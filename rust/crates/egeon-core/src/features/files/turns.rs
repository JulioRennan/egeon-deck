//! A progressão por turnos (decisão 124): a foto da pasta da bancada no começo
//! e no fim de cada turno de agente. A foto é uma árvore do git escrita numa
//! pasta do Egeon, com um índice só dela: o repositório do usuário não ganha
//! objeto, commit nem linha no índice.
//!
//! O registro é um arquivo de linhas, uma por começo e uma por fim: o app que
//! cai no meio de um turno só deixa um começo sem fim.
//!
//! Síncrono e um de cada vez: quem chama é a tarefa dos turnos do ator.

use std::collections::BTreeMap;
use std::ffi::OsString;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

use super::model::FilesError;
use crate::features::chat::time::format_iso;
use crate::features::worktree::git::Git;
use crate::log;
use crate::protocol::files::TurnEntry;

/// Quantos turnos a tela mostra, e quantos ficam depois da limpeza.
const KEEP: usize = 200;
const MAX: usize = 400;
/// Passou disso na limpeza, as fotos recomeçam do zero.
const MAX_BYTES: u64 = 500 * 1024 * 1024;
/// Arquivo novo maior que isso não entra na foto: um vídeo gerado pelo agente
/// seria copiado a cada turno.
const BIG_FILE: u64 = 5 * 1024 * 1024;
const MAX_BIG: usize = 500;
/// O prompt do histórico que vale para uma foto: o gancho e o transcript
/// marcam a hora cada um por si.
const NEAR: Duration = Duration::from_secs(60);

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(
    tag = "kind",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
enum Line {
    Start {
        id: String,
        node: String,
        at: u64,
        tree: String,
    },
    End {
        id: String,
        at: u64,
        tree: String,
        files: usize,
        added: usize,
        removed: usize,
    },
}

/// Um turno fotografado.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Turn {
    pub id: String,
    pub node: String,
    pub started: u64,
    pub before: String,
    pub end: Option<End>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct End {
    pub at: u64,
    pub tree: String,
    pub files: usize,
    pub added: usize,
    pub removed: usize,
}

fn log_file(store: &Path) -> PathBuf {
    store.join("turns.jsonl")
}

fn objects(store: &Path) -> PathBuf {
    store.join("objects")
}

fn millis(at: SystemTime) -> u64 {
    at.duration_since(UNIX_EPOCH)
        .map(|d| u64::try_from(d.as_millis()).unwrap_or(u64::MAX))
        .unwrap_or_default()
}

/// Os turnos registrados, na ordem em que começaram.
pub fn load(store: &Path) -> Vec<Turn> {
    let Ok(text) = fs::read_to_string(log_file(store)) else {
        return Vec::new();
    };
    let mut turns: Vec<Turn> = Vec::new();
    for line in text.lines() {
        match serde_json::from_str(line) {
            Ok(Line::Start { id, node, at, tree }) => turns.push(Turn {
                id,
                node,
                started: at,
                before: tree,
                end: None,
            }),
            Ok(Line::End {
                id,
                at,
                tree,
                files,
                added,
                removed,
            }) => {
                if let Some(turn) = turns.iter_mut().rev().find(|t| t.id == id) {
                    turn.end = Some(End {
                        at,
                        tree,
                        files,
                        added,
                        removed,
                    });
                }
            }
            Err(_) => {}
        }
    }
    turns
}

fn append(store: &Path, line: &Line) -> std::io::Result<()> {
    let mut text = serde_json::to_string(line)?;
    text.push('\n');
    fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(log_file(store))?
        .write_all(text.as_bytes())
}

/// O turno de `node` começou. Um anterior sem fim (Esc, falha) fecha aqui, com
/// a mesma foto: o que ele fez não passa para o próximo.
pub fn start(git: &Git, root: &Path, store: &Path, node: &str, at: SystemTime) {
    let Some(tree) = snapshot(git, root, store) else {
        return;
    };
    tidy(store);
    close(git, root, store, node, at, &tree);
    let at = millis(at);
    let line = Line::Start {
        id: format!("{at}-{node}"),
        node: node.to_owned(),
        at,
        tree,
    };
    if let Err(error) = append(store, &line) {
        log!("turnos: não gravei o começo de {node}: {error}");
    }
}

/// O turno de `node` terminou.
pub fn end(git: &Git, root: &Path, store: &Path, node: &str, at: SystemTime) {
    if open_turn(store, node).is_none() {
        return;
    }
    if let Some(tree) = snapshot(git, root, store) {
        close(git, root, store, node, at, &tree);
    }
}

fn open_turn(store: &Path, node: &str) -> Option<Turn> {
    load(store)
        .into_iter()
        .rev()
        .find(|t| t.node == node)
        .filter(|t| t.end.is_none())
}

fn close(git: &Git, root: &Path, store: &Path, node: &str, at: SystemTime, tree: &str) {
    let Some(turn) = open_turn(store, node) else {
        return;
    };
    let (files, added, removed) = count(git, root, store, &turn.before, tree);
    let line = Line::End {
        id: turn.id,
        at: millis(at),
        tree: tree.to_owned(),
        files,
        added,
        removed,
    };
    if let Err(error) = append(store, &line) {
        log!("turnos: não gravei o fim de {node}: {error}");
    }
}

fn count(git: &Git, root: &Path, store: &Path, from: &str, to: &str) -> (usize, usize, usize) {
    if from == to {
        return (0, 0, 0);
    }
    let raw = with_store(git, root, store).and_then(|git| {
        git.stdout_bytes(
            &[
                "diff",
                "--numstat",
                "--no-renames",
                "--relative",
                from,
                to,
                "--",
            ],
            root,
        )
    });
    let text = raw.map(|r| String::from_utf8_lossy(&r).into_owned());
    let mut total = (0, 0, 0);
    for line in text.unwrap_or_default().lines() {
        let mut fields = line.split('\t');
        // O binário vem com `-` no lugar das contas.
        let mut number = || fields.next().and_then(|f| f.parse().ok()).unwrap_or(0);
        total.0 += 1;
        total.1 += number();
        total.2 += number();
    }
    total
}

/// O git lendo também as fotos e gravando só nelas.
pub fn with_store(git: &Git, root: &Path, store: &Path) -> Option<Git> {
    let own = git_path(git, root, "objects")?;
    let mut env = git.env().to_vec();
    env.push(("GIT_OBJECT_DIRECTORY".into(), objects(store).into()));
    // Aspas: o `:` separa as pastas, e o caminho pode ter um.
    let mut quoted = OsString::from("\"");
    quoted.push(
        own.to_string_lossy()
            .replace('\\', "\\\\")
            .replace('"', "\\\""),
    );
    quoted.push("\"");
    env.push(("GIT_ALTERNATE_OBJECT_DIRECTORIES".into(), quoted));
    Some(Git::new(env))
}

fn git_path(git: &Git, root: &Path, name: &str) -> Option<PathBuf> {
    let raw = git.stdout_bytes(&["rev-parse", "--git-path", name], root)?;
    let path = String::from_utf8_lossy(&raw)
        .trim_end_matches(['\n', '\r'])
        .to_owned();
    fs::canonicalize(root.join(path)).ok()
}

/// A árvore da pasta como está agora; `None` fora do git.
pub fn snapshot(git: &Git, root: &Path, store: &Path) -> Option<String> {
    let mut git = with_store(git, root, store)?;
    fs::create_dir_all(objects(store)).ok()?;
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    let index = store.join(format!(
        "index-{}-{}",
        std::process::id(),
        COUNTER.fetch_add(1, Ordering::Relaxed)
    ));
    // A cópia do índice traz o que o git já sabe de cada arquivo: só o que
    // mudou é lido de novo. Repositório sem commit nem `add` não tem índice.
    if let Some(own) = git_path(&git, root, "index") {
        fs::copy(own, &index).ok()?;
    }
    let mut env = git.env().to_vec();
    env.push(("GIT_INDEX_FILE".into(), index.clone().into()));
    git = Git::new(env);
    let tree = write_tree(&git, root);
    let _ = fs::remove_file(&index);
    let mut lock = index.into_os_string();
    lock.push(".lock");
    let _ = fs::remove_file(lock);
    tree
}

fn write_tree(git: &Git, root: &Path) -> Option<String> {
    let big = big_files(git, root)?;
    let mut args = vec![
        // O filtro do LFS copiaria cada arquivo para dentro do repositório.
        "-c",
        "filter.lfs.clean=cat",
        "-c",
        "filter.lfs.process=",
        "-c",
        "filter.lfs.required=false",
        "-c",
        "core.safecrlf=false",
        "add",
        "--all",
        "--ignore-errors",
        "--",
        ".",
    ];
    args.extend(big.iter().map(String::as_str));
    // Um arquivo ilegível não perde a foto do resto.
    let _ = git.stdout_bytes(&args, root);
    let raw = git.stdout_bytes(&["write-tree"], root)?;
    let tree = String::from_utf8_lossy(&raw).trim().to_owned();
    (!tree.is_empty()).then_some(tree)
}

/// Os arquivos novos grandes demais, como exclusões do `git add`. `None`
/// quando são tantos que a foto não vale a pena.
fn big_files(git: &Git, root: &Path) -> Option<Vec<String>> {
    let raw = git.stdout_bytes(
        &[
            "ls-files",
            "--others",
            "--exclude-standard",
            "-z",
            "--",
            ".",
        ],
        root,
    )?;
    let big: Vec<String> = String::from_utf8_lossy(&raw)
        .split('\0')
        .filter(|p| !p.is_empty())
        .filter(|p| fs::symlink_metadata(root.join(p)).is_ok_and(|m| m.len() > BIG_FILE))
        .map(|p| format!(":(exclude,literal){p}"))
        .collect();
    (big.len() <= MAX_BIG).then_some(big)
}

/// De tempos em tempos: ficam os últimos turnos e, com as fotos grandes
/// demais, nenhum.
fn tidy(store: &Path) {
    let turns = load(store);
    if turns.len() < MAX {
        return;
    }
    if size_of(&objects(store)) > MAX_BYTES {
        let _ = fs::remove_dir_all(objects(store));
        let _ = fs::remove_file(log_file(store));
        let _ = fs::create_dir_all(objects(store));
        return;
    }
    let mut text = String::new();
    for turn in &turns[turns.len() - KEEP..] {
        let start = Line::Start {
            id: turn.id.clone(),
            node: turn.node.clone(),
            at: turn.started,
            tree: turn.before.clone(),
        };
        let end = turn.end.clone().map(|e| Line::End {
            id: turn.id.clone(),
            at: e.at,
            tree: e.tree,
            files: e.files,
            added: e.added,
            removed: e.removed,
        });
        for line in std::iter::once(start).chain(end) {
            if let Ok(line) = serde_json::to_string(&line) {
                text.push_str(&line);
                text.push('\n');
            }
        }
    }
    let fresh = store.join("turns.jsonl.new");
    if fs::write(&fresh, text).is_ok() {
        let _ = fs::rename(fresh, log_file(store));
    }
}

fn size_of(dir: &Path) -> u64 {
    let Ok(entries) = fs::read_dir(dir) else {
        return 0;
    };
    entries
        .flatten()
        .map(|e| match e.metadata() {
            Ok(m) if m.is_dir() => size_of(&e.path()),
            Ok(m) => m.len(),
            Err(_) => 0,
        })
        .sum()
}

/// De onde a onde vai o diff do turno `from` ao `to`: o começo do que veio
/// primeiro e o fim do outro. Turno sem fim vai até a pasta como está.
pub fn trees(
    git: &Git,
    root: &Path,
    store: &Path,
    from: &str,
    to: &str,
) -> Result<(String, String), FilesError> {
    let turns = load(store);
    let find = |id: &str| turns.iter().find(|t| t.id == id);
    let (Some(from), Some(to)) = (find(from), find(to)) else {
        return Err(FilesError::GoneChange);
    };
    let after = match &to.end {
        Some(end) => end.tree.clone(),
        None => snapshot(git, root, store).ok_or(FilesError::NoRepo)?,
    };
    Ok((from.before.clone(), after))
}

/// Um prompt do histórico do chat: de quem, quando, o texto.
#[derive(Debug, Clone)]
pub struct Prompt {
    pub node: String,
    pub at: SystemTime,
    pub text: String,
}

/// A linha do tempo, do mais novo ao mais velho. `working` são os agentes no
/// meio de um turno: sem fim e fora dela, o turno foi interrompido e não entra.
pub fn timeline(turns: &[Turn], prompts: &[Prompt], working: &[String]) -> Vec<TurnEntry> {
    let last: BTreeMap<&str, &str> = turns
        .iter()
        .map(|t| (t.node.as_str(), t.id.as_str()))
        .collect();
    let live = |t: &Turn| {
        t.end.is_none()
            && last.get(t.node.as_str()) == Some(&t.id.as_str())
            && working.contains(&t.node)
    };
    let until = |t: &Turn| t.end.as_ref().map_or(u64::MAX, |e| e.at);
    let shown: Vec<&Turn> = turns
        .iter()
        .filter(|t| t.end.is_some() || live(t))
        .collect();
    let stamp = |ms: u64| format_iso(UNIX_EPOCH + Duration::from_millis(ms));
    shown
        .iter()
        .rev()
        .take(KEEP)
        .map(|t| {
            let mut together: Vec<String> = shown
                .iter()
                .filter(|o| o.node != t.node && o.started < until(t) && t.started < until(o))
                .map(|o| o.node.clone())
                .collect();
            together.sort();
            together.dedup();
            let end = t.end.as_ref();
            TurnEntry {
                id: t.id.clone(),
                node: t.node.clone(),
                started_at: stamp(t.started),
                ended_at: end.map(|e| stamp(e.at)),
                files: end.map(|e| e.files),
                added: end.map_or(0, |e| e.added),
                removed: end.map_or(0, |e| e.removed),
                prompt: prompt_of(t, turns, prompts),
                together,
            }
        })
        .collect()
}

/// O prompt mais perto do começo do turno, se não estiver mais perto do de
/// outro: o turno que acabou de abrir ficaria com o prompt do anterior até o
/// dele chegar ao histórico.
fn prompt_of(turn: &Turn, turns: &[Turn], prompts: &[Prompt]) -> Option<String> {
    let from = |p: &Prompt, t: &Turn| millis(p.at).abs_diff(t.started);
    let away = |p: &Prompt| from(p, turn);
    let of_another = |p: &Prompt| {
        turns
            .iter()
            .any(|t| t.node == turn.node && t.id != turn.id && from(p, t) < away(p))
    };
    prompts
        .iter()
        .filter(|p| {
            p.node == turn.node && !of_another(p) && u128::from(away(p)) <= NEAR.as_millis()
        })
        .min_by_key(|p| away(p))
        .map(|p| p.text.chars().take(300).collect())
}
