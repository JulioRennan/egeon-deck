//! As skills do Egeon (decisão 93): o tópico `skills/<bancada>`, os comandos
//! `skill_*`, as pastas `mounts/` dos agentes, o que cada agente ainda não
//! recebeu, os avisos na conversa e o `/skill` do composer.

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fmt::Write as _;
use std::path::PathBuf;
use std::time::SystemTime;

use super::Actor;
use crate::commons::ids::WorkbenchId;
use crate::features::agent::model::AgentProfile;
use crate::features::agent::slash::{SlashCommand, SlashSource};
use crate::features::chat::notes::{ChatNote, SkillsAction};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::skills::model::{SKILL_FILE, SkillName, SkillsError};
use crate::features::skills::service::{self, AgentInfo, Catalog, Mount};
use crate::features::skills::store::Library;
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::message::{CommandKind, Event, EventBody, Reply, Topic};
use crate::protocol::skills::{Delivery, NodeSkills, SkillDetail, SkillSource};

/// O que um agente recebe na subida.
#[derive(Debug, Default)]
pub(super) struct SkillsLaunch {
    /// A pasta para o `--add-dir`, quando a entrega é `live`.
    pub dir: Option<String>,
    /// O índice para o system prompt, quando a entrega é `index`.
    pub index: Option<String>,
    /// As skills que a linha proíbe, quando o perfil sabe proibir.
    pub denied: Vec<String>,
}

/// `(id da bancada, id do nó)`.
type NodeKey = (String, String);

/// Estado das skills que só o ator guarda.
#[derive(Debug, Default)]
pub(super) struct SkillsState {
    /// O retrato do que importa às skills na última conta: bancada mexida
    /// sem mudar nada disso (arrastar um card) não relê o disco.
    seen: Option<String>,
    /// O que valia em cada agente na última conta, e como chega a ele.
    effective: HashMap<NodeKey, (Delivery, BTreeSet<String>)>,
    /// O que mudou e o agente ainda não recebeu.
    pending: HashMap<NodeKey, BTreeSet<String>>,
    /// O `used` de cada agente no último evento, para mandar de novo quando
    /// o agente usar uma skill.
    used: HashMap<NodeKey, Vec<String>>,
    /// O que a linha de comando proibiu na última subida de cada agente cujo
    /// perfil sabe proibir: a diferença para o de agora é o `restart`.
    launched: HashMap<NodeKey, BTreeSet<String>>,
}

/// A mudança de vínculo, para o aviso na conversa.
struct Change<'a> {
    action: SkillsAction,
    name: &'a str,
    node: Option<&'a str>,
}

impl Actor {
    fn skills_library(&self) -> Library {
        Library::new(self.config.paths.home().join("skills"))
    }

    fn skill_profile(&self, node: &NodeConfig) -> Option<&AgentProfile> {
        node.agent.as_ref().and_then(|a| self.org.profiles.get(a))
    }

    fn skills_home(&self) -> PathBuf {
        self.config.default_cwd.clone()
    }

    /// A linha de um agente, com as importadas e as do repositório lidas agora.
    fn skills_line(
        &self,
        bench: &WorkbenchConfig,
        node: &NodeConfig,
        catalog: &Catalog,
    ) -> Option<NodeSkills> {
        let profile = self.skill_profile(node);
        let outside = service::outside_of(bench, node, profile, &self.skills_home());
        let delivery = service::delivery(node, profile);
        service::node_skills(node, delivery, catalog, &bench.skills, &outside)
    }

    pub(super) fn skills_event(&mut self, id: &WorkbenchId) -> Option<Event> {
        let catalog = Catalog::load(&self.skills_library());
        let event = self.skills_event_with(id, &catalog)?;
        self.skills_remember_used(&event);
        Some(event)
    }

