//! Dono: `dispatch`. Liga ao ator o [`Coordination`] (envio entre agentes,
//! permissões, atividade, maestro) e as rotas /targets, /conversation,
//! /permission*, /activity, /retry, /message, /maestro*, /peers, /status e
//! /dispatch.
//!
//! O core mantém a assinatura destas funções, que o `actor.rs` chama; o
//! corpo é do dono. A regra mora nas features (`dispatch`, `permission`,
//! `maestro`); aqui só se monta o mundo que elas leem e se executa o que
//! devolvem.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::Path;
use std::sync::Arc;
use std::time::SystemTime;

use serde_json::json;

use super::{Actor, Node, Replier, not_ported};
use crate::commons::clock::local_offset_secs;
use crate::commons::ids::NodeId;
use crate::features::activity::model::Activity;
use crate::features::agent::claude::catalog as claude_catalog;
use crate::features::agent::claude::transcript::{MODEL_TAIL_BYTES, last_model_at};
use crate::features::agent::model::AgentProfile;
use crate::features::agent::model_catalog::ModelCatalog;
use crate::features::agent::store::Profiles;
use crate::features::chat::runtime::Source as ChatSource;
use crate::features::dispatch::coordination::Links;
use crate::features::dispatch::coordination::{Coordination, Outward, World};
use crate::features::dispatch::marker::{
    LastMarker, MARKER_TAIL_BYTES, MarkerConfig, last_marker_at,
};
use crate::features::dispatch::profile::TargetProfile;
use crate::features::dispatch::request::DispatchRequest;
use crate::features::dispatch::routes as dispatch;
use crate::features::dispatch::service::workbench_of;
use crate::features::dispatch::{Dispatcher, Hold, Hook, Surface};
use crate::features::maestro::controller::{self, MaestroEffect, MaestroWiring};
use crate::features::maestro::plan::MaestroPlan;
use crate::features::maestro::planner::MaestroContext;
use crate::features::maestro::routes as maestro;
use crate::features::node::model::NodeConfig;
use crate::features::node::model::NodeKind;
use crate::features::permission::routes as permission;
use crate::features::terminal::model::peek_lines;
use crate::features::trace::routes::{NodeIdentities, NodeIdentity, TraceRoutes};
use crate::features::trace::store::TraceLog;
use crate::features::workbench::model::WorkbenchConfig;
use crate::features::workspace::model::WorkspaceConfig;
use crate::log;
use crate::ports::notifier::{Notice, NoticeClick, SoundError};
use crate::protocol::handler::{RouteReply, RouteRequest};
use crate::protocol::replies::PermissionCard;
use crate::protocol::route_replies::{MaestroSet, Peeked, StatusReply};
use crate::protocol::routes::FeatureRoute;
use crate::runtime::org::screen_id;

/// O estado do dispatch dentro do ator.
#[derive(Default)]
pub(super) struct DispatchState {
    /// A fila de prompts lê a atividade e envia "de você" por aqui.
    pub(super) coordination: Coordination,
    /// Os terminais de nó já registrados no Dispatcher: id do terminal →
    /// `bancada/nó` e a geração que foi registrada.
    registered: HashMap<NodeId, (String, u64)>,
}

/// O que o chat lê do dispatch (o `ChatHost` do `chat_commands`). Leitura só:
/// o `OrgHost` empresta o `DispatchState` junto da organização.
impl DispatchState {
    /// A atividade do terminal `bancada/nó`.
    pub(super) fn activity(&self, address: &str) -> Option<Activity> {
        self.coordination
            .dispatcher
            .target(address)
            .map(|t| t.activity().clone())
    }

    pub(super) fn held(&self, address: &str, now: SystemTime) -> Vec<(String, Hold)> {
        self.coordination.dispatcher.held(address, now)
    }

    /// O transcript que o gancho `/conversation` relatou para o nó e o início
    /// do turno em curso (`chat.liveSource` do Swift).
    pub(super) fn source(&self, bench: &WorkbenchConfig, node: &str) -> Option<ChatSource> {
        let config = bench.nodes.iter().find(|n| n.id == node)?;
        let path = config.transcript.as_deref().filter(|p| !p.is_empty())?;
        let address = format!("{}/{node}", bench.name);
        Some(ChatSource {
            path: path.into(),
            not_before: self
                .coordination
                .dispatcher
                .target(&address)
                .and_then(|t| t.turn_started_at()),
        })
    }

    /// Os pedidos de permissão em aberto da bancada para a bandeja do chat —
    /// todos, empilhados como no Swift.
    pub(super) fn permissions(
        &self,
        bench: &WorkbenchConfig,
        now: SystemTime,
    ) -> Vec<PermissionCard> {
        self.coordination
            .desk
            .pending_at(&bench.name, now)
            .into_iter()
            .map(|ask| ask.card())
            .collect()
    }
}

/// O que as features leem do ator, emprestado só enquanto a chamada dura.
/// A tela do terminal é lida já pronta, porque o `rows_text` pede `&mut`.
struct View<'a> {
    screens: HashMap<String, Vec<String>>,
    running: HashSet<String>,
    workbenches: &'a [WorkbenchConfig],
    workspaces: &'a [WorkspaceConfig],
    profiles: &'a Profiles,
    authorized: bool,
    app_active: bool,
    /// A bancada na tela.
    active: Option<&'a str>,
    focused: Option<&'a str>,
    home: &'a str,
    data: &'a Path,
    activities: HashMap<String, Activity>,
    /// O `PATH` dos terminais, para dizer se um CLI está na máquina. Montado
    /// só quando o maestro pergunta: a vista nasce a cada tique.
    path: std::cell::OnceCell<String>,
    pty: &'a dyn crate::ports::pty::PtyDriver,
    cli_dir: std::path::PathBuf,
    is_executable: crate::features::agent::claude::catalog::Executable,
    /// As bancadas que um Duo toca.
    attended: HashSet<String>,
}

impl View<'_> {
    fn path(&self) -> &str {
        self.path.get_or_init(|| {
            crate::features::terminal::environment::for_child(
                self.pty,
                &self.cli_dir,
                &crate::features::processes::mark::inherited(),
            )
            .into_iter()
            .find(|(k, _)| k == "PATH")
            .map(|(_, v)| v)
            .unwrap_or_default()
        })
    }
}

impl Surface for View<'_> {
    fn running(&self, address: &str) -> bool {
        self.running.contains(address)
    }

    /// Você está olhando para ESTE terminal: o app na frente e o foco do
    /// teclado nele (`isFocused` do Swift), como a UI diz pelo `ui_focus`.
    fn focused(&self, address: &str) -> bool {
        self.app_active && self.focused == Some(address)
    }

    fn peek(&self, address: &str, lines: usize) -> Vec<String> {
        self.screens
            .get(address)
            .map(|rows| peek_lines(rows.clone(), lines))
            .unwrap_or_default()
    }

    /// Síncrono, dentro do ator: a cauda é de 512 KiB e o `Stop` relê no
    /// máximo sete vezes. Se pesar, sai por `run_later`.
    fn last_marker(&self, transcript: &Path, marker: &MarkerConfig) -> Option<LastMarker> {
        last_marker_at(transcript, marker, MARKER_TAIL_BYTES)
    }
}

impl World for View<'_> {
    fn workbench(&self, name: &str) -> Option<WorkbenchConfig> {
        self.workbenches.iter().find(|b| b.name == name).cloned()
    }

    fn in_view(&self, address: &str) -> bool {
        let name = address.split_once('/').map_or(address, |(name, _)| name);
        self.app_active
            && self
                .workbenches
                .iter()
                .any(|b| b.name == name && self.active == Some(b.id.as_str()))
    }

    fn notifier_authorized(&self) -> bool {
        self.authorized
    }

    fn attended(&self, address: &str) -> bool {
        self.attended.contains(workbench_of(address))
    }
}

impl MaestroWiring for View<'_> {
    fn bench(&self, name: &str) -> Option<WorkbenchConfig> {
        World::workbench(self, name)
    }

    /// Como o `makeMaestro` do Swift: pedido de permissão parado é turno em
    /// curso; shell "trabalhando" é só log correndo e vai com o segundo plano.
    fn context(&self, bench: &WorkbenchConfig, caller: &str) -> MaestroContext<'_> {
        let mut context = MaestroContext::new(caller, self.profiles.clone(), self.home);
        let data = self.data.to_path_buf();
        context.catalog = Box::new(move |profile| catalog(&data, profile));
        context.installed =
            Box::new(|profile| profile.is_installed(self.path(), self.home, self.is_executable));
        let state = |id: &str| self.activities.get(&format!("{}/{id}", bench.name));
        let shells: HashSet<&str> = bench
            .nodes
            .iter()
            .filter(|n| n.kind == NodeKind::Shell)
            .map(|n| n.id.as_str())
            .collect();
        for node in &bench.nodes {
            let id = node.id.as_str();
            match state(id) {
                Some(Activity::Working | Activity::Asking) if shells.contains(id) => {
                    context.background.insert(id.to_owned());
                }
                Some(Activity::Working | Activity::Asking) => {
                    context.working.insert(id.to_owned());
                }
                Some(Activity::Background | Activity::Awaiting(_)) => {
                    context.background.insert(id.to_owned());
                }
                _ => {}
            }
        }
        let suggested = bench
            .project
            .as_deref()
            .and_then(|project| {
                self.workspaces
                    .iter()
                    .find(|w| w.projects.iter().any(|p| p.id == project))
            })
            .and_then(|w| w.last_configs.clone())
            .unwrap_or_default();
        context.suggested_config = Box::new(move |cli| suggested.get(cli).cloned());
        context
    }

    fn activity(&self, address: &str) -> Option<Activity> {
        self.activities.get(address).cloned()
    }

    fn profiles(&self) -> BTreeMap<String, AgentProfile> {
        self.profiles.clone()
    }

    fn catalog(&self, profile: &AgentProfile) -> Option<ModelCatalog> {
        catalog(self.data, profile)
    }

    fn installed(&self, profile: &AgentProfile) -> bool {
        profile.is_installed(self.path(), self.home, self.is_executable)
    }

    fn home(&self) -> String {
        self.home.to_owned()
    }
}

/// O catálogo de modelos do Claude Code, do cache que a feature `agent` grava;
/// o de um CLI que fala ACP, da última conversa que um nó dele abriu.
fn catalog(data: &Path, profile: &AgentProfile) -> Option<ModelCatalog> {
    if profile.speaks_acp() {
        let key = crate::features::acp::catalog::cache_key(&profile.command)?;
        return crate::features::acp::catalog::load_cache(
            &crate::features::acp::catalog::cache_file(data, &key),
        );
    }
    if !claude_catalog::applies_to(profile) {
        return None;
    }
    claude_catalog::load_cache(&claude_catalog::cache_file(data)).map(|c| c.catalog)
}

