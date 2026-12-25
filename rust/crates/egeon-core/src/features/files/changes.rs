//! O que mudou entre dois pontos da bancada (decisão 124): o que não foi
//! commitado, a branch inteira, um commit ou um intervalo de turnos, sempre
//! relativo à raiz da bancada.
//!
//! Síncrono: o ator chama de `spawn_blocking`.

use std::collections::BTreeMap;
use std::path::Path;

use super::git;
use super::model::FilesError;
use super::turns;
use crate::features::worktree::git::Git;
use crate::protocol::files::{
    ChangedPath, ChangesRange, DiffHunk, FilesChangesReply, FilesCommitsReply, GitStatus,
};

/// A árvore vazia do git (SHA-1): o "antes" do primeiro commit.
const EMPTY_TREE: &str = "4b825dc642cb6eb9a060e54bf8d69288fbee4904";
/// As linhas de diff que um arquivo leva; daí em diante vai cortado.
const FILE_LINES: usize = 3_000;
/// As linhas de todos os arquivos juntos.
const TOTAL_LINES: usize = 40_000;
/// Uma linha de arquivo minificado não vai inteira.
const LINE_CHARS: usize = 1_000;
/// O arquivo novo que se lê para o diff do não commitado.
const NEW_FILE_BYTES: u64 = 512 * 1024;
const RECENT: &str = "50";
const AHEAD: &str = "200";

/// As mudanças de `range`. `store` é a pasta das fotos dos turnos da bancada.
pub fn changes(
    git: &Git,
    root: &Path,
    store: &Path,
    range: &ChangesRange,
) -> Result<FilesChangesReply, FilesError> {
    if text(git, root, &["rev-parse", "--git-dir"]).is_none() {
        return Err(FilesError::NoRepo);
    }
    let head = || text(git, root, &["rev-parse", "--verify", "-q", "HEAD"]);
    let (files, git) = match range {
        ChangesRange::Pending => {
            let from = head().unwrap_or_else(|| EMPTY_TREE.to_owned());
            let mut files = between(git, root, &from, None)?;
            files.extend(untracked(git, root));
            files.sort_by(|a, b| a.path.cmp(&b.path));
            return Ok(finish(files));
        }
        ChangesRange::Branch => {
            let (Some(base), Some(head)) = (base_of(git, root), head()) else {
                return Err(FilesError::NoBase);
            };
            let from = text(git, root, &["merge-base", &base, &head]).ok_or(FilesError::NoBase)?;
            (between(git, root, &from, Some(&head)), git.clone())
        }
        ChangesRange::Commit { sha } => {
            // O que não é hexadecimal poderia passar por opção do git.
            if sha.len() < 4 || !sha.bytes().all(|b| b.is_ascii_hexdigit()) {
                return Err(FilesError::GoneChange);
            }
            let commit = format!("{sha}^{{commit}}");
            let to = text(git, root, &["rev-parse", "--verify", "-q", &commit])
                .ok_or(FilesError::GoneChange)?;
            let parent = format!("{to}^1");
            let from = text(git, root, &["rev-parse", "--verify", "-q", &parent])
                .unwrap_or_else(|| EMPTY_TREE.to_owned());
            (between(git, root, &from, Some(&to)), git.clone())
        }
        ChangesRange::Turns { from, to } => {
            let (from, to) = turns::trees(git, root, store, from, to)?;
            let git = turns::with_store(git, root, store).ok_or(FilesError::NoRepo)?;
            (between(&git, root, &from, Some(&to)), git)
        }
    };
    drop(git);
    Ok(finish(files?))
}

/// Corta o que passa do total e soma.
fn finish(mut files: Vec<ChangedPath>) -> FilesChangesReply {
    let mut left = TOTAL_LINES;
    for file in &mut files {
        let lines = file.hunks.iter().map(|h| h.lines.len()).sum::<usize>();
        if lines > left {
            file.hunks.clear();
            file.truncated = true;
        } else {
            left -= lines;
        }
    }
    FilesChangesReply { files }
}

fn text(git: &Git, root: &Path, args: &[&str]) -> Option<String> {
    let raw = git.stdout_bytes(args, root)?;
    let out = String::from_utf8_lossy(&raw).trim().to_owned();
    (!out.is_empty()).then_some(out)
}

