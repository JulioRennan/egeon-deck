//! O git da tarefa: de onde ela sai, o que foi entregue e a entrada na
//! principal.
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use std::collections::BTreeMap;
use std::hash::{DefaultHasher, Hasher};
use std::path::Path;

mod glance;
mod join;
mod leave;
mod main_line;

pub use glance::glance;
pub use join::{Joined, Refused, Settled, join, landed, settle, settle_midway};
pub use leave::{clearable, drop_branch};

use super::model::{Place, Since, Site};
use crate::features::path_text;
use crate::features::worktree::git::Git;
use crate::features::worktree::model::Failure;
use crate::features::worktree::routes::OrgSnapshot;
use crate::features::worktree::{new_bench, service};
use crate::ports::runner::CommandRunner;

/// O que o core viu na entrega, sem depender da palavra de quem fez.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Inspection {
    pub commit: String,
    pub files: u32,
    pub touches_code: bool,
    /// Mudou ou apagou código que o projeto já tinha.
    pub alters: bool,
}

/// O que falta para o que está no git valer como entrega. O texto é para o
/// agente.
#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum Undelivered {
    #[error("há mudança sem commit em {0}: faça o commit e entregue de novo")]
    Loose(String),
    #[error(
        "a {base} andou desde que esta branch saiu: rode `git merge {tip}` em {path}, resolva o \
         que conflitar, rode a verificação do projeto e entregue de novo"
    )]
    Behind {
        base: String,
        tip: String,
        path: String,
    },
    #[error("não há commit novo nesta branch: faça o commit e entregue de novo")]
    Empty,
    #[error("{0}")]
    Git(String),
}

/// Os repositórios do projeto e onde cada um ficou na bancada aberta em `root`.
pub fn places(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    root: &str,
    home: &str,
) -> Result<Vec<Place>, String> {
    let (multi, folders) = new_bench::folders(git, org, project, home)?;
    let place = |f: new_bench::Folder| {
        let (base, remote) = main_line::find(git, &f.folder, &f.branch);
        Place {
            path: if multi {
                path_text::join(root, &f.name)
            } else {
                root.to_owned()
            },
            root: f.folder,
            base,
            remote,
            since: None,
        }
    };
    Ok(folders.into_iter().map(place).collect())
}

/// Traz do servidor o que entrou na principal de cada repositório do projeto, e
/// diz de onde a branch nova sai em cada um, pela pasta dele.
pub fn starts(
    git: &Git,
    runner: &dyn CommandRunner,
    org: &OrgSnapshot,
    project: &str,
    home: &str,
) -> Result<BTreeMap<String, String>, String> {
    let (_, folders) = new_bench::folders(git, org, project, home)?;
    for f in &folders {
        main_line::fetch(git, runner, &f.folder, &f.branch);
    }
    let places = places(git, org, project, "", home)?;
    Ok(places
        .into_iter()
        .map(|p| (p.root.clone(), p.tip()))
        .collect())
}

/// A tarefa com a principal de agora: traz do servidor o que entrou nela, e vê
/// de novo qual ela é.
pub fn refresh(git: &Git, runner: &dyn CommandRunner, mut site: Site) -> Site {
    for place in site.places.iter_mut().filter(|p| !p.in_place()) {
        main_line::fetch(git, runner, &place.root, &place.base);
        (place.base, place.remote) = main_line::find(git, &place.root, &place.base);
    }
    if let Some(first) = site.places.first() {
        site.base.clone_from(&first.base);
    }
    site
}

/// As pastas de uma bancada que já existe e a branch de cada uma, vistas na
/// hora: você pode ter trocado a branch dela.
pub fn located(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    path: &str,
    home: &str,
) -> Result<Vec<(Place, String)>, String> {
    let top = |folder: &str| service::top_level(git, folder);
    let mut found = Vec::new();
    for mut place in places(git, org, project, path, home)? {
        // A pasta que falta na bancada não é dela.
        let Some(here) = service::current_branch(git, &place.path) else {
            continue;
        };
        if top(&place.path) == top(&place.root) || here == place.base {
            place.root.clone_from(&place.path);
            place.base.clone_from(&here);
            place.remote = false;
        }
        found.push((place, here));
    }
    Ok(found)
}

