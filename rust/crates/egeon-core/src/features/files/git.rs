//! O git que o editor de arquivos lê: o `status` da bancada, a hora do último
//! commit de um arquivo e o `log` dele. Tudo relativo à raiz da bancada, que
//! pode ser uma subpasta do repositório.
//!
//! Síncrono: o ator chama de `spawn_blocking`.

use std::collections::BTreeMap;
use std::path::Path;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use crate::features::chat::time::format_iso;
use crate::features::worktree::git::Git;
use crate::protocol::files::{FileHistory, GitStatus};

/// O `git status` da raiz. Fora do git: sem branch e sem nada.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct StatusSnapshot {
    pub repo: bool,
    pub branch: Option<String>,
    pub status: BTreeMap<String, GitStatus>,
    /// O commit de agora: quando muda, a hora do último commit de cada
    /// arquivo e o `log` têm de ser relidos.
    pub head: Option<String>,
}

pub fn status(git: &Git, root: &Path) -> StatusSnapshot {
    let Some(prefix) = git.stdout_bytes(&["rev-parse", "--show-prefix"], root) else {
        return StatusSnapshot::default();
    };
    let prefix = String::from_utf8_lossy(&prefix).trim().to_owned();
    let Some(raw) = git.stdout_bytes(
        &[
            "status",
            "--porcelain=v1",
            "-z",
            "-b",
            "--untracked-files=all",
        ],
        root,
    ) else {
        return StatusSnapshot {
            repo: true,
            ..StatusSnapshot::default()
        };
    };
    let (branch, status) = parse_status(&raw, &prefix);
    let head = git
        .stdout_bytes(&["rev-parse", "HEAD"], root)
        .map(|b| String::from_utf8_lossy(&b).trim().to_owned())
        .filter(|h| !h.is_empty());
    StatusSnapshot {
        repo: true,
        branch,
        status,
        head,
    }
}

/// O `status --porcelain=v1 -z -b`: a linha `## branch...upstream` e um
/// registro por arquivo, com o caminho velho logo depois do novo no
/// renomeado. Só entra o que está sob `prefix` (a raiz dentro do
/// repositório), já sem ele.
pub fn parse_status(raw: &[u8], prefix: &str) -> (Option<String>, BTreeMap<String, GitStatus>) {
    let text = String::from_utf8_lossy(raw);
    let mut records = text.split('\0').filter(|r| !r.is_empty());
    let mut branch = None;
    let mut status = BTreeMap::new();
    while let Some(record) = records.next() {
        if let Some(head) = record.strip_prefix("## ") {
            branch = branch_of(head);
            continue;
        }
        let (Some(code), Some(path)) = (record.get(..2), record.get(3..)) else {
            continue;
        };
        let mut code = code.chars();
        let (x, y) = (code.next().unwrap_or(' '), code.next().unwrap_or(' '));
        if x == 'R' || x == 'C' {
            // O caminho de origem vem no registro seguinte.
            records.next();
        }
        let Some(letter) = letter_of(x, y) else {
            continue;
        };
        let Some(rel) = path.strip_prefix(prefix) else {
            continue;
        };
        if !rel.is_empty() {
            status.insert(rel.to_owned(), letter);
        }
    }
    (branch, status)
}

fn branch_of(head: &str) -> Option<String> {
    let head = head
        .strip_prefix("No commits yet on ")
        .or_else(|| head.strip_prefix("Initial commit on "))
        .unwrap_or(head);
    if head.starts_with("HEAD (no branch)") {
        return None;
    }
    let name = head.split("...").next().unwrap_or(head);
    let name = name.split(" [").next().unwrap_or(name).trim();
    (!name.is_empty()).then(|| name.to_owned())
}

fn letter_of(x: char, y: char) -> Option<GitStatus> {
    let conflict = matches!(
        (x, y),
        ('D', 'D') | ('A', 'U') | ('U', 'D') | ('U', 'A') | ('D', 'U') | ('A', 'A') | ('U', 'U')
    );
    Some(if conflict {
        GitStatus::C
    } else if x == '?' {
        GitStatus::A
    } else if x == '!' {
        return None;
    } else if x == 'R' || y == 'R' {
        GitStatus::R
    } else if x == 'A' || x == 'C' {
        GitStatus::A
    } else if x == 'D' || y == 'D' {
        GitStatus::D
    } else {
        GitStatus::M
    })
}

/// A hora do último commit que tocou `rel`; `None` se nunca foi commitado.
pub fn last_commit_at(git: &Git, root: &Path, rel: &str) -> Option<SystemTime> {
    let raw = git.stdout_bytes(&["log", "-1", "--format=%at", "--", rel], root)?;
    let secs: u64 = String::from_utf8_lossy(&raw).trim().parse().ok()?;
    Some(UNIX_EPOCH + Duration::from_secs(secs))
}

/// Os 20 últimos commits que tocaram `rel`, seguindo renomeação.
pub fn log(git: &Git, root: &Path, rel: &str) -> Vec<(SystemTime, FileHistory)> {
    let email = git
        .stdout_bytes(&["config", "user.email"], root)
        .map(|b| String::from_utf8_lossy(&b).trim().to_lowercase())
        .unwrap_or_default();
    let Some(raw) = git.stdout_bytes(
        &[
            "log",
            "--follow",
            "-n",
            "20",
            "--format=%h%x1f%an%x1f%ae%x1f%at%x1f%s%x1e",
            "--",
            rel,
        ],
        root,
    ) else {
        return Vec::new();
    };
    parse_log(&String::from_utf8_lossy(&raw), &email)
}

pub fn parse_log(text: &str, email: &str) -> Vec<(SystemTime, FileHistory)> {
    text.split('\u{1e}')
        .filter_map(|record| {
            let fields: Vec<&str> = record.trim_matches('\n').split('\u{1f}').collect();
            let [sha, author, mail, at, subject] = fields.as_slice() else {
                return None;
            };
            let at = UNIX_EPOCH + Duration::from_secs(at.trim().parse().ok()?);
            Some((
                at,
                FileHistory::Commit {
                    sha: (*sha).to_owned(),
                    author: (*author).to_owned(),
                    mine: !email.is_empty() && mail.trim().to_lowercase() == email,
                    at: format_iso(at),
                    subject: (*subject).to_owned(),
                },
            ))
        })
        .collect()
}
