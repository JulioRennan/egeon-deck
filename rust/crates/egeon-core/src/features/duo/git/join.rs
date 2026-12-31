//! A junção: o que falta para a tarefa entrar na principal, e como ela entra.
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use super::super::model::{Place, Site};
use super::{
    Inspection, Undelivered, dirty, head, inspect, main_line, missing, names, run, said, strays,
};
use crate::features::worktree::git::Git;
use crate::features::worktree::model::Failure;
use crate::features::worktree::service;

/// Por que ela não entrou, e com quem fica resolver.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Refused {
    /// A bancada resolve: há commit novo depois da conferência.
    Bench(String),
    /// A principal andou depois da conferência. A bancada traz o que entrou, com
    /// os conflitos, se houver, e a entrega é conferida de novo.
    Behind {
        base: String,
        conflicts: Option<String>,
    },
    /// A pasta do projeto está de um jeito que só você muda.
    You(String),
}

/// Como a tarefa entra na principal.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Joined {
    /// Já está lá.
    Done,
    /// A principal fica num servidor: quem leva é a bancada, do jeito que o
    /// projeto faz.
    ByBench,
}

/// O que o git diz do trabalho de uma tarefa.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Settled {
    /// Tudo o que ela fez já está na principal.
    Entered,
    /// Está em commit e em dia; falta entrar.
    Clean(Inspection),
}

/// `accepted` é o commit da última entrega aceita: a branch pode já ter sido
/// apagada no servidor e aqui.
pub fn settle(
    git: &Git,
    site: &Site,
    accepted: Option<&str>,
    apart: bool,
) -> Result<Settled, Undelivered> {
    // Branch que nunca andou também está inteira na principal, e nem por isso
    // a tarefa foi feita.
    let worked = || {
        let mut places = site.places.iter();
        accepted.is_some() || places.any(|p| worked_on(git, p, &site.branch))
    };
    let clean = || {
        let mut places = site.places.iter();
        places.all(|p| !dirty(git, &p.path).unwrap_or(false))
    };
    let now = || tips(git, site).or_else(|| accepted.map(str::to_owned));
    if !site.in_place() && clean() && worked() && now().is_some_and(|c| landed(git, site, &c)) {
        return Ok(Settled::Entered);
    }
    inspect(git, site, apart).map(Settled::Clean)
}

/// O mesmo, de quem parou no meio do trabalho: arquivo novo que o git ainda não
/// conhece também falta guardar.
pub fn settle_midway(
    git: &Git,
    site: &Site,
    accepted: Option<&str>,
    apart: bool,
) -> Result<Settled, Undelivered> {
    let mut places = site.places.iter().filter(|_| !site.in_place());
    match places.find(|p| !strays(git, p).is_empty()) {
        Some(place) => Err(Undelivered::Loose(place.path.clone())),
        None => settle(git, site, accepted, apart),
    }
}

/// O commit de cada repositório da tarefa, com a pasta dela aberta ou não.
fn tips(git: &Git, site: &Site) -> Option<String> {
    let branch = format!("refs/heads/{}", site.branch);
    let commits: Option<Vec<String>> = site
        .places
        .iter()
        .map(|p| {
            service::commit_of(git, &p.path, "HEAD")
                .or_else(|_| service::commit_of(git, &p.root, &branch))
                .ok()
        })
        .collect();
    Some(commits?.join("+"))
}

/// Alguém fez commit nela. Trazer o que entrou na principal também a move, e
/// não é trabalho.
fn worked_on(git: &Git, place: &Place, branch: &str) -> bool {
    let log = ["reflog", "show", "--format=%gs", branch];
    let mine = |line: &str| line.starts_with("commit") || line.starts_with("cherry-pick");
    run(git, &log, &place.root).is_ok_and(|out| out.lines().any(mine))
}

/// Estes commits, um por repositório, já estão na principal.
pub fn landed(git: &Git, site: &Site, commits: &str) -> bool {
    let commits: Vec<&str> = commits.split('+').collect();
    !site.places.is_empty()
        && commits.len() == site.places.len()
        && site
            .places
            .iter()
            .zip(commits)
            .all(|(place, commit)| main_line::has_all_of(git, place, commit))
}