impl Actor {
    pub(super) fn dispatch_route(
        &mut self,
        route: FeatureRoute,
        request: RouteRequest,
        reply: Replier,
    ) {
        use FeatureRoute::*;
        let now = SystemTime::now();
        let prompted = self.naming_route(route, &request);
        let handled = match route {
            Targets => self.with_coordination(|c, w| dispatch::targets(c, &request, now, w)),
            Conversation => {
                self.with_coordination(|c, w| dispatch::conversation(c, &request, now, w))
            }
            PermissionAnswer => {
                self.with_coordination(|c, w| permission::answer(c, &request, now, w))
            }
            Permissions => self.with_coordination(|c, w| permission::list(c, &request, now, w)),
            PermissionOpen => self.with_coordination(|c, w| permission::open(c, &request, now, w)),
            PermissionPoll => self.with_coordination(|c, w| permission::poll(c, &request, now, w)),
            // As linhas que o agente está escrevendo: só interessam à conversa
            // por voz, e não são estado do turno.
            Activity if request.param("event") == Some("say") => {
                let caller = self
                    .dispatch
                    .coordination
                    .hook_caller(request.origin.as_deref(), request.param("target"));
                if let (Some(address), Ok(delta)) = (caller, serde_json::from_slice(&request.body))
                {
                    self.speech_line(&address, delta);
                }
                let _ = reply.send(RouteReply::ok(json!({"ok": true})));
                return;
            }
            Activity => self.with_coordination(|c, w| dispatch::activity(c, &request, now, w)),
            Retry => self.with_coordination(|c, w| dispatch::retry(c, &request, now, w)),
            Message => self.with_coordination(|c, w| dispatch::message(c, &request, now, w)),
            Maestro => self.with_coordination(|c, w| maestro::maestro(c, &request, now, w, w)),
            Peers => self.with_coordination(|c, w| dispatch::peers(c, &request, now, w)),
            Dispatch => self.with_coordination(|c, w| dispatch::dispatch(c, &request, now, w)),
            MaestroGuide => (self.set_maestro(&request), Vec::new()),
            Status => return self.status(&request, reply),
            Peek => (self.peek(&request), Vec::new()),
            other => return not_ported(other, reply),
        };
        let (answer, out) = handled;
        let delivered = answer.json["ok"] != false;
        let _ = reply.send(answer);
        self.dispatch_apply(out);
        if let Some(prompted) = prompted.filter(|_| delivered) {
            self.naming_delivered(prompted);
        }
    }

    /// O laço de 250 ms. Antes de tudo, os terminais de nó que nasceram ou
    /// morreram desde o último tique entram e saem do Dispatcher.
    pub(super) fn dispatch_tick(&mut self, now: SystemTime) {
        self.dispatch_sync(now);
        let out = self.with_coordination(|c, w| ((), c.tick(now, w))).1;
        self.dispatch_apply(out);
    }

    /// Depois de a tela receber os bytes de `node`.
    ///
    /// O terminal que acabou de subir escreve (o prompt do shell, o banner da
    /// TUI) antes do tique que o registraria: sem registrar aqui, essa saída
    /// se perdia, o alvo nunca "via saída" e nunca ficava pronto para receber.
    pub(super) fn dispatch_output(&mut self, node: &NodeId, now: SystemTime) {
        let Some((address, generation)) = self
            .nodes
            .get(node)
            .and_then(|n| Some((n.address.clone()?, n.generation)))
        else {
            return;
        };
        match self.dispatch.registered.get(node) {
            Some(seen) if *seen == (address.clone(), generation) => {}
            Some((old, _)) => {
                let old = old.clone();
                self.dispatch.registered.remove(node);
                if !self.dispatch.coordination.dispatcher.is_suspended(&old) {
                    let out = self
                        .with_coordination(|c, w| ((), c.unregister(&old, now, w)))
                        .1;
                    self.dispatch_apply(out);
                }
                self.dispatch_register(node, now);
            }
            None => self.dispatch_register(node, now),
        }
        self.with_screens(Some(&address), |c, w| {
            c.output(&address, now, w);
            ((), Vec::new())
        });
    }

    /// O que um nó que fala por protocolo relata, como se fosse o gancho do
    /// CLI: o turno abriu, fechou, falhou, pediu permissão.
    pub(super) fn dispatch_hook(&mut self, address: &str, hook: Hook) {
        let now = SystemTime::now();
        let out = self
            .with_coordination(|c, w| ((), c.hook(address, hook, now, w).unwrap_or_default()))
            .1;
        self.dispatch_apply(out);
    }

    /// O pedido aberto por protocolo também vai ao maestro que aprova pelo time.
    pub(super) fn dispatch_notify_approver(
        &mut self,
        ask: &crate::features::permission::model::PermissionAsk,
    ) {
        self.with_coordination(|c, w| {
            permission::notify_approver(c, ask, w);
            ((), Vec::new())
        });
    }

    /// Tira o Coordination do ator enquanto a feature roda, para o mundo
    /// poder emprestar o resto do estado.
    fn with_coordination<T>(
        &mut self,
        run: impl FnOnce(&mut Coordination, &View<'_>) -> (T, Vec<Outward>),
    ) -> (T, Vec<Outward>) {
        self.with_screens(None, run)
    }

    /// Como `with_coordination`, mas lendo só a tela de `only` quando dado:
    /// a saída do pty chega a cada pedaço de bytes, e montar a tela de todos
    /// os nós ali é trabalho à toa.
    fn with_screens<T>(
        &mut self,
        only: Option<&str>,
        run: impl FnOnce(&mut Coordination, &View<'_>) -> (T, Vec<Outward>),
    ) -> (T, Vec<Outward>) {
        let mut coordination = std::mem::take(&mut self.dispatch.coordination);
        let activities = coordination
            .dispatcher
            .addresses()
            .into_iter()
            .filter_map(|a| {
                let activity = coordination.dispatcher.target(&a)?.activity().clone();
                Some((a, activity))
            })
            .collect();
        let mut screens = HashMap::new();
        let mut running = HashSet::new();
        for node in self.nodes.values_mut() {
            let Some(address) = node.address.clone() else {
                continue;
            };
            if node.session.is_some() && node.info.alive {
                running.insert(address.clone());
            }
            if only.is_none_or(|o| o == address) {
                screens.insert(address, node.text_rows());
            }
        }
        let view = View {
            screens,
            running,
            workbenches: &self.org.state.workbenches,
            workspaces: &self.org.state.workspaces,
            profiles: &self.org.profiles,
            authorized: self.drivers.notifier.authorized(),
            app_active: self.app_active,
            active: self.bench_on_screen(),
            focused: self.focused.as_deref(),
            home: &self.org.home,
            data: self.config.paths.home(),
            activities,
            path: std::cell::OnceCell::new(),
            pty: &*self.drivers.pty,
            cli_dir: self.config.paths.cli_dir(),
            is_executable: self.drivers.is_executable,
            attended: self.duo_attended(),
        };
        let result = run(&mut coordination, &view);
        self.dispatch.coordination = coordination;
        result
    }

    /// A bancada do terminal mudou de nome: o mesmo alvo passa a atender pelo
    /// endereço novo, com as esperas e a atividade dele. O nó e o registro
    /// trocam junto, mantendo a geração: com só um dos três trocado, a origem
    /// dos ganchos e a saída do pty caíam no nome velho, ou o `dispatch_sync`
    /// recriava o alvo do zero.
    pub(super) fn dispatch_rename(&mut self, old: &str, new: &str) {
        self.dispatch.coordination.rekey(old, new);
        self.voice_rename(old, new);
        for node in self.nodes.values_mut() {
            if node.address.as_deref() == Some(old) {
                node.address = Some(new.to_owned());
            }
        }
        for (address, _) in self.dispatch.registered.values_mut() {
            if address == old {
                new.clone_into(address);
            }
        }
        if self.focused.as_deref() == Some(old) {
            self.focused = Some(new.to_owned());
        }
    }

    /// Registra os terminais de nó novos e tira os que saíram.
    pub(super) fn dispatch_sync(&mut self, now: SystemTime) {
        let live: HashMap<NodeId, (String, u64)> = self
            .nodes
            .iter()
            .filter_map(|(id, node)| Some((id.clone(), (node.address.clone()?, node.generation))))
            .collect();
        // Saiu, ou subiu de novo (outra geração): o alvo velho sai. O Swift
        // cria um `Target` novo a cada `makeNode`.
        let gone: Vec<(NodeId, String)> = self
            .dispatch
            .registered
            .iter()
            .filter(|(id, seen)| live.get(*id) != Some(*seen))
            .map(|(id, (address, _))| (id.clone(), address.clone()))
            .collect();
        for (id, address) in gone {
            // Suspenso (decisão 108): o alvo fica congelado; quando o agente
            // acorda, o registro novo herda a fila dele.
            let bench_open = address.split_once('/').is_some_and(|(name, _)| {
                self.org
                    .state
                    .workbenches
                    .iter()
                    .any(|b| b.name == name && self.org.live.contains(&b.id))
            });
            if bench_open && self.dispatch.coordination.dispatcher.is_suspended(&address) {
                if live.contains_key(&id) {
                    self.dispatch.registered.remove(&id);
                }
                continue;
            }
            self.dispatch.registered.remove(&id);
            let out = self
                .with_coordination(|c, w| ((), c.unregister(&address, now, w)))
                .1;
            self.dispatch_apply(out);
        }
        let fresh: Vec<NodeId> = live
            .into_keys()
            .filter(|id| !self.dispatch.registered.contains_key(id))
            .collect();
        for id in fresh {
            self.dispatch_register(&id, now);
        }
    }

    /// Põe no Dispatcher o terminal de nó `id`. Fala por gancho quem subiu com
    /// os argumentos de relato (`LaunchPlan.hooked`, `main.swift:2763`).
    pub(super) fn dispatch_register(&mut self, id: &NodeId, now: SystemTime) {
        let Some((address, generation, hooked)) = self
            .nodes
            .get(id)
            .and_then(|n| Some((n.address.clone()?, n.generation, n.hooked)))
        else {
            return;
        };
        let target = self
            .agent_profile(&address)
            .as_ref()
            .map(TargetProfile::from_agent);
        self.dispatch
            .coordination
            .register(address.clone(), target, hooked, now);
        self.dispatch
            .registered
            .insert(id.clone(), (address.clone(), generation));
        self.resume_interrupted(&address);
    }

    /// O papel de quem não tem flag de system prompt vai como primeira
    /// mensagem (`TerminalNode.swift:326`): o alvo entra agora, sem esperar o
    /// tique, e o texto espera na fila até a TUI ficar pronta.
    pub(super) fn dispatch_enqueue_role(&mut self, address: &str, prompt: String) {
        let now = SystemTime::now();
        let pending = self.dispatch.registered.values().any(|(a, _)| a == address);
        if !pending {
            let id = self
                .nodes
                .iter()
                .find(|(_, n)| n.address.as_deref() == Some(address))
                .map(|(id, _)| id.clone());
            if let Some(id) = id {
                self.dispatch_register(&id, now);
            }
        }
        let size = prompt.chars().count();
        if self
            .dispatch
            .coordination
            .dispatcher
            .enqueue(address, prompt)
        {
            log!("terminal[{address}]: papel enfileirado ({size} caracteres)");
        }
    }

    /// Você digitou no terminal `node` — o `input` e o `paste` do `/ui`, nunca
    /// a injeção. Qual tecla chega ao pty (o ⌘ dos atalhos não chega) a UI
    /// decide (`reachesPty`); aqui a tecla que chegou fecha o pedido de
    /// permissão, cancela a nova tentativa e zera a cadeia (`userTyped`).
    pub(super) fn dispatch_user_typed(
        &mut self,
        node: &NodeId,
        key: crate::features::dispatch::Keystroke,
    ) {
        let Some((address, _)) = self.dispatch.registered.get(node).cloned() else {
            return;
        };
        let now = SystemTime::now();
        let submit = key == crate::features::dispatch::Keystroke::Submit;
        let out = self
            .with_coordination(|c, w| ((), c.user_typed(&address, key, now, w)))
            .1;
        self.dispatch_apply(out);
        if submit {
            self.conversation_moved(&address);
        }
    }

    /// O pedido deste terminal foi respondido por fora da tela.
    pub(super) fn dispatch_answered(&mut self, address: &str, now: SystemTime) {
        let out = self
            .with_coordination(|c, w| ((), c.answered(address, now, w)))
            .1;
        self.dispatch_apply(out);
    }

    /// A bancada `name` ficou na frente (ou saiu dela): o "terminou" dos
    /// terminais dela já foi visto (`main.swift:714`).
    pub(super) fn dispatch_workbench_opened(&mut self, name: &str) {
        self.dispatch.coordination.workbench_opened(name);
    }

    /// O perfil do agente do nó, pelo `agent` do `NodeConfig`. Shell é `None`.
    fn agent_profile(&mut self, address: &str) -> Option<AgentProfile> {
        let (bench, node) = address.split_once('/')?;
        let config = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)?
            .nodes
            .iter()
            .find(|n| n.id == node)?
            .clone();
        if config.kind != NodeKind::Agent {
            return None;
        }
        let key = config.agent?;
        self.org.profiles.get(&key).cloned()
    }

    /// O terminal de nó com este endereço.
    pub(super) fn node_at(&self, address: &str) -> Option<(&NodeId, &Node)> {
        self.nodes
            .iter()
            .find(|(_, n)| n.address.as_deref() == Some(address))
    }

    /// Executa o que as features devolveram.
    pub(super) fn dispatch_apply(&mut self, out: Vec<Outward>) {
        for effect in out {
            match effect {
                Outward::Write { address, bytes } => {
                    let Some(id) = self.node_at(&address).map(|(id, _)| id.clone()) else {
                        continue;
                    };
                    if let Err(error) = self.write(&id, &bytes) {
                        log!("dispatch[{address}]: escrita falhou — {error}");
                    }
                }
                Outward::Prompt {
                    address,
                    text,
                    images,
                } => self.acp_prompt(&address, &text, &images),
                Outward::Conversation {
                    address,
                    id,
                    transcript,
                } => self.record_conversation(&address, &id, transcript.as_deref()),
                Outward::Maestro(effect) => self.maestro_apply(effect),
                Outward::Notify(n) => {
                    let name = self.shown_name(&n.workbench, &n.node);
                    let n = n.called(name.as_deref());
                    self.drivers.notifier.post(Notice {
                        identifier: n.identifier,
                        title: n.title,
                        body: n.body,
                        click: NoticeClick::Terminal {
                            workbench: n.workbench,
                            node: n.node,
                        },
                    });
                }
                Outward::Sound { name, volume } => {
                    if let Err(error) = self.drivers.notifier.play_sound(&name, volume) {
                        log!("atenção: {error} — veja os nomes em /System/Library/Sounds");
                        // Nome errado não cala o certo pela janela de 1,5s.
                        if matches!(error, SoundError::Unknown(_)) {
                            self.dispatch.coordination.sound_failed();
                        }
                    }
                }
                Outward::Withdraw { identifier } => self.drivers.notifier.withdraw(&identifier),
                // Depois das releituras do `Stop`: a resposta inteira já está no
                // transcript quando o histórico a lê (`AppControl.turnEnded`).
                Outward::TurnStarted { address } => {
                    self.turn_moved(&address, true);
                    self.duo_turn_started(&address);
                }
                Outward::TurnEnded {
                    address,
                    transcript,
                    started_at,
                } => {
                    self.turn_moved(&address, false);
                    self.chat_turn_ended(&address);
                    self.naming_turn_ended(&address);
                    self.duo_turn_ended(&address, transcript, started_at);
                }
                Outward::Spoke { address } => self.conversation_moved(&address),
            }
        }
    }

    /// `AppControl.recordConversation`: o transcript é conferido mesmo com a
    /// conversa igual — depois de um rebuild o id volta do arquivo e o
    /// caminho não.
    pub(super) fn record_conversation(
        &mut self,
        address: &str,
        id: &str,
        transcript: Option<&str>,
    ) {
        let Some((bench, node)) = address.split_once('/') else {
            return;
        };
        let Some(config) = self
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|b| b.name == bench)
            .and_then(|b| b.nodes.iter_mut().find(|n| n.id == node))
        else {
            return;
        };
        let mut changed = false;
        if let Some(transcript) = transcript.filter(|t| !t.is_empty())
            && config.transcript.as_deref() != Some(transcript)
        {
            config.transcript = Some(transcript.to_owned());
            changed = true;
        }
        if config.conversation_id.as_deref() != Some(id) {
            let before = config
                .conversation_id
                .clone()
                .unwrap_or_else(|| "nenhuma".to_owned());
            // Conversa nova, assunto novo: o próximo pedido dá outro nome.
            if config.conversation_id.is_some() && config.names_itself() {
                config.name = None;
            }
            config.conversation_id = Some(id.to_owned());
            config.conversation_started = Some(true);
            changed = true;
            log!("conversa[{address}]: {before} → {id}");
        }
        if changed {
            self.persist();
        }
    }

