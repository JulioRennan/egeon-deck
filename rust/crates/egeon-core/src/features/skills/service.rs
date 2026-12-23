//! O que vale em cada agente, os vínculos e as pastas `mounts/`.
//!
//! O que vale = linked(nó) + (linked(bancada) − off(nó)) + (globais −
//! off(bancada) − off(nó)). As importadas e as do repositório o CLI já carrega
//! sozinho: entram na conta (menos as desligadas no nó) para o painel mostrar
//! e avisar de nome repetido.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use super::model::{OWN_PUBLISHED, SKILL_FILE, SkillLinks, SkillLook, SkillsError};
use super::store::{FoundSkill, Library, scan};
use crate::commons::ids::NodeId;
use crate::features::agent::model::{AgentProfile, expand_tilde};
use crate::features::chat::notes::SkillsAction;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::skills::{
    Delivery, EffectiveSkill, NodeSkills, SkillNodeKind, SkillOrigin, SkillSource, SkillView,
    SkillsState,
};

/// A biblioteca lida uma vez para uma conta inteira.
#[derive(Debug, Clone, Default)]
pub struct Catalog {
    pub skills: Vec<FoundSkill>,
    pub global: Vec<String>,
    pub looks: BTreeMap<String, SkillLook>,
}

impl Catalog {
    pub fn load(library: &Library) -> Self {
        let skills = library.list();
        let index = library.index();
        let global = index
            .global
            .into_iter()
            .filter(|g| skills.iter().any(|s| &s.name == g))
            .collect();
        Self {
            skills,
            global,
            looks: index.looks,
        }
    }

    pub fn has(&self, name: &str) -> bool {
        self.skills.iter().any(|s| s.name == name)
    }

    pub fn get(&self, name: &str) -> Option<&FoundSkill> {
        self.skills.iter().find(|s| s.name == name)
    }

    pub fn is_global(&self, name: &str) -> bool {
        self.global.iter().any(|g| g == name)
    }
}

/// Como a skill chega ao CLI deste nó. Comando próprio (outro binário) não
/// recebe as flags do perfil, então não recebe nada.
pub fn delivery(node: &NodeConfig, profile: Option<&AgentProfile>) -> Delivery {
    let Some(profile) = profile.filter(|_| node.kind == NodeKind::Agent) else {
        return Delivery::None;
    };
    let base = node
        .cmd
        .clone()
        .unwrap_or_else(|| profile.command.join(" "));
    if !profile.speaks_acp() && !profile.runs_own_binary(&base) {
        return Delivery::None;
    }
    if !profile.speaks_acp() && profile.skills_dir_arguments("").is_some() {
        Delivery::Live
    } else {
        Delivery::Index
    }
}

/// As skills do Egeon que valem no nó, cada uma com de onde veio, sem repetir:
/// a do nó ganha da bancada, que ganha da global. O `off` do nó tira também a
/// vinculada à bancada, só naquele agente.
pub fn egeon_effective(
    catalog: &Catalog,
    bench: &SkillLinks,
    node: &SkillLinks,
) -> Vec<EffectiveSkill> {
    let mut out: Vec<EffectiveSkill> = Vec::new();
    let mut add = |name: &str, from: SkillOrigin| {
        if catalog.has(name) && !out.iter().any(|e| e.name == name) {
            out.push(EffectiveSkill {
                name: name.to_owned(),
                from,
            });
        }
    };
    for name in &node.linked {
        add(name, SkillOrigin::Node);
    }
    for name in bench.linked.iter().filter(|n| !node.off.contains(n)) {
        add(name, SkillOrigin::Workbench);
    }
    for name in &catalog.global {
        if !bench.off.contains(name) && !node.off.contains(name) {
            add(name, SkillOrigin::Global);
        }
    }
    out
}

/// O que o CLI do nó carrega sozinho.
#[derive(Debug, Clone, Default)]
pub struct Outside {
    pub repo: Vec<FoundSkill>,
    pub imported: Vec<FoundSkill>,
}

impl Outside {
    pub fn has(&self, name: &str) -> bool {
        self.repo
            .iter()
            .chain(&self.imported)
            .any(|s| s.name == name)
    }
}

