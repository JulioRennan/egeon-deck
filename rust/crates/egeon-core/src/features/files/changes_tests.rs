//! O git de verdade, num repositório temporário.

use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use super::changes::{changes, commits};
use super::model::FilesError;
use super::turns::{self, Prompt};
use crate::features::worktree::git::Git;
use crate::protocol::files::{ChangedPath, ChangesRange, GitStatus};

struct Repo {
    _dir: tempfile::TempDir,
    root: PathBuf,
    store: PathBuf,
    git: Git,
}

impl Repo {
    fn new() -> Self {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("proj");
        let store = dir.path().join("egeon");
        std::fs::create_dir_all(&root).unwrap();
        let mut env: Vec<_> = std::env::vars_os()
            .filter(|(k, _)| !k.to_string_lossy().starts_with("GIT_"))
            .collect();
        env.push(("GIT_CONFIG_GLOBAL".into(), dir.path().join("nada").into()));
        env.push(("GIT_CONFIG_NOSYSTEM".into(), "1".into()));
        let repo = Self {
            _dir: dir,
            root,
            store,
            git: Git::new(env),
        };
        repo.run(&["init", "-q", "-b", "main"]);
        repo.run(&["config", "user.email", "eu@x"]);
        repo.run(&["config", "user.name", "Eu"]);
        repo
    }

    fn run(&self, args: &[&str]) -> String {
        self.git.run(args, &self.root).unwrap()
    }

    fn write(&self, rel: &str, text: &str) {
        let path = self.root.join(rel);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, text).unwrap();
    }

    fn commit(&self, subject: &str) {
        self.run(&["add", "-A"]);
        self.run(&["commit", "-q", "-m", subject]);
    }

    fn diff(&self, range: &ChangesRange) -> Vec<ChangedPath> {
        changes(&self.git, &self.root, &self.store, range)
            .unwrap()
            .files
    }
}

fn at(secs: u64) -> SystemTime {
    UNIX_EPOCH + Duration::from_secs(1_800_000_000 + secs)
}

fn paths(files: &[ChangedPath]) -> Vec<&str> {
    files.iter().map(|f| f.path.as_str()).collect()
}

fn turn(from: &turns::Turn, to: &turns::Turn) -> ChangesRange {
    ChangesRange::Turns {
        from: from.id.clone(),
        to: to.id.clone(),
    }
}

#[test]
fn nao_commitado_traz_editado_apagado_renomeado_e_os_arquivos_da_pasta_nova() {
    let r = Repo::new();
    r.write("a.txt", "um\ndois\ntrês\n");
    r.write("velho.txt", "linha 1\nlinha 2\nlinha 3\nlinha 4\n");
    r.write("sai.txt", "x\n");
    r.commit("base");
    r.write("a.txt", "um\n++dois\ntrês\n");
    r.run(&["mv", "velho.txt", "ação nova.txt"]);
    std::fs::remove_file(r.root.join("sai.txt")).unwrap();
    r.write(".omc/estado.json", "{\n}\n");
    std::fs::write(r.root.join(".omc/foto.png"), [0u8, 1, 2]).unwrap();

    let files = r.diff(&ChangesRange::Pending);
    assert_eq!(
        paths(&files),
        [
            ".omc/estado.json",
            ".omc/foto.png",
            "a.txt",
            "ação nova.txt",
            "sai.txt"
        ]
    );
    assert_eq!((files[0].status, files[0].added), (GitStatus::A, 2));
    assert_eq!(files[0].hunks[0].lines, ["+{", "+}"]);
    assert!(files[1].binary);
    assert_eq!((files[2].added, files[2].removed), (1, 1));
    assert_eq!(
        files[2].hunks[0].lines,
        [" um", "-dois", "+++dois", " três"]
    );
    assert_eq!(files[3].from.as_deref(), Some("velho.txt"));
    assert_eq!(files[3].status, GitStatus::R);
    assert_eq!(files[4].status, GitStatus::D);
}

#[test]
fn repositorio_sem_commit_e_pasta_fora_do_git() {
    let r = Repo::new();
    r.write("a.txt", "oi\n");
    assert_eq!(paths(&r.diff(&ChangesRange::Pending)), ["a.txt"]);
    r.run(&["add", "-A"]);
    assert_eq!(paths(&r.diff(&ChangesRange::Pending)), ["a.txt"]);
    let outside = tempfile::tempdir().unwrap();
    let env = |k: &str| std::env::var_os(k).unwrap_or_default();
    let git = Git::new(vec![("PATH".into(), env("PATH"))]);
    assert_eq!(
        changes(&git, outside.path(), &r.store, &ChangesRange::Pending),
        Err(FilesError::NoRepo)
    );
    assert!(!commits(&git, outside.path()).repo);
}