/// O mesmo, para um pedido que começa agora: a branch, e como cada pasta sem
/// branch própria está.
pub fn survey(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    path: &str,
    home: &str,
) -> Result<(String, Vec<Place>), String> {
    let mut branches: Vec<String> = Vec::new();
    let mut places = Vec::new();
    for (mut place, branch) in located(git, org, project, path, home)? {
        if place.in_place() {
            place.since = since(git, &place.path);
        }
        if !branches.contains(&branch) {
            branches.push(branch);
        }
        places.push(place);
    }
    Ok((branches.join(" + "), places))
}

/// Como a pasta está agora, sem mexer nela: o `stash create` só cria um commit
/// solto com o que já estava alterado.
fn since(git: &Git, folder: &str) -> Option<Since> {
    let commit = run(git, &["stash", "create"], folder)
        .ok()
        .filter(|c| c.len() >= 40 && c.chars().all(|c| c.is_ascii_hexdigit()))
        .or_else(|| run(git, &["rev-parse", "HEAD"], folder).ok())?;
    Some(Since {
        commit,
        loose: names(git, LOOSE, folder).len(),
    })
}

/// Os arquivos novos que o git ainda não conhece.
const LOOSE: &[&str] = &["ls-files", "--others", "--exclude-standard", "-z"];

/// Os arquivos que a bancada criou e o git ainda não conhece. Não contam os que
/// vieram copiados da pasta do projeto, nem o que uma ferramenta guarda em pasta
/// escondida.
fn strays(git: &Git, place: &Place) -> Vec<String> {
    let copied = names(git, LOOSE, &place.root);
    let mut new = names(git, LOOSE, &place.path);
    new.retain(|f| !is_of_tool(f) && !copied.contains(f));
    new
}

/// O estado que uma ferramenta guarda em pasta escondida: muda sozinho a cada
/// turno, e não é trabalho de ninguém.
fn is_of_tool(file: &str) -> bool {
    file.starts_with('.') && file.contains('/') && !file.starts_with(".github/")
}

fn names(git: &Git, args: &[&str], folder: &str) -> Vec<String> {
    let out = git
        .stdout_bytes(args, Path::new(folder))
        .unwrap_or_default();
    out.split(|b| *b == 0)
        .filter(|n| !n.is_empty())
        .map(|n| String::from_utf8_lossy(n).into_owned())
        .collect()
}

/// Uma branch que nenhum repositório do projeto tem.
pub fn free_branch(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    wanted: &str,
    home: &str,
) -> Result<String, String> {
    let found = new_bench::check(git, org, project, wanted, home)?;
    Ok(found.available.unwrap_or_else(|| wanted.to_owned()))
}

fn said(failure: &Failure) -> String {
    match failure {
        Failure::Git { output, .. } => output.trim().to_owned(),
        other => other.to_string(),
    }
}

fn run(git: &Git, args: &[&str], dir: &str) -> Result<String, String> {
    git.run(args, Path::new(dir))
        .map(|out| out.trim().to_owned())
        .map_err(|e| said(&e))
}

fn dirty(git: &Git, dir: &str) -> Result<bool, String> {
    // Os não versionados ficam de fora: a worktree já nasce com os que foram
    // copiados da pasta do projeto.
    run(git, &["status", "--porcelain", "--untracked-files=no"], dir).map(|out| !out.is_empty())
}

/// O commit de agora em cada repositório, junto num nome só.
fn head(git: &Git, site: &Site) -> Result<String, String> {
    let heads: Result<Vec<String>, String> = site
        .places
        .iter()
        .map(|p| run(git, &["rev-parse", "--short=10", "HEAD"], &p.path))
        .collect();
    Ok(heads?.join("+"))
}

/// Quantos commits a principal tem que esta branch ainda não trouxe.
fn missing(git: &Git, place: &Place) -> Result<u32, String> {
    let range = format!("HEAD..{}", place.tip());
    let count = run(git, &["rev-list", "--count", &range], &place.path)?;
    Ok(count.parse().unwrap_or(0))
}

const PROSE: &[&str] = &["md", "markdown", "txt", "rst", "adoc"];

fn is_code(file: &str) -> bool {
    Path::new(file)
        .extension()
        .and_then(|e| e.to_str())
        .is_none_or(|e| !PROSE.contains(&e.to_lowercase().as_str()))
}