    /// Um Duo muda o time de uma bancada dos projetos dele. `Err` traz o que o
    /// planejador recusou, e aí nada mudou.
    pub(super) fn maestro_for_duo(
        &mut self,
        bench: &str,
        plan: &MaestroPlan,
    ) -> Result<(), String> {
        let run = |view: &View<'_>| controller::apply_for_duo(view, bench, plan);
        let (reply, _) = self.with_coordination(|_, view| (run(view), Vec::new()));
        if reply.status != 200 {
            let errors: Vec<&str> = reply.json["errors"]
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(|e| e.as_str())
                .collect();
            let alone = reply.json["error"].as_str().unwrap_or("o plano não valeu");
            return Err(if errors.is_empty() {
                alone.to_owned()
            } else {
                errors.join("; ")
            });
        }
        for effect in reply.effects {
            self.maestro_apply(effect);
        }
        Ok(())
    }

    /// O que o maestro mandou mudar. Montar, reerguer e tirar terminal da tela
    /// é da fiação dos nós (core); aqui fica a bancada gravada e a trilha.
    fn maestro_apply(&mut self, effect: MaestroEffect) {
        match effect {
            MaestroEffect::Commit(next) => {
                if let Some(slot) = self
                    .org
                    .state
                    .workbenches
                    .iter_mut()
                    .find(|b| b.id == next.id)
                {
                    *slot = *next;
                }
            }
            MaestroEffect::Persist => self.persist(),
            MaestroEffect::Trace { address, text } => self.maestro_trace(address, text),
            // A bancada gravada já é a nova (`Commit` vem antes): subir é
            // abrir os terminais que faltam; reiniciar é tirar e subir de novo.
            MaestroEffect::Spawn { bench, .. } => self.maestro_open(&bench),
            MaestroEffect::Restart { bench, node } => {
                self.maestro_close(&bench, &node);
                self.maestro_open(&bench);
            }
            MaestroEffect::Reconfigure { bench, node } => self.maestro_reconfigure(&bench, &node),
            MaestroEffect::Dispose { bench, node } => self.maestro_close(&bench, &node),
            MaestroEffect::RedrawEdges { .. } | MaestroEffect::Arrange { .. } => self.publish_org(),
            MaestroEffect::PermissionAnswered { .. } => {}
        }
    }

