//! Dono: `chat-rs`. Liga ao ator o tópico chat/<id>, a cauda do transcript e as rotas /chat/clear, /compose, /chat e /usage.
//!
//! A lógica está em `features::chat::runtime`, que não conhece o [`Actor`]; aqui
//! só a fiação: o [`ChatHost`] que lê a organização, o roteamento das respostas
//! (HTTP ou `/ui`), a publicação das linhas do canal e os jobs de disco, que
//! saem por `tokio::spawn` + `spawn_blocking` e voltam por `Msg::Run`.
//!
//! O que ainda não existe no ator e entra nos pontos marcados com `dispatch`:
//! a atividade de cada terminal, a conversa que o gancho relatou (de onde vem a
//! cauda ao vivo), o pedido de permissão da bandeja e a entrega do `chat_send`.
//! Sem eles o chat monta a thread só do histórico gravado.

use std::collections::{BTreeMap, HashMap};
use std::path::PathBuf;
use std::time::SystemTime;

use super::super::org::Org;
use super::dispatch_commands::DispatchState;
use super::{Actor, ClientId, Replier, WireLine, not_ported};
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::activity::model::Activity;
use crate::features::agent::claude::command_registry::CommandRegistry;
use crate::features::agent::slash::SlashCommand;
use crate::features::chat::model::Quoted;
use crate::features::chat::notes::{ChatNote, NoteKind};
use crate::features::chat::routes::{chat_compose, chat_get};
use crate::features::chat::runtime::{
    Answer, BenchInfo, ChatDone, ChatHost, ChatJob, ChatRuntime, Complete, Identity, JobKind, Out,
    SlashInputs, Source,
};
use crate::features::dispatch::{DispatchError, Hold};
use crate::features::node::model::NodeKind;
use crate::features::queue::chat::ChatQueue;
use crate::features::usage::PriceTable;
use crate::features::usage::panel::{Panel, Pill};
use crate::features::usage::store::{PriceMemo, UsageStore};
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::handler::{RouteReply, RouteRequest};
use crate::protocol::message::{CommandKind, Reply, Topic};
use crate::protocol::replies::PermissionCard;
use crate::protocol::routes::FeatureRoute;

/// Quem espera a resposta de um job.
enum Waiter {
    Http(Replier),
    Ui { client: ClientId, re: u64 },
}

/// O estado do chat no ator: o runtime (criado no primeiro uso, porque precisa da
/// pasta de dados) e quem espera cada job.
#[derive(Default)]
pub(super) struct ChatState {
    runtime: Option<ChatRuntime>,
    waiting: HashMap<u64, Waiter>,
    next_token: u64,
    prices: PriceMemo,
}

/// O que o chat lê do ator: a organização, o dispatch (atividade, conversa e
/// bandeja de permissão) e o `/` lido do binário do CLI.
struct OrgHost<'a> {
    org: &'a Org,
    dispatch: &'a DispatchState,
    commands: Option<&'a CommandRegistry>,
    /// As filas de cada bancada, já lidas do ator: o host só empresta `&self`.
    queues: BTreeMap<String, Vec<ChatQueue>>,
    /// Os comandos que cada nó ACP anunciou, por `(bancada, nó)`.
    announced: HashMap<(String, String), Vec<SlashCommand>>,
    prices: PriceTable,
    now: SystemTime,
    /// A pasta real (sem link) de cada pasta de bancada, lida fora do ator.
    real_roots: &'a HashMap<String, Option<String>>,
}

impl OrgHost<'_> {
    fn bench(&self, id: &str) -> Option<&WorkbenchConfig> {
        self.org.state.workbenches.iter().find(|b| b.id == id)
    }
}