/// As skills que a linha de comando do nó proíbe: as desligadas nele e as
/// globais desligadas na bancada, menos as que valem nele. Das de fora é o
/// único bloqueio; as do Egeon já saem da pasta e do índice, e entram aqui por
/// garantia, caso o CLI ache outra com o mesmo nome.
pub fn denied(catalog: &Catalog, bench: &SkillLinks, node: &SkillLinks) -> Vec<String> {
    let ours: BTreeSet<String> = egeon_effective(catalog, bench, node)
        .into_iter()
        .map(|e| e.name)
        .collect();
    let all: BTreeSet<&String> = node.off.iter().chain(&bench.off).collect();
    all.into_iter()
        .filter(|n| !ours.contains(*n))
        .cloned()
        .collect()
}

/// O que mudou no bloqueio desde a subida e só vale ao reiniciar: as de fora
/// que entraram ou saíram do `denied`. As do Egeon mudam pela pasta.
pub fn restart(catalog: &Catalog, launched: &BTreeSet<String>, now: &[String]) -> Vec<String> {
    let now: BTreeSet<&String> = now.iter().collect();
    let then: BTreeSet<&String> = launched.iter().collect();
    now.symmetric_difference(&then)
        .filter(|n| !catalog.has(n))
        .map(|n| (*n).clone())
        .collect()
}

/// As skills de `<config>/skills`, menos as que o próprio app publica lá.
pub fn imported(config: &Path) -> Vec<FoundSkill> {
    scan(&config.join("skills"))
        .into_iter()
        .filter(|s| !OWN_PUBLISHED.contains(&s.name.as_str()))
        .collect()
}

/// As skills do repositório: o `.claude/skills` da raiz da bancada.
pub fn repo(root: &Path) -> Vec<FoundSkill> {
    scan(&root.join(".claude").join("skills"))
}

/// A pasta de config do CLI do nó, para as importadas. Só agente tem.
pub fn node_config_dir(
    node: &NodeConfig,
    profile: Option<&AgentProfile>,
    home: &Path,
) -> Option<PathBuf> {
    let profile = profile.filter(|_| node.kind == NodeKind::Agent)?;
    profile.config_directory(node.config.as_deref(), home)
}

/// Uma linha do painel para um agente.
pub fn node_skills(
    node: &NodeConfig,
    delivery: Delivery,
    catalog: &Catalog,
    bench: &SkillLinks,
    outside: &Outside,
) -> Option<NodeSkills> {
    let id = NodeId::new(node.id.clone()).ok()?;
    let mut effective = egeon_effective(catalog, bench, &node.skills);
    let ours: Vec<String> = effective.iter().map(|e| e.name.clone()).collect();
    let mut conflicts: Vec<String> = Vec::new();
    for (list, from) in [
        (&outside.repo, SkillOrigin::Repo),
        (&outside.imported, SkillOrigin::Imported),
    ] {
        for skill in list
            .iter()
            .filter(|s| !node.skills.off.contains(&s.name) && !bench.off.contains(&s.name))
        {
            if ours.contains(&skill.name) && !conflicts.contains(&skill.name) {
                conflicts.push(skill.name.clone());
            }
            effective.push(EffectiveSkill {
                name: skill.name.clone(),
                from,
            });
        }
    }
    Some(NodeSkills {
        node: id,
        kind: SkillNodeKind::Agent,
        linked: node.skills.linked.clone(),
        off: node.skills.off.clone(),
        delivery,
        effective,
        conflicts,
        pending: Vec::new(),
        used: Vec::new(),
        restart: Vec::new(),
    })
}

/// A linha de um shell: está na lista para o painel dizer que não recebe.
fn shell_line(node: &NodeConfig) -> Option<NodeSkills> {
    Some(NodeSkills {
        node: NodeId::new(node.id.clone()).ok()?,
        kind: SkillNodeKind::Shell,
        linked: Vec::new(),
        off: Vec::new(),
        delivery: Delivery::None,
        effective: Vec::new(),
        conflicts: Vec::new(),
        pending: Vec::new(),
        used: Vec::new(),
        restart: Vec::new(),
    })
}

/// O que o CLI do nó carrega sozinho: as importadas da config dele e as do
/// repositório da bancada.
pub fn outside_of(
    bench: &WorkbenchConfig,
    node: &NodeConfig,
    profile: Option<&AgentProfile>,
    home: &Path,
) -> Outside {
    let config = node_config_dir(node, profile, home);
    Outside {
        repo: repo(&expand_tilde(&bench.path, home)),
        imported: config.as_deref().map(imported).unwrap_or_default(),
    }
}