    /// A bancada gravada já tem o modelo e o esforço novos (`Commit` vem antes);
    /// a conversa aberta é levada até eles. Fora do ar, o arranque os pede.
    fn maestro_reconfigure(&mut self, bench: &str, node: &str) {
        let Some((id, config)) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)
            .and_then(|b| Some((b.id.clone(), b.nodes.iter().find(|n| n.id == node)?.clone())))
        else {
            return;
        };
        let mut wanted = config.clone();
        self.acp_reconfigure(&id, &config, &mut wanted);
    }

    /// A linha do maestro na trilha da bancada, carimbada como ele, como o
    /// `wiring.trace` do Swift. Grava em disco: fora do ator.
    fn maestro_trace(&mut self, address: String, text: String) {
        let Some((bench, node)) = address.split_once('/') else {
            return;
        };
        let Some(workbench) = self.org.state.workbenches.iter().find(|b| b.name == bench) else {
            return;
        };
        let Some(config) = workbench.nodes.iter().find(|n| n.id == node).cloned() else {
            return;
        };
        let profile = config
            .agent
            .as_ref()
            .and_then(|k| self.org.profiles.get(k))
            .cloned();
        let workbench_id = workbench.id.clone();
        let dir = self.config.paths.workbenches_dir();
        let home = std::path::PathBuf::from(&self.org.home);
        let inbox = self.inbox.clone();
        tokio::task::spawn_blocking(move || {
            let identity = NodeIdentity {
                workbench_id,
                cli: profile
                    .as_ref()
                    .map(|p| p.display_name.clone())
                    .or_else(|| config.agent.clone()),
                model: literal_model(&config, profile.as_ref(), &home),
                conversation: config.conversation_id.clone(),
            };
            let routes = TraceRoutes {
                log: TraceLog::new(dir, Arc::new(local_offset_secs)),
                identities: Box::new(One(address.clone(), identity)),
            };
            if routes.record(&address, &text, SystemTime::now()).is_none() {
                log!("trilha[{address}]: não gravou — {text}");
                return;
            }
            let job = |actor: &mut Actor| actor.reindex();
            let _ = inbox.blocking_send(super::Msg::Run(Box::new(job)));
        });
    }

    fn bench_id(&self, name: &str) -> Option<String> {
        self.org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == name)
            .map(|b| b.id.clone())
    }

    fn maestro_open(&mut self, bench: &str) {
        if let Some(id) = self.bench_id(bench) {
            self.open_terminals(&id);
        }
    }

    fn maestro_close(&mut self, bench: &str, node: &str) {
        let Some(id) = self.bench_id(bench).and_then(|b| screen_id(&b, node)) else {
            return;
        };
        if self.nodes.contains_key(&id)
            && let Err(error) = self.close(&id)
        {
            log!("maestro[{bench}/{node}]: não fechou — {error}");
        }
    }

    /// `GET /maestro?target=<bancada/nó>&on=1|0` — liga o maestro de fora, como
    /// o checkbox do formulário. De dentro de um terminal seria um agente se
    /// promovendo (ADR-066).
    fn set_maestro(&mut self, request: &RouteRequest) -> RouteReply {
        if request.origin.is_some() {
            return RouteReply::err(
                400,
                "só o usuário liga o maestro — de dentro de um terminal, não",
            );
        }
        let target = request.param("target").unwrap_or_default().to_owned();
        let on = request.param("on") != Some("0");
        let refused = (|| {
            // O split do Swift descarta a peça vazia: "deck/" não tem nó.
            let (bench, node) = target
                .split_once('/')
                .filter(|(b, n)| !b.is_empty() && !n.is_empty())
                .ok_or("bancada desconhecida")?;
            let config = self
                .org
                .state
                .workbenches
                .iter_mut()
                .find(|b| b.name == bench)
                .ok_or("bancada desconhecida")?;
            let name = config.name.clone();
            let node = config
                .nodes
                .iter_mut()
                .find(|n| n.id == node)
                .ok_or("nó desconhecido")?;
            if node.kind != NodeKind::Agent {
                return Err("não é um agente");
            }
            if node.is_maestro() != on {
                node.maestro = on.then_some(true);
                let id = node.id.clone();
                log!(
                    "bancada {name}: nó \"{id}\" {}",
                    if on {
                        "virou maestro"
                    } else {
                        "deixou de ser maestro"
                    }
                );
                return Ok(Some((name, id)));
            }
            Ok(None)
        })();
        match refused {
            Ok(changed) => {
                // Como o detach/makeNode do Swift: o maestro sobe de novo com a
                // guia e as ligações implícitas no system prompt.
                if let Some((bench, node)) = changed {
                    self.persist();
                    self.maestro_close(&bench, &node);
                    self.maestro_open(&bench);
                    self.publish_org();
                }
                RouteReply::ok(MaestroSet {
                    ok: true,
                    target,
                    maestro: on,
                })
            }
            Err("não é um agente") => RouteReply::err(400, format!("'{target}' não é um agente")),
            Err(kind) => RouteReply::err(400, format!("{kind} '{target}'")),
        }
    }

    /// O que você mandou pelo chat (`chat.send` do Swift): `from: nil` de
    /// propósito — quem manda é VOCÊ, e as guardas de cadeia só valem entre
    /// agentes. `Err` traz o texto do erro para o chat mostrar.
    pub(super) fn dispatch_chat_send(
        &mut self,
        workbench_id: &str,
        node: &str,
        text: &str,
    ) -> Result<(), String> {
        self.dispatch_send(workbench_id, node, text, true)
    }

    /// "Enviar agora" numa mensagem que espera; sai no próximo tique.
    pub(super) fn dispatch_send_now(
        &mut self,
        workbench_id: &str,
        node: &str,
        text: &str,
        now: SystemTime,
    ) -> Result<(), String> {
        let address = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == workbench_id)
            .map(|b| format!("{}/{node}", b.name))
            .ok_or("bancada sumiu")?;
        self.dispatch
            .coordination
            .dispatcher
            .send_now(&address, text, now)
            .map_err(|e| e.to_string())
    }

    /// `live` é o que você manda agora, pelo chat; o resto (a limpeza da
    /// bancada) espera o turno e a pergunta aberta.
    pub(super) fn dispatch_send(
        &mut self,
        workbench_id: &str,
        node: &str,
        text: &str,
        live: bool,
    ) -> Result<(), String> {
        let Some(name) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == workbench_id)
            .map(|b| b.name.clone())
        else {
            return Err("bancada sumiu".to_owned());
        };
        let mut request = DispatchRequest::new(format!("{name}/{node}"));
        request.text = Some(text.to_owned());
        self.with_coordination(|c, w| {
            let sent = if live {
                c.dispatcher.dispatch_chat(&request, &Links(w))
            } else {
                c.dispatcher.dispatch_queued(&request, &Links(w))
            };
            (sent.map(|_| ()).map_err(|e| e.to_string()), Vec::new())
        })
        .0
    }

    /// O botão da bandeja do chat (`permission_answer` do `/ui`): o mesmo
    /// caminho do `POST /permission/answer` — `answer`, `choice` da pergunta
    /// única ou `answers` do AskUserQuestion com várias. `Err` traz o texto do
    /// erro da rota.
    pub(super) fn dispatch_permission_answer(
        &mut self,
        answer: &crate::protocol::chat::PermissionAnswer,
    ) -> Result<(), String> {
        use crate::protocol::chat::PermissionChoice;
        let mut query = HashMap::from([("id".to_owned(), answer.request.clone())]);
        if let Some(choice) = &answer.answer {
            let raw = match choice {
                PermissionChoice::Allow => "allow",
                PermissionChoice::Always => "always",
                PermissionChoice::Deny => "deny",
            };
            query.insert("answer".to_owned(), raw.to_owned());
        }
        if let Some(choice) = &answer.choice {
            query.insert("choice".to_owned(), choice.clone());
        }
        let body = answer
            .answers
            .as_ref()
            .map(|answers| json!({ "answers": answers }).to_string().into_bytes())
            .unwrap_or_default();
        let request = RouteRequest {
            method: "POST".to_owned(),
            target: "/permission/answer".to_owned(),
            path: "/permission/answer".to_owned(),
            query,
            body,
            origin: None,
        };
        let now = SystemTime::now();
        let (reply, out) = self.with_coordination(|c, w| permission::answer(c, &request, now, w));
        self.dispatch_apply(out);
        if reply.status == 200 {
            Ok(())
        } else {
            Err(reply.json["error"]
                .as_str()
                .unwrap_or("resposta recusada")
                .to_owned())
        }
    }

    /// O comando `retry` do `/ui`: a mesma rota `/retry`, para o card dizer
    /// "tentar agora" ou "cancelar tentativa" sem HTTP.
    pub(super) fn retry_node(&mut self, address: &str, now_flag: bool) -> Result<(), String> {
        let mut query = HashMap::from([("target".to_owned(), address.to_owned())]);
        if now_flag {
            query.insert("now".to_owned(), "1".to_owned());
        }
        let request = RouteRequest {
            method: "POST".to_owned(),
            target: "/retry".to_owned(),
            path: "/retry".to_owned(),
            query,
            body: Vec::new(),
            origin: None,
        };
        let now = SystemTime::now();
        let (reply, out) = self.with_coordination(|c, w| dispatch::retry(c, &request, now, w));
        self.dispatch_apply(out);
        if reply.status == 200 {
            Ok(())
        } else {
            Err(reply.json["error"]
                .as_str()
                .unwrap_or("tentativa recusada")
                .to_owned())
        }
    }

    /// `GET /peek?target=<bancada/id>[&lines=n]` — `ControlSocket.swift:744`:
    /// o que o terminal realmente exibe. De dentro de um terminal, só de
    /// vizinho; o id de terminal (`t1`, `1a2b3c4d.b`) vale como reserva para
    /// quem chama de fora.
    fn peek(&mut self, request: &RouteRequest) -> RouteReply {
        let target = request
            .param("target")
            .or_else(|| request.param("id"))
            .unwrap_or_default()
            .to_owned();
        let count = request
            .param("lines")
            .and_then(|n| n.parse::<i64>().ok())
            .unwrap_or(20)
            .clamp(1, 200) as usize;
        let origin = request
            .origin
            .clone()
            .filter(|o| self.dispatch.coordination.dispatcher.target(o).is_some());
        let (resolved, allowed) = self
            .with_coordination(|c, w| {
                let peers: Vec<String> = origin
                    .as_deref()
                    .map(|o| c.dispatcher.peers(o, &Links(w)))
                    .unwrap_or_default()
                    .into_iter()
                    .map(|p| p.address)
                    .collect();
                let resolved = origin
                    .as_deref()
                    .and_then(|o| c.dispatcher.resolve(&target, o))
                    .unwrap_or_else(|| target.clone());
                let allowed = Dispatcher::may_peek(&resolved, origin.as_deref(), &peers);
                ((resolved, allowed), Vec::new())
            })
            .0;
        if !allowed {
            return RouteReply::err(
                403,
                format!("não existe ligação de você para '{target}' — desenhe a aresta no canvas"),
            );
        }
        let node = self
            .nodes
            .values_mut()
            .find(|n| n.address.as_deref() == Some(resolved.as_str()));
        let node = match node {
            Some(node) => Some(node),
            None => NodeId::new(resolved.as_str())
                .ok()
                .and_then(|id| self.nodes.get_mut(&id)),
        };
        let Some(node) = node else {
            return RouteReply::err(404, format!("alvo desconhecido '{target}'"));
        };
        let lines = peek_lines(node.text_rows(), count);
        RouteReply::ok(Peeked {
            target: target.to_owned(),
            lines,
        })
    }

    /// `GET /status` — este terminal, do ponto de vista do app. Quem você é
    /// vem antes de como você está.
    ///
    /// O modelo literal lê a cauda do transcript (até 256 KiB): o payload sai
    /// montado do ator, a leitura vai a um `spawn_blocking` e a resposta segue
    /// pelo `reply` quando ela voltar.
    fn status(&mut self, request: &RouteRequest, reply: Replier) {
        let Some(origin) = request
            .origin
            .clone()
            .filter(|o| self.dispatch.coordination.dispatcher.target(o).is_some())
        else {
            let _ = reply.send(RouteReply::ok(StatusReply {
                detail: Some("esta conexão não veio de um terminal".to_owned()),
                ..StatusReply::default()
            }));
            return;
        };
        let (pending, peers) = self
            .with_coordination(|c, w| (c.status(&origin, w), Vec::new()))
            .0
            .unwrap_or((0, 0));
        let mut payload = StatusReply {
            address: Some(origin.clone()),
            pending: Some(pending),
            peers: Some(peers),
            ..StatusReply::default()
        };
        let mut identity = None;
        let (bench, node) = origin.split_once('/').unwrap_or((origin.as_str(), ""));
        payload.workbench = Some(bench.to_owned());
        let config = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)
            .and_then(|b| b.nodes.iter().find(|n| n.id == node))
            .cloned();
        if let Some(config) = config {
            payload.role = config.effective_prompt().map(|r| r.to_string());
            payload.maestro = config.is_maestro().then_some(true);
            // `nodeIdentity` do Swift: o CLI pelo nome do perfil (ou a
            // chave) e o modelo literal; o que não se sabe some da resposta.
            let profile = config
                .agent
                .as_ref()
                .and_then(|k| self.org.profiles.get(k))
                .cloned();
            payload.cli = profile
                .as_ref()
                .map(|p| p.display_name.clone())
                .or_else(|| config.agent.clone());
            identity = Some((config, profile));
        }
        let Some((config, profile)) = identity else {
            let _ = reply.send(RouteReply::ok(payload));
            return;
        };
        let home = std::path::PathBuf::from(&self.org.home);
        tokio::spawn(async move {
            payload.model = tokio::task::spawn_blocking(move || {
                literal_model(&config, profile.as_ref(), &home)
            })
            .await
            .ok()
            .flatten();
            let _ = reply.send(RouteReply::ok(payload));
        });
    }
}

/// A identidade de um nó só, já montada.
struct One(String, NodeIdentity);

impl NodeIdentities for One {
    fn identity(&self, address: &str) -> Option<NodeIdentity> {
        (address == self.0).then(|| self.1.clone())
    }
}

/// `literalModel` do `main.swift`: o nome que o transcript diz; sem
/// transcript, o do `settings.json` do CLI, mas só se o nó está no padrão —
/// com modelo escolhido ele diz o que o CLI usaria sem a flag. A cópia única:
/// o `/status` daqui e a trilha (`trace_commands`) usam esta. Lê o fim do
/// transcript: bloqueia.
pub(super) fn literal_model(
    node: &NodeConfig,
    profile: Option<&AgentProfile>,
    user_home: &Path,
) -> Option<String> {
    if let Some(path) = node.transcript.as_deref().filter(|p| !p.is_empty())
        && let Some(model) = last_model_at(Path::new(path), None, MODEL_TAIL_BYTES)
    {
        return Some(model);
    }
    if node.model.is_some() {
        return None;
    }
    profile?.default_model_name(node.config.as_deref(), user_home)
}

#[cfg(test)]
mod tests {
    use std::time::SystemTime;

    use super::super::processes_commands::support::{Rig, request};
    use crate::features::agent::model::AgentProfile;
    use crate::features::edge::model::EdgeConfig;
    use crate::features::node::model::{NodeConfig, NodeKind};
    use crate::features::workbench::model::WorkbenchConfig;
    use crate::protocol::routes::FeatureRoute;
    use crate::runtime::org::screen_id;