impl ChatHost for OrgHost<'_> {
    fn benches(&self) -> Vec<BenchInfo> {
        self.org
            .state
            .workbenches
            .iter()
            .map(|b| BenchInfo {
                id: b.id.clone(),
                name: b.name.clone(),
                mode: b.view_mode().raw().to_owned(),
                nodes: b.nodes.clone(),
                roots: {
                    let given = b.url_path(&self.org.home);
                    let real = self.real_roots.get(&given).cloned().flatten();
                    let mut roots = vec![given];
                    roots.extend(real.filter(|r| !roots.contains(r)));
                    roots
                },
            })
            .collect()
    }

    fn activity(&self, address: &str) -> Option<Activity> {
        self.dispatch.activity(address)
    }

    fn held(&self, address: &str) -> Vec<(String, Hold)> {
        self.dispatch.held(address, self.now)
    }

    fn voice(&self, address: &str) -> bool {
        let Some((bench, node)) = address.split_once('/') else {
            return false;
        };
        self.org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)
            .and_then(|b| b.nodes.iter().find(|n| n.id == node))
            .and_then(|n| n.agent.as_ref())
            .and_then(|agent| self.org.profiles.get(agent))
            .is_some_and(|p| p.voice.as_deref() == Some(crate::features::voice::HOLD_SPACE))
    }

    /// O transcript que o gancho `/conversation` relatou, e o início do turno.
    fn source(&self, workbench: &str, node: &str) -> Option<Source> {
        self.dispatch.source(self.bench(workbench)?, node)
    }

    fn identity(&self, workbench: &str, node: &str) -> Identity {
        let found = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == workbench)
            .and_then(|b| {
                b.nodes
                    .iter()
                    .find(|n| n.id == node && n.kind == NodeKind::Agent)
            });
        Identity {
            conversation: found.and_then(|n| n.conversation_id.clone()),
            cli: found.and_then(|n| n.agent.clone()),
            model: found.and_then(|n| n.model.clone()),
        }
    }

    fn queues(&self, workbench: &str) -> Vec<ChatQueue> {
        self.queues.get(workbench).cloned().unwrap_or_default()
    }

    /// Os pedidos de permissão abertos da bancada, para a bandeja.
    fn permissions(&self, workbench: &str) -> Vec<PermissionCard> {
        self.bench(workbench)
            .map(|bench| self.dispatch.permissions(bench, self.now))
            .unwrap_or_default()
    }

    /// Como o `chat.slashCommands` do Swift: o perfil do agente, a config que
    /// o nó escolheu, a pasta em que ele roda e o transcript dele.
    fn slash(&self, workbench: &str, node: &str) -> Option<SlashInputs> {
        let bench = self.bench(workbench)?;
        let config = bench.nodes.iter().find(|n| n.id == node)?;
        let profile = self.org.profiles.get(config.agent.as_ref()?)?;
        Some(SlashInputs {
            profile: profile.clone(),
            node_config: config.config.clone(),
            cwd: PathBuf::from(bench.directory(config, &self.org.home).path),
            transcript: config.transcript.as_ref().map(PathBuf::from),
            binary: self.commands.cloned(),
            home: PathBuf::from(&self.org.home),
            announced: self
                .announced
                .get(&(workbench.to_owned(), node.to_owned()))
                .cloned(),
        })
    }

    fn prices(&self) -> PriceTable {
        self.prices.clone()
    }
}

impl Actor {
    pub(super) fn chat_route(
        &mut self,
        route: FeatureRoute,
        request: RouteRequest,
        reply: Replier,
    ) {
        let now = SystemTime::now();
        match route {
            FeatureRoute::ChatClear => {
                let name = request.param("target").unwrap_or("").to_owned();
                let token = self.chat_wait(Waiter::Http(reply));
                let out = self.chat_with(|rt, _| rt.clear(token, true, &name, now));
                self.chat_out(out);
            }
            FeatureRoute::Compose => {
                let (answer, effects) =
                    self.chat_with_host(|rt, _| chat_compose(rt.routes_mut(), &request, now));
                let out = self.chat_with(|rt, host| rt.effects(host, effects, now));
                let _ = reply.send(answer);
                self.chat_out(out);
            }
            FeatureRoute::Chat => {
                let (answer, effects) =
                    self.chat_with_host(|rt, _| chat_get(rt.routes_mut(), &request, now));
                let out = self.chat_with(|rt, host| rt.effects(host, effects, now));
                let _ = reply.send(answer);
                self.chat_out(out);
            }
            FeatureRoute::Usage => {
                let (answer, _show_panel) =
                    self.chat_with_host(|rt, host| rt.usage_route(host, &request, now));
                let _ = reply.send(answer);
            }
            other => not_ported(other, reply),
        }
    }