/// Onde mais a skill está vinculada, fora da bancada `except`: `bancada` ou
/// `bancada/nó`, pelo nome.
pub fn elsewhere(benches: &[WorkbenchConfig], except: &str, name: &str) -> Vec<String> {
    let mut out = Vec::new();
    for bench in benches.iter().filter(|b| b.id != except) {
        if bench.skills.linked.iter().any(|l| l == name) {
            out.push(bench.name.clone());
        }
        for node in &bench.nodes {
            if node.skills.linked.iter().any(|l| l == name) {
                out.push(format!("{}/{}", bench.name, node.id));
            }
        }
    }
    out
}

fn view(skill: &FoundSkill, source: SkillSource, global: bool, config: Option<&Path>) -> SkillView {
    SkillView {
        name: skill.name.clone(),
        description: skill.description.clone(),
        source,
        global,
        config: config.map(|c| c.to_string_lossy().into_owned()),
        files: skill.files.clone(),
        elsewhere: Vec::new(),
        look: None,
    }
}

/// O que se precisa saber de um nó para montar o estado: o perfil dele. Shell
/// entra sem perfil.
pub struct AgentInfo<'a> {
    pub node: &'a NodeConfig,
    pub profile: Option<&'a AgentProfile>,
}

/// O estado do tópico `skills/<bancada>`. Lê as pastas de skill da config de
/// cada agente e a do repositório; a biblioteca vem lida. `benches` são todas
/// as bancadas, para o `elsewhere`.
pub fn state(
    bench: &WorkbenchConfig,
    benches: &[WorkbenchConfig],
    agents: &[AgentInfo<'_>],
    catalog: &Catalog,
    home: &Path,
) -> SkillsState {
    let mut library: Vec<SkillView> = catalog
        .skills
        .iter()
        .map(|s| {
            let mut line = view(s, SkillSource::Egeon, catalog.is_global(&s.name), None);
            line.elsewhere = elsewhere(benches, &bench.id, &s.name);
            line.look = catalog.looks.get(&s.name).cloned();
            line
        })
        .collect();
    let root = expand_tilde(&bench.path, home);
    let repo_skills = repo(&root);
    let mut seen_configs: BTreeSet<PathBuf> = BTreeSet::new();
    let mut nodes = Vec::new();
    for agent in agents {
        if agent.node.kind == NodeKind::Shell {
            nodes.extend(shell_line(agent.node));
            continue;
        }
        let config = node_config_dir(agent.node, agent.profile, home);
        let imported = config.as_deref().map(imported).unwrap_or_default();
        if let Some(config) = &config
            && seen_configs.insert(config.clone())
        {
            library.extend(
                imported
                    .iter()
                    .map(|s| view(s, SkillSource::Imported, true, Some(config))),
            );
        }
        let outside = Outside {
            repo: repo_skills.clone(),
            imported,
        };
        let delivery = delivery(agent.node, agent.profile);
        if let Some(line) = node_skills(agent.node, delivery, catalog, &bench.skills, &outside) {
            nodes.push(line);
        }
    }
    library.extend(
        repo_skills
            .iter()
            .map(|s| view(s, SkillSource::Repo, false, None)),
    );
    SkillsState {
        library,
        workbench: bench.skills.clone(),
        nodes,
    }
}

/// O índice que vai no system prompt de quem não tem pasta de skills: nome,
/// quando usar e onde está o `SKILL.md`. `None` sem skill nenhuma.
pub fn prompt_index(catalog: &Catalog, names: &[EffectiveSkill]) -> Option<String> {
    let lines: Vec<String> = names
        .iter()
        .filter_map(|e| catalog.get(&e.name))
        .map(|s| {
            let path = s.folder.join(SKILL_FILE);
            let description = s.description.replace('\n', " ");
            format!("- {}: {} ({})", s.name, description, path.display())
        })
        .collect();
    if lines.is_empty() {
        return None;
    }
    Some(format!(
        "Skills do Egeon para este terminal. Quando o pedido casar com a descrição de uma delas, \
         leia o SKILL.md dela antes de agir e siga o que ele diz (os arquivos que ele cita estão \
         na mesma pasta):\n{}",
        lines.join("\n")
    ))
}

// ── Vínculos ────────────────────────────────────────────────────────────────

/// Os vínculos de onde se mexe: a bancada ou um agente dela.
pub fn links_mut<'a>(
    bench: &'a mut WorkbenchConfig,
    node: Option<&str>,
) -> Result<&'a mut SkillLinks, SkillsError> {
    let Some(node) = node else {
        return Ok(&mut bench.skills);
    };
    let found = bench
        .nodes
        .iter_mut()
        .find(|n| n.id == node)
        .ok_or_else(|| SkillsError::UnknownNode(node.to_owned()))?;
    match found.kind {
        NodeKind::Agent => Ok(&mut found.skills),
        NodeKind::Shell => Err(SkillsError::Shell),
        _ => Err(SkillsError::NotAgent(node.to_owned())),
    }
}