    /// A bancada "deck" com os agentes `a` e `b` (perfil "fake") e o shell
    /// `sh`, de pé e registrados no Dispatcher.
    fn deck() -> (Rig, String) {
        let mut rig = Rig::new();
        let agent = |id: &str| {
            let mut n = NodeConfig::new(NodeKind::Agent, id);
            n.agent = Some("fake".into());
            n
        };
        let mut b = agent("b");
        b.model = Some("opus".into());
        let bench = WorkbenchConfig::new(
            "deck",
            rig.dir.path().to_string_lossy(),
            vec![agent("a"), b, NodeConfig::new(NodeKind::Shell, "sh")],
        );
        let mut bench = bench;
        bench.edges = Some(vec![EdgeConfig::new("a", "b"), EdgeConfig::new("b", "a")]);
        let id = bench.id.clone();
        rig.actor.org.state.workbenches.push(bench);
        rig.actor
            .org
            .profiles
            .insert("fake".into(), AgentProfile::new("Fake", &["/bin/zsh"]));
        rig.actor.open_terminals(&id);
        rig.actor.dispatch_tick(SystemTime::now());
        (rig, id)
    }

    /// O agente ocioso é fechado, mas o alvo fica para os vizinhos e guarda
    /// o que chegar; a mensagem o acorda, e o processo novo recebe a fila
    /// (decisão 108).
    #[tokio::test]
    async fn suspenso_guarda_a_fila_e_acorda_com_a_mensagem() {
        use crate::features::dispatch::request::DispatchRequest;
        let mut rig = Rig::new();
        let mut a = NodeConfig::new(NodeKind::Agent, "a");
        a.agent = Some("fake".into());
        a.conversation_id = Some("c1".into());
        let bench = WorkbenchConfig::new("deck", rig.dir.path().to_string_lossy(), vec![a.clone()]);
        let id = bench.id.clone();
        rig.actor.org.state.workbenches.push(bench.clone());
        let mut profile = AgentProfile::new("Fake", &["/bin/sh"]);
        profile.resume = Some(vec!["-c".into(), "sleep 30 # {sessionId}".into()]);
        profile.new_session = Some(vec!["-c".into(), "sleep 30 # {sessionId}".into()]);
        rig.actor.org.profiles.insert("fake".into(), profile);
        rig.actor.open_terminals(&id);
        rig.actor.dispatch_tick(SystemTime::now());
        let before = generation(&rig, &id, "a");

        rig.actor.suspend(&bench, &a);
        let terminal = screen_id(&id, "a").unwrap();
        assert!(
            !rig.actor.nodes.contains_key(&terminal),
            "o processo fechou"
        );
        rig.actor.dispatch_tick(SystemTime::now());
        assert!(
            rig.actor
                .dispatch
                .coordination
                .dispatcher
                .is_suspended("deck/a"),
            "o alvo fica"
        );
        assert!(
            rig.actor
                .dispatch
                .coordination
                .dispatcher
                .addresses()
                .contains(&"deck/a".to_owned())
        );

        // Ninguém chamou: continua suspenso.
        rig.actor.suspend_tick(SystemTime::now());
        assert!(!rig.actor.nodes.contains_key(&terminal));

        rig.actor
            .dispatch
            .coordination
            .dispatcher
            .dispatch(
                &DispatchRequest {
                    target: "deck/a".into(),
                    text: Some("oi".into()),
                    ..DispatchRequest::default()
                },
                None,
                &super::super::queue_commands::NoTopology,
            )
            .unwrap();
        rig.actor.suspend_tick(SystemTime::now());
        assert!(
            rig.actor.nodes.contains_key(&terminal),
            "a mensagem acordou"
        );
        assert_ne!(generation(&rig, &id, "a"), before, "processo novo");
        assert!(
            !rig.actor
                .dispatch
                .coordination
                .dispatcher
                .is_suspended("deck/a")
        );
        assert_eq!(
            rig.actor
                .dispatch
                .coordination
                .dispatcher
                .target("deck/a")
                .unwrap()
                .pending(),
            1,
            "a mensagem passou para o alvo novo"
        );

        // Abrir a bancada acorda quem está suspenso nela.
        rig.actor.suspend(&bench, &a);
        assert!(!rig.actor.nodes.contains_key(&terminal));
        rig.actor.org.state.active_id = Some(id.clone());
        rig.actor.suspend_tick(SystemTime::now());
        assert!(rig.actor.nodes.contains_key(&terminal), "na tela, acorda");

        // Fechar a bancada leva o alvo congelado junto.
        rig.actor.org.state.active_id = None;
        rig.actor.suspend(&bench, &a);
        rig.actor.org.live.remove(&id);
        rig.actor.dispatch_tick(SystemTime::now());
        assert!(
            !rig.actor
                .dispatch
                .coordination
                .dispatcher
                .addresses()
                .contains(&"deck/a".to_owned())
        );
    }

    fn generation(rig: &Rig, bench: &str, node: &str) -> u64 {
        let id = screen_id(bench, node).unwrap();
        rig.actor.nodes[&id].generation
    }

    #[tokio::test]
    async fn os_terminais_de_no_entram_no_dispatcher() {
        let (mut rig, _) = deck();
        let reply = rig
            .call(FeatureRoute::Targets, request("GET", "/targets", None))
            .await;
        assert_eq!(
            reply.json["targets"],
            serde_json::json!(["deck/a", "deck/b", "deck/sh"])
        );
    }

    /// `main.swift:3127`: virar maestro troca a flag, grava e reergue o nó —
    /// o system prompt passa a levar a guia e as ligações implícitas.
    #[tokio::test]
    async fn ligar_o_maestro_reergue_o_no() {
        let (mut rig, bench) = deck();
        let before = generation(&rig, &bench, "a");
        let reply = rig
            .call(
                FeatureRoute::MaestroGuide,
                request("GET", "/maestro?target=deck/a&on=1", None),
            )
            .await;
        assert_eq!(reply.status, 200, "{}", reply.json);
        assert_eq!(
            reply.json,
            serde_json::json!({"ok": true, "target": "deck/a", "maestro": true})
        );
        assert!(rig.actor.org.state.workbenches[0].nodes[0].is_maestro());
        assert!(generation(&rig, &bench, "a") > before, "o nó subiu de novo");

        // Já é maestro: nada muda, nada reergue.
        let again = generation(&rig, &bench, "a");
        rig.call(
            FeatureRoute::MaestroGuide,
            request("GET", "/maestro?target=deck/a&on=1", None),
        )
        .await;
        assert_eq!(generation(&rig, &bench, "a"), again);
    }

    #[tokio::test]
    async fn ligar_o_maestro_recusa_como_o_swift() {
        let (mut rig, _) = deck();
        let mut call = async |target: &str, origin: Option<&str>| {
            let reply = rig
                .call(
                    FeatureRoute::MaestroGuide,
                    request("GET", &format!("/maestro?target={target}&on=1"), origin),
                )
                .await;
            (
                reply.status,
                reply.json["error"].as_str().unwrap_or("").to_owned(),
            )
        };
        assert_eq!(
            call("deck/a", Some("deck/b")).await,
            (
                400,
                "só o usuário liga o maestro — de dentro de um terminal, não".into()
            )
        );
        assert_eq!(
            call("deck/", None).await,
            (400, "bancada desconhecida 'deck/'".into())
        );
        assert_eq!(
            call("outra/a", None).await,
            (400, "bancada desconhecida 'outra/a'".into())
        );
        assert_eq!(
            call("deck/zz", None).await,
            (400, "nó desconhecido 'deck/zz'".into())
        );
        assert_eq!(
            call("deck/sh", None).await,
            (400, "'deck/sh' não é um agente".into())
        );
    }

    /// `nodeIdentity`: com modelo escolhido e sem transcript, o modelo
    /// literal não se sabe e a chave some; o CLI é o nome do perfil.
    #[tokio::test]
    async fn status_traz_quem_voce_e_sem_inventar_modelo() {
        let (mut rig, _) = deck();
        let reply = rig
            .call(
                FeatureRoute::Status,
                request("GET", "/status", Some("deck/b")),
            )
            .await;
        assert_eq!(reply.json["address"], "deck/b");
        assert_eq!(reply.json["workbench"], "deck");
        assert_eq!(reply.json["cli"], "Fake");
        assert_eq!(reply.json["pending"], 0);
        assert!(reply.json.get("model").is_none(), "{}", reply.json);
        let shell = rig
            .call(
                FeatureRoute::Status,
                request("GET", "/status", Some("deck/sh")),
            )
            .await;
        assert!(shell.json.get("cli").is_none(), "{}", shell.json);
        let you = rig
            .call(FeatureRoute::Status, request("GET", "/status", None))
            .await;
        assert_eq!(you.json["detail"], "esta conexão não veio de um terminal");
    }

    /// A linha do maestro vai para a trilha da bancada, carimbada como ele.
    #[tokio::test]
    async fn trilha_do_maestro_grava_no_arquivo_da_bancada() {
        let (mut rig, bench) = deck();
        rig.actor
            .maestro_trace("deck/a".into(), "maestro aplicou: +dev".into());
        rig.settle().await;
        let file = rig.data.join("workbenches").join(&bench).join("trace.md");
        // A gravação sai num `spawn_blocking`: com a suíte inteira em
        // paralelo ela pode demorar, e o arquivo nasce com o cabeçalho antes
        // da entrada. Espera a linha, não o arquivo.
        let mut text = String::new();
        for _ in 0..250 {
            text = std::fs::read_to_string(&file).unwrap_or_default();
            if text.contains("maestro aplicou: +dev") {
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(20)).await;
        }
        assert!(text.contains("maestro aplicou: +dev"), "{file:?}: {text}");
        assert!(
            text.contains("· a\nFake"),
            "carimbado como o maestro: {text}"
        );
    }

    /// Direto ao `dispatch_route`: a tabela do core ainda manda o `/peek` ao
    /// `org` até trocar a rota.
    async fn peek(rig: &mut Rig, query: &str, origin: Option<&str>) -> (u16, serde_json::Value) {
        let (tx, mut rx) = tokio::sync::oneshot::channel();
        let req = request("GET", &format!("/peek?{query}"), origin);
        rig.actor.dispatch_route(FeatureRoute::Peek, req, tx);
        let reply = rig.pump(&mut rx).await;
        (reply.status, reply.json)
    }

    /// `ControlSocket.swift:744`: de fora vale qualquer alvo, pelo endereço
    /// ou pelo id do terminal; de dentro, só vizinho — e o id curto resolve
    /// na mesma bancada.
    #[tokio::test]
    async fn peek_pelo_endereco_e_so_de_vizinho() {
        let (mut rig, bench) = deck();
        let (status, body) = peek(&mut rig, "target=deck/sh&lines=3", None).await;
        assert_eq!(status, 200, "{body}");
        assert_eq!(body["target"], "deck/sh");
        assert!(body["lines"].is_array());
        let (status, body) = peek(&mut rig, &format!("id={bench}.b"), None).await;
        assert_eq!(
            (status, body["target"].clone()),
            (200, serde_json::json!(format!("{bench}.b")))
        );

        let (status, _) = peek(&mut rig, "target=b", Some("deck/a")).await;
        assert_eq!(status, 200, "vizinho pelo id curto");
        let (status, _) = peek(&mut rig, "target=deck/a", Some("deck/a")).await;
        assert_eq!(status, 200, "a si mesmo");
        let (status, body) = peek(&mut rig, "target=sh", Some("deck/a")).await;
        assert_eq!(status, 403);
        assert_eq!(
            body["error"],
            "não existe ligação de você para 'sh' — desenhe a aresta no canvas"
        );
        let (status, _) = peek(&mut rig, &format!("id={bench}.b"), Some("deck/a")).await;
        assert_eq!(status, 403, "de dentro, o id de terminal não fura a aresta");
        let (status, body) = peek(&mut rig, "target=deck/zz", None).await;
        assert_eq!(
            (status, body["error"].clone()),
            (404, serde_json::json!("alvo desconhecido 'deck/zz'"))
        );
    }