    pub(super) fn chat_tick(&mut self, now: SystemTime) {
        if self.chat.runtime.is_none() {
            return;
        }
        let out = self.chat_with(|rt, host| rt.tick(host, now));
        self.chat_out(out);
    }

    /// A UI assinou `chat/<id>`. `false` é bancada desconhecida. O `reset` sai
    /// para quem assina o tópico, o novo cliente inclusive — por isso o tópico
    /// já tem de estar na lista dele.
    pub(super) fn chat_subscribe(
        &mut self,
        workbench: &WorkbenchId,
        node: Option<&NodeId>,
    ) -> bool {
        let now = SystemTime::now();
        let id = workbench.to_string();
        let node = node.map(NodeId::to_string);
        let out = self.chat_with(|rt, host| rt.subscribe(host, &id, node.as_deref(), now));
        match out {
            Some(out) => {
                self.chat_out(out);
                true
            }
            None => false,
        }
    }

    /// Um cliente largou estes tópicos (deixou de assinar ou caiu): a conversa
    /// de nó que ficou sem assinante sai, para não ser remontada à toa.
    pub(super) fn chat_release(&mut self, topics: impl IntoIterator<Item = Topic>) {
        for topic in topics {
            let Topic::NodeChat(bench, node) = &topic else {
                continue;
            };
            if self.clients.values().any(|c| c.topics.contains(&topic)) {
                continue;
            }
            let (bench, node) = (bench.to_string(), node.to_string());
            self.chat_with(|rt, _| rt.close_node(&bench, &node));
        }
    }

    /// `chat_snapshot`, `chat_step`, `chat_more`, `chat_clear` e `chat_send`. A
    /// resposta de `chat_clear` sai depois do job: `None` quer dizer "já está a
    /// caminho". O `permission_answer` é do dispatch.
    pub(super) fn chat_command(
        &mut self,
        client: ClientId,
        re: u64,
        kind: CommandKind,
    ) -> Option<Reply> {
        let now = SystemTime::now();
        match kind {
            CommandKind::ChatSnapshot(r) => {
                let id = r.workbench.to_string();
                let node = r.node.as_ref().map(NodeId::to_string);
                self.chat_with(|rt, host| {
                    let mut sink = Out::default();
                    rt.sync(host, &mut sink);
                    Some(match rt.snapshot(&id, node.as_deref()) {
                        Some(snapshot) => Reply::with(re, &snapshot),
                        None => Reply::err(re, format!("bancada desconhecida '{id}'")),
                    })
                })
            }
            CommandKind::ChatStep(s) => {
                let id = s.workbench.to_string();
                let node = s.node.as_ref().map(NodeId::to_string);
                let out =
                    self.chat_with(|rt, host| rt.step(host, &id, node.as_deref(), &s.block, now));
                self.chat_out(out);
                Some(Reply::ok(re))
            }
            CommandKind::ChatMore(r) => {
                let id = r.workbench.to_string();
                let node = r.node.as_ref().map(NodeId::to_string);
                let out = self.chat_with(|rt, host| rt.more(host, &id, node.as_deref(), now));
                self.chat_out(out);
                Some(Reply::ok(re))
            }
            CommandKind::ChatReveal(r) => {
                let id = r.workbench.to_string();
                let node = r.node.as_ref().map(NodeId::to_string);
                let out = self.chat_with(|rt, host| {
                    rt.reveal(host, &id, node.as_deref(), &r.message_key, now)
                });
                match out {
                    Some(out) => {
                        self.chat_out(out);
                        Some(Reply::ok(re))
                    }
                    None => Some(Reply::err(
                        re,
                        format!("a mensagem '{}' não está nesta conversa", r.message_key),
                    )),
                }
            }
            CommandKind::ChatClear(r) => {
                let id = r.workbench.to_string();
                let token = self.chat_wait(Waiter::Ui { client, re });
                let out = self.chat_with(|rt, _| rt.clear(token, false, &id, now));
                self.chat_out(out);
                None
            }
            CommandKind::ChatSeen(r) => {
                let id = r.workbench.to_string();
                let name = self
                    .org
                    .state
                    .workbenches
                    .iter()
                    .find(|w| w.id == id)
                    .map(|w| w.name.clone());
                if let Some(name) = name {
                    self.dispatch_workbench_opened(&name);
                }
                Some(Reply::ok(re))
            }
            CommandKind::ChatSendNow(s) => {
                let id = s.workbench.to_string();
                let found = self.chat_with(|rt, _| rt.pending_of(&id, &s.message_key));
                let sent = match found {
                    Some((node, text)) => self.dispatch_send_now(&id, &node, &text, now),
                    None => Err(DispatchError::NotHeld.to_string()),
                };
                Some(match sent {
                    Ok(()) => Reply::ok(re),
                    Err(error) => Reply::err(re, error),
                })
            }
            CommandKind::ChatSend(mut s) => {
                let to: Vec<String> = s.to.iter().map(ToString::to_string).collect();
                s.text = self.skills_rewrite(&s.workbench, &to, &s.text);
                if s.quotes.is_empty() {
                    return Some(match self.chat_send_quoted(&s, &to, None) {
                        Ok(()) => Reply::ok(re),
                        Err(error) => Reply::err(re, error),
                    });
                }
                // Os trechos citados saem do disco, fora do ator; o envio
                // segue quando eles voltam.
                let quotes = std::mem::take(&mut s.quotes);
                let text = std::mem::take(&mut s.text);
                let workbench = s.workbench.clone();
                self.files_quotes(&workbench, quotes, text, move |actor, done| {
                    let reply = match done {
                        Ok((text, quoted)) => {
                            s.text = text;
                            match actor.chat_send_quoted(&s, &to, Some(quoted)) {
                                Ok(()) => Reply::ok(re),
                                Err(error) => Reply::err(re, error),
                            }
                        }
                        Err(error) => Reply::err(re, error),
                    };
                    actor.send_reply(client, &reply);
                });
                None
            }
            _ => None,
        }
    }

