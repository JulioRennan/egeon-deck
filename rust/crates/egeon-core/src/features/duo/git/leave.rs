//! A bancada que nasceu com a tarefa sai quando ela entra na principal (D43): o
//! que ainda a segura, e a branch que fica sem uso.
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use std::fs;
use std::path::Path;

use super::super::model::{Place, Site};
use super::{LOOSE, is_of_tool, main_line, names, run, strays};
use crate::features::worktree::git::Git;
use crate::features::worktree::service;

/// Quantos arquivos o motivo diz pelo nome.
const NAMED: usize = 3;

/// Dá para apagar a bancada sem perder nada. O erro diz a você o que só existe
/// nela.
pub fn clearable(git: &Git, site: &Site) -> Result<(), String> {
    let several = site.places.len() > 1;
    let mut left = Vec::new();
    let mut unmerged = false;
    // A pasta que alguém já apagou não tem mais o que perder.
    for place in site.places.iter().filter(|p| Path::new(&p.path).is_dir()) {
        let mut files = names(git, &["diff", "--name-only", "-z", "HEAD"], &place.path);
        files.extend(strays(git, place));
        files.extend(edited(git, place));
        let folder = Path::new(&place.path).file_name().unwrap_or_default();
        left.extend(files.into_iter().map(|f| match several {
            true => format!("{}/{f}", folder.to_string_lossy()),
            false => f,
        }));
        let head = run(git, &["rev-parse", "HEAD"], &place.path);
        unmerged |= !head.is_ok_and(|c| main_line::has_all_of(git, place, &c));
    }
    if !left.is_empty() {
        return Err(only_there(&left, &site.base));
    }
    if unmerged {
        return Err(format!("há commit nela que não está na {}", site.base));
    }
    Ok(())
}

/// Os que vieram copiados da pasta do projeto e mudaram aqui depois. A cópia
/// que só ficou velha não conta: a de lá é a que vale.
fn edited(git: &Git, place: &Place) -> Vec<String> {
    let theirs = names(git, LOOSE, &place.root);
    let changed = |file: &String| {
        let here = Path::new(&place.path).join(file);
        let there = Path::new(&place.root).join(file);
        let written = |path: &Path| fs::metadata(path).and_then(|m| m.modified()).ok();
        written(&here) > written(&there) && fs::read(&here).ok() != fs::read(&there).ok()
    };
    let mut both = names(git, LOOSE, &place.path);
    both.retain(|f| !is_of_tool(f) && theirs.contains(f) && changed(f));
    both
}

fn only_there(files: &[String], base: &str) -> String {
    let named = files[..files.len().min(NAMED)].join(", ");
    match files.len() {
        1 => format!("1 arquivo dela não está na {base}: {named}"),
        n if n <= NAMED => format!("{n} arquivos dela não estão na {base}: {named}"),
        n => format!(
            "{n} arquivos dela não estão na {base}: {named} e mais {}",
            n - NAMED
        ),
    }
}

/// Apaga daqui a branch da tarefa, onde ela já está inteira na principal. Só
/// depois de a worktree sair: antes o git recusa.
pub fn drop_branch(git: &Git, site: &Site) {
    let branch = site.branch.as_str();
    let reference = format!("refs/heads/{branch}");
    for place in site.places.iter().filter(|p| !p.in_place()) {
        let tip = service::commit_of(git, &place.root, &reference);
        if branch == place.base || !tip.is_ok_and(|c| main_line::has_all_of(git, place, &c)) {
            continue;
        }
        if let Err(why) = run(git, &["branch", "-q", "-D", branch], &place.root) {
            crate::log!("duo: a branch {branch} ficou em {} — {why}", place.root);
        }
    }
}
