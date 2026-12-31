//! O que o Duo faz nas bancadas que já existem: olhar de perto, ver a pasta
//! antes de um pedido, e mudar o nome, o time ou tirá-la das abertas. Nenhuma
//! regra mora aqui.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::SystemTime;

use super::Actor;
use super::duo_commands::{ask, now};
use crate::commons::ids::WorkbenchName;
use crate::features::activity::model::Activity;
use crate::features::duo::decider::SpokenAgent;
use crate::features::duo::look::{self, Agent, Bench, Close, Near, Places};
use crate::features::duo::model::{Cast, DuoId, Profile, Role, Site};
use crate::features::duo::office::Change;
use crate::features::duo::{bench, git};
use crate::features::maestro::plan::{MaestroPlan, PlanField, PlanNode};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::terminal::model::peek_lines;
use crate::features::workspace::routes::OrgEffect;
use crate::features::worktree::routes::OrgSnapshot;
use crate::log;
use crate::protocol::duo::{DuoAdopt, DuoBench};
use crate::protocol::message::Reply;
use crate::runtime::org::link_views;

/// Linhas do fim da tela de quem não tem conversa gravada que se leia.
const SCREEN_LINES: usize = 40;

/// O que a ficha do agente diz dele: " (revisa o app; claude, opus)".
fn about(node: &NodeConfig) -> String {
    let what = node.description.as_deref().map(str::trim);
    let with: Vec<&str> = [&node.agent, &node.model, &node.effort]
        .into_iter()
        .filter_map(|v| v.as_deref())
        .collect();
    let with = with.join(", ");
    let parts: Vec<&str> = what
        .into_iter()
        .chain([with.as_str()])
        .filter(|p| !p.is_empty())
        .collect();
    if parts.is_empty() {
        String::new()
    } else {
        format!(" ({})", parts.join("; "))
    }
}

fn set(value: Option<String>) -> PlanField<String> {
    value.map_or(PlanField::Keep, PlanField::Set)
}

impl Actor {
    /// O que ele alcança, como está agora: a bancada de que se fala pode ter
    /// nascido, ou mudado de nome, depois do último tique.
    pub(super) fn duo_see(&mut self) {
        let (projects, benches) = (self.duo_projects(), self.duo_benches());
        let office = self.office();
        office.set_projects(projects);
        office.set_benches(benches);
    }

    /// Toda bancada de projeto, com o que cada agente faz agora.
    fn duo_benches(&self) -> Vec<Bench> {
        let names: BTreeMap<&str, &str> = self
            .org
            .state
            .workspaces
            .iter()
            .flat_map(|w| &w.projects)
            .map(|p| (p.id.as_str(), p.name.as_str()))
            .collect();
        let coordination = &self.dispatch.coordination;
        let dispatcher = &coordination.dispatcher;
        let at = SystemTime::now();
        self.org
            .state
            .workbenches
            .iter()
            .filter_map(|bench| {
                let project = bench.project.clone()?;
                let project_name = (*names.get(project.as_str())?).to_owned();
                let agents = bench
                    .nodes
                    .iter()
                    .filter(|n| n.kind == NodeKind::Agent)
                    .map(|n| {
                        let target = dispatcher.target(&format!("{}/{}", bench.name, n.id));
                        Agent {
                            node: n.id.clone(),
                            maestro: n.is_maestro(),
                            // Sem alvo, a bancada está fechada: o recado a abre.
                            activity: target.map_or(Activity::Ready, |t| t.activity().clone()),
                        }
                    })
                    .collect();
                let asks = coordination.desk.pending_at(&bench.name, at);
                Some(Bench {
                    id: bench.id.clone(),
                    name: bench.name.clone(),
                    project,
                    project_name,
                    agents,
                    asks: asks.into_iter().map(|a| ask(&bench.id, a)).collect(),
                })
            })
            .collect()
    }

