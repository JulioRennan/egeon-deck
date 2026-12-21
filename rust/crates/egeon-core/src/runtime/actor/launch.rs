//! Os terminais dos nós de uma bancada: o que sobe quando ela abre.
//!
//! A linha, o ambiente e o gancho do shell são do `features::node::launch`
//! (porte do `launchPlan` e do ambiente do `TerminalNode`); aqui só se lança.

use std::path::{Path, PathBuf};

use super::Actor;
use super::acp_node::AcpLaunch;
use crate::commons::ids::NodeId;
use crate::features::agent::antigravity::{self, plugin};
use crate::features::agent::claude::catalog::applies_to;
use crate::features::agent::claude::trust_dialog::TrustDialog;
use crate::features::agent::model::AgentProfile;
use crate::features::node::edit::prepare_conversation;
use crate::features::node::launch::{
    ChildContext, LaunchSkills, catalog, launch_plan, node_environment, rules_for,
};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::terminal::shell::{BASH_DIR, Role};
use crate::features::workbench::frames::apply_default_frames;
use crate::features::workbench::model::WorkbenchConfig;
use crate::features::workspace::routes::OrgEffect;
use crate::runtime::install::agy_plugin_files;
use crate::runtime::org::screen_id;

/// O arquivo de ganchos do Claude que o `--settings` aponta.
pub const HOOK_FILE: &str = "claude-hooks.json";