    /// `chat_complete{workbench, text, caret, to?, search?}`: o core monta o
    /// [`Complete`] a partir do `ChatComplete` do protocolo. `@` responde na hora;
    /// `/` volta do job.
    pub(super) fn chat_complete(
        &mut self,
        client: ClientId,
        re: u64,
        request: Complete,
    ) -> Option<Reply> {
        let token = self.chat_wait(Waiter::Ui { client, re });
        let out = self.chat_with(|rt, host| rt.complete(host, token, &request));
        self.chat_out(out);
        None
    }

    /// O `Stop` de um agente (efeito `TurnEnded` do dispatch): grava o turno no
    /// histórico e relê o consumo, ambos em job. `address` é `bancada/nó`.
    // Sem chamador até o dispatch ligar o efeito `TurnEnded`; quem ligar tira o allow.
    #[allow(dead_code)]
    pub(super) fn chat_turn_ended(&mut self, address: &str) {
        let now = SystemTime::now();
        let out = self.chat_with(|rt, host| rt.turn_ended(host, address, now));
        self.chat_out(out);
    }

    /// Arquiva o `chat.jsonl` da bancada (o `ChatHistory.archive` do Swift) para o
    /// `clear_workbench`, que não passa pelo chat. Faz disco no ator, como o
    /// `rename` do Swift na fila serial: se o org preferir fora do ator, chame de
    /// dentro do job dele.
    pub(super) fn chat_archive(
        &mut self,
        workbench_id: &str,
        now: SystemTime,
    ) -> Option<std::path::PathBuf> {
        self.chat_with(|rt, _| rt.archive_now(workbench_id, now))
    }

    /// O `clearedHistory()` do Swift: esvazia o eco local e o turno ao vivo, e a
    /// UI vê a thread esvaziar.
    pub(super) fn chat_cleared(&mut self, workbench_id: &str) {
        let out = self.chat_with(|rt, _| rt.cleared(workbench_id));
        self.chat_out(out);
    }

    /// Um job terminou; o ator o recebe por `Msg::Run`.
    fn chat_done(&mut self, token: u64, done: ChatDone) {
        let now = SystemTime::now();
        let out = self.chat_with(|rt, host| rt.done(host, token, done, now));
        self.chat_out(out);
    }

    fn chat_wait(&mut self, waiter: Waiter) -> u64 {
        self.chat.next_token += 1;
        let token = self.chat.next_token;
        self.chat.waiting.insert(token, waiter);
        token
    }