    /// A bancada como a tela do Duo a desenha.
    pub(super) fn duo_drawn(&self, seen: &Bench) -> Option<DuoBench> {
        let bench = &self.org.state.workbenches[self.duo_bench(&seen.id)?];
        let crew = bench.nodes.iter();
        let crew = crew.filter(|n| matches!(n.kind, NodeKind::Agent | NodeKind::Shell));
        let who = |wanted: fn(&Agent) -> bool| {
            let agents = seen.agents.iter().filter(|a| wanted(a));
            agents.map(|a| a.node.clone()).collect()
        };
        Some(DuoBench {
            workbench: seen.id.clone(),
            cards: self.template_cards(crew.cloned().collect()),
            links: link_views(bench.edge_list()),
            working: who(Agent::is_busy),
            asking: who(|a| a.activity.needs_attention()),
        })
    }

    pub(super) fn duo_cast(&self, workbench: &str) -> Cast {
        let office = self.duo.office.as_ref();
        office.map_or_else(Cast::default, |o| o.cast(workbench))
    }

    pub(super) fn duo_survey(&mut self, duo: DuoId, task: DuoId, project: String, mut site: Site) {
        let home = self.org.home.clone();
        let Some(index) = self.duo_bench(&site.workbench) else {
            let gone = Err("ela foi removida".to_owned());
            return self.office().opened(&duo, &task, gone, now());
        };
        let path = self.org.state.workbenches[index].url_path(&home);
        let snapshot = OrgSnapshot {
            workbenches: vec![],
            workspaces: self.org.state.workspaces.clone(),
        };
        let git = self.user_git();
        self.blocking(
            move || {
                let (branch, places) = git::survey(&git, &snapshot, &project, &path, &home)?;
                site.branch = branch;
                site.base = places.first().map(|p| p.base.clone()).unwrap_or_default();
                site.places = places;
                Ok(site)
            },
            Box::new(
                move |actor: &mut Actor, done: Result<Result<Site, String>, String>| {
                    let site = done.and_then(|d| d);
                    actor.office().opened(&duo, &task, site, now());
                    actor.duo_run();
                },
            ),
        );
    }

    /// A bancada que era sua pode não ter quem confira: ela nasce na primeira
    /// entrega, com o CLI e a conta do maestro de lá.
    pub(super) fn duo_reviewer(&mut self, workbench: &str, profile: &Profile) {
        let cast = self.duo_cast(workbench);
        let Some(index) = self.duo_bench(workbench) else {
            return;
        };
        let bench = &self.org.state.workbenches[index];
        let node = |id: &str| bench.nodes.iter().find(|n| n.id == id);
        if node(&cast.reviewer).is_some() {
            return;
        }
        let Some(lead) = node(&cast.maestro) else {
            return;
        };
        let (role, about) = bench::reviewing(profile);
        let plan = MaestroPlan {
            nodes: vec![PlanNode {
                id: cast.node(Role::Reviewer).to_owned(),
                kind: Some(NodeKind::Agent),
                cli: set(lead.agent.clone()),
                config: set(lead.config.clone()),
                role: PlanField::Set(role),
                description: PlanField::Set(about.to_owned()),
                ..PlanNode::default()
            }],
            ..MaestroPlan::default()
        };
        let name = bench.name.clone();
        if let Err(why) = self.maestro_for_duo(&name, &plan) {
            log!("duo: a revisora de \"{name}\" não nasceu — {why}");
            let why = format!("Não consegui criar quem confere: {why}");
            self.office().broke(workbench, why, now());
        }
    }