    /// O papel de quem não tem flag de system prompt entra na fila já, sem
    /// esperar o tique.
    #[tokio::test]
    async fn papel_enfileirado_registra_o_alvo_na_hora() {
        let (mut rig, bench) = deck();
        rig.actor.dispatch.registered.clear();
        rig.actor.dispatch.coordination = Default::default();
        rig.actor
            .dispatch_enqueue_role("deck/a", "Você revisa.".into());
        let target = rig.actor.dispatch.coordination.dispatcher.target("deck/a");
        assert_eq!(target.map(|t| t.pending()), Some(1));
        assert!(
            rig.actor
                .dispatch
                .registered
                .contains_key(&screen_id(&bench, "a").unwrap())
        );
        let _ = &mut rig;
    }

    /// Reerguido (outra geração), o nó volta ao Dispatcher como alvo novo.
    #[tokio::test]
    async fn no_reerguido_entra_de_novo() {
        let (mut rig, bench) = deck();
        rig.actor
            .dispatch
            .coordination
            .dispatcher
            .enqueue("deck/a", "texto".into());
        rig.actor.maestro_close("deck", "a");
        rig.actor.maestro_open("deck");
        rig.actor.dispatch_tick(SystemTime::now());
        let target = rig.actor.dispatch.coordination.dispatcher.target("deck/a");
        assert_eq!(
            target.map(|t| t.pending()),
            Some(0),
            "o alvo novo nasce sem fila"
        );
        let id = screen_id(&bench, "a").unwrap();
        assert_eq!(
            rig.actor.dispatch.registered[&id].1,
            rig.actor.nodes[&id].generation
        );
    }

    /// `main.swift:714`: abrir a bancada dá por visto o "terminou" dela.
    #[tokio::test]
    async fn abrir_a_bancada_apaga_o_verde() {
        use crate::features::activity::model::Activity;
        let (mut rig, _) = deck();
        for query in ["event=prompt", "event=stop&last=[[ED:ok]]"] {
            rig.call(
                FeatureRoute::Activity,
                request("POST", &format!("/activity?{query}"), Some("deck/b")),
            )
            .await;
        }
        let activity = |rig: &Rig| {
            rig.actor
                .dispatch
                .coordination
                .dispatcher
                .target("deck/b")
                .map(|t| t.activity().clone())
        };
        assert_eq!(activity(&rig), Some(Activity::Waiting));
        rig.actor.dispatch_workbench_opened("deck");
        assert_eq!(activity(&rig), Some(Activity::Ready));
    }

    /// Decisão 124: o prompt e o fim do turno fotografam a pasta da bancada.
    #[tokio::test]
    async fn o_turno_fotografa_a_pasta() {
        use crate::features::files::turns;
        let (mut rig, bench) = deck();
        let dir = tempfile::tempdir().expect("pasta");
        let git = crate::features::worktree::git::Git::inheriting();
        git.run(&["init", "-q"], dir.path()).expect("git init");
        rig.actor.org.state.workbenches[0].path = dir.path().to_string_lossy().into_owned();
        let store = rig.actor.config.paths.workbench_dir(&bench).join("turns");
        let until = async |done: &dyn Fn(&[turns::Turn]) -> bool| {
            for _ in 0..200 {
                if done(&turns::load(&store)) {
                    return;
                }
                tokio::time::sleep(std::time::Duration::from_millis(25)).await;
            }
            panic!("a foto não saiu: {:?}", turns::load(&store));
        };
        hook(&mut rig, "deck/b", "event=prompt").await;
        until(&|t| t.len() == 1).await;
        std::fs::write(dir.path().join("novo.txt"), "a\nb\n").expect("escreve");
        hook(&mut rig, "deck/b", "event=stop&last=[[ED:ok]]").await;
        until(&|t| t[0].end.is_some()).await;
        let end = turns::load(&store)[0].end.clone().expect("fim");
        assert_eq!((end.files, end.added, end.removed), (1, 2, 0));
    }

    /// Decisão 70: no chat, qualquer clique dá por visto o "terminou", como
    /// abrir a bancada no canvas.
    #[tokio::test]
    async fn clique_no_chat_apaga_o_verde() {
        use crate::features::activity::model::Activity;
        use crate::protocol::chat::ChatRef;
        use crate::protocol::message::CommandKind;
        let (mut rig, _) = deck();
        for query in ["event=prompt", "event=stop&last=[[ED:ok]]"] {
            rig.call(
                FeatureRoute::Activity,
                request("POST", &format!("/activity?{query}"), Some("deck/b")),
            )
            .await;
        }
        let activity = |rig: &Rig| {
            rig.actor
                .dispatch
                .coordination
                .dispatcher
                .target("deck/b")
                .map(|t| t.activity().clone())
        };
        assert_eq!(activity(&rig), Some(Activity::Waiting));
        let id = rig.actor.org.state.workbenches[0].id.clone();
        let workbench = crate::commons::ids::WorkbenchId::new(&id).expect("id");
        let reply = rig.actor.chat_command(
            1,
            7,
            CommandKind::ChatSeen(ChatRef {
                workbench,
                node: None,
            }),
        );
        assert!(reply.is_some(), "responde na hora");
        assert_eq!(activity(&rig), Some(Activity::Ready));
    }

    /// O resumo de atividade vai na árvore (`workspaces`), e o gancho de um
    /// agente o muda sem nenhuma ação sobre a organização: o relógio republica
    /// a árvore quando o resumo muda, e só então — nunca a cada tick.
    #[tokio::test]
    async fn a_arvore_e_republicada_quando_a_atividade_muda_e_so_entao() {
        use crate::protocol::message::Topic;
        let (mut rig, _) = deck();
        let (line_tx, mut lines) = tokio::sync::mpsc::channel(32);
        let (alive, _kept) = tokio::sync::oneshot::channel();
        rig.actor.clients.insert(
            1,
            super::super::Client {
                window: true,
                queue: line_tx,
                _alive: alive,
                topics: std::collections::HashSet::from([Topic::Workspaces]),
                resync: std::collections::HashSet::new(),
            },
        );
        let published = |lines: &mut tokio::sync::mpsc::Receiver<std::sync::Arc<[u8]>>| {
            let mut trees = Vec::new();
            while let Ok(line) = lines.try_recv() {
                let value: serde_json::Value = serde_json::from_slice(&line).unwrap();
                if value["topic"] == "workspaces" {
                    trees.push(value);
                }
            }
            trees
        };

        // A primeira conferência publica o que já está lá (nada foi publicado).
        rig.actor.activity_tick();
        assert_eq!(published(&mut lines).len(), 1);
        // Sem mudança, o tick não publica.
        rig.actor.activity_tick();
        rig.actor.activity_tick();
        assert!(published(&mut lines).is_empty());

        // O gancho do agente muda o resumo; a árvore sai com ele.
        hook(&mut rig, "deck/b", "event=prompt").await;
        hook(&mut rig, "deck/b", "event=stop&last=[[ED:ok]]").await;
        rig.actor.activity_tick();
        let trees = published(&mut lines);
        assert_eq!(trees.len(), 1, "{trees:?}");
        let activity = &trees[0]["workbenches"][0]["activity"];
        assert_eq!(activity["done"], 1, "{activity}");
        rig.actor.activity_tick();
        assert!(published(&mut lines).is_empty());
    }

    /// O número do ícone (decisão 92): o "terminou" conta fora da sua vista,
    /// some com a bancada na tela e o app na frente, e sair do app com ela na
    /// tela a dá por vista.
    #[tokio::test]
    async fn o_numero_do_icone_conta_o_terminou_que_voce_nao_viu() {
        use crate::protocol::message::{Command, CommandKind};
        use crate::protocol::node::UiFocus;
        let (mut rig, bench) = deck();
        let focus = |rig: &mut Rig, app_active: bool| {
            rig.actor.command(
                1,
                Command {
                    id: 1,
                    kind: CommandKind::UiFocus(UiFocus {
                        app_active,
                        node: None,
                        window: None,
                    }),
                },
            );
        };
        let badge = |rig: &mut Rig| rig.actor.workspaces_state().badge;

        hook(&mut rig, "deck/b", "event=prompt").await;
        hook(&mut rig, "deck/b", "event=stop&last=[[ED:ok]]").await;
        // App fora da frente: o "terminou" conta.
        assert_eq!(badge(&mut rig), 1);
        // A bancada na tela, mas o app atrás: ainda conta.
        rig.actor.org.state.active_id = Some(bench.clone());
        assert_eq!(badge(&mut rig), 1);
        // O app na frente com ela na tela: você está olhando.
        focus(&mut rig, true);
        assert_eq!(badge(&mut rig), 0);
        // Sair do app com ela na tela é dar por visto: não volta como número.
        focus(&mut rig, false);
        assert_eq!(badge(&mut rig), 0);
        let summary = rig
            .actor
            .dispatch
            .coordination
            .dispatcher
            .activity_summary();
        assert_eq!(summary.get("deck").map(|s| s.done), Some(0));
    }

    /// Um template aberto toma o lugar da bancada (decisão 117): com o app na
    /// frente, ela não está à vista, e o "terminou" de lá conta e notifica.
    #[tokio::test]
    async fn com_um_template_na_frente_a_bancada_de_tras_nao_esta_a_vista() {
        use crate::features::dispatch::coordination::World as _;
        use crate::protocol::message::{Command, CommandKind, Topic};
        use crate::protocol::template::TemplateOpen;
        let (mut rig, bench) = deck();
        let (line_tx, _lines) = tokio::sync::mpsc::channel(64);
        let (alive, _kept) = tokio::sync::oneshot::channel();
        rig.actor.clients.insert(
            1,
            super::super::Client {
                window: true,
                queue: line_tx,
                _alive: alive,
                topics: std::collections::HashSet::new(),
                resync: std::collections::HashSet::new(),
            },
        );
        rig.actor.org.state.active_id = Some(bench);
        rig.actor.app_active = true;
        let badge = |rig: &mut Rig| rig.actor.workspaces_state().badge;
        let in_view = |rig: &mut Rig| {
            rig.actor
                .with_coordination(|_, w| (w.in_view("deck/b"), Vec::new()))
                .0
        };
        let send = |rig: &mut Rig, kind| rig.actor.command(1, Command { id: 1, kind });

        hook(&mut rig, "deck/b", "event=prompt").await;
        hook(&mut rig, "deck/b", "event=stop&last=[[ED:ok]]").await;
        assert!(in_view(&mut rig));
        assert_eq!(badge(&mut rig), 0);

        send(
            &mut rig,
            CommandKind::TemplateOpen(TemplateOpen {
                template: None,
                workbench: None,
            }),
        );
        let draft = rig.actor.drafts.keys().next().unwrap().clone();
        let topic = Topic::Template(crate::commons::ids::WorkbenchId::new(draft).unwrap());
        rig.actor.subscribe(1, 2, topic.clone());
        assert!(!in_view(&mut rig));
        assert_eq!(badge(&mut rig), 0, "o que você já tinha visto não volta");

        // O "visto" só cai quando o terminal escreve de novo.
        rig.actor.with_coordination(|c, w| {
            c.output("deck/a", SystemTime::now(), w);
            ((), Vec::new())
        });
        hook(&mut rig, "deck/a", "event=prompt").await;
        hook(&mut rig, "deck/a", "event=stop&last=[[ED:ok]]").await;
        assert_eq!(badge(&mut rig), 1);

        send(&mut rig, CommandKind::Unsubscribe { topic });
        assert!(in_view(&mut rig));
        assert_eq!(badge(&mut rig), 0, "de volta à bancada, você está vendo");
    }