/// O diff de `from` a `to` (sem ele, a pasta como está).
fn between(
    git: &Git,
    root: &Path,
    from: &str,
    to: Option<&str>,
) -> Result<Vec<ChangedPath>, FilesError> {
    let run = |mode: &[&str]| {
        let mut args = vec![
            "--no-optional-locks",
            "diff",
            "--no-ext-diff",
            "--no-textconv",
            "--no-color",
            "--find-renames",
            "--relative",
        ];
        args.extend_from_slice(mode);
        args.push(from);
        args.extend(to);
        args.push("--");
        git.stdout_bytes(&args, root).ok_or(FilesError::GoneChange)
    };
    let names = parse_names(&run(&["--name-status", "-z"])?);
    let patch = run(&["--patch", "--unified=3"])?;
    Ok(join(names, &String::from_utf8_lossy(&patch)))
}

/// O `--name-status -z`: a letra, o caminho e, no renomeado, o de origem
/// antes do novo.
fn parse_names(raw: &[u8]) -> Vec<(GitStatus, Option<String>, String)> {
    let text = String::from_utf8_lossy(raw);
    let mut fields = text.split('\0').filter(|f| !f.is_empty());
    let mut out = Vec::new();
    while let Some(code) = fields.next() {
        let Some(path) = fields.next() else { break };
        let entry = match code.as_bytes().first() {
            Some(b'R' | b'C') => {
                let Some(new) = fields.next() else { break };
                (GitStatus::R, Some(path.to_owned()), new.to_owned())
            }
            Some(b'A') => (GitStatus::A, None, path.to_owned()),
            Some(b'D') => (GitStatus::D, None, path.to_owned()),
            Some(b'U') => (GitStatus::C, None, path.to_owned()),
            _ => (GitStatus::M, None, path.to_owned()),
        };
        out.push(entry);
    }
    out
}

/// Junta cada nome à seção dele no patch. Os dois saem na mesma ordem, e o
/// nome do cabeçalho do patch vem entre aspas quando tem acento: por isso não
/// se lê dele.
fn join(names: Vec<(GitStatus, Option<String>, String)>, patch: &str) -> Vec<ChangedPath> {
    let mut sections: Vec<Vec<&str>> = Vec::new();
    for line in patch.split('\n') {
        // Dentro de um trecho toda linha começa por ` `, `+`, `-` ou `\`.
        if line.starts_with("diff --git ")
            || line.starts_with("diff --cc ")
            || line.starts_with("* Unmerged path ")
        {
            sections.push(Vec::new());
        } else if let Some(section) = sections.last_mut() {
            section.push(line);
        }
    }
    let mut sections = sections.into_iter();
    names
        .into_iter()
        .map(|(status, from, path)| {
            let mut file = ChangedPath::new(path, status);
            file.from = from;
            if let Some(section) = sections.next() {
                read_section(&mut file, &section);
            }
            file
        })
        .collect()
}

fn read_section(file: &mut ChangedPath, section: &[&str]) {
    let mut kept = 0;
    for line in section {
        if let Some((old, new, about)) = hunk_header(line) {
            if kept < FILE_LINES {
                file.hunks.push(DiffHunk {
                    old,
                    new,
                    about,
                    lines: Vec::new(),
                });
            }
            continue;
        }
        if file.hunks.is_empty() {
            file.binary |= line.starts_with("Binary files ") || *line == "GIT binary patch";
            continue;
        }
        match line.as_bytes().first() {
            Some(b'+') => file.added += 1,
            Some(b'-') => file.removed += 1,
            Some(b' ') => {}
            // O aviso de fim de arquivo e a sobra depois da última linha.
            _ => continue,
        }
        if kept >= FILE_LINES {
            file.truncated = true;
            continue;
        }
        kept += 1;
        if let Some(hunk) = file.hunks.last_mut() {
            hunk.lines.push(cut(line));
        }
    }
}

fn cut(line: &str) -> String {
    let line = line.strip_suffix('\r').unwrap_or(line);
    match line.char_indices().nth(LINE_CHARS) {
        Some((at, _)) => format!("{}…", &line[..at]),
        None => line.to_owned(),
    }
}