impl Actor {
    /// Sobe os terminais dos nós de shell e de agente da bancada `id` que
    /// ainda não estão de pé, como o `build(index)` do Swift ao ativar uma
    /// bancada pela primeira vez. Web e fila não têm processo.
    pub(super) fn open_terminals(&mut self, id: &str) {
        // O build da bancada dá frame a quem não tem e resgata quem foi gravado
        // fora do documento; o resultado é gravado e dali em diante manda o
        // arquivo. Sem a janela da UI, vale o mínimo de 900×600.
        let window = self.window;
        if let Some(live) = self.org.state.workbenches.iter_mut().find(|w| w.id == id) {
            let before: Vec<_> = live
                .nodes
                .iter()
                .map(|n| n.frame().map(|f| (f.x, f.y)))
                .collect();
            for line in apply_default_frames(live, window) {
                crate::log!("{line}");
            }
            let after: Vec<_> = live
                .nodes
                .iter()
                .map(|n| n.frame().map(|f| (f.x, f.y)))
                .collect();
            if before != after {
                self.apply_org(vec![OrgEffect::PersistWorkbenches]);
            }
        }
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|w| w.id == id)
            .cloned()
        else {
            return;
        };
        // Viva antes dos terminais: o lançamento confere que a bancada está
        // aberta (`launch_gone`).
        self.org.live.insert(bench.id.clone());
        for node in &bench.nodes {
            self.open_terminal(&bench, node);
        }
    }

    /// Sobe o terminal de um nó, se for de shell ou de agente e ainda não
    /// estiver de pé: o que criar um nó e reiniciar um nó editado usam.
    pub(super) fn open_terminal(&mut self, bench: &WorkbenchConfig, node: &NodeConfig) {
        if !matches!(node.kind, NodeKind::Shell | NodeKind::Agent) {
            return;
        }
        let Some(terminal) = screen_id(&bench.id, &node.id) else {
            crate::log!(
                "bancada {}: nó \"{}\" sem id de terminal válido",
                bench.name,
                node.id
            );
            return;
        };
        if self
            .nodes
            .get(&terminal)
            .is_some_and(|n| n.session.is_some())
        {
            return;
        }
        let home = self.config.default_cwd.clone();
        let home_text = home.to_string_lossy().into_owned();
        let paths = self.config.paths.clone();
        let hook_file = paths.config(HOOK_FILE).to_string_lossy().into_owned();
        let egeon_home = paths.home().to_string_lossy().into_owned();
        let zsh_dir = paths.config("zsh");
        let deck = self.config.flavor.identifier();
        let flavor = if self.config.flavor.is_dev() {
            "dev"
        } else {
            ""
        };
        let profile = node
            .agent
            .as_ref()
            .and_then(|a| self.org.profiles.get(a))
            .cloned();
        // O `prepared` do Swift: agente que guarda conversa ganha o id uma vez,
        // antes de subir, e a bancada é gravada — sem ele o `--session-id` e o
        // `--resume` do launch_plan nunca entram.
        let mut node = node.clone();
        if prepare_conversation(&mut node, profile.as_ref()) {
            if let Some(stored) = self
                .org
                .state
                .workbenches
                .iter_mut()
                .find(|w| w.id == bench.id)
                .and_then(|w| w.nodes.iter_mut().find(|n| n.id == node.id))
            {
                *stored = node.clone();
            }
            self.persist();
        }
        let node = &node;
        let skills = self.skills_launch(bench, node, profile.as_ref());
        let address = bench.address_of(node);
        let shell = self.launch_shell();
        let bash_dir = paths.config(BASH_DIR);
        let catalog_text = with_index(catalog(node, shell.syntax()), skills.index.as_deref());
        let plan = launch_plan(
            node,
            profile.as_ref(),
            catalog_text.as_deref(),
            rules_for(node, bench.rules.as_deref()).as_deref(),
            &hook_file,
            &shell.interactive(Role::Shell, &bash_dir),
            shell.syntax(),
            LaunchSkills {
                dir: skills.dir.as_deref(),
                denied: &skills.denied,
            },
        );
        // Como o Swift ao criar o terminal (`main.swift`, `conversationStarted`):
        // a linha acima já leva a conversa, e da próxima subida em diante ela é
        // retomada (`--resume … || --session-id …`). Sem a marca, reabrir o app
        // mandava `--session-id` de novo e o CLI recusava ("already in use").
        if node.conversation_id.is_some() && !node.has_started_conversation() {
            if let Some(stored) = self
                .org
                .state
                .workbenches
                .iter_mut()
                .find(|w| w.id == bench.id)
                .and_then(|w| w.nodes.iter_mut().find(|n| n.id == node.id))
            {
                stored.conversation_started = Some(true);
            }
            self.persist();
        }
        let ctx = ChildContext {
            base: self.base_environment(),
            address: &address,
            deck,
            egeon_home: &egeon_home,
            flavor,
            zsh_dir: &zsh_dir,
            home: &home,
        };
        let (env, notes) = node_environment(node, profile.as_ref(), &ctx);
        let directory = bench.directory(node, &home_text);
        // Agente por protocolo: sem terminal, sem linha de shell; o papel vai
        // no `session/new` (decisão 85).
        if let Some(profile) = profile.as_ref().filter(|p| p.speaks_acp()) {
            for line in notes.iter().chain(&directory.warning) {
                crate::log!("{line}");
            }
            let system_prompt = profile.system_prompt_text(
                node.effective_prompt(),
                catalog_text.as_deref(),
                rules_for(node, bench.rules.as_deref()).as_deref(),
            );
            let mut command = profile.command.clone();
            let folder = node
                .config
                .as_deref()
                .map(|c| crate::features::path_text::expand_tilde(c, &home_text));
            let config = antigravity::config_arguments(&command, folder.as_deref());
            if let Some(dir) = config.get(1) {
                crate::log!("terminal[{address}]: --gemini-dir {dir}");
                // Com a pasta própria o `agy` não lê a config do HOME: o
                // plugin vai junto (decisão 87). Antes do processo subir, que
                // é quando ele lê; são poucos KB e só grava o que mudou.
                let folder = plugin::folder(&plugin::node_root(Path::new(dir)));
                match plugin::install(&folder, &agy_plugin_files(shell.syntax())) {
                    Ok(true) => crate::log!("agy: plugin egeon gravado em {}", folder.display()),
                    Ok(false) => {}
                    Err(error) => crate::log!(
                        "agy: não consegui gravar o plugin em {} — {error}",
                        folder.display()
                    ),
                }
            }
            command.extend(config);
            let launch = AcpLaunch {
                terminal,
                bench: bench.id.clone(),
                node: node.id.clone(),
                resolved: bench.resolved_directory(node, &home_text),
                address,
                cwd: PathBuf::from(&directory.path),
                command,
                env,
                system_prompt,
                previous: node.conversation_id.clone(),
                model: node.model.clone(),
                effort: node.effort.clone(),
                mode: node.mode.clone(),
            };
            self.launch_acp(launch);
            return;
        }
        for line in plan.notes.iter().chain(&notes).chain(&directory.warning) {
            crate::log!("{line}");
        }
        let hooked = plan.hooked;
        // CLI sem flag de system prompt: o papel entra como primeira
        // mensagem, pela fila do dispatch (TerminalNode.swift:326).
        let role = plan
            .prompt_to_inject
            .clone()
            .filter(|p| profile.is_some() && !p.is_empty());
        let launch = Launch {
            terminal,
            bench: bench.id.clone(),
            node: node.id.clone(),
            resolved: bench.resolved_directory(node, &home_text),
            address,
            cwd: PathBuf::from(&directory.path),
            command: plan.command,
            // Quem tem perfil sobe como agente; o resto é o nó `shell`, o
            // mesmo critério do `ZDOTDIR` em `node_environment`.
            shell_role: if profile.is_some() {
                Role::Agent
            } else {
                Role::Shell
            },
            env,
            hooked,
            claude: profile.as_ref().is_some_and(applies_to),
            role,
        };
        // Claude herda a confiança do repositório antes de subir (ADR-071,
        // TerminalNode.swift:310), no `.claude.json` da config real do nó; a
        // pasta da config vem do ambiente final do filho.
        match profile.filter(applies_to) {
            Some(profile) => {
                let config_dir = profile.config_env.as_ref().and_then(|name| {
                    launch
                        .env
                        .iter()
                        .find(|(k, _)| k == name)
                        .map(|(_, v)| v.clone())
                });
                let cwd = launch.cwd.clone();
                let extra: Vec<PathBuf> = skills.dir.iter().map(PathBuf::from).collect();
                self.seed_trust_then(cwd, extra, config_dir, move |actor| {
                    actor.launch(launch);
                });
            }
            None => self.launch(launch),
        }
    }

    fn launch(&mut self, launch: Launch) {
        if let Some(gone) = self.launch_gone(&launch) {
            crate::log!("terminal {}: não subo, {gone}", launch.address);
            return;
        }
        let Launch {
            terminal,
            address,
            cwd,
            command,
            shell_role,
            env,
            hooked,
            claude,
            role,
            ..
        } = launch;
        // A gravação da confiança corre fora do ator: outro pedido pode ter
        // subido este terminal nesse meio-tempo.
        if self
            .nodes
            .get(&terminal)
            .is_some_and(|n| n.session.is_some())
        {
            return;
        }
        match self.spawn_terminal(
            terminal.clone(),
            Some(address.clone()),
            &cwd,
            Some(command),
            shell_role,
            env,
            super::DEFAULT_SIZE,
        ) {
            Ok(info) => {
                if let Some(n) = self.nodes.get_mut(&terminal) {
                    n.hooked = hooked;
                    n.trust = claude.then(TrustDialog::default);
                }
                crate::log!("terminal {address}: pid {}", info.pid);
                if let Some(role) = role {
                    self.dispatch_enqueue_role(&address, role);
                }
                // O agente sobe depois da confiança, já com a bancada na
                // tela: o "vivo" do nó e a contagem da árvore mudam agora.
                self.publish_org();
            }
            Err(err) => crate::log!("terminal {address}: não subiu — {err}"),
        }
    }

    /// O lançamento ainda vale? A confiança é gravada fora do ator, e nesse
    /// meio-tempo a bancada pode ter fechado, o nó sumido ou a pasta mudado
    /// (a bancada movida para outra worktree fecha e reabre): o lançamento
    /// velho não sobe um terminal fantasma nem toma o lugar do novo.
    fn launch_gone(&self, launch: &Launch) -> Option<&'static str> {
        self.launch_gone_at(&launch.bench, &launch.node, &launch.resolved)
    }

    pub(super) fn launch_gone_at(
        &self,
        bench: &str,
        node: &str,
        resolved: &str,
    ) -> Option<&'static str> {
        let (bench_id, node_id) = (bench, node);
        let Some(bench) = self.org.state.workbenches.iter().find(|w| w.id == bench_id) else {
            return Some("a bancada foi removida");
        };
        if !self.org.live.contains(&bench.id) {
            return Some("a bancada foi fechada");
        }
        let Some(node) = bench.nodes.iter().find(|n| n.id == node_id) else {
            return Some("o nó foi removido");
        };
        let home = self.config.default_cwd.to_string_lossy();
        if bench.resolved_directory(node, &home) != resolved {
            return Some("a pasta mudou");
        }
        None
    }

    /// O perfil de agente do terminal `id` (`<wb>.<nó>`), para quem decide
    /// pelo modo de injeção ou pelos ganchos. Terminal solto ou de shell não
    /// tem.
    pub(super) fn node_profile(&self, id: &NodeId) -> Option<&AgentProfile> {
        let (bench, node) = id.as_str().split_once('.')?;
        let bench = self.org.state.workbenches.iter().find(|w| w.id == bench)?;
        let node = bench.nodes.iter().find(|n| n.id == node)?;
        self.org.profiles.get(node.agent.as_ref()?)
    }
}