    /// O agente a que a fila nova da bancada nasce ligada: o que está em foco e,
    /// se o foco não é um agente, o primeiro. `None` sem agente — a fila nasce solta.
    pub(super) fn chat_new_queue_agent(&self, workbench: &str) -> Option<String> {
        self.chat
            .runtime
            .as_ref()
            .and_then(|rt| rt.new_queue_agent(workbench))
    }

    /// O consumo de uma bancada, já formatado, para o core publicar em
    /// `workbench/<id>/usage` a cada refresh do registro.
    pub(super) fn usage_state(&mut self, workbench_id: &str) -> Option<(Pill, Panel)> {
        self.chat_with_host(|rt, host| rt.usage_state(host, workbench_id))
    }

    fn chat_with_host<R>(&mut self, f: impl FnOnce(&mut ChatRuntime, &dyn ChatHost) -> R) -> R {
        self.chat_with(f)
    }

    pub(super) fn chat_with<R>(
        &mut self,
        f: impl FnOnce(&mut ChatRuntime, &dyn ChatHost) -> R,
    ) -> R {
        // As filas pedem `&mut self` (sincronizam os controladores): lidas antes
        // de emprestar o runtime e a organização ao host.
        let ids: Vec<String> = self
            .org
            .state
            .workbenches
            .iter()
            .map(|b| b.id.clone())
            .collect();
        let queues: BTreeMap<String, Vec<ChatQueue>> = ids
            .into_iter()
            .map(|id| {
                let list = self.queue_chat_queues(&id);
                (id, list)
            })
            .collect();
        let announced = self.acp_commands();
        let prices = self.price_table();
        // O runtime e a organização são campos distintos: um empresta o outro.
        let home = self.config.paths.home().to_path_buf();
        let images = self.config.paths.chat_images_dir();
        let user_home = std::path::PathBuf::from(&self.org.home);
        let runtime = self.chat.runtime.get_or_insert_with(|| {
            ChatRuntime::new(
                home.join("workbenches"),
                images,
                crate::commons::clock::local_offset_secs,
                UsageStore::new(home.clone(), user_home),
            )
        });
        let host = OrgHost {
            org: &self.org,
            dispatch: &self.dispatch,
            commands: self.detail.commands(),
            queues,
            announced,
            prices,
            now: SystemTime::now(),
            real_roots: &self.files.real_roots,
        };
        f(runtime, &host)
    }

    /// A tabela de preços em vigor.
    pub(super) fn price_table(&mut self) -> PriceTable {
        let catalog = self
            .detail
            .catalog
            .as_ref()
            .and_then(|c| c.prices.clone())
            .unwrap_or_default();
        self.chat
            .prices
            .table(self.config.paths.home(), &catalog)
            .clone()
    }

    /// Com citações de arquivo, a bolha mostra os chips no lugar dos blocos
    /// (decisão 98); o texto ao agente é o mesmo. Sem ninguém para receber,
    /// recusa: um "ok" ali perderia a mensagem calado.
    fn chat_send_quoted(
        &mut self,
        s: &crate::protocol::chat::ChatSend,
        to: &[String],
        quoted: Option<Quoted>,
    ) -> Result<(), String> {
        let id = s.workbench.to_string();
        let out = self.chat_with(|rt, host| {
            // Logo que o app abre, o chat ainda não conhece a bancada.
            let mut out = Out::default();
            rt.sync(host, &mut out);
            let text = rt.quoted(&id, s.quote.as_deref(), &s.text);
            if let Some(quoted) = quoted {
                rt.will_send(&id, &text, quoted);
            }
            let sent = rt.send(&id, to, &text, s.private);
            (out, sent)
        });
        let (synced, out) = out;
        self.chat_out(synced);
        let nobody = out.deliveries.is_empty() && !s.text.trim().is_empty();
        self.chat_out(out);
        self.bench_moved(&id);
        if nobody {
            return Err("ninguém recebeu a mensagem: o agente não está aberto".into());
        }
        Ok(())
    }

    /// A bancada se remonta no próximo tique do chat.
    pub(super) fn chat_refresh(&mut self, id: &str) {
        if let Some(rt) = self.chat.runtime.as_mut() {
            rt.refresh(id);
        }
    }