/// `@@ -12,7 +12,9 @@ fn main()`: onde começa em cada lado e o contexto.
fn hunk_header(line: &str) -> Option<(usize, usize, String)> {
    let (ranges, about) = line.strip_prefix("@@ -")?.split_once(" @@")?;
    let (old, new) = ranges.split_once(" +")?;
    let first = |s: &str| s.split(',').next().and_then(|n| n.parse().ok());
    Some((first(old)?, first(new)?, about.trim().to_owned()))
}

/// Os arquivos novos que o git ainda não segue, um a um: a pasta nova do
/// `status` vira os arquivos dela.
fn untracked(git: &Git, root: &Path) -> Vec<ChangedPath> {
    let Some(raw) = git.stdout_bytes(
        &[
            "ls-files",
            "--others",
            "--exclude-standard",
            "-z",
            "--",
            ".",
        ],
        root,
    ) else {
        return Vec::new();
    };
    let mut left = TOTAL_LINES;
    String::from_utf8_lossy(&raw)
        .split('\0')
        // A pasta com repositório próprio vem com a barra no fim.
        .filter(|p| !p.is_empty() && !p.ends_with('/'))
        .map(|rel| {
            let mut file = ChangedPath::new(rel.to_owned(), GitStatus::A);
            read_new(&root.join(rel), &mut file, &mut left);
            file
        })
        .collect()
}

fn read_new(path: &Path, file: &mut ChangedPath, left: &mut usize) {
    let Ok(meta) = std::fs::symlink_metadata(path) else {
        return;
    };
    if !meta.is_file() {
        return;
    }
    if meta.len() > NEW_FILE_BYTES || *left == 0 {
        file.truncated = true;
        return;
    }
    let Ok(bytes) = std::fs::read(path) else {
        return;
    };
    if bytes.contains(&0) {
        file.binary = true;
        return;
    }
    let text = String::from_utf8_lossy(&bytes);
    file.added = text.lines().count();
    file.truncated = file.added > FILE_LINES;
    let lines: Vec<String> = text
        .lines()
        .take(FILE_LINES)
        .map(|l| cut(&format!("+{l}")))
        .collect();
    *left = left.saturating_sub(lines.len());
    if !lines.is_empty() {
        file.hunks.push(DiffHunk {
            old: 0,
            new: 1,
            about: String::new(),
            lines,
        });
    }
}

/// A branch de que as outras saem: a padrão do remoto ou, sem ela, a `main`
/// ou a `master` daqui.
fn base_of(git: &Git, root: &Path) -> Option<String> {
    text(
        git,
        root,
        &["symbolic-ref", "--short", "-q", "refs/remotes/origin/HEAD"],
    )
    .or_else(|| {
        ["origin/main", "origin/master", "main", "master"]
            .into_iter()
            .find(|name| {
                let commit = format!("{name}^{{commit}}");
                text(git, root, &["rev-parse", "--verify", "-q", &commit]).is_some()
            })
            .map(str::to_owned)
    })
}

/// Os commits da branch que a base não tem e, embaixo, os últimos de antes.
pub fn commits(git: &Git, root: &Path) -> FilesCommitsReply {
    let mut out = FilesCommitsReply {
        repo: text(git, root, &["rev-parse", "--git-dir"]).is_some(),
        ..FilesCommitsReply::default()
    };
    if !out.repo {
        return out;
    }
    out.branch = text(git, root, &["symbolic-ref", "--short", "-q", "HEAD"]);
    let base = base_of(git, root);
    if let Some(base) = &base {
        let short = base.strip_prefix("origin/").unwrap_or(base);
        // Na própria base não há "a branch inteira".
        if out.branch.as_deref() != Some(short) {
            out.base = Some(short.to_owned());
            out.ahead = git::commits(git, root, &["-n", AHEAD, &format!("{base}..HEAD")]);
        }
    }
    let known: BTreeMap<&str, ()> = out.ahead.iter().map(|c| (c.sha.as_str(), ())).collect();
    let recent = git::commits(git, root, &["-n", RECENT, "HEAD"])
        .into_iter()
        .filter(|c| !known.contains_key(c.sha.as_str()))
        .collect();
    out.before = recent;
    out
}
