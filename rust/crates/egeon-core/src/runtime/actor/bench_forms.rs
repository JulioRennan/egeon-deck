//! Dono: `org`. Os formulários de bancada (decisão 37): os templates de
//! bancada (listar e salvar o canvas como um) e as leituras do formulário de
//! worktree e da janela "Nova bancada".
//!
//! Comandos do `/ui` que chegam aqui: templates, save_template, worktree_info,
//! worktree_plan, new_bench_info e new_bench_branch.

use std::time::SystemTime;

use super::node_commands::unknown_bench;
use super::node_form::wire_kind;
use super::{Actor, ClientId};
use crate::commons::clock::local_month_day;
use crate::commons::ids::WorkbenchId;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::path_text;
use crate::features::workbench::frames;
use crate::features::workbench::model::{ViewMode as ConfigView, WorkbenchConfig};
use crate::features::workbench::service::{capture_template, template_summary};
use crate::features::workbench::store as bench_store;
use crate::features::workspace::model::ProjectConfig;
use crate::features::workspace::tree::WorkspaceTree;
use crate::features::worktree::routes::OrgSnapshot;
use crate::features::worktree::{form, new_bench, service};
use crate::protocol::message::Reply;
use crate::protocol::org::{
    NewBenchBranchRequest, NewBenchSource, Rect, SaveTemplate, TemplateCard, TemplatePlan,
    TemplateView, ViewMode, WorkspaceFolder, WorkspaceFolders, WorktreeInfo, WorktreePlanRequest,
    WorktreeSource,
};
use crate::protocol::replies::{FolderList, TemplateList, TemplateName};
use crate::runtime::org::link_views;

/// De onde o formulário de worktree parte, já resolvido contra a organização.
enum Origin {
    Bench(Box<WorkbenchConfig>),
    /// A pasta de um terminal, expandida e como a tela a mostra.
    Folder {
        path: String,
        shown: String,
    },
    Multi(Result<WorktreeInfo, String>),
}

fn count(nodes: &[NodeConfig], kind: NodeKind) -> u32 {
    let found = nodes.iter().filter(|n| n.kind == kind).count();
    u32::try_from(found).unwrap_or(u32::MAX)
}

impl Actor {
    /// Os templates salvos, para o formulário de bancada nova.
    pub(super) fn templates(&self, re: u64) -> Reply {
        Reply::with(
            re,
            &TemplateList {
                templates: self.template_views(),
            },
        )
    }

    pub(super) fn template_views(&self) -> Vec<TemplateView> {
        let file = self.config.paths.config(bench_store::TEMPLATES_FILE);
        bench_store::load_templates(&file)
            .into_iter()
            .map(|(name, template)| TemplateView {
                name,
                links: link_views(&template.instantiate_edges().unwrap_or_default()),
                nodes: u32::try_from(template.nodes.len()).unwrap_or(u32::MAX),
                agents: count(&template.nodes, NodeKind::Agent),
                shells: count(&template.nodes, NodeKind::Shell),
                base_path: template.base_path,
                view: template.view.map(|view| match view {
                    ConfigView::Canvas => ViewMode::Canvas,
                    ConfigView::Chat => ViewMode::Chat,
                    ConfigView::Files => ViewMode::Files,
                }),
                cards: self.template_cards(template.nodes),
            })
            .collect()
    }

    /// Os nós do template, onde a bancada nova os poria: o que não tem lugar
    /// gravado entra no layout padrão.
    pub(super) fn template_cards(&self, nodes: Vec<NodeConfig>) -> Vec<TemplateCard> {
        let mut bench = WorkbenchConfig::new("", "", nodes);
        frames::apply_default_frames(&mut bench, self.window);
        bench
            .nodes
            .into_iter()
            .filter_map(|node| {
                let frame = node.frame()?;
                Some(TemplateCard {
                    kind: wire_kind(node.kind),
                    id: node.id,
                    avatar: node.avatar,
                    color: node.color,
                    model: self.model_name(node.agent.as_deref(), node.model),
                    description: node.description,
                    agent: node.agent,
                    maestro: node.maestro.unwrap_or_default(),
                    frame: Rect {
                        x: frame.x,
                        y: frame.y,
                        w: frame.w,
                        h: frame.h,
                    },
                })
            })
            .collect()
    }