    /// O runtime do chat, se já nasceu: o editor de arquivos lê dele os turnos.
    pub(super) fn chat_runtime(&self) -> Option<&ChatRuntime> {
        self.chat.runtime.as_ref()
    }

    /// Um aviso solto na conversa da bancada.
    pub(super) fn chat_note(&mut self, workbench: &str, note: NoteKind) {
        let now = SystemTime::now();
        let note = ChatNote::new(note);
        let out = self.chat_with(|rt, host| rt.note(host, workbench, note, now));
        self.chat_out(out);
    }

    /// As skills que o agente usou na conversa atual, pelo que o chat já leu.
    pub(super) fn chat_skills_used(
        &self,
        workbench: &str,
        node: &str,
        conversation: Option<&str>,
    ) -> Vec<String> {
        self.chat
            .runtime
            .as_ref()
            .map(|rt| rt.skills_used(workbench, node, conversation))
            .unwrap_or_default()
    }

    /// O que você mandou sem passar pelo dispatch (a voz, que o próprio CLI
    /// escreve no prompt): o eco entra na thread até o transcript confirmar, no
    /// canal certo.
    pub(super) fn chat_echo(&mut self, workbench: &str, node: &str, text: &str, private: bool) {
        let now = SystemTime::now();
        let echo = self.chat_with(|rt, host| rt.sent(host, workbench, node, text, private, now));
        self.chat_out(echo);
    }

    /// Faz o que o runtime pediu: responde, publica no canal e dispara os jobs.
    pub(super) fn chat_out(&mut self, out: Out) {
        for (token, answer) in out.replies {
            self.chat_reply(token, answer);
        }
        let published = !out.publish.is_empty();
        for (topic, line) in out.publish {
            let Ok(wanted @ (Topic::Chat(_) | Topic::NodeChat(..))) = Topic::parse(&topic) else {
                continue;
            };
            let line: WireLine = line.into_bytes().into();
            let targets: Vec<ClientId> = self
                .clients
                .iter()
                .filter(|(_, c)| c.topics.contains(&wanted))
                .map(|(id, _)| *id)
                .collect();
            for client in targets {
                self.push(client, line.clone(), false);
            }
        }
        for delivery in out.deliveries {
            // `from: nil` como o `chat.send` do Swift: quem manda é o usuário, e as
            // guardas de cadeia só valem entre agentes. Entregue, o eco entra na
            // thread até o transcript confirmar.
            match self.dispatch_chat_send(&delivery.workbench, &delivery.node, &delivery.text) {
                Ok(()) => {
                    let address = self
                        .org
                        .state
                        .workbenches
                        .iter()
                        .find(|b| b.id == delivery.workbench)
                        .map(|b| format!("{}/{}", b.name, delivery.node));
                    if let Some(address) = address {
                        self.bench_prompted(&address, &delivery.text);
                    }
                    let now = SystemTime::now();
                    let echo = self.chat_with(|rt, host| {
                        rt.sent(
                            host,
                            &delivery.workbench,
                            &delivery.node,
                            &delivery.text,
                            delivery.private,
                            now,
                        )
                    });
                    self.chat_out(echo);
                }
                Err(error) => crate::log!(
                    "chat: envio para {}/{} falhou: {error}",
                    delivery.workbench,
                    delivery.node
                ),
            }
        }
        for said in out.said {
            self.speech_said(&said);
        }
        for id in out.usage {
            if let Ok(id) = WorkbenchId::new(&id) {
                self.publish_usage(&id);
            }
        }
        for (token, job) in out.jobs {
            self.chat_spawn(token, job);
        }
        if published {
            self.skills_used_changed();
        }
    }

    fn chat_reply(&mut self, token: u64, answer: Answer) {
        let Some(waiter) = self.chat.waiting.remove(&token) else {
            return;
        };
        match waiter {
            Waiter::Http(reply) => {
                let _ = reply.send(match answer {
                    Answer::Ok(json) => RouteReply::ok(json),
                    Answer::Err { status, message } => RouteReply::err(status, message),
                });
            }
            Waiter::Ui { client, re } => {
                let reply = match answer {
                    Answer::Ok(json) => Reply::with(re, &json),
                    Answer::Err { message, .. } => Reply::err(re, message),
                };
                self.send_reply(client, &reply);
            }
        }
    }