    /// Lê de perto as bancadas que ele quis olhar, fora do ator.
    pub(super) fn duo_inspect(&mut self, duo: DuoId, wanted: &[(String, Option<String>)]) {
        let scene = self.duo_benches();
        let home = self.org.home.clone();
        let mut close = Vec::new();
        for (workbench, only) in wanted {
            let found = scene.iter().find(|b| b.id == *workbench);
            let (Some(bench), Some(index)) = (found, self.duo_bench(workbench)) else {
                continue;
            };
            let config = &self.org.state.workbenches[index];
            let path = config.url_path(&home);
            let nodes: Vec<NodeConfig> = config
                .nodes
                .iter()
                .filter(|n| n.kind == NodeKind::Agent)
                .filter(|n| only.as_ref().is_none_or(|o| *o == n.id))
                .cloned()
                .collect();
            let agents = nodes
                .iter()
                .map(|n| Close {
                    about: about(n),
                    transcript: n.transcript.as_ref().map(PathBuf::from),
                    screen: self.duo_screen(&format!("{}/{}", bench.name, n.id)),
                    node: n.id.clone(),
                })
                .collect();
            close.push(Near {
                bench: bench.clone(),
                path,
                agents,
                alone: only.is_some(),
            });
        }
        let places = Places {
            git: self.user_git(),
            org: OrgSnapshot {
                workbenches: vec![],
                workspaces: self.org.state.workspaces.clone(),
            },
            home,
            workbenches: self.config.paths.workbenches_dir(),
        };
        self.blocking(
            move || {
                let read: Vec<String> = close.iter().map(|n| look::near(&places, n)).collect();
                read.join("\n\n")
            },
            Box::new(move |actor: &mut Actor, read: Result<String, String>| {
                let text = read.unwrap_or_else(|why| format!("Não deu para olhar: {why}"));
                actor.office().inspected(&duo, &text, now());
                actor.duo_run();
            }),
        );
    }

    fn duo_screen(&mut self, address: &str) -> Vec<String> {
        let node = self
            .nodes
            .values_mut()
            .find(|n| n.address.as_deref() == Some(address));
        node.map_or_else(Vec::new, |n| peek_lines(n.text_rows(), SCREEN_LINES))
    }

    pub(super) fn duo_change(&mut self, duo: &DuoId, workbench: &str, what: Change) {
        let done = match self.duo_bench(workbench) {
            None => Err("a bancada foi removida".to_owned()),
            Some(index) => match what {
                Change::Rename(title) => self.duo_rename(index, &title),
                Change::Close => self.duo_close(index),
                Change::Team(agents) => self.duo_team(index, agents),
            },
        };
        if let Err(why) = done {
            self.office().refused(duo, &why, now());
        }
    }

    /// Como o nome dado à mão na tela: a nomeação automática não passa por cima.
    fn duo_rename(&mut self, index: usize, title: &str) -> Result<(), String> {
        WorkbenchName::new(title).map_err(|_| format!("\"{title}\" não serve de nome"))?;
        let bench = &mut self.org.state.workbenches[index];
        bench.auto_name = false;
        let id = bench.id.clone();
        self.naming_forget(&id);
        self.rename(index, title);
        self.apply_org(vec![OrgEffect::PersistWorkbenches]);
        Ok(())
    }

    fn duo_close(&mut self, index: usize) -> Result<(), String> {
        let bench = &self.org.state.workbenches[index];
        if !self.org.state.open_tabs.contains(&bench.id) {
            return Err(format!("\"{}\" já não está entre as abertas", bench.name));
        }
        let name = bench.name.clone();
        self.tabs(0, &[("close", name)]);
        Ok(())
    }

    /// Só cria e muda: tirar um agente é com você.
    fn duo_team(&mut self, index: usize, agents: Vec<SpokenAgent>) -> Result<(), String> {
        let bench = &self.org.state.workbenches[index];
        let nodes = agents
            .into_iter()
            .map(|agent| {
                let known = bench.nodes.iter().any(|n| n.id == agent.name);
                PlanNode {
                    id: agent.name,
                    kind: (!known).then_some(NodeKind::Agent),
                    cli: set(agent.cli),
                    model: set(agent.model),
                    effort: set(agent.effort),
                    role: set(agent.role),
                    ..PlanNode::default()
                }
            })
            .collect();
        let name = bench.name.clone();
        let plan = MaestroPlan {
            nodes,
            ..MaestroPlan::default()
        };
        self.maestro_for_duo(&name, &plan)
    }

    pub(super) fn duo_adopt(&mut self, re: u64, asked: &DuoAdopt) -> Reply {
        self.duo_see();
        let done = DuoId::new(&asked.duo)
            .map_err(|e| e.to_string())
            .and_then(|id| self.office().adopt_here(&id, &asked.workbench, now()));
        self.duo_done(re, done)
    }
}
