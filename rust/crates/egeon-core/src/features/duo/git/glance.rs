//! A pasta de uma bancada em poucas linhas, para o Duo saber o que há nela sem
//! ler código (D38).

use super::super::model::Place;
use super::{main_line, names, run};
use crate::features::path_text;
use crate::features::worktree::git::Git;
use crate::features::worktree::service;

/// Os arquivos citados pelo nome; dos outros, só a conta.
const FILES: usize = 12;
const COMMITS: &str = "-8";

pub fn glance(git: &Git, places: &[Place]) -> String {
    let parts: Vec<String> = places.iter().filter_map(|p| one(git, p)).collect();
    if parts.is_empty() {
        return "A pasta dela não tem git.".to_owned();
    }
    parts.join("\n")
}

fn one(git: &Git, place: &Place) -> Option<String> {
    let branch = service::current_branch(git, &place.path)?;
    let main = main_line::published(git, &place.path, &branch);
    let count = |range: String| -> u32 {
        let out = run(git, &["rev-list", "--count", &range], &place.path);
        out.ok().and_then(|n| n.parse().ok()).unwrap_or(0)
    };
    let mut out = format!(
        "Repositório {}, branch {branch}. ",
        path_text::last_component(&place.root)
    );
    out.push_str(&if branch == main {
        "É a principal, e não há servidor".to_owned()
    } else {
        let behind = match count(format!("HEAD..{main}")) {
            0 => String::new(),
            n => format!("; faltam trazer {n} que entraram nela"),
        };
        match count(format!("{main}..HEAD")) {
            0 => format!("Todo commit dela já está na {main}{behind}"),
            1 => format!("1 commit ainda não está na {main}{behind}"),
            n => format!("{n} commits ainda não estão na {main}{behind}"),
        }
    });
    let status = ["status", "--porcelain", "-z", "--no-renames"];
    let loose: Vec<String> = names(git, &status, &place.path)
        .into_iter()
        .map(|entry| entry.chars().skip(3).collect())
        .collect();
    out.push_str(&if loose.is_empty() {
        ". Nada fora de commit.".to_owned()
    } else {
        let more = if loose.len() > FILES { "…" } else { "" };
        let shown: Vec<&str> = loose.iter().take(FILES).map(String::as_str).collect();
        format!(
            ". Fora de commit, {} arquivo(s): {}{more}",
            loose.len(),
            shown.join(", ")
        )
    });
    let log = [
        "log",
        COMMITS,
        "--format=%h %cd %s",
        "--date=format:%d/%m %H:%M",
    ];
    if let Ok(log) = run(git, &log, &place.path) {
        out.push_str("\nÚltimos commits:");
        for line in log.lines() {
            out.push_str(&format!("\n- {line}"));
        }
    }
    Some(out)
}