/// O que sobe o terminal, guardado enquanto a confiança é gravada.
struct Launch {
    terminal: NodeId,
    bench: String,
    node: String,
    /// A pasta pedida, sem o disco: o que se compara na volta.
    resolved: String,
    address: String,
    cwd: PathBuf,
    command: String,
    shell_role: Role,
    env: Vec<(String, String)>,
    hooked: bool,
    /// Roda o `claude`: a tela é vigiada pelo diálogo de confiança.
    claude: bool,
    role: Option<String>,
}

/// O índice das skills (decisão 93) entra depois do catálogo de vizinhos: os
/// dois dizem o que o terminal tem à mão, antes do papel e das regras.
fn with_index(catalog: Option<String>, index: Option<&str>) -> Option<String> {
    match (catalog, index) {
        (Some(catalog), Some(index)) => Some(format!("{catalog}\n\n{index}")),
        (None, Some(index)) => Some(index.to_owned()),
        (catalog, None) => catalog,
    }
}

#[cfg(test)]
mod tests {
    use super::super::processes_commands::support::Rig;
    use super::*;

    /// A volta da gravação da confiança não sobe terminal para nó removido,
    /// bancada fechada ou pasta que mudou; o lançamento que ainda vale sobe.
    #[tokio::test]
    async fn lancamento_que_volta_tarde_confere_se_ainda_vale() {
        let mut rig = Rig::new();
        let bench = WorkbenchConfig::new(
            "deck",
            "/tmp/deck",
            vec![NodeConfig::new(NodeKind::Agent, "dev")],
        );
        let id = bench.id.clone();
        let terminal = screen_id(&id, "dev").unwrap();
        let home = rig.actor.config.default_cwd.to_string_lossy().into_owned();
        let resolved = bench.resolved_directory(&bench.nodes[0], &home);
        let launch = || Launch {
            terminal: terminal.clone(),
            bench: id.clone(),
            node: "dev".into(),
            resolved: resolved.clone(),
            address: "deck/dev".into(),
            cwd: PathBuf::from("/tmp/deck"),
            command: "true".into(),
            shell_role: Role::Shell,
            env: Vec::new(),
            hooked: false,
            claude: false,
            role: None,
        };
        rig.actor.org.state.workbenches.push(bench);

        // Fechada: não está entre as vivas.
        rig.actor.launch(launch());
        assert!(!rig.actor.nodes.contains_key(&terminal));

        rig.actor.org.live.insert(id.clone());
        rig.actor.org.state.workbenches[0].nodes[0].cwd = Some("outra".into());
        rig.actor.launch(launch());
        assert!(!rig.actor.nodes.contains_key(&terminal), "pasta mudou");

        rig.actor.org.state.workbenches[0].nodes.clear();
        rig.actor.launch(launch());
        assert!(!rig.actor.nodes.contains_key(&terminal), "nó removido");

        rig.actor.org.state.workbenches[0]
            .nodes
            .push(NodeConfig::new(NodeKind::Agent, "dev"));
        rig.actor.launch(launch());
        assert!(rig.actor.nodes.contains_key(&terminal), "ainda vale");
    }
}