    /// "Atualizar o template de origem" (`updateOriginTemplate`). Os nós da
    /// bancada já têm o layout da tela: o `move_node` grava cada frame.
    pub(super) fn save_template(&mut self, re: u64, s: &SaveTemplate) -> Reply {
        let Some(index) = self.org.index_of(&s.workbench) else {
            return unknown_bench(re, &s.workbench);
        };
        let bench = &self.org.state.workbenches[index];
        let file = self.config.paths.config(bench_store::TEMPLATES_FILE);
        let name = bench.template.clone();
        let exists = name
            .as_deref()
            .is_some_and(|n| bench_store::template(&file, n).is_some());
        if s.dry_run {
            let plan = TemplatePlan {
                summary: template_summary(bench),
                nodes: u32::try_from(bench.nodes.len()).unwrap_or(u32::MAX),
                template: name,
                exists,
            };
            return Reply::with(re, &plan);
        }
        let Some(name) = name else {
            return Reply::err(re, "a bancada não nasceu de um template");
        };
        if bench.nodes.is_empty() {
            return Reply::err(re, "canvas vazio");
        }
        // Apagado desde que a bancada nasceu: virar um "salvar como" silencioso
        // seria pior do que dizer.
        if !exists {
            return Reply::err(re, format!("o template \"{name}\" não existe mais"));
        }
        if let Err(error) = bench_store::put_template(&file, &name, capture_template(bench)) {
            return Reply::err(re, error.to_string());
        }
        crate::log!(
            "template \"{name}\" atualizado a partir da bancada \"{}\"",
            bench.name
        );
        self.publish_library();
        Reply::with(re, &TemplateName { template: name })
    }

    /// O resumo do formulário de worktree. O git roda fora do ator, sobre uma
    /// cópia da bancada.
    pub(super) fn worktree_info(
        &mut self,
        client: ClientId,
        re: u64,
        source: &WorktreeSource,
    ) -> Option<Reply> {
        let origin = match self.worktree_origin(source) {
            Ok(origin) => origin,
            Err(error) => return Some(Reply::err(re, error)),
        };
        let (git, home) = (self.user_git(), self.org.home.clone());
        let script = self
            .config
            .paths
            .config("worktree-copy.sh")
            .to_string_lossy()
            .into_owned();
        match origin {
            Origin::Multi(info) => {
                return Some(match info {
                    Ok(info) => Reply::with(re, &info),
                    Err(error) => Reply::err(re, error),
                });
            }
            Origin::Bench(bench) => {
                self.answer_form(client, re, move || form::info(&git, &bench, &home, &script));
            }
            Origin::Folder { path, shown } => {
                self.answer_form(client, re, move || {
                    form::info_at(&git, &path, &shown, &script)
                });
            }
        }
        None
    }

    /// O veredito do nome da branch, a cada tecla do formulário.
    pub(super) fn worktree_plan(
        &mut self,
        client: ClientId,
        re: u64,
        r: WorktreePlanRequest,
    ) -> Option<Reply> {
        let (path, shown) = match self.worktree_origin(&r.source) {
            Ok(Origin::Bench(bench)) => (bench.url_path(&self.org.home), bench.path.clone()),
            Ok(Origin::Folder { path, shown }) => (path, shown),
            // O formulário do multi-projeto não mostra veredito.
            Ok(Origin::Multi(_)) => {
                return Some(Reply::err(re, "multi-projeto não tem veredito de branch"));
            }
            Err(error) => return Some(Reply::err(re, error)),
        };
        let (git, home) = (self.user_git(), self.org.home.clone());
        self.answer_form(client, re, move || {
            form::plan_at(&git, &path, &shown, &r.branch, &home)
        });
        None
    }

    /// A bancada (multi-projeto vai ao formulário de um campo por repositório,
    /// como o `duplicateWorkbenchAsWorktree`), ou a pasta de um terminal dela.
    fn worktree_origin(&self, source: &WorktreeSource) -> Result<Origin, String> {
        let home = &self.org.home;
        let id = &source.workbench;
        let unknown = || format!("bancada desconhecida '{id}'");
        // Um terminal só: o repositório é o da pasta em que ele abre, que pode
        // ser vizinho ao da bancada.
        if let Some(node) = &source.node {
            let index = self.org.index_of(id).ok_or_else(unknown)?;
            let path = self.org.node_directory(index, node.as_str())?;
            return Ok(Origin::Folder {
                shown: path_text::abbreviate_tilde(&path, home),
                path,
            });
        }
        let bench = self.bench_by_id(id).ok_or_else(unknown)?;
        if let Some(multi) = bench.project.as_deref().and_then(|p| self.multi_info(p)) {
            return Ok(Origin::Multi(multi));
        }
        Ok(Origin::Bench(Box::new(bench)))
    }