#[test]
fn commits_da_branch_separados_dos_de_antes_e_o_diff_de_cada_um() {
    let r = Repo::new();
    r.write("a.txt", "1\n");
    r.commit("primeiro");
    let on_main = commits(&r.git, &r.root);
    assert_eq!(on_main.base, None);
    assert_eq!(on_main.before.len(), 1);
    r.run(&["checkout", "-q", "-b", "tela"]);
    r.write("a.txt", "2\n");
    r.commit("segundo");
    r.write("b.txt", "b\n");
    r.commit("terceiro");
    r.write("c.txt", "solto\n");

    let log = commits(&r.git, &r.root);
    assert_eq!(log.branch.as_deref(), Some("tela"));
    assert_eq!(log.base.as_deref(), Some("main"));
    let subjects = |l: &[crate::protocol::files::CommitEntry]| {
        l.iter().map(|c| c.subject.clone()).collect::<Vec<_>>()
    };
    assert_eq!(subjects(&log.ahead), ["terceiro", "segundo"]);
    assert_eq!(subjects(&log.before), ["primeiro"]);
    assert!(log.ahead[0].mine);

    assert_eq!(paths(&r.diff(&ChangesRange::Branch)), ["a.txt", "b.txt"]);
    let one = |sha: &str| ChangesRange::Commit {
        sha: sha.to_owned(),
    };
    assert_eq!(paths(&r.diff(&one(&log.ahead[0].sha))), ["b.txt"]);
    assert_eq!(paths(&r.diff(&one(&log.before[0].sha))), ["a.txt"]);
    for bad in ["--output=x", "zzzz", "abcdef1"] {
        assert_eq!(
            changes(&r.git, &r.root, &r.store, &one(bad)),
            Err(FilesError::GoneChange),
            "{bad}"
        );
    }
}

#[test]
fn arquivo_em_conflito_sai_uma_vez_so() {
    let r = Repo::new();
    r.write("a.txt", "base\n");
    r.write("z.txt", "z\n");
    r.commit("base");
    r.run(&["checkout", "-q", "-b", "outra"]);
    r.write("a.txt", "outra\n");
    r.commit("outra");
    r.run(&["checkout", "-q", "main"]);
    r.write("a.txt", "daqui\n");
    r.commit("daqui");
    assert!(r.git.run(&["merge", "outra"], &r.root).is_err());
    r.write("z.txt", "mudou\n");
    let files = r.diff(&ChangesRange::Pending);
    assert_eq!(paths(&files), ["a.txt", "z.txt"]);
    assert!(files[0].hunks[0].lines.iter().any(|l| l == "+outra"));
    assert_eq!(files[1].hunks[0].lines, ["-z", "+mudou"]);
}

#[test]
fn turnos_guardam_o_antes_e_o_depois_sem_tocar_no_repositorio() {
    let r = Repo::new();
    r.write("a.txt", "1\n");
    r.write(".gitignore", "lixo/\n");
    r.commit("base");
    r.write("meu.txt", "solto antes do turno\n");
    let before = r.run(&["status", "--porcelain"]);
    let objects = || {
        let mut all = Vec::new();
        let mut dirs = vec![r.root.join(".git/objects")];
        while let Some(dir) = dirs.pop() {
            for e in std::fs::read_dir(dir).unwrap().flatten() {
                if e.path().is_dir() {
                    dirs.push(e.path());
                } else {
                    all.push(e.path());
                }
            }
        }
        all.sort();
        all
    };
    let own = objects();

    turns::start(&r.git, &r.root, &r.store, "claude", at(0));
    r.write("a.txt", "2\n");
    r.write("lixo/x", "ignorado\n");
    turns::end(&r.git, &r.root, &r.store, "claude", at(60));
    assert_eq!(objects(), own, "nenhum objeto no repositório do usuário");

    turns::start(&r.git, &r.root, &r.store, "codex", at(100));
    r.write("novo/b.txt", "b\n");
    // Interrompido: o próximo prompt fecha este turno.
    turns::start(&r.git, &r.root, &r.store, "codex", at(200));
    r.write("a.txt", "3\n");

    let all = turns::load(&r.store);
    assert_eq!(all.len(), 3);
    assert_eq!(paths(&r.diff(&turn(&all[0], &all[0]))), ["a.txt"]);
    assert_eq!(paths(&r.diff(&turn(&all[1], &all[1]))), ["novo/b.txt"]);
    let open = r.diff(&turn(&all[2], &all[2]));
    assert_eq!(open[0].hunks[0].lines, ["-2", "+3"]);
    assert_eq!(
        paths(&r.diff(&turn(&all[0], &all[2]))),
        ["a.txt", "novo/b.txt"]
    );
    assert_eq!(
        all[0].end.as_ref().map(|e| (e.files, e.added)),
        Some((1, 1))
    );
    assert!(before.contains("meu.txt"));
    assert!(r.run(&["diff", "--cached", "--name-only"]).is_empty());
    let left: Vec<_> = std::fs::read_dir(&r.store)
        .unwrap()
        .flatten()
        .filter(|e| e.file_name().to_string_lossy().starts_with("index"))
        .collect();
    assert!(left.is_empty(), "o índice da foto não fica");
}