    /// O retrato de quem acabou de assinar vai só para ele: não pode dar o
    /// resumo novo como "já publicado", ou quem já assinava ficaria com a
    /// árvore velha até a próxima mudança.
    #[tokio::test]
    async fn quem_assina_no_meio_nao_faz_o_relogio_pular_a_publicacao() {
        use crate::protocol::message::Topic;
        let (mut rig, _) = deck();
        let client = |rig: &mut Rig, id, topics: &[Topic]| {
            let (line_tx, lines) = tokio::sync::mpsc::channel(32);
            let (alive, kept) = tokio::sync::oneshot::channel();
            rig.actor.clients.insert(
                id,
                super::super::Client {
                    window: true,
                    queue: line_tx,
                    _alive: alive,
                    topics: topics.iter().cloned().collect(),
                    resync: std::collections::HashSet::new(),
                },
            );
            (lines, kept)
        };
        let (mut first, _first_alive) = client(&mut rig, 1, &[Topic::Workspaces]);
        rig.actor.activity_tick();
        while first.try_recv().is_ok() {}

        // A atividade muda; antes do tick um segundo cliente assina.
        hook(&mut rig, "deck/b", "event=prompt").await;
        hook(&mut rig, "deck/b", "event=stop&last=[[ED:ok]]").await;
        let (_second, _second_alive) = client(&mut rig, 2, &[]);
        rig.actor.subscribe(2, 1, Topic::Workspaces);

        rig.actor.activity_tick();
        let mut got = Vec::new();
        while let Ok(line) = first.try_recv() {
            let value: serde_json::Value = serde_json::from_slice(&line).unwrap();
            if value["topic"] == "workspaces" {
                got.push(value);
            }
        }
        assert_eq!(got.len(), 1, "o primeiro cliente ficou com a árvore velha");
        assert_eq!(got[0]["workbenches"][0]["activity"]["done"], 1);
    }

    /// O chat lê do dispatch a atividade, o transcript do turno e a bandeja; e
    /// o que você manda pelo chat entra sem guarda de cadeia.
    #[tokio::test]
    async fn o_chat_le_e_entrega_pelo_dispatch() {
        use crate::features::activity::model::Activity;
        let (mut rig, bench) = deck();
        let now = SystemTime::now();
        assert_eq!(
            rig.actor.dispatch.activity("deck/a"),
            Some(Activity::Starting)
        );
        assert_eq!(rig.actor.dispatch.activity("deck/zz"), None);

        rig.actor
            .dispatch_chat_send(&bench, "a", "oi do chat")
            .unwrap();
        let target = rig.actor.dispatch.coordination.dispatcher.target("deck/a");
        assert_eq!(target.map(|t| t.pending()), Some(1));
        assert_eq!(
            rig.actor.dispatch_chat_send("nada", "a", "x"),
            Err("bancada sumiu".to_owned())
        );
        assert!(
            rig.actor
                .dispatch_chat_send(&bench, "zz", "x")
                .unwrap_err()
                .starts_with("alvo desconhecido 'deck/zz'")
        );

        let workbench = rig.actor.org.state.workbenches[0].clone();
        assert!(
            rig.actor.dispatch.source(&workbench, "a").is_none(),
            "sem transcript"
        );
        rig.actor
            .record_conversation("deck/a", "conv-1", Some("/tmp/t.jsonl"));
        let workbench = rig.actor.org.state.workbenches[0].clone();
        let source = rig.actor.dispatch.source(&workbench, "a").unwrap();
        assert_eq!(source.path, std::path::PathBuf::from("/tmp/t.jsonl"));

        assert!(rig.actor.dispatch.permissions(&workbench, now).is_empty());
        for (address, command) in [("deck/b", "ls"), ("deck/a", "pwd")] {
            rig.actor
                .dispatch
                .coordination
                .desk
                .open_ask(
                    address,
                    &serde_json::json!({"tool_name": "Bash", "tool_input": {"command": command}}),
                    now,
                )
                .unwrap();
        }
        // Dois agentes pedindo ao mesmo tempo: os dois vão à bandeja.
        let tray = rig.actor.dispatch.permissions(&workbench, now);
        let shown: Vec<_> = tray
            .iter()
            .map(|t| (t.address.clone(), t.summary.clone()))
            .collect();
        assert_eq!(
            shown,
            [
                ("deck/b".to_owned(), "ls".to_owned()),
                ("deck/a".to_owned(), "pwd".to_owned()),
            ]
        );
    }

    /// A saída que chega antes do tique registra o alvo na hora: o shell que
    /// só escreveu o prompt ao subir fica pronto e recebe em ~1 s, como no
    /// Swift (`idleWindow` 1,0 s e aquecimento 0 sem perfil).
    #[tokio::test]
    async fn saida_antes_do_tique_registra_e_o_shell_quieto_recebe() {
        let (mut rig, bench) = deck();
        rig.actor.dispatch.registered.clear();
        rig.actor.dispatch.coordination = Default::default();
        let sh = screen_id(&bench, "sh").unwrap();
        let start = SystemTime::now();
        rig.actor.dispatch_output(&sh, start);
        assert!(rig.actor.dispatch.registered.contains_key(&sh));
        rig.actor
            .dispatch
            .coordination
            .dispatcher
            .enqueue("deck/sh", "echo oi".into());
        let later = start + std::time::Duration::from_millis(1100);
        rig.actor.dispatch_tick(later);
        let target = rig.actor.dispatch.coordination.dispatcher.target("deck/sh");
        assert_eq!(
            target.map(|t| t.pending()),
            Some(0),
            "entregue ao shell quieto"
        );
    }

    /// A tecla sua fecha o pedido de permissão em aberto e zera a cadeia: o
    /// que o terminal fizer depois nasce de você (`userTyped` do Swift).
    #[tokio::test]
    async fn digitar_no_terminal_fecha_a_permissao_e_zera_a_cadeia() {
        let (mut rig, bench) = deck();
        let now = SystemTime::now();
        rig.actor
            .dispatch
            .coordination
            .desk
            .open_ask("deck/a", &serde_json::json!({"tool_name": "Bash"}), now)
            .unwrap();
        rig.actor.dispatch_user_typed(
            &screen_id(&bench, "a").unwrap(),
            crate::features::dispatch::Keystroke::Typing,
        );
        assert!(rig.actor.dispatch.coordination.desk.open(now).is_empty());
    }

    async fn hook(rig: &mut Rig, address: &str, query: &str) {
        rig.call(
            FeatureRoute::Activity,
            request("POST", &format!("/activity?{query}"), Some(address)),
        )
        .await;
    }

    fn header(rig: &Rig, address: &str) -> (Option<String>, Option<String>, Option<String>, bool) {
        let activity = rig
            .actor
            .dispatch
            .activity(address)
            .expect("alvo registrado");
        let view = crate::runtime::org::activity_view(&activity, 0, 0);
        (view.label, view.glyph, view.tone, view.needs_attention)
    }

    /// `ActivityTests.testBackgroundIsAnHourglassWithoutAlarm`: o `[[ED:wait]]`
    /// com trabalho de fundo vira ampulheta, sem cor de parada e sem alarme.
    #[tokio::test]
    async fn segundo_plano_e_ampulheta_sem_alarme() {
        let (mut rig, _) = deck();
        hook(&mut rig, "deck/a", "event=prompt").await;
        hook(
            &mut rig,
            "deck/a",
            "event=stop&bg=1&last=rodando%0A[[ED:wait]]",
        )
        .await;
        let s = |t: &str| Some(t.to_owned());
        assert_eq!(
            header(&rig, "deck/a"),
            (s("em segundo plano"), s("hourglass"), None, false)
        );
    }

    /// `ActivityTests.testAwaitingNamesThePeers`: quem acionou um vizinho fica
    /// na ampulheta com o nome dele, sem cor de parada.
    #[tokio::test]
    async fn aguardando_diz_o_nome_dos_vizinhos() {
        let (mut rig, _) = deck();
        hook(&mut rig, "deck/a", "event=prompt").await;
        let mut send = request("POST", "/message?target=b", Some("deck/a"));
        send.body = b"revisa".to_vec();
        let sent = rig.call(FeatureRoute::Message, send).await;
        assert_eq!(sent.status, 200, "{}", sent.json);
        hook(&mut rig, "deck/a", "event=stop&last=[[ED:ok]]").await;
        let s = |t: &str| Some(t.to_owned());
        assert_eq!(
            header(&rig, "deck/a"),
            (s("aguardando b"), s("hourglass"), None, false)
        );
        let two = crate::runtime::org::activity_view(
            &crate::features::activity::model::Activity::Awaiting(vec![
                "back".into(),
                "front".into(),
            ]),
            0,
            0,
        );
        assert_eq!(two.label, s("aguardando back, front"));
        assert_eq!(two.tone, None);
    }

    /// A ligação do canvas anda do envio à resposta: com quem mandou ainda
    /// trabalhando, com ele parado à espera, e para quando a volta chega.
    #[tokio::test]
    async fn a_conversa_aparece_do_envio_a_resposta() {
        let (mut rig, _) = deck();
        let talking = |rig: &Rig| rig.actor.dispatch.coordination.dispatcher.conversations();
        let say = |from: &str, to: &str| {
            let mut send = request("POST", &format!("/message?target={to}"), Some(from));
            send.body = b"revisa".to_vec();
            send
        };
        hook(&mut rig, "deck/a", "event=prompt").await;
        assert!(talking(&rig).is_empty());

        rig.call(FeatureRoute::Message, say("deck/a", "b")).await;
        assert_eq!(talking(&rig)["deck/a"], ["deck/b"], "ainda no turno");
        let nodes = rig.actor.nodes_state(0).unwrap().nodes;
        let shown = |id: &str| {
            let node = nodes.iter().find(|n| n.id.as_str() == id).unwrap();
            node.activity.clone().unwrap().talking_to
        };
        assert_eq!(shown("a"), ["deck/b"]);
        assert!(shown("b").is_empty());

        hook(&mut rig, "deck/a", "event=stop&last=[[ED:ok]]").await;
        assert_eq!(talking(&rig)["deck/a"], ["deck/b"], "parado, à espera");

        rig.call(FeatureRoute::Message, say("deck/b", "a")).await;
        assert!(talking(&rig).is_empty(), "respondido");
    }

    fn chat_answer(
        request: &str,
        answer: Option<crate::protocol::chat::PermissionChoice>,
        choice: Option<&str>,
        answers: Option<&[(&str, &[&str])]>,
    ) -> crate::protocol::chat::PermissionAnswer {
        crate::protocol::chat::PermissionAnswer {
            workbench: crate::commons::ids::WorkbenchId::generate(),
            request: request.to_owned(),
            answer,
            choice: choice.map(str::to_owned),
            answers: answers.map(|list| {
                list.iter()
                    .map(|(q, picked)| {
                        (
                            (*q).to_owned(),
                            picked.iter().map(|p| (*p).to_owned()).collect(),
                        )
                    })
                    .collect()
            }),
        }
    }