/// Leva a branch da tarefa para a principal, em todos os repositórios ou em
/// nenhum: tudo o que dá para recusar é visto antes do primeiro merge.
pub fn join(git: &Git, site: &Site, commit: &str, title: &str) -> Result<Joined, Refused> {
    let now = head(git, site);
    if landed(git, site, now.as_deref().unwrap_or(commit)) {
        return Ok(Joined::Done);
    }
    if now.map_err(Refused::You)? != commit {
        return Err(Refused::Bench(
            "a branch mudou depois da conferência; entregue de novo".to_owned(),
        ));
    }
    for place in &site.places {
        if missing(git, place).map_err(Refused::You)? > 0 {
            return Err(Refused::Behind {
                base: place.base.clone(),
                conflicts: conflicts(git, place, &site.branch),
            });
        }
    }
    if site.places.iter().any(|p| p.remote) {
        return Ok(Joined::ByBench);
    }
    for place in &site.places {
        clash(git, place, &site.branch)?;
    }
    let message = format!("Merge da tarefa: {title}");
    let mut done: Vec<&str> = Vec::new();
    for place in &site.places {
        if let Err(why) = land(git, place, &site.branch, &message) {
            let before = if done.is_empty() {
                String::new()
            } else {
                format!(" (já entrou em {})", done.join(", "))
            };
            return Err(Refused::You(format!(
                "o merge não saiu em {}: {why}{before}",
                place.root
            )));
        }
        done.push(&place.root);
    }
    Ok(Joined::Done)
}

/// A pasta em que a principal está aberta, se alguma está.
fn open_in(git: &Git, place: &Place) -> Option<String> {
    let mut open = service::index(git, &place.root).checked_out;
    open.remove(&place.base)
}

/// Mudança sua sem commit só atrapalha nos arquivos em que a tarefa também
/// mexeu: aí o git recusaria no meio.
fn clash(git: &Git, place: &Place, branch: &str) -> Result<(), Refused> {
    let Some(folder) = open_in(git, place) else {
        return Ok(());
    };
    let changed = ["diff", "--name-only", "-z", &place.base, branch];
    let theirs = names(git, &changed, &place.root);
    let yours = names(git, &["diff", "--name-only", "-z", "HEAD"], &folder);
    let both: Vec<&str> = yours
        .iter()
        .filter(|f| theirs.contains(f))
        .map(String::as_str)
        .collect();
    if both.is_empty() {
        return Ok(());
    }
    Err(Refused::You(format!(
        "há mudança sem commit em {folder}, nos mesmos arquivos da tarefa: {}. Guarde e tente de \
         novo",
        both.join(", ")
    )))
}

/// A principal já está inteira na branch da tarefa, então o merge não tem o que
/// conflitar. Sem pasta aberta nela, ele é feito sem trocar a branch de
/// ninguém.
fn land(git: &Git, place: &Place, branch: &str, message: &str) -> Result<(), String> {
    if let Some(folder) = open_in(git, place) {
        let merge = ["merge", "--no-ff", "-m", message, branch];
        return run(git, &merge, &folder).map(|_| ()).inspect_err(|_| {
            let _ = run(git, &["merge", "--abort"], &folder);
        });
    }
    let commit = |name: &str| service::commit_of(git, &place.root, name).map_err(|e| said(&e));
    let (before, mine) = (commit(&place.base)?, commit(branch)?);
    let tree = format!("{mine}^{{tree}}");
    let parents = ["-p", before.as_str(), "-p", mine.as_str()];
    let args: Vec<&str> = ["commit-tree", tree.as_str()]
        .into_iter()
        .chain(parents)
        .chain(["-m", message])
        .collect();
    let made = run(git, &args, &place.root)?;
    let reference = format!("refs/heads/{}", place.base);
    // Com o commit de antes, o git recusa se ela andou nesse meio-tempo.
    let update = ["update-ref", "-m", message, &reference, &made, &before];
    run(git, &update, &place.root).map(|_| ())
}

/// Os arquivos em conflito, sem tocar em nada. O git antigo não tem o
/// `merge-tree --write-tree`: aí quem diz é o próprio merge.
fn conflicts(git: &Git, place: &Place, branch: &str) -> Option<String> {
    let main = place.tip();
    let args = ["merge-tree", "--write-tree", "--name-only", &main, branch];
    let output = match git.run(&args, std::path::Path::new(&place.root)) {
        Err(Failure::Git { output, .. }) => output,
        _ => return None,
    };
    let listed: Vec<&str> = output
        .lines()
        .skip(1)
        .take_while(|l| !l.trim().is_empty())
        .collect();
    let refused = output.contains("usage:") || output.contains("unknown option");
    (!refused).then(|| {
        if listed.is_empty() {
            place.root.clone()
        } else {
            listed.join(", ")
        }
    })
}
