//! O git que o editor de arquivos lê: o `status` da bancada, a hora do último
//! commit de um arquivo e o `log` dele. Tudo relativo à raiz da bancada, que
//! pode ser uma subpasta do repositório.
//!
//! Síncrono: o ator chama de `spawn_blocking`.

use std::collections::{BTreeMap, HashMap};
use std::path::Path;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use crate::features::chat::time::format_iso;
use crate::features::worktree::git::Git;
use crate::protocol::files::{CommitEntry, FileHistory, GitStatus};

/// O `git status` da raiz. Fora do git: sem branch e sem nada.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct StatusSnapshot {
    pub repo: bool,
    pub branch: Option<String>,
    pub status: BTreeMap<String, GitStatus>,
    /// O commit de agora: quando muda, a hora do último commit de cada
    /// arquivo e o `log` têm de ser relidos.
    pub head: Option<String>,
    /// A raiz dentro do repositório (`app/`), que não muda entre uma rodada e
    /// a outra: só a primeira pergunta ao git.
    pub prefix: Option<String>,
}

/// Um processo só por rodada: o porcelain v2 traz o HEAD e a branch junto. Sem
/// a trava opcional do índice, o status não disputa o `index.lock` com o git
/// que os agentes rodam na mesma pasta. A pasta nova vem numa chave só
/// (`target/`): descer nela custava 4× o status inteiro num `target/` de Rust.
pub fn status(git: &Git, root: &Path, prefix: Option<String>) -> StatusSnapshot {
    let prefix = match prefix {
        Some(prefix) => prefix,
        None => {
            let Some(raw) = git.stdout_bytes(&["rev-parse", "--show-prefix"], root) else {
                return StatusSnapshot::default();
            };
            String::from_utf8_lossy(&raw).trim().to_owned()
        }
    };
    let run = |untracked: &str| {
        git.stdout_bytes(
            &[
                "--no-optional-locks",
                "status",
                "--porcelain=v2",
                "-z",
                "--branch",
                untracked,
            ],
            root,
        )
    };
    let Some(mut raw) = run("--untracked-files=normal") else {
        return StatusSnapshot::default();
    };
    // A bancada é ela mesma uma pasta nova dentro do repositório: a chave só
    // dela não diria nada, então os arquivos vêm um a um.
    if !prefix.is_empty() && untracked_root(&raw, &prefix) {
        let Some(all) = run("--untracked-files=all") else {
            return StatusSnapshot::default();
        };
        raw = all;
    }
    let (branch, head, status) = parse_status(&raw, &prefix);
    StatusSnapshot {
        repo: true,
        branch,
        status,
        head,
        prefix: Some(prefix),
    }
}

/// O `status --porcelain=v2 -z --branch`: os cabeçalhos `# branch.*` e um
/// registro por arquivo, com o caminho velho logo depois do novo no
/// renomeado. Só entra o que está sob `prefix` (a raiz dentro do
/// repositório), já sem ele. Devolve a branch, o HEAD e as letras.
pub fn parse_status(
    raw: &[u8],
    prefix: &str,
) -> (Option<String>, Option<String>, BTreeMap<String, GitStatus>) {
    let text = String::from_utf8_lossy(raw);
    let mut records = text.split('\0').filter(|r| !r.is_empty());
    let (mut branch, mut head) = (None, None);
    let mut status = BTreeMap::new();
    while let Some(record) = records.next() {
        if let Some(oid) = record.strip_prefix("# branch.oid ") {
            head = (oid != "(initial)").then(|| oid.to_owned());
            continue;
        }
        if let Some(name) = record.strip_prefix("# branch.head ") {
            branch = (name != "(detached)").then(|| name.to_owned());
            continue;
        }
        // Os campos antes do caminho: o caminho pode ter espaço.
        let (code, path) = match record.as_bytes().first() {
            Some(b'1') => (record.get(2..4), record.splitn(9, ' ').nth(8)),
            Some(b'2') => {
                // O caminho de origem vem no registro seguinte.
                records.next();
                (record.get(2..4), record.splitn(10, ' ').nth(9))
            }
            Some(b'u') => (record.get(2..4), record.splitn(11, ' ').nth(10)),
            Some(b'?') => (Some("??"), record.get(2..)),
            _ => continue,
        };
        let (Some(code), Some(path)) = (code, path) else {
            continue;
        };
        let mut code = code.chars();
        let (x, y) = (code.next().unwrap_or('.'), code.next().unwrap_or('.'));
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
    (branch, head, status)
}

fn untracked_root(raw: &[u8], prefix: &str) -> bool {
    raw.split(|b| *b == 0)
        .any(|r| r.strip_prefix(b"? ") == Some(prefix.as_bytes()))
}

/// A letra de `rel`: a dele, ou a da pasta nova mais próxima que o contém
/// (`target/` vale para `target/debug/x`).
pub fn status_of(status: &BTreeMap<String, GitStatus>, rel: &str) -> Option<GitStatus> {
    if let Some(letter) = status.get(rel) {
        return Some(*letter);
    }
    rel.rmatch_indices('/')
        .find_map(|(i, _)| status.get(&rel[..=i]).copied())
}

/// As letras dos arquivos que o git já datou (`commits`): só eles entram como
/// mudança pendente, porque antes disso a edição podia já estar no último
/// commit. O criado dentro de pasta nova pega a letra da pasta.
pub fn dated(
    status: &BTreeMap<String, GitStatus>,
    commits: &HashMap<String, Option<SystemTime>>,
) -> BTreeMap<String, GitStatus> {
    commits
        .keys()
        .filter_map(|rel| Some((rel.clone(), status_of(status, rel)?)))
        .collect()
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
    let email = user_email(git, root);
    let Some(raw) = git.stdout_bytes(
        &["log", "--follow", "-n", "20", LOG_FORMAT, "--", rel],
        root,
    ) else {
        return Vec::new();
    };
    parse_log(&String::from_utf8_lossy(&raw), &email)
}

/// Os commits de um `git log` com estes argumentos, o mais novo primeiro.
pub fn commits(git: &Git, root: &Path, args: &[&str]) -> Vec<CommitEntry> {
    let email = user_email(git, root);
    let mut all = vec!["log", LOG_FORMAT];
    all.extend_from_slice(args);
    // Na subpasta do repositório, só os commits que mexeram nela.
    all.extend(["--", "."]);
    let Some(raw) = git.stdout_bytes(&all, root) else {
        return Vec::new();
    };
    parse_log(&String::from_utf8_lossy(&raw), &email)
        .into_iter()
        .filter_map(|(_, entry)| match entry {
            FileHistory::Commit {
                sha,
                author,
                mine,
                at,
                subject,
            } => Some(CommitEntry {
                sha,
                author,
                mine,
                at,
                subject,
            }),
            _ => None,
        })
        .collect()
}

const LOG_FORMAT: &str = "--format=%h%x1f%an%x1f%ae%x1f%at%x1f%s%x1e";

fn user_email(git: &Git, root: &Path) -> String {
    git.stdout_bytes(&["config", "user.email"], root)
        .map(|b| String::from_utf8_lossy(&b).trim().to_lowercase())
        .unwrap_or_default()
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