    /// A bandeja do chat responde pelo mesmo caminho do `/permission/answer`:
    /// botão, escolha da pergunta única e várias perguntas de uma vez.
    #[tokio::test]
    async fn a_bandeja_do_chat_responde_como_a_rota() {
        use crate::features::permission::service::PermissionState;
        use crate::protocol::chat::PermissionChoice;
        let (mut rig, _) = deck();
        let now = SystemTime::now();
        let bash = rig
            .actor
            .dispatch
            .coordination
            .desk
            .open_ask("deck/a", &serde_json::json!({"tool_name": "Bash"}), now)
            .unwrap();
        rig.actor
            .dispatch_permission_answer(&chat_answer(
                &bash.id,
                Some(PermissionChoice::Deny),
                None,
                None,
            ))
            .unwrap();
        assert!(matches!(
            rig.actor.dispatch.coordination.desk.state(&bash.id, now),
            PermissionState::Answered(_)
        ));

        let questions = serde_json::json!({"tool_name": "AskUserQuestion", "tool_input": {"questions": [
            {"question": "Qual banco?", "options": [{"label": "Postgres"}, {"label": "SQLite"}]},
            {"question": "Quais testes?", "multiSelect": true,
             "options": [{"label": "unidade"}, {"label": "contrato"}]}]}});
        let many = rig
            .actor
            .dispatch
            .coordination
            .desk
            .open_ask("deck/b", &questions, now)
            .unwrap();
        let picked: &[(&str, &[&str])] = &[
            ("Qual banco?", &["Postgres"]),
            ("Quais testes?", &["unidade", "contrato"]),
        ];
        rig.actor
            .dispatch_permission_answer(&chat_answer(&many.id, None, None, Some(picked)))
            .unwrap();
        let reply = rig.actor.dispatch.coordination.desk.poll(&many.id, now);
        assert_eq!(
            reply["output"]["hookSpecificOutput"]["decision"]["updatedInput"]["answers"],
            serde_json::json!({"Qual banco?": "Postgres", "Quais testes?": "unidade, contrato"})
        );

        let single = serde_json::json!({"tool_name": "AskUserQuestion", "tool_input": {"questions": [
            {"question": "Segue?", "options": [{"label": "Sim"}, {"label": "Não"}]}]}});
        let one = rig
            .actor
            .dispatch
            .coordination
            .desk
            .open_ask("deck/b", &single, now)
            .unwrap();
        assert_eq!(
            rig.actor
                .dispatch_permission_answer(&chat_answer(&one.id, None, Some("Talvez"), None)),
            Err(format!(
                "pedido {} já acabou, ou escolha fora das opções",
                one.id
            ))
        );
        rig.actor
            .dispatch_permission_answer(&chat_answer(&one.id, None, Some("Sim"), None))
            .unwrap();
        assert_eq!(
            rig.actor.dispatch_permission_answer(&chat_answer(
                "zz",
                Some(PermissionChoice::Allow),
                None,
                None
            )),
            Err("pedido zz já acabou, ou escolha fora das opções".to_owned())
        );
    }

    /// Com o app na frente e a bancada do nó na tela, a parada não vira
    /// notificação — a borda já diz tudo; noutra bancada, vira. E o foco é dele
    /// só com o app na frente.
    /// A bancada sobe nos Recentes com a sua mensagem e com a fala final para
    /// você; digitar sem enviar não a move (decisão 106).
    #[tokio::test]
    async fn a_conversa_sobe_a_bancada_nos_recentes() {
        use crate::features::dispatch::Hook;
        use crate::features::dispatch::Keystroke;
        use crate::features::dispatch::coordination::Outward;
        use crate::features::dispatch::marker::HookEvent;
        let (mut rig, _) = deck();
        let bench = rig.actor.org.state.workbenches[0].id.clone();
        let node = screen_id(&bench, "a").unwrap();
        let event = |rig: &mut Rig| rig.actor.clock_of(&bench).last_event;
        let before = event(&mut rig);

        rig.actor.dispatch_user_typed(&node, Keystroke::Typing);
        assert_eq!(event(&mut rig), before, "digitar não é mandar");
        rig.actor.dispatch_user_typed(&node, Keystroke::Submit);
        let sent = event(&mut rig);
        assert!(sent > before, "o Enter manda");

        let now = SystemTime::now() + std::time::Duration::from_secs(5);
        let out = rig
            .actor
            .with_coordination(|c, w| {
                c.hook("deck/a", Hook::new(HookEvent::Prompt), now, w);
                (
                    (),
                    c.hook("deck/a", Hook::new(HookEvent::Ask), now, w)
                        .unwrap_or_default(),
                )
            })
            .1;
        assert!(
            out.iter()
                .any(|o| matches!(o, Outward::Spoke { address } if address == "deck/a")),
            "a pergunta é fala para você"
        );
        std::thread::sleep(std::time::Duration::from_millis(5));
        rig.actor.dispatch_apply(out);
        assert!(event(&mut rig) > sent);
    }

    #[tokio::test]
    async fn no_focado_com_o_app_na_frente_nao_notifica() {
        use crate::features::dispatch::Hook;
        use crate::features::dispatch::Surface;
        use crate::features::dispatch::coordination::Outward;
        use crate::features::dispatch::marker::HookEvent;
        let (mut rig, _) = deck();
        let now = SystemTime::now();
        let ask = |rig: &mut Rig| {
            rig.actor
                .with_coordination(|c, w| {
                    c.hook("deck/a", Hook::new(HookEvent::Prompt), now, w);
                    (
                        (),
                        c.hook("deck/a", Hook::new(HookEvent::Ask), now, w)
                            .unwrap_or_default(),
                    )
                })
                .1
        };
        let notified = |out: &[Outward]| out.iter().any(|o| matches!(o, Outward::Notify(_)));
        assert!(notified(&ask(&mut rig)), "no fundo, a pergunta notifica");

        rig.actor.app_active = true;
        rig.actor.focused = Some("deck/a".into());
        rig.actor.dispatch_user_typed(
            &screen_id(&rig.actor.org.state.workbenches[0].id, "a").unwrap(),
            crate::features::dispatch::Keystroke::Typing,
        );
        rig.actor.org.state.active_id = Some(rig.actor.org.state.workbenches[0].id.clone());
        assert!(!notified(&ask(&mut rig)), "na frente, só a borda");
        let focus = |rig: &mut Rig| {
            rig.actor
                .with_coordination(|_, w| (w.focused("deck/a"), Vec::new()))
                .0
        };
        assert!(focus(&mut rig));
        rig.actor.app_active = false;
        assert!(!focus(&mut rig), "app no fundo: ninguém está olhando");
    }

    /// Renomear a bancada troca a chave dos alvos de pé: o gancho e o
    /// cronômetro seguem a bancada pelo nome novo, e ela não fica "parada".
    #[tokio::test]
    async fn renomear_a_bancada_leva_os_alvos_para_o_nome_novo() {
        use crate::features::dispatch::Hook;
        use crate::features::dispatch::marker::HookEvent;
        let (mut rig, bench) = deck();
        let now = SystemTime::now();
        // Um estado que um alvo recriado do zero não teria.
        rig.actor.with_coordination(|c, w| {
            c.hook("deck/a", Hook::new(HookEvent::Prompt), now, w);
            (
                (),
                c.hook("deck/a", Hook::new(HookEvent::Ask), now, w)
                    .unwrap_or_default(),
            )
        });
        rig.actor.focused = Some("deck/a".into());
        rig.actor.rename(0, "nova bancada");
        assert!(
            rig.actor
                .dispatch
                .activity("nova bancada/a")
                .is_some_and(|a| a.needs_attention()),
            "o mesmo alvo, com o pedido que ele tinha"
        );
        rig.actor.dispatch_tick(now);
        let node = screen_id(&bench, "a").unwrap();

        let addresses = rig.actor.dispatch.coordination.dispatcher.addresses();
        assert_eq!(
            addresses.iter().filter(|a| a.ends_with("/a")).count(),
            1,
            "um alvo só: {addresses:?}"
        );
        assert!(
            addresses.contains(&"nova bancada/a".to_owned()),
            "{addresses:?}"
        );
        assert!(
            !addresses.iter().any(|a| a.starts_with("deck/")),
            "{addresses:?}"
        );
        assert_eq!(
            rig.actor.nodes[&node].address.as_deref(),
            Some("nova bancada/a"),
            "o nó responde pelo nome novo: ganchos e saída do pty chegam ao alvo"
        );
        assert_eq!(
            rig.actor.dispatch.registered[&node].0, "nova bancada/a",
            "o registro acompanha, e o dispatch_sync não recria o alvo"
        );
        assert_eq!(rig.actor.focused.as_deref(), Some("nova bancada/a"));
        // A saída do pty vai para o alvo do nome novo, sem refazer o registro.
        rig.actor.dispatch_output(&node, now);
        assert_eq!(rig.actor.dispatch.registered[&node].0, "nova bancada/a");
        assert_eq!(
            rig.actor.dispatch.coordination.dispatcher.addresses().len(),
            addresses.len()
        );
        let summary = rig
            .actor
            .dispatch
            .coordination
            .dispatcher
            .activity_summary();
        assert!(
            summary.contains_key("nova bancada") && !summary.contains_key("deck"),
            "o cronômetro acha a bancada pelo nome novo: {summary:?}"
        );
    }

    /// App na frente, mas você está noutra bancada: o terminal não está à
    /// vista, e a parada vira notificação (decisão 56).
    #[tokio::test]
    async fn app_na_frente_noutra_bancada_notifica() {
        use crate::features::dispatch::Hook;
        use crate::features::dispatch::coordination::Outward;
        use crate::features::dispatch::marker::HookEvent;
        let (mut rig, _) = deck();
        let now = SystemTime::now();
        let ask = |rig: &mut Rig| {
            rig.actor
                .with_coordination(|c, w| {
                    c.hook("deck/a", Hook::new(HookEvent::Prompt), now, w);
                    (
                        (),
                        c.hook("deck/a", Hook::new(HookEvent::Ask), now, w)
                            .unwrap_or_default(),
                    )
                })
                .1
        };
        let notified = |out: &[Outward]| out.iter().any(|o| matches!(o, Outward::Notify(_)));
        rig.actor.app_active = true;
        rig.actor.org.state.active_id = Some("outra".into());
        assert!(notified(&ask(&mut rig)), "noutra bancada, notifica");
    }

    /// O modelo literal sai do transcript, lido fora do ator: a resposta do
    /// `/status` chega depois, com ele.
    #[tokio::test]
    async fn status_le_o_modelo_do_transcript_fora_do_ator() {
        let (mut rig, _) = deck();
        let transcript = rig.dir.path().join("a.jsonl");
        std::fs::write(
            &transcript,
            r#"{"type":"assistant","message":{"model":"claude-fable-5","content":[{"type":"text","text":"x"}]}}"#,
        )
        .unwrap();
        rig.actor
            .record_conversation("deck/a", "c1", transcript.to_str());
        let reply = rig
            .call(
                FeatureRoute::Status,
                request("GET", "/status", Some("deck/a")),
            )
            .await;
        assert_eq!(reply.json["model"], "claude-fable-5", "{}", reply.json);
        assert_eq!(reply.json["cli"], "Fake");
    }
}