    fn skills_event_with(&self, id: &WorkbenchId, catalog: &Catalog) -> Option<Event> {
        let bench = self
            .org
            .state
            .workbenches
            .iter()
            .find(|w| w.id == id.as_str())?;
        let agents: Vec<AgentInfo<'_>> = bench
            .nodes
            .iter()
            .filter(|n| matches!(n.kind, NodeKind::Agent | NodeKind::Shell))
            .map(|node| AgentInfo {
                node,
                profile: self.skill_profile(node),
            })
            .collect();
        let mut state = service::state(
            bench,
            &self.org.state.workbenches,
            &agents,
            catalog,
            &self.skills_home(),
        );
        for line in &mut state.nodes {
            let key = (bench.id.clone(), line.node.to_string());
            if let Some(pending) = self.skills.pending.get(&key) {
                line.pending = pending.iter().cloned().collect();
            }
            if let Some(node) = bench.nodes.iter().find(|n| n.id == key.1) {
                line.used = self.skills_used_of(bench, node);
                if let Some(launched) = self.skills.launched.get(&key) {
                    let now = service::denied(catalog, &bench.skills, &node.skills);
                    line.restart = service::restart(catalog, launched, &now);
                }
            }
        }
        Some(Event {
            topic: Topic::Skills(id.clone()),
            body: EventBody::Skills(state),
        })
    }

    fn skills_used_of(&self, bench: &WorkbenchConfig, node: &NodeConfig) -> Vec<String> {
        if node.kind != NodeKind::Agent {
            return Vec::new();
        }
        self.chat_skills_used(&bench.id, &node.id, node.conversation_id.as_deref())
    }

    fn skills_remember_used(&mut self, event: &Event) {
        let (Topic::Skills(id), EventBody::Skills(state)) = (&event.topic, &event.body) else {
            return;
        };
        for line in &state.nodes {
            self.skills
                .used
                .insert((id.to_string(), line.node.to_string()), line.used.clone());
        }
    }

    fn skills_watched(&self) -> Vec<WorkbenchId> {
        self.clients
            .values()
            .flat_map(|c| c.topics.iter())
            .filter_map(|t| match t {
                Topic::Skills(id) => Some(id.clone()),
                _ => None,
            })
            .collect::<BTreeSet<_>>()
            .into_iter()
            .collect()
    }

    fn skills_publish(&mut self, ids: &[WorkbenchId], catalog: &Catalog) {
        for id in ids {
            if let Some(event) = self.skills_event_with(id, catalog) {
                self.skills_remember_used(&event);
                self.publish(&event);
            }
        }
    }

    /// Recalcula as pastas `mounts/`, marca o que cada agente ainda não
    /// recebeu e manda o estado a quem assina. `refresh` são as skills cujo
    /// texto mudou agora.
    pub(super) fn skills_sync(&mut self, refresh: &[String]) {
        let library = self.skills_library();
        let catalog = Catalog::load(&library);
        let mounts = self.skills_mounts(&catalog, &library);
        let links = self.drivers.links.clone();
        let make_link =
            |target: &std::path::Path, link: &std::path::Path| links.symlink(target, link);
        for line in service::sync_mounts(&library, &mounts, refresh, &make_link) {
            crate::log!("{line}");
        }
        self.skills_mark_pending(&catalog);
        self.skills.seen = Some(self.skills_signature());
        let watched = self.skills_watched();
        self.skills_publish(&watched, &catalog);
    }

    /// Compara o que vale agora em cada agente com a última conta: o que
    /// entrou ou saiu fica pendente até chegar a ele. Agente visto pela
    /// primeira vez não tem pendência: ele sobe já com tudo.
    fn skills_mark_pending(&mut self, catalog: &Catalog) {
        let mut now: HashMap<NodeKey, (Delivery, BTreeSet<String>)> = HashMap::new();
        for bench in &self.org.state.workbenches {
            for node in bench.nodes.iter().filter(|n| n.kind == NodeKind::Agent) {
                let Some(line) = self.skills_line(bench, node, catalog) else {
                    continue;
                };
                let names = line.effective.into_iter().map(|e| e.name).collect();
                now.insert((bench.id.clone(), node.id.clone()), (line.delivery, names));
            }
        }
        for (key, (delivery, names)) in &now {
            let Some((_, before)) = self.skills.effective.get(key) else {
                continue;
            };
            if *delivery == Delivery::None {
                continue;
            }
            let changed: Vec<String> = before.symmetric_difference(names).cloned().collect();
            if !changed.is_empty() {
                self.skills
                    .pending
                    .entry(key.clone())
                    .or_default()
                    .extend(changed);
            }
        }
        self.skills.pending.retain(|key, _| now.contains_key(key));
        self.skills.used.retain(|key, _| now.contains_key(key));
        self.skills.effective = now;
    }

