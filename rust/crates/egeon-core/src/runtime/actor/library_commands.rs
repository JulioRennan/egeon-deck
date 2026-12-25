//! Dono: `org`. A biblioteca (decisão 116): o tópico `library` e o que se faz
//! com um componente ou um template sem bancada — editar, duplicar, excluir.
//!
//! Comandos do `/ui` que chegam aqui: component_form, save_component,
//! duplicate_component, remove_component, duplicate_template e
//! remove_template.

use std::collections::BTreeMap;

use super::Actor;
use super::node_form::{fields_in, shown_in, template_in};
use crate::features::json_file::PersistError;
use crate::features::node::form;
use crate::features::node::model::{NodeKind, NodeTemplate};
use crate::features::node::store as components;
use crate::features::workbench::store as templates;
use crate::features::workspace::routes::OrgEffect;
use crate::protocol::library::{ComponentForm, LibraryRef, LibraryState, SaveComponent};
use crate::protocol::message::{Event, EventBody, Reply, Topic};
use crate::protocol::replies::NameReply;

pub(super) fn unknown_component(re: u64, name: &str) -> Reply {
    Reply::err(re, format!("componente desconhecido '{name}'"))
}

pub(super) fn unknown_template(re: u64, name: &str) -> Reply {
    Reply::err(re, format!("template desconhecido '{name}'"))
}

impl Actor {
    pub(super) fn library_event(&self) -> Event {
        Event {
            topic: Topic::Library,
            body: EventBody::Library(LibraryState {
                components: self.component_views(),
                templates: self.template_views(),
            }),
        }
    }

    /// O estado novo a quem assina; sem assinante não lê os arquivos.
    pub(super) fn publish_library(&mut self) {
        let watched = self
            .clients
            .values()
            .any(|c| c.topics.contains(&Topic::Library));
        if watched {
            let event = self.library_event();
            self.publish(&event);
        }
    }

    /// Responde com o nome que ficou e avisa a barra; a falha de disco volta
    /// como erro, sem aviso.
    fn library_saved(&mut self, re: u64, name: &str, saved: Result<(), PersistError>) -> Reply {
        match saved {
            Ok(()) => {
                self.publish_library();
                Reply::with(
                    re,
                    &NameReply {
                        name: name.to_owned(),
                    },
                )
            }
            Err(error) => Reply::err(re, error.to_string()),
        }
    }

    pub(super) fn component_form(&self, re: u64, f: &ComponentForm) -> Reply {
        let template = match &f.name {
            Some(name) => {
                let file = self.config.paths.config(components::FILE);
                let Some(component) = components::component(&file, name) else {
                    return unknown_component(re, name);
                };
                component
            }
            None => {
                let mut template = NodeTemplate::new("", NodeKind::Agent);
                template.agent = Some("claude".to_owned());
                template
            }
        };
        Reply::with(re, &self.form_view(&template, &BTreeMap::new()))
    }

    pub(super) fn save_component(&mut self, re: u64, s: SaveComponent) -> Reply {
        let file = self.config.paths.config(components::FILE);
        let previous = s.name.as_deref();
        // Excluído com a janela aberta: criar de novo, calado, seria trazer de
        // volta o que se acabou de tirar.
        if let Some(name) = previous
            && components::component(&file, name).is_none()
        {
            return unknown_component(re, name);
        }
        let mut component = form::finish(
            &template_in(s.form.template),
            &fields_in(s.form.fields),
            s.form.shown.map(shown_in).as_ref(),
        );
        component.name = components::name_for(&file, &component.name, previous);
        let name = component.name.clone();
        // Os templates primeiro: se um dos dois arquivos falhar, salvar de novo
        // completa a troca.
        let templates_file = self.config.paths.config(templates::TEMPLATES_FILE);
        let saved = previous
            .map_or(Ok(()), |previous| {
                templates::relink_component(&templates_file, previous, &name)
            })
            .and_then(|()| components::replace(&file, previous, component));
        if let (true, Some(previous)) = (saved.is_ok(), previous) {
            self.relink_component(previous, &name);
        }
        self.library_saved(re, &name, saved)
    }

    /// Os nós que saíram do componente seguem ligados a ele com o nome novo.
    fn relink_component(&mut self, previous: &str, name: &str) {
        if previous == name {
            return;
        }
        for draft in self.drafts.values_mut() {
            draft.relink_component(previous, name);
        }
        let mut changed = false;
        for node in self
            .org
            .state
            .workbenches
            .iter_mut()
            .flat_map(|b| b.nodes.iter_mut())
            .filter(|n| n.component.as_deref() == Some(previous))
        {
            node.component = Some(name.to_owned());
            changed = true;
        }
        if changed {
            self.apply_org(vec![OrgEffect::PersistWorkbenches]);
        }
    }

    pub(super) fn duplicate_component(&mut self, re: u64, r: &LibraryRef) -> Reply {
        let file = self.config.paths.config(components::FILE);
        let Some(mut copy) = components::component(&file, &r.name) else {
            return unknown_component(re, &r.name);
        };
        copy.name = components::free_name(&file, &r.name);
        let name = copy.name.clone();
        let saved = components::put(&file, copy);
        self.library_saved(re, &name, saved)
    }

    /// Os terminais que saíram dele ficam: o componente só serviu para criá-los.
    pub(super) fn remove_component(&mut self, re: u64, r: &LibraryRef) -> Reply {
        let file = self.config.paths.config(components::FILE);
        if components::component(&file, &r.name).is_none() {
            return unknown_component(re, &r.name);
        }
        let saved = components::remove(&file, &r.name);
        self.library_saved(re, &r.name, saved)
    }

    pub(super) fn duplicate_template(&mut self, re: u64, r: &LibraryRef) -> Reply {
        let file = self.config.paths.config(templates::TEMPLATES_FILE);
        let Some(copy) = templates::template(&file, &r.name) else {
            return unknown_template(re, &r.name);
        };
        let name = templates::free_template_name(&file, &r.name);
        let saved = templates::put_template(&file, &name, copy);
        self.library_saved(re, &name, saved)
    }

    pub(super) fn remove_template(&mut self, re: u64, r: &LibraryRef) -> Reply {
        let file = self.config.paths.config(templates::TEMPLATES_FILE);
        if templates::template(&file, &r.name).is_none() {
            return unknown_template(re, &r.name);
        }
        let saved = templates::remove_template(&file, &r.name);
        if saved.is_ok() {
            self.orphan_drafts(&r.name);
        }
        self.library_saved(re, &r.name, saved)
    }
}