    /// A janela "Nova bancada", ao entrar no passo da worktree.
    pub(super) fn new_bench_info(&self, client: ClientId, re: u64, source: &NewBenchSource) {
        let (git, home) = (self.user_git(), self.org.home.clone());
        let org = OrgSnapshot {
            workbenches: self.org.state.workbenches.clone(),
            workspaces: self.org.state.workspaces.clone(),
        };
        let project = source.project.to_string();
        let today = local_month_day(SystemTime::now());
        self.answer_form(client, re, move || {
            new_bench::info(&git, &org, &project, &home, today)
        });
    }

    /// A branch escrita na janela "Nova bancada".
    pub(super) fn new_bench_branch(&self, client: ClientId, re: u64, r: NewBenchBranchRequest) {
        let (git, home) = (self.user_git(), self.org.home.clone());
        let org = OrgSnapshot {
            workbenches: self.org.state.workbenches.clone(),
            workspaces: self.org.state.workspaces.clone(),
        };
        self.answer_form(client, re, move || {
            new_bench::check(&git, &org, r.project.as_str(), &r.branch, &home)
        });
    }

    /// O que o formulário de workspace mostra de cada pasta. O git fica fora do
    /// ator; o nome e as bancadas saem da organização.
    pub(super) fn workspace_folders(&self, client: ClientId, re: u64, r: WorkspaceFolders) {
        let (git, home) = (self.user_git(), self.org.home.clone());
        let tree = WorkspaceTree::new(&self.org.state.workspaces, &self.org.state.workbenches);
        let projects = r.workspace.as_ref().map_or(&[][..], |id| {
            let spaces = &self.org.state.workspaces;
            let space = spaces.iter().find(|w| w.id == id.as_str());
            space.map_or(&[][..], |w| w.projects.as_slice())
        });
        let mut folders: Vec<WorkspaceFolder> = r
            .folders
            .into_iter()
            .map(|folder| {
                let project = projects
                    .iter()
                    .find(|p| !p.is_multi() && p.owns(&folder, &home));
                let benches = project.map_or(0, |p| tree.indices_in_project(&p.id).len());
                WorkspaceFolder {
                    name: project.map_or_else(
                        || ProjectConfig::for_folder(&folder, &home).name,
                        |p| p.name.clone(),
                    ),
                    benches: u32::try_from(benches).unwrap_or(u32::MAX),
                    branch: None,
                    exists: false,
                    folder,
                }
            })
            .collect();
        self.answer_form(client, re, move || {
            for item in &mut folders {
                let path = path_text::normalize(&item.folder, &home);
                item.exists = std::path::Path::new(&path).is_dir();
                if item.exists {
                    item.branch = service::current_branch(&git, &path);
                }
            }
            Ok(FolderList { folders })
        });
    }

    /// O formulário de multi-projeto, quando o projeto é um.
    fn multi_info(&self, project: &str) -> Option<Result<WorktreeInfo, String>> {
        self.org.state.workspaces.iter().find_map(|space| {
            let project = space.project_with_id(project).filter(|p| p.is_multi())?;
            Some(form::multi_info(
                project,
                &space.members_of(project),
                &self.org.home,
            ))
        })
    }

    pub(super) fn bench_by_id(&self, id: &WorkbenchId) -> Option<WorkbenchConfig> {
        self.org
            .state
            .workbenches
            .iter()
            .find(|w| w.id == id.as_str())
            .cloned()
    }

    /// Roda a leitura do formulário fora do ator e responde com o resultado, ou
    /// com o erro dela.
    pub(super) fn answer_form<T: serde::Serialize + Send + 'static>(
        &self,
        client: ClientId,
        re: u64,
        read: impl FnOnce() -> Result<T, String> + Send + 'static,
    ) {
        self.blocking(
            read,
            Box::new(
                move |actor: &mut Actor, done: Result<Result<T, String>, String>| {
                    let reply = match done.and_then(|read| read) {
                        Ok(value) => Reply::with(re, &value),
                        Err(error) => Reply::err(re, error),
                    };
                    actor.send_reply(client, &reply);
                },
            ),
        );
    }
}