    /// O core entregou uma mensagem ao agente (`bancada/nó`, pelo nome): o
    /// que estava pendente na pasta dele chegou junto.
    pub(super) fn skills_prompted(&mut self, address: &str) {
        let Some((bench_name, node)) = address.split_once('/') else {
            return;
        };
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench_name)
        else {
            return;
        };
        let key = (bench.id.clone(), node.to_owned());
        let live = self
            .skills
            .effective
            .get(&key)
            .is_some_and(|(d, _)| *d == Delivery::Live);
        if live && self.skills.pending.remove(&key).is_some() {
            self.skills_republish(&key.0);
        }
    }

    fn skills_republish(&mut self, bench: &str) {
        let Some(id) = self
            .skills_watched()
            .into_iter()
            .find(|w| w.as_str() == bench)
        else {
            return;
        };
        let catalog = Catalog::load(&self.skills_library());
        self.skills_publish(&[id], &catalog);
    }

    /// Um turno do chat mudou: se algum agente de bancada assistida usou
    /// skill nova, o tópico vai de novo.
    pub(super) fn skills_used_changed(&mut self) {
        let watched = self.skills_watched();
        let mut stale: Vec<WorkbenchId> = Vec::new();
        for id in watched {
            let Some(bench) = self
                .org
                .state
                .workbenches
                .iter()
                .find(|b| b.id == id.as_str())
            else {
                continue;
            };
            let moved = bench
                .nodes
                .iter()
                .filter(|n| n.kind == NodeKind::Agent)
                .any(|node| {
                    let used = self.skills_used_of(bench, node);
                    let key = (bench.id.clone(), node.id.clone());
                    self.skills
                        .used
                        .get(&key)
                        .map_or(!used.is_empty(), |u| *u != used)
                });
            if moved {
                stale.push(id);
            }
        }
        if !stale.is_empty() {
            let catalog = Catalog::load(&self.skills_library());
            self.skills_publish(&stale, &catalog);
        }
    }

    /// A organização mudou: se mexeu no que importa às skills (nós, perfis,
    /// pastas, vínculos, nome da bancada), recalcula.
    pub(super) fn skills_org_changed(&mut self) {
        if self.skills.seen.as_deref() != Some(self.skills_signature().as_str()) {
            self.skills_sync(&[]);
        }
    }

    fn skills_signature(&self) -> String {
        let mut out = String::new();
        for bench in &self.org.state.workbenches {
            let _ = write!(
                out,
                "{}|{}|{}|{:?};",
                bench.id, bench.name, bench.path, bench.skills
            );
            for node in &bench.nodes {
                let _ = write!(
                    out,
                    "{}:{:?}:{:?}:{:?}:{:?}:{:?};",
                    node.id, node.kind, node.agent, node.cmd, node.config, node.skills
                );
            }
        }
        let _ = write!(out, "{:?}", self.org.profiles);
        out
    }

    fn skills_mounts(&self, catalog: &Catalog, library: &Library) -> Vec<Mount> {
        let mut out = Vec::new();
        for bench in &self.org.state.workbenches {
            for node in bench.nodes.iter().filter(|n| n.kind == NodeKind::Agent) {
                if service::delivery(node, self.skill_profile(node)) != Delivery::Live {
                    continue;
                }
                let skills = service::egeon_effective(catalog, &bench.skills, &node.skills)
                    .into_iter()
                    .map(|e| {
                        let folder = library.folder(&e.name);
                        (e.name, folder)
                    })
                    .collect();
                out.push(Mount {
                    workbench: bench.id.clone(),
                    node: node.id.clone(),
                    skills,
                });
            }
        }
        out
    }

    /// O que o agente recebe ao subir: a pasta (já montada) ou o índice. Quem
    /// sobe recebe tudo: a pendência dele some.
    pub(super) fn skills_launch(
        &mut self,
        bench: &WorkbenchConfig,
        node: &NodeConfig,
        profile: Option<&AgentProfile>,
    ) -> SkillsLaunch {
        self.skills_org_changed();
        let key = (bench.id.clone(), node.id.clone());
        let library = self.skills_library();
        let catalog = Catalog::load(&library);
        let delivery = service::delivery(node, profile);
        let blocks = delivery != Delivery::None && profile.is_some_and(AgentProfile::blocks_skills);
        let denied = if blocks {
            service::denied(&catalog, &bench.skills, &node.skills)
        } else {
            Vec::new()
        };
        let launched = blocks.then(|| denied.iter().cloned().collect::<BTreeSet<_>>());
        let changed = match launched {
            Some(set) => self.skills.launched.insert(key.clone(), set.clone()) != Some(set),
            None => self.skills.launched.remove(&key).is_some(),
        };
        if self.skills.pending.remove(&key).is_some() | changed {
            self.skills_republish(&bench.id);
        }
        match delivery {
            Delivery::None => SkillsLaunch::default(),
            Delivery::Live => SkillsLaunch {
                dir: Some(
                    library
                        .mount_of(&bench.id, &node.id)
                        .to_string_lossy()
                        .into_owned(),
                ),
                index: None,
                denied,
            },
            Delivery::Index => {
                let names = service::egeon_effective(&catalog, &bench.skills, &node.skills);
                SkillsLaunch {
                    dir: None,
                    index: service::prompt_index(&catalog, &names),
                    denied,
                }
            }
        }
    }

    // ── O composer ─────────────────────────────────────────────────────────

    /// A lista de `/` de cada agente da bancada: as skills que valem nele e,
    /// depois, as da biblioteca que ele ainda não tem.
    pub(super) fn skills_for_complete(
        &self,
        id: &WorkbenchId,
    ) -> BTreeMap<String, Vec<SlashCommand>> {
        let mut out = BTreeMap::new();
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == id.as_str())
        else {
            return out;
        };
        let catalog = Catalog::load(&self.skills_library());
        for node in bench.nodes.iter().filter(|n| n.kind == NodeKind::Agent) {
            let profile = self.skill_profile(node);
            let outside = service::outside_of(bench, node, profile, &self.skills_home());
            let Some(line) = service::node_skills(
                node,
                service::delivery(node, profile),
                &catalog,
                &bench.skills,
                &outside,
            ) else {
                continue;
            };
            let detail = |name: &str| {
                catalog
                    .get(name)
                    .or_else(|| outside.repo.iter().find(|s| s.name == name))
                    .or_else(|| outside.imported.iter().find(|s| s.name == name))
                    .map(|s| s.description.clone())
                    .unwrap_or_default()
            };
            let mut items: Vec<SlashCommand> = Vec::new();
            for skill in &line.effective {
                if !items.iter().any(|i| i.name == skill.name) {
                    items.push(SlashCommand::new(
                        &skill.name,
                        &detail(&skill.name),
                        SlashSource::Skill,
                    ));
                }
            }
            for skill in &catalog.skills {
                if !items.iter().any(|i| i.name == skill.name) {
                    items.push(SlashCommand::new(
                        &skill.name,
                        &skill.description,
                        SlashSource::SkillLibrary,
                    ));
                }
            }
            out.insert(node.id.clone(), items);
        }
        out
    }

    /// Mensagem que começa com `/<skill>` vai como "use a skill <skill>" e o
    /// resto, em qualquer CLI. Skill da biblioteca que o agente não tem é
    /// vinculada a ele antes. `/` que não é skill (comando do CLI) passa
    /// como está.
    pub(super) fn skills_rewrite(&mut self, id: &WorkbenchId, to: &[String], text: &str) -> String {
        let Some(rest) = text.strip_prefix('/') else {
            return text.to_owned();
        };
        let (name, rest) = rest
            .split_once(char::is_whitespace)
            .map_or((rest, ""), |(n, r)| (n, r.trim()));
        if name.is_empty() {
            return text.to_owned();
        }
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == id.as_str())
            .cloned()
        else {
            return text.to_owned();
        };
        let catalog = Catalog::load(&self.skills_library());
        let mut skill = false;
        let mut needs_path = false;
        let mut missing: Vec<String> = Vec::new();
        for node in bench
            .nodes
            .iter()
            .filter(|n| n.kind == NodeKind::Agent && to.contains(&n.id))
        {
            let Some(line) = self.skills_line(&bench, node, &catalog) else {
                continue;
            };
            let has = line.effective.iter().any(|e| e.name == name);
            skill |= has || catalog.has(name);
            needs_path |= catalog.has(name) && line.delivery != Delivery::Live;
            if !has && catalog.has(name) {
                missing.push(node.id.clone());
            }
        }
        if !skill {
            return text.to_owned();
        }
        for node in &missing {
            let change = Change {
                action: SkillsAction::Added,
                name,
                node: Some(node),
            };
            let linked = self.skills_change(id, &change, |bench| {
                service::link(bench, Some(node), name, true, &catalog)
            });
            if let Err(error) = linked {
                crate::log!("skills: vincular {name} a {node} falhou: {error}");
            }
        }
        let mut out = format!("use a skill {name}");
        if needs_path && let Some(found) = catalog.get(name) {
            let _ = write!(
                out,
                " (o SKILL.md está em {})",
                found.folder.join(SKILL_FILE).display()
            );
        }
        if !rest.is_empty() {
            out.push_str(": ");
            out.push_str(rest);
        }
        out
    }

    // ── Os comandos ────────────────────────────────────────────────────────

    pub(super) fn skills_command(&mut self, re: u64, kind: CommandKind) -> Reply {
        match self.skills_apply(re, kind) {
            Ok(reply) => reply,
            Err(error) => Reply::err(re, error.to_string()),
        }
    }

    fn skills_apply(&mut self, re: u64, kind: CommandKind) -> Result<Reply, SkillsError> {
        let library = self.skills_library();
        match kind {
            CommandKind::SkillRead(r) => {
                let (description, files) = library.read(&r.name)?;
                let detail = SkillDetail {
                    look: library.index().looks.remove(&r.name),
                    global: library.is_global(&r.name),
                    name: r.name,
                    description,
                    source: SkillSource::Egeon,
                    files,
                };
                Ok(Reply::with(re, &detail))
            }
            CommandKind::SkillSave(save) => {
                let name = SkillName::new(save.name)?;
                library.save(
                    &name,
                    save.previous.as_deref(),
                    &save.description,
                    save.global,
                    &save.files,
                )?;
                if let Some(look) = save.look {
                    library.set_look(name.as_str(), look)?;
                }
                let mut refresh = vec![name.to_string()];
                if let Some(from) = save.previous.filter(|p| p != name.as_str()) {
                    if service::rename_everywhere(
                        &mut self.org.state.workbenches,
                        &from,
                        name.as_str(),
                    ) {
                        self.persist();
                    }
                    refresh.push(from);
                }
                self.skills_sync(&refresh);
                Ok(Reply::ok(re))
            }
            CommandKind::SkillLook(l) => {
                library.set_look(&l.name, l.look)?;
                let watched = self.skills_watched();
                self.skills_publish(&watched, &Catalog::load(&library));
                Ok(Reply::ok(re))
            }
            CommandKind::SkillDelete(r) => {
                library.delete(&r.name)?;
                if service::remove_everywhere(&mut self.org.state.workbenches, &r.name) {
                    self.persist();
                }
                self.skills_sync(&[r.name]);
                Ok(Reply::ok(re))
            }
            CommandKind::SkillLink(l) => {
                let catalog = Catalog::load(&library);
                let node = l.node.as_ref().map(|n| n.as_str().to_owned());
                let change = Change {
                    action: SkillsAction::Added,
                    name: &l.name,
                    node: node.as_deref(),
                };
                self.skills_change(&l.workbench, &change, |bench| {
                    service::link(bench, node.as_deref(), &l.name, true, &catalog)
                })?;
                Ok(Reply::ok(re))
            }
            CommandKind::SkillUnlink(l) => {
                let catalog = Catalog::load(&library);
                let node = l.node.as_ref().map(|n| n.as_str().to_owned());
                let change = Change {
                    action: SkillsAction::Removed,
                    name: &l.name,
                    node: node.as_deref(),
                };
                self.skills_change(&l.workbench, &change, |bench| {
                    service::link(bench, node.as_deref(), &l.name, false, &catalog)
                })?;
                Ok(Reply::ok(re))
            }
            CommandKind::SkillToggle(t) => {
                let catalog = Catalog::load(&library);
                let node = t.node.as_ref().map(|n| n.as_str().to_owned());
                let outside = self.skills_outside(&t.workbench, node.as_deref());
                let change = Change {
                    action: if t.on {
                        SkillsAction::On
                    } else {
                        SkillsAction::Off
                    },
                    name: &t.name,
                    node: node.as_deref(),
                };
                self.skills_change(&t.workbench, &change, |bench| {
                    service::toggle(bench, node.as_deref(), &t.name, t.on, &catalog, &outside)
                })?;
                Ok(Reply::ok(re))
            }
            other => Ok(Reply::err(
                re,
                format!("comando '{}' não é de skill", other.name()),
            )),
        }
    }

    /// O que o CLI do agente carrega sozinho; na bancada, o de todos os
    /// agentes dela; vazio para nó que não é agente.
    fn skills_outside(&self, id: &WorkbenchId, node: Option<&str>) -> service::Outside {
        let mut out = service::Outside::default();
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == id.as_str())
        else {
            return out;
        };
        for n in bench
            .nodes
            .iter()
            .filter(|n| node.is_none_or(|id| n.id == id))
        {
            let found = service::outside_of(bench, n, self.skill_profile(n), &self.skills_home());
            out.repo.extend(found.repo);
            out.imported.extend(found.imported);
        }
        out
    }

    /// Aplica a mudança e, se mudou algo, avisa na conversa da bancada.
    fn skills_change(
        &mut self,
        id: &WorkbenchId,
        change: &Change<'_>,
        edit: impl FnOnce(&mut WorkbenchConfig) -> Result<bool, SkillsError>,
    ) -> Result<(), SkillsError> {
        if self.skills_edit(id, edit)?
            && let Some(bench) = self
                .org
                .state
                .workbenches
                .iter()
                .find(|b| b.id == id.as_str())
                .cloned()
        {
            self.skills_note(&bench, change);
        }
        Ok(())
    }

    fn skills_edit(
        &mut self,
        id: &WorkbenchId,
        edit: impl FnOnce(&mut WorkbenchConfig) -> Result<bool, SkillsError>,
    ) -> Result<bool, SkillsError> {
        let bench = self
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|w| w.id == id.as_str())
            .ok_or_else(|| SkillsError::UnknownWorkbench(id.to_string()))?;
        let changed = edit(bench)?;
        if changed {
            self.persist();
            self.skills_sync(&[]);
        }
        Ok(changed)
    }

    fn skills_note(&mut self, bench: &WorkbenchConfig, change: &Change<'_>) {
        let delivery = change.node.and_then(|id| {
            let node = bench.nodes.iter().find(|n| n.id == id)?;
            Some(service::delivery(node, self.skill_profile(node)))
        });
        // Ligar e desligar a de fora só pega quando a linha de comando muda.
        let on_restart = matches!(change.action, SkillsAction::On | SkillsAction::Off)
            && change.node.is_some_and(|id| {
                self.skills
                    .launched
                    .contains_key(&(bench.id.clone(), id.to_owned()))
            })
            && !Catalog::load(&self.skills_library()).has(change.name);
        let text = service::note_text(
            change.action,
            change.name,
            change.node,
            delivery,
            on_restart,
        );
        let note = ChatNote {
            id: 0,
            at: SystemTime::UNIX_EPOCH,
            text,
            action: change.action,
            skills: vec![change.name.to_owned()],
            node: change.node.map(str::to_owned),
        };
        self.chat_note(&bench.id, note);
    }
}

#[cfg(test)]
#[path = "skills_commands_tests.rs"]
mod tests;