/// Vincular (`present`) ou desvincular. Devolve se mudou.
pub fn link(
    bench: &mut WorkbenchConfig,
    node: Option<&str>,
    name: &str,
    present: bool,
    catalog: &Catalog,
) -> Result<bool, SkillsError> {
    if present && !catalog.has(name) {
        return Err(SkillsError::Unknown(name.to_owned()));
    }
    let links = links_mut(bench, node)?;
    Ok(SkillLinks::set(&mut links.linked, name, present))
}

/// Ligar ou desligar. Na bancada, a global e as que o CLI carrega sozinho
/// (`outside`: na bancada, as de todos os agentes dela); no nó, também a
/// vinculada à bancada. Devolve se mudou.
pub fn toggle(
    bench: &mut WorkbenchConfig,
    node: Option<&str>,
    name: &str,
    on: bool,
    catalog: &Catalog,
    outside: &Outside,
) -> Result<bool, SkillsError> {
    let bench_linked = bench.skills.linked.iter().any(|l| l == name);
    let allowed = catalog.is_global(name)
        || outside.has(name)
        || (node.is_some() && bench_linked && catalog.has(name));
    if !on && !allowed {
        if !catalog.has(name) && !outside.has(name) {
            return Err(SkillsError::Unknown(name.to_owned()));
        }
        return Err(SkillsError::NotGlobal(name.to_owned()));
    }
    let links = links_mut(bench, node)?;
    Ok(SkillLinks::set(&mut links.off, name, !on))
}

/// Renomear leva os vínculos junto, em todas as bancadas. Devolve se mudou.
pub fn rename_everywhere(benches: &mut [WorkbenchConfig], from: &str, to: &str) -> bool {
    let mut changed = false;
    for bench in benches {
        changed |= bench.skills.rename(from, to);
        for node in &mut bench.nodes {
            changed |= node.skills.rename(from, to);
        }
    }
    changed
}

/// Apagar tira a skill de todos os vínculos. Devolve se mudou.
pub fn remove_everywhere(benches: &mut [WorkbenchConfig], name: &str) -> bool {
    let mut changed = false;
    for bench in benches {
        changed |= bench.skills.remove(name);
        for node in &mut bench.nodes {
            changed |= node.skills.remove(name);
        }
    }
    changed
}

// ── As pastas `mounts/` ─────────────────────────────────────────────────────

/// Uma pasta de agente com o que deve ter: `(nome, pasta da skill)`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Mount {
    pub workbench: String,
    pub node: String,
    pub skills: Vec<(String, PathBuf)>,
}

/// Deixa `mounts/` com uma pasta por agente de entrega `live`, cada uma com um
/// link por skill que vale ali, e sem as pastas de bancada e nó que saíram.
/// `refresh` são as skills editadas agora: onde o link virou cópia (Windows
/// sem permissão de link) a cópia é refeita. Devolve as linhas de log.
pub fn sync_mounts(
    library: &Library,
    mounts: &[Mount],
    refresh: &[String],
    make_link: &dyn Fn(&Path, &Path) -> io::Result<()>,
) -> Vec<String> {
    let root = library.mounts_dir();
    let mut log = Vec::new();
    let benches: BTreeSet<&str> = mounts.iter().map(|m| m.workbench.as_str()).collect();
    for bench_dir in children(&root) {
        let name = file_name(&bench_dir);
        if !benches.contains(name.as_str()) {
            let _ = fs::remove_dir_all(&bench_dir);
            continue;
        }
        for node_dir in children(&bench_dir) {
            let node = file_name(&node_dir);
            if !mounts.iter().any(|m| m.workbench == name && m.node == node) {
                let _ = fs::remove_dir_all(&node_dir);
            }
        }
    }
    for mount in mounts {
        let folder = library
            .mount_of(&mount.workbench, &mount.node)
            .join(".claude")
            .join("skills");
        for problem in sync_folder(&folder, &mount.skills, refresh, make_link) {
            log.push(format!(
                "skills {}/{}: {problem}",
                mount.workbench, mount.node
            ));
        }
    }
    log
}