    /// O job vai para `spawn_blocking` e o resultado volta ao ator por `Msg::Run`.
    fn chat_spawn(&mut self, token: u64, job: ChatJob) {
        let inbox = self.inbox.clone();
        let kind = job.kind();
        tokio::spawn(async move {
            let run: Box<dyn FnOnce(&mut Actor) + Send> =
                match tokio::task::spawn_blocking(move || job.run()).await {
                    Ok(done) => Box::new(move |actor: &mut Actor| actor.chat_done(token, done)),
                    // O job deu pânico: o ator recebe o aviso, responde a quem
                    // esperava e destrava a bancada — nada fica esperando para sempre.
                    Err(_) => {
                        crate::log!("chat: job de disco não terminou ({kind:?})");
                        Box::new(move |actor: &mut Actor| actor.chat_failed(token, &kind))
                    }
                };
            let _ = inbox.send(super::Msg::Run(run)).await;
        });
    }

    /// O job morreu: ver [`ChatRuntime::failed`].
    fn chat_failed(&mut self, token: u64, kind: &JobKind) {
        let now = SystemTime::now();
        let out = self.chat_with(|rt, host| rt.failed(host, token, kind, now));
        self.chat_out(out);
    }
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::path::Path;

    use super::super::processes_commands::support::Rig;
    use crate::features::agent::claude::profile::claude_code;
    use crate::features::agent::claude::slash_catalog;
    use crate::features::node::model::{NodeConfig, NodeKind};
    use crate::features::workbench::model::WorkbenchConfig;

    #[tokio::test]
    async fn a_barra_do_chat_le_o_catalogo_do_agente() {
        let mut rig = Rig::new();
        let root = rig.dir.path().to_path_buf();
        let repo = root.join("deck");
        fs::create_dir_all(repo.join(".claude/commands")).unwrap();
        fs::write(
            repo.join(".claude/commands/deploy.md"),
            "---\ndescription: sobe o app\n---\n",
        )
        .unwrap();
        let config = root.join("claude-x");
        fs::create_dir_all(config.join("commands")).unwrap();
        fs::write(config.join("commands/meu.md"), "do usuário\n").unwrap();
        // O home do teste: nada de varrer o `~/.claude` de verdade.
        rig.actor.org.home = root.to_string_lossy().into_owned();
        rig.actor
            .org
            .profiles
            .insert("claude".into(), claude_code());
        let mut agent = NodeConfig::new(NodeKind::Agent, "dev");
        agent.agent = Some("claude".into());
        agent.config = Some(config.to_string_lossy().into_owned());
        agent.transcript = Some("/nao/existe.jsonl".into());
        let shell = NodeConfig::new(NodeKind::Shell, "sh");
        let bench =
            WorkbenchConfig::new("deck", repo.to_string_lossy().as_ref(), vec![agent, shell]);
        let id = bench.id.clone();
        rig.actor.org.state.workbenches.push(bench);

        let (inputs, of_shell) = rig
            .actor
            .chat_with(|_, host| (host.slash(&id, "dev"), host.slash(&id, "sh")));
        assert!(of_shell.is_none(), "shell não tem `/`");
        let inputs = inputs.expect("o agente tem `/`");
        assert_eq!(inputs.cwd, repo);
        assert_eq!(inputs.node_config, agent_config(&config));
        assert_eq!(
            inputs.transcript.as_deref(),
            Some(Path::new("/nao/existe.jsonl"))
        );
        assert!(inputs.binary.is_none(), "o binário ainda não foi lido");

        let names: Vec<String> = slash_catalog::commands_for_profile(
            &inputs.profile,
            inputs.node_config.as_deref(),
            &inputs.cwd,
            inputs.transcript.as_deref(),
            inputs.binary.as_ref(),
            &inputs.home,
        )
        .expect("perfil do Claude Code")
        .into_iter()
        .map(|c| c.name)
        .collect();
        for name in ["deploy", "meu", "clear"] {
            assert!(names.iter().any(|n| n == name), "falta /{name}: {names:?}");
        }
    }

    fn agent_config(config: &Path) -> Option<String> {
        Some(config.to_string_lossy().into_owned())
    }
}