#[test]
fn bancada_numa_subpasta_so_ve_a_subpasta() {
    let r = Repo::new();
    r.write("fora.txt", "1\n");
    r.write("app/dentro.txt", "1\n");
    r.commit("base");
    let app = r.root.join("app");
    turns::start(&r.git, &app, &r.store, "claude", at(0));
    r.write("fora.txt", "2\n");
    r.write("app/dentro.txt", "2\n");
    turns::end(&r.git, &app, &r.store, "claude", at(9));
    let all = turns::load(&r.store);
    for range in [turn(&all[0], &all[0]), ChangesRange::Pending] {
        let files = changes(&r.git, &app, &r.store, &range).unwrap().files;
        assert_eq!(paths(&files), ["dentro.txt"], "{range:?}");
    }
}

#[test]
fn worktree_e_arquivo_grande() {
    let r = Repo::new();
    r.write("a.txt", "1\n");
    r.commit("base");
    let tree: PathBuf = r.root.with_file_name("outra: pasta");
    r.run(&[
        "worktree",
        "add",
        "-q",
        "-b",
        "outra",
        tree.to_str().unwrap(),
    ]);
    let file = |name: &str| Path::new(&tree).join(name);
    turns::start(&r.git, &tree, &r.store, "claude", at(0));
    std::fs::write(file("a.txt"), "2\n").unwrap();
    std::fs::write(file("video [1].mp4"), vec![b'x'; 6 * 1024 * 1024]).unwrap();
    turns::end(&r.git, &tree, &r.store, "claude", at(9));
    let all = turns::load(&r.store);
    let files = changes(&r.git, &tree, &r.store, &turn(&all[0], &all[0]))
        .unwrap()
        .files;
    assert_eq!(paths(&files), ["a.txt"]);
}

#[test]
fn a_linha_do_tempo_diz_quem_o_que_e_com_quem() {
    let end = |secs: u64| {
        Some(turns::End {
            at: secs * 1000,
            tree: String::new(),
            files: 1,
            added: 2,
            removed: 0,
        })
    };
    let made = |id: &str, node: &str, from: u64, end| turns::Turn {
        id: id.into(),
        node: node.into(),
        started: from * 1000,
        before: String::new(),
        end,
    };
    let all = [
        made("1", "claude", 0, end(100)),
        made("2", "codex", 50, end(80)),
        made("3", "claude", 200, end(210)),
        made("4", "codex", 300, None),
        made("5", "claude", 400, None),
    ];
    let prompts = [Prompt {
        node: "claude".into(),
        at: UNIX_EPOCH + Duration::from_secs(3),
        text: "arruma o carrinho".into(),
    }];
    let line = turns::timeline(&all, &prompts, &["claude".into()]);
    let ids: Vec<_> = line.iter().map(|t| t.id.as_str()).collect();
    assert_eq!(ids, ["5", "3", "2", "1"], "o 4 foi interrompido");
    assert_eq!(line[0].files, None);
    assert_eq!(line[3].prompt.as_deref(), Some("arruma o carrinho"));
    assert_eq!(line[1].prompt, None);
    assert_eq!(line[3].together, ["codex"]);
    assert!(line[1].together.is_empty());

    // Logo depois de abrir, o prompt novo ainda não está no histórico: melhor
    // sem prompt que com o do turno de antes.
    let near = [made("1", "claude", 0, end(5)), made("2", "claude", 8, None)];
    let line = turns::timeline(&near, &prompts, &["claude".into()]);
    assert_eq!(line[0].prompt, None);
    assert_eq!(line[1].prompt.as_deref(), Some("arruma o carrinho"));
}