fn children(dir: &Path) -> Vec<PathBuf> {
    fs::read_dir(dir)
        .map(|e| {
            e.flatten()
                .filter(|e| e.file_type().is_ok_and(|k| k.is_dir()))
                .map(|e| e.path())
                .collect()
        })
        .unwrap_or_default()
}

fn file_name(path: &Path) -> String {
    path.file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default()
}

/// A pasta `.claude/skills` de um agente. Tudo nela é do app: o que não está
/// na lista sai, link ou cópia.
fn sync_folder(
    folder: &Path,
    wanted: &[(String, PathBuf)],
    refresh: &[String],
    make_link: &dyn Fn(&Path, &Path) -> io::Result<()>,
) -> Vec<String> {
    if let Err(error) = fs::create_dir_all(folder) {
        return vec![format!("não consegui criar {} — {error}", folder.display())];
    }
    let mut problems = Vec::new();
    if let Ok(entries) = fs::read_dir(folder) {
        for entry in entries.flatten() {
            let name = entry.file_name().to_string_lossy().into_owned();
            let path = entry.path();
            let target = fs::read_link(&path).ok();
            let keep = wanted.iter().any(|(n, t)| {
                *n == name
                    && match &target {
                        Some(current) => current == t,
                        None => !refresh.contains(n),
                    }
            });
            if !keep {
                remove_entry(&path);
            }
        }
    }
    for (name, target) in wanted {
        let path = folder.join(name);
        if fs::symlink_metadata(&path).is_ok() {
            continue;
        }
        if make_link(target, &path).is_ok() && fs::symlink_metadata(&path).is_ok() {
            continue;
        }
        // Sem link (Windows sem modo de desenvolvedor): cópia, refeita a cada
        // edição da skill.
        if let Err(error) = copy_dir(target, &path) {
            problems.push(format!("{name}: nem link nem cópia — {error}"));
        }
    }
    problems
}

fn remove_entry(path: &Path) {
    let is_dir = fs::symlink_metadata(path).is_ok_and(|m| m.file_type().is_dir());
    let _ = if is_dir {
        fs::remove_dir_all(path)
    } else {
        fs::remove_file(path).or_else(|_| fs::remove_dir(path))
    };
}

fn copy_dir(from: &Path, to: &Path) -> io::Result<()> {
    fs::create_dir_all(to)?;
    for entry in fs::read_dir(from)?.flatten() {
        let target = to.join(entry.file_name());
        if entry.path().is_dir() {
            copy_dir(&entry.path(), &target)?;
        } else {
            fs::copy(entry.path(), &target)?;
        }
    }
    Ok(())
}

// ── O aviso na conversa ─────────────────────────────────────────────────────

/// A linha discreta da conversa para uma mudança que você fez: de quem
/// (`node`; sem ele, a bancada) e quando o agente a vê (`delivery`, ou só ao
/// reiniciar, com `on_restart`).
pub fn note_text(
    action: SkillsAction,
    name: &str,
    node: Option<&str>,
    delivery: Option<Delivery>,
    on_restart: bool,
) -> String {
    let when = match (node, delivery) {
        (Some(_), _) if on_restart => " · vale quando ele reiniciar",
        (None, _) => " · vale na próxima mensagem de cada agente",
        (Some(_), Some(Delivery::Live)) => " · vale na próxima mensagem dele",
        (Some(_), Some(Delivery::Index)) => " · vale quando ele reiniciar",
        (Some(_), _) => " · ele roda com comando próprio e não recebe skill",
    };
    match (action, node) {
        (SkillsAction::Added, Some(node)) => format!("você adicionou {name} a {node}{when}"),
        (SkillsAction::Added, None) => format!("você adicionou {name} à bancada{when}"),
        (SkillsAction::Removed, Some(node)) => format!("você tirou {name} de {node}"),
        (SkillsAction::Removed, None) => format!("você tirou {name} da bancada"),
        (SkillsAction::On, Some(node)) => format!("você ligou {name} em {node}{when}"),
        (SkillsAction::On, None) => format!("você ligou {name} na bancada{when}"),
        (SkillsAction::Off, Some(node)) if on_restart => {
            format!("você desligou {name} em {node}{when}")
        }
        (SkillsAction::Off, Some(node)) => format!("você desligou {name} em {node}"),
        (SkillsAction::Off, None) => format!("você desligou {name} na bancada"),
    }
}
