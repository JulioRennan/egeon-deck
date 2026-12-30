//! Dono: `org`. O modo canvas do template (decisão 117): os templates abertos,
//! em memória, e o tópico `template/<id>` de cada um.
//!
//! Comandos do `/ui` que chegam aqui: template_open, template_edit,
//! template_save e template_close.

use super::Actor;
use super::library_commands::{unknown_component, unknown_template};
use super::node_commands::unknown_bench;
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::node::edit;
use crate::features::node::model::Frame;
use crate::features::node::store as components;
use crate::features::workbench::draft::{DraftError, TemplateDraft};
use crate::features::workbench::merge;
use crate::features::workbench::store as templates;
use crate::features::workspace::routes::OrgEffect;
use crate::protocol::message::{Event, EventBody, Reply, Topic};
use crate::protocol::org::Rect;
use crate::protocol::replies::{DraftRef, MaybeNode, NodeIds};
use crate::protocol::template::{
    AddTemplate, TemplateChange, TemplateEdit, TemplateHead, TemplateOpen, TemplateRef,
    TemplateSave, TemplateSaved, TemplateState,
};

pub(super) const NOT_OPEN: &str = "este template não está mais aberto";
const EMPTY: &str = "canvas vazio: monte os nós que você quer no template e salve de novo";

fn frame_in(r: Rect) -> Frame {
    Frame {
        x: r.x,
        y: r.y,
        w: r.w,
        h: r.h,
    }
}

impl Actor {
    pub(super) fn template_event(&self, id: &WorkbenchId) -> Option<Event> {
        let draft = self.drafts.get(id.as_str())?;
        Some(Event {
            topic: Topic::Template(id.clone()),
            body: EventBody::Template(TemplateState {
                template: TemplateHead {
                    name: draft.bench.name.clone(),
                    origin: draft.origin.clone(),
                    dirty: draft.dirty,
                },
                nodes: self.org.bench_nodes(&draft.bench, |_| false, |_| None, 0)?,
            }),
        })
    }

    fn publish_template(&mut self, id: &WorkbenchId) {
        if let Some(event) = self.template_event(id) {
            self.publish(&event);
        }
    }

    /// Os templates abertos que editavam [name], que acabou de ser excluído.
    pub(super) fn orphan_drafts(&mut self, name: &str) {
        let mut orphans = Vec::new();
        for draft in self.drafts.values_mut() {
            if draft.origin.as_deref() == Some(name) {
                draft.orphan();
                orphans.push(draft.bench.id.clone());
            }
        }
        for id in orphans
            .into_iter()
            .filter_map(|id| WorkbenchId::new(id).ok())
        {
            self.publish_template(&id);
        }
    }

    pub(super) fn template_open(&mut self, re: u64, o: &TemplateOpen) -> Reply {
        let file = self.config.paths.config(templates::TEMPLATES_FILE);
        let draft = match (&o.template, &o.workbench) {
            (Some(name), _) => match templates::template(&file, name) {
                Some(template) => TemplateDraft::from_template(name, &template, self.window),
                None => return unknown_template(re, name),
            },
            (None, Some(id)) => match self.org.index_of(id) {
                Some(index) => {
                    let bench = &self.org.state.workbenches[index];
                    if bench.nodes.is_empty() {
                        return Reply::err(re, EMPTY);
                    }
                    let name = templates::free_template_name(&file, &bench.name);
                    TemplateDraft::from_bench(&name, bench, self.window)
                }
                None => return unknown_bench(re, id),
            },
            (None, None) => TemplateDraft::empty(),
        };
        let id = match WorkbenchId::new(draft.bench.id.clone()) {
            Ok(id) => id,
            Err(error) => return Reply::err(re, error.to_string()),
        };
        // O que ficou de uma janela que caiu: ninguém mais o assina. Não sai
        // quando a conexão cai porque a UI reconecta e segue nele.
        let clients = &self.clients;
        self.drafts.retain(|open, _| {
            clients
                .values()
                .flat_map(|c| &c.topics)
                .any(|t| matches!(t, Topic::Template(id) if id.as_str() == open))
        });
        self.drafts.insert(id.to_string(), draft);
        // Abrir um template é sair da bancada: o "terminou" que você estava
        // vendo nela não volta como número no ícone (decisão 92).
        if let Some(name) = self.bench_in_view() {
            self.dispatch_workbench_opened(&name);
            self.activity_tick();
        }
        Reply::with(
            re,
            &DraftRef {
                draft: id.to_string(),
            },
        )
    }