/// Onde mora o que se escreve sobre o projeto. Um protótipo ou um diagrama em
/// HTML ali não é o app.
const PAPERS: &[&str] = &["docs", "doc", "design", "designs"];

/// Código que já existia e saiu ou mudou. Arquivo novo sozinho não muda o que o
/// app faz.
fn alters(git: &Git, range: &str, folder: &str) -> bool {
    let args = [
        "diff",
        "--name-only",
        "--no-renames",
        "--diff-filter=MDT",
        "-z",
        range,
    ];
    let paper = |file: &str| {
        let folders = file.rsplit_once('/').map_or("", |(folders, _)| folders);
        folders
            .split('/')
            .any(|f| PAPERS.contains(&f.to_lowercase().as_str()))
    };
    let changed = names(git, &args, folder);
    changed.iter().any(|f| is_code(f) && !paper(f))
}

/// Na pasta do projeto não há commit a cobrar: conta o que mudou nela desde o
/// pedido. O que não mexe em arquivo, como um anúncio publicado, também se
/// entrega (D36).
fn inspect_in_place(git: &Git, site: &Site) -> Inspection {
    let mut print = DefaultHasher::new();
    let mut files = 0;
    let mut touches_code = false;
    let mut altered = false;
    for place in &site.places {
        let from = place.since.as_ref().map_or("HEAD", |s| s.commit.as_str());
        let changed = names(git, &["diff", "--name-only", "-z", from], &place.path);
        let loose = names(git, LOOSE, &place.path);
        let before = place.since.as_ref().map_or(0, |s| s.loose);
        let new = loose.len().saturating_sub(before);
        files += changed.len() + new;
        altered |= alters(git, from, &place.path);
        touches_code |= changed.iter().any(|f| is_code(f));
        touches_code |= new > 0 && loose.iter().any(|f| is_code(f));
        let folder = Path::new(&place.path);
        print.write(
            &git.stdout_bytes(&["diff", from], folder)
                .unwrap_or_default(),
        );
        print.write(loose.join("\n").as_bytes());
    }
    Inspection {
        commit: format!("{:016x}", print.finish())[..10].to_owned(),
        files: u32::try_from(files).unwrap_or(u32::MAX),
        touches_code,
        alters: altered,
    }
}

/// `apart`: ela não vai para a principal. Não importa se a principal andou, e um
/// desenho feito fora do git também é entrega (D50).
pub fn inspect(git: &Git, site: &Site, apart: bool) -> Result<Inspection, Undelivered> {
    if let Some(gone) = site.places.iter().find(|p| !Path::new(&p.path).is_dir()) {
        return Err(Undelivered::Git(format!(
            "a pasta da bancada não existe mais: {}",
            gone.path
        )));
    }
    if site.in_place() {
        return Ok(inspect_in_place(git, site));
    }
    let mut files: Vec<String> = Vec::new();
    let mut commits = 0;
    let mut altered = false;
    for place in &site.places {
        let ask = |args: &[&str]| run(git, args, &place.path).map_err(Undelivered::Git);
        if dirty(git, &place.path).map_err(Undelivered::Git)? {
            return Err(Undelivered::Loose(place.path.clone()));
        }
        let tip = place.tip();
        commits += ask(&["rev-list", "--count", &format!("{tip}..HEAD")])?
            .parse::<u32>()
            .unwrap_or(0);
        if !apart && missing(git, place).map_err(Undelivered::Git)? > 0 {
            return Err(Undelivered::Behind {
                base: place.base.clone(),
                path: place.path.clone(),
                tip,
            });
        }
        let changed = ask(&["diff", "--name-only", &format!("{tip}...HEAD")])?;
        files.extend(changed.lines().map(str::to_owned));
        altered |= alters(git, &format!("{tip}...HEAD"), &place.path);
    }
    if commits == 0 && !apart {
        return Err(Undelivered::Empty);
    }
    Ok(Inspection {
        commit: head(git, site).map_err(Undelivered::Git)?,
        files: u32::try_from(files.len()).unwrap_or(u32::MAX),
        touches_code: files.iter().any(|f| is_code(f)),
        alters: altered,
    })
}

#[cfg(test)]
mod tests;