    pub(super) fn template_edit(&mut self, re: u64, e: TemplateEdit) -> Reply {
        let components = self.config.paths.config(components::FILE);
        let Some(draft) = self.drafts.get_mut(e.draft.as_str()) else {
            return Reply::err(re, NOT_OPEN);
        };
        let done: Result<Option<String>, DraftError> = match e.edit {
            TemplateChange::Rename { name } => {
                draft.rename(&name);
                Ok(None)
            }
            TemplateChange::Add {
                component: Some(name),
                frame,
            } => {
                let Some(component) = components::component(&components, &name) else {
                    return unknown_component(re, &name);
                };
                Ok(Some(draft.add_component(&component, frame_in(frame))))
            }
            TemplateChange::Add {
                component: None,
                frame,
            } => Ok(Some(draft.add_shell(frame_in(frame)))),
            TemplateChange::SetShell {
                node,
                name,
                command,
                cwd,
            } => draft
                .set_shell(node.as_str(), &name, command, cwd)
                .map(Some),
            TemplateChange::Place { frames } => {
                let moved: Vec<(String, Frame)> = frames
                    .into_iter()
                    .map(|p| (p.node.into(), frame_in(p.frame)))
                    .collect();
                draft.place(&moved).map(|()| None)
            }
            TemplateChange::Remove { node } => draft.remove(node.as_str()).map(|()| None),
            TemplateChange::Link { from, to } => {
                draft.link(from.as_str(), to.as_str()).map(|()| None)
            }
            TemplateChange::Unlink { from, to } => {
                draft.unlink(from.as_str(), to.as_str()).map(|()| None)
            }
            TemplateChange::Turn { from, to } => {
                draft.turn(from.as_str(), to.as_str()).map(|()| None)
            }
            TemplateChange::Limit {
                from,
                to,
                max_sends,
            } => draft
                .limit(from.as_str(), to.as_str(), max_sends)
                .map(|()| None),
        };
        match done {
            Ok(node) => {
                self.publish_template(&e.draft);
                match node.map(NodeId::new) {
                    Some(Ok(node)) => Reply::with(
                        re,
                        &MaybeNode {
                            node: Some(node.into()),
                        },
                    ),
                    _ => Reply::ok(re),
                }
            }
            Err(error) => Reply::err(re, error.to_string()),
        }
    }

    pub(super) fn template_save(&mut self, re: u64, s: &TemplateSave) -> Reply {
        let file = self.config.paths.config(templates::TEMPLATES_FILE);
        let Some(draft) = self.drafts.get_mut(s.draft.as_str()) else {
            return Reply::err(re, NOT_OPEN);
        };
        let name = draft.bench.name.clone();
        if name.is_empty() {
            return Reply::err(re, "o template pede um nome");
        }
        if draft.bench.nodes.is_empty() {
            return Reply::err(re, "um template sem nós não abre nada");
        }
        let origin = draft.origin.clone();
        let renamed = origin.as_deref() != Some(name.as_str());
        if renamed && !s.replace && templates::template(&file, &name).is_some() {
            return Reply::with(
                re,
                &TemplateSaved {
                    template: name,
                    exists: true,
                },
            );
        }
        let saved = templates::replace_template(&file, origin.as_deref(), &name, draft.template());
        if let Err(error) = saved {
            return Reply::err(re, error.to_string());
        }
        let source = draft.source.take();
        draft.saved_as(&name);
        crate::log!(
            "template \"{name}\" salvo com {} nós",
            draft.bench.nodes.len()
        );
        self.follow_template(source.as_deref(), origin.as_deref(), &name);
        self.publish_library();
        self.publish_template(&s.draft);
        Reply::with(
            re,
            &TemplateSaved {
                template: name,
                exists: false,
            },
        )
    }

    /// A bancada copiada passa a ter origem, e as que nasceram do template
    /// que mudou de nome seguem ligadas a ele.
    fn follow_template(&mut self, source: Option<&str>, origin: Option<&str>, name: &str) {
        let mut changed = false;
        for bench in &mut self.org.state.workbenches {
            let born = origin.is_some() && bench.template.as_deref() == origin;
            if (born || source == Some(bench.id.as_str()))
                && bench.template.as_deref() != Some(name)
            {
                bench.template = Some(name.to_owned());
                changed = true;
            }
        }
        if changed {
            self.apply_org(vec![OrgEffect::PersistWorkbenches]);
        }
    }

    pub(super) fn template_close(&mut self, re: u64, r: &TemplateRef) -> Reply {
        self.drafts.remove(r.draft.as_str());
        Reply::ok(re)
    }

    /// Solta um template numa bancada (decisão 118). Ela continua sendo de
    /// onde nasceu: o template de origem dela não muda.
    pub(super) fn add_template(&mut self, re: u64, a: &AddTemplate) -> Reply {
        let Some(index) = self.org.index_of(&a.workbench) else {
            return unknown_bench(re, &a.workbench);
        };
        let file = self.config.paths.config(templates::TEMPLATES_FILE);
        let Some(template) = templates::template(&file, &a.template) else {
            return unknown_template(re, &a.template);
        };
        if template.nodes.is_empty() {
            return Reply::err(re, "este template não tem nós");
        }
        let before = self.org.state.workbenches[index].nodes.len();
        let bench = &mut self.org.state.workbenches[index];
        merge::add_template(bench, &template, (a.x, a.y), self.window);
        for position in before..self.org.state.workbenches[index].nodes.len() {
            let profile = self.profile_of(&self.org.state.workbenches[index].nodes[position]);
            let node = &mut self.org.state.workbenches[index].nodes[position];
            edit::prepare_conversation(node, profile.as_ref());
        }
        let bench = self.org.state.workbenches[index].clone();
        let added = &bench.nodes[before..];
        let ids: Vec<&str> = added.iter().map(|n| n.id.as_str()).collect();
        crate::log!(
            "bancada {}: template \"{}\" acrescentou {}",
            bench.name,
            a.template,
            ids.join(", ")
        );
        if self.org.live.contains(bench.id.as_str()) {
            for node in added {
                self.open_terminal(&bench, node);
            }
        }
        self.apply_org(vec![OrgEffect::PersistWorkbenches]);
        Reply::with(
            re,
            &NodeIds {
                nodes: ids.into_iter().map(str::to_owned).collect(),
            },
        )
    }
}
