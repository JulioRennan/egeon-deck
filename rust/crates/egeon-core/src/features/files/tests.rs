use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use super::attribution::{self, AgentTurns, Roots};
use super::model::{
    EditorGroup, EditorLayout, EditorPane, FilesError, PreviewTabs, Tab, language_of,
};
use super::{disk, git, model, service, symbols, tree};
use crate::commons::ids::NodeId;
use crate::features::chat::model::{ChatStep, ChatTurn};
use crate::features::worktree::git::Git;
use crate::protocol::files::{FileHistory, GitStatus, LineOwner, SymbolKind, TouchKind};

fn sandbox() -> (tempfile::TempDir, PathBuf) {
    let dir = tempfile::tempdir().unwrap();
    let root = fs::canonicalize(dir.path()).unwrap();
    (dir, root)
}

fn put(root: &Path, rel: &str, text: &str) {
    let path = root.join(rel);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(path, text).unwrap();
}

fn node(id: &str) -> NodeId {
    NodeId::new(id).unwrap()
}

fn at(secs: u64) -> SystemTime {
    UNIX_EPOCH + Duration::from_secs(1_800_000_000 + secs)
}

fn edit(path: &str, diff: &[&str]) -> ChatStep {
    let mut step = ChatStep::new("±", path);
    step.path = Some(path.to_owned());
    step.diff = Some(diff.iter().map(|l| (*l).to_owned()).collect());
    step
}

fn write(path: &str) -> ChatStep {
    let mut step = edit(path, &["+tudo"]);
    step.write = true;
    step
}

fn read(path: &str) -> ChatStep {
    let mut step = ChatStep::new("→", &format!("read {path}"));
    step.path = Some(path.to_owned());
    step
}

fn turn(id: &str, secs: u64, steps: Vec<ChatStep>) -> ChatTurn {
    let mut turn = ChatTurn::new(id, "faz", at(secs), None);
    turn.reply_at = Some(at(secs + 1));
    turn.steps = steps;
    turn
}

fn roots() -> Roots {
    Roots(vec!["/repo".into()])
}

// ---- disco ----

#[test]
fn caminho_fora_da_raiz_e_recusado() {
    let (_dir, root) = sandbox();
    put(&root, "src/a.ts", "a");
    assert_eq!(
        disk::resolve(&root, "src/a.ts").unwrap(),
        root.join("src/a.ts")
    );
    assert_eq!(
        disk::resolve(&root, "./src//a.ts").unwrap(),
        root.join("src/a.ts")
    );
    assert_eq!(disk::resolve(&root, "").unwrap(), root);
    assert_eq!(
        disk::resolve(&root, "../fora.txt"),
        Err(FilesError::Outside)
    );
    assert_eq!(
        disk::resolve(&root, "src/../../fora.txt"),
        Err(FilesError::Outside)
    );
    assert_eq!(disk::resolve(&root, "/etc/hosts"), Err(FilesError::Outside));
    let inside = root.join("src/a.ts");
    assert_eq!(
        disk::resolve(&root, inside.to_str().unwrap()).unwrap(),
        inside
    );
}

#[cfg(unix)]
#[test]
fn link_que_sai_da_raiz_e_recusado() {
    let (_dir, root) = sandbox();
    let (_other, outside) = sandbox();
    put(&outside, "segredo.txt", "x");
    std::os::unix::fs::symlink(outside.join("segredo.txt"), root.join("link.txt")).unwrap();
    std::os::unix::fs::symlink(&outside, root.join("pasta")).unwrap();
    assert_eq!(disk::resolve(&root, "link.txt"), Err(FilesError::Outside));
    assert_eq!(
        disk::resolve(&root, "pasta/novo.txt"),
        Err(FilesError::Outside)
    );
    // Pasta nova atrás do link: o `create_dir_all` criaria lá fora.
    assert_eq!(
        disk::resolve(&root, "pasta/nova/funda/a.txt"),
        Err(FilesError::Outside)
    );
    // Link pendurado: o destino não existe, e gravar com `force` o criaria.
    std::os::unix::fs::symlink(outside.join("nao-existe.txt"), root.join("solto.txt")).unwrap();
    assert_eq!(disk::resolve(&root, "solto.txt"), Err(FilesError::Outside));
    assert_eq!(
        disk::resolve(&root, "solto.txt/x"),
        Err(FilesError::Outside)
    );
    assert!(!outside.join("nao-existe.txt").exists());
    // Link que fica dentro e pasta nova de verdade continuam valendo.
    put(&root, "src/a.ts", "a");
    std::os::unix::fs::symlink(root.join("src/a.ts"), root.join("atalho.ts")).unwrap();
    assert!(disk::resolve(&root, "atalho.ts").is_ok());
    assert!(disk::resolve(&root, "src/nova/funda/b.ts").is_ok());
}

/// Gravar troca o arquivo inteiro de uma vez (temporário e rename), sem
/// sobrar o temporário, com as permissões do original, e pelo link grava no
/// destino sem trocar o link por arquivo.
#[cfg(unix)]
#[test]
fn gravacao_atomica_mantem_permissao_e_link() {
    use std::os::unix::fs::PermissionsExt;
    let (_dir, root) = sandbox();
    put(&root, "run.sh", "echo a\n");
    let script = root.join("run.sh");
    fs::set_permissions(&script, fs::Permissions::from_mode(0o755)).unwrap();
    let version = disk::stat(&script).unwrap();
    disk::write(&script, "echo b\n", &version, false).unwrap();
    assert_eq!(fs::read_to_string(&script).unwrap(), "echo b\n");
    let mode = fs::metadata(&script).unwrap().permissions().mode() & 0o777;
    assert_eq!(mode, 0o755);

    std::os::unix::fs::symlink(&script, root.join("atalho.sh")).unwrap();
    let link = disk::resolve(&root, "atalho.sh").unwrap();
    let version = disk::stat(&link).unwrap();
    disk::write(&link, "echo c\n", &version, false).unwrap();
    assert!(
        fs::symlink_metadata(&link)
            .unwrap()
            .file_type()
            .is_symlink()
    );
    assert_eq!(fs::read_to_string(&script).unwrap(), "echo c\n");

    disk::write(&root.join("novo/a.txt"), "n", "", true).unwrap();
    let left: Vec<String> = fs::read_dir(&root)
        .unwrap()
        .chain(fs::read_dir(root.join("novo")).unwrap())
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .filter(|n| n.ends_with(".tmp"))
        .collect();
    assert!(left.is_empty(), "{left:?}");
}

#[test]
fn leitura_texto_binario_grande_e_apagado() {
    let (_dir, root) = sandbox();
    put(&root, "crlf.txt", "um\r\ndois\r\n");
    let got = disk::read(&root.join("crlf.txt"));
    assert!(got.exists && !got.binary && !got.too_large);
    // O fim de linha vai como está no disco.
    assert_eq!(got.text.as_deref(), Some("um\r\ndois\r\n"));
    let version = got.version.unwrap();
    let (millis, size) = version.split_once('-').unwrap();
    assert!(millis.parse::<u128>().unwrap() > 0);
    assert_eq!(size, "10");

    fs::write(root.join("logo.png"), [0x89, b'P', b'N', b'G', 0, 1, 2]).unwrap();
    let png = disk::read(&root.join("logo.png"));
    assert!(png.binary && png.text.is_none() && png.version.is_some());
    assert_eq!(png.text_or_error(), Err(FilesError::Binary));

    fs::write(root.join("grande.txt"), vec![b'a'; 2 * 1024 * 1024 + 1]).unwrap();
    let big = disk::read(&root.join("grande.txt"));
    assert!(big.too_large && big.text.is_none());
    assert_eq!(big.text_or_error(), Err(FilesError::TooLarge));

    let gone = disk::read(&root.join("nada.txt"));
    assert!(!gone.exists && gone.version.is_none());
    assert_eq!(gone.text_or_error(), Err(FilesError::Missing));
}

#[test]
fn gravacao_confere_a_versao() {
    let (_dir, root) = sandbox();
    put(&root, "a.txt", "um\n");
    let path = root.join("a.txt");
    let opened = disk::stat(&path).unwrap();
    let saved = disk::write(&path, "um\ndois\n", &opened, false).unwrap();
    assert_eq!(fs::read_to_string(&path).unwrap(), "um\ndois\n");
    assert_eq!(disk::stat(&path).as_deref(), Some(saved.as_str()));
    // A tela ainda com a versão velha: conflito, e o disco fica.
    assert_eq!(
        disk::write(&path, "meu\n", &opened, false),
        Err(FilesError::Conflict)
    );
    assert_eq!(fs::read_to_string(&path).unwrap(), "um\ndois\n");
    disk::write(&path, "meu\n", &opened, true).unwrap();
    assert_eq!(fs::read_to_string(&path).unwrap(), "meu\n");
    fs::remove_file(&path).unwrap();
    assert_eq!(
        disk::write(&path, "x", &opened, false),
        Err(FilesError::Missing)
    );
}

// ---- árvore ----

#[test]
fn lista_pastas_primeiro_sem_git_e_sem_ignorado() {
    let (_dir, root) = sandbox();
    put(&root, ".gitignore", "build/\n*.log\n");
    put(&root, ".git/HEAD", "ref");
    put(&root, "build/out.js", "x");
    put(&root, "erro.log", "x");
    put(&root, "Zeta.md", "x");
    put(&root, "alfa.md", "x");
    put(&root, "src/b.ts", "x");
    put(&root, "Docs/c.md", "x");
    put(&root, "src/sub/d.ts", "x");
    let names: Vec<(String, bool)> = tree::list(&root, "")
        .unwrap()
        .into_iter()
        .map(|e| (e.name, e.dir))
        .collect();
    assert_eq!(
        names,
        [
            ("Docs".to_owned(), true),
            ("src".to_owned(), true),
            (".gitignore".to_owned(), false),
            ("alfa.md".to_owned(), false),
            ("Zeta.md".to_owned(), false),
        ]
    );
    let sub: Vec<String> = tree::list(&root, "src")
        .unwrap()
        .into_iter()
        .map(|e| e.name)
        .collect();
    assert_eq!(sub, ["sub", "b.ts"]);
    assert_eq!(tree::list(&root, "../"), Err(FilesError::Outside));
    let mut all = tree::files(&root);
    all.sort();
    assert_eq!(
        all,
        [
            ".gitignore",
            "Docs/c.md",
            "Zeta.md",
            "alfa.md",
            "src/b.ts",
            "src/sub/d.ts"
        ]
    );
}

#[test]
fn busca_difusa_prefere_o_nome_e_marca_os_indices() {
    let all: Vec<String> = [
        "src/checkout/cart.ts",
        "src/checkout/cart.test.ts",
        "src/catalog/art.ts",
        "README.md",
    ]
    .iter()
    .map(|s| (*s).to_owned())
    .collect();
    let found = tree::find(&all, "cart", &[], 50);
    assert_eq!(found[0].path, "src/checkout/cart.ts");
    assert_eq!(found[0].hits, [13, 14, 15, 16]);
    assert_eq!(found[1].path, "src/checkout/cart.test.ts");
    // Casa no caminho, não só no nome: "ca" de catalog e "rt" de art.
    assert!(found.iter().any(|f| f.path == "src/catalog/art.ts"));
    assert!(!found.iter().any(|f| f.path == "README.md"));
    assert_eq!(tree::find(&all, "CART", &[], 1).len(), 1);
    assert!(tree::find(&all, "zzz", &[], 50).is_empty());

    let first = vec!["README.md".to_owned(), "nao-existe.ts".to_owned()];
    let empty: Vec<String> = tree::find(&all, "", &first, 3)
        .into_iter()
        .map(|f| f.path)
        .collect();
    assert_eq!(
        empty,
        [
            "README.md",
            "src/catalog/art.ts",
            "src/checkout/cart.test.ts"
        ]
    );
}

#[test]
fn busca_no_conteudo() {
    let (_dir, root) = sandbox();
    put(&root, ".gitignore", "dist/\n");
    put(&root, "a.ts", "const subtotal = 1;\nlet Subtotal = 2;\n");
    put(&root, "b.ts", "\tsubtotal(x)\n");
    put(&root, "dist/a.js", "subtotal\n");
    fs::write(root.join("bin.dat"), b"subtotal\0").unwrap();
    let (found, truncated) = tree::search(&root, "subtotal", false, true, 500).unwrap();
    let got: Vec<(String, usize, usize)> = found
        .iter()
        .map(|m| (m.path.clone(), m.line, m.column))
        .collect();
    assert_eq!(got, [("a.ts".into(), 1, 7), ("b.ts".into(), 1, 2)]);
    assert!(!truncated);
    let (found, _) = tree::search(&root, "subtotal", false, false, 500).unwrap();
    assert_eq!(found.len(), 3);
    let (found, truncated) = tree::search(&root, "subtotal", false, false, 2).unwrap();
    assert_eq!(found.len(), 2);
    assert!(truncated);
    let (found, _) = tree::search(&root, r"^\w+ Sub", true, true, 500).unwrap();
    assert_eq!(found[0].text, "let Subtotal = 2;");
    assert!(matches!(
        tree::search(&root, "(", true, true, 500),
        Err(FilesError::Pattern(_))
    ));
    // Um "." literal não é qualquer caractere.
    let (found, _) = tree::search(&root, "l.", false, true, 500).unwrap();
    assert!(found.is_empty());
}

// ---- git ----

#[test]
fn status_em_letras_relativo_a_raiz() {
    let raw = concat!(
        "# branch.oid 4a1f\0# branch.head deck-frete\0# branch.upstream origin/deck-frete\0",
        "# branch.ab +1 -0\0",
        "1 .M N... 100644 100644 100644 aa aa app/src/a.ts\0",
        "1 A. N... 000000 100644 100644 00 bb app/src/b b.ts\0",
        "? app/novo.md\0",
        "1 .D N... 100644 100644 000000 cc cc app/velho.ts\0",
        "2 R. N... 100644 100644 100644 dd dd R100 app/c.ts\0app/c-velho.ts\0",
        "u UU N... 100644 100644 100644 100644 e1 e2 e3 app/d.ts\0",
        "1 M. N... 100644 100644 100644 ff ff fora/e.ts\0",
    );
    let (branch, head, status) = git::parse_status(raw.as_bytes(), "app/");
    assert_eq!(branch.as_deref(), Some("deck-frete"));
    assert_eq!(head.as_deref(), Some("4a1f"));
    let want: BTreeMap<String, GitStatus> = [
        ("src/a.ts", GitStatus::M),
        ("src/b b.ts", GitStatus::A),
        ("novo.md", GitStatus::A),
        ("velho.ts", GitStatus::D),
        ("c.ts", GitStatus::R),
        ("d.ts", GitStatus::C),
    ]
    .into_iter()
    .map(|(k, v)| (k.to_owned(), v))
    .collect();
    assert_eq!(status, want);
    let (branch, head, _) = git::parse_status(b"# branch.oid (initial)\0# branch.head main\0", "");
    assert_eq!((branch.as_deref(), head), (Some("main"), None));
    let (branch, head, _) = git::parse_status(b"# branch.oid 4a1f\0# branch.head (detached)\0", "");
    assert_eq!((branch, head.as_deref()), (None, Some("4a1f")));
}

fn quiet_git() -> Git {
    Git::new(
        std::env::vars_os()
            .filter(|(k, _)| !k.to_string_lossy().starts_with("GIT_"))
            .collect(),
    )
}

#[test]
fn git_de_verdade_numa_subpasta() {
    let (_dir, root) = sandbox();
    let g = quiet_git();
    let run = |args: &[&str]| g.run(args, &root).unwrap();
    run(&["init", "-q", "-b", "main", "."]);
    run(&["config", "user.email", "Eu@Egeon"]);
    run(&["config", "user.name", "Eu"]);
    put(&root, "app/a.txt", "um\n");
    put(&root, "outro/b.txt", "x\n");
    run(&["add", "-A"]);
    run(&["commit", "-qm", "primeiro"]);
    put(&root, "app/a.txt", "um\ndois\n");
    put(&root, "app/novo.txt", "n\n");
    put(&root, "outro/b.txt", "y\n");
    put(&root, "app/gerado/fundo/x.txt", "x\n");
    put(&root, "solta/c.txt", "c\n");

    let app = root.join("app");
    let snap = git::status(&g, &app, None);
    assert_eq!(snap.prefix.as_deref(), Some("app/"));
    // Com o prefixo já sabido, o mesmo resultado sem perguntar de novo.
    assert_eq!(git::status(&g, &app, snap.prefix.clone()), snap);
    assert!(snap.repo);
    assert_eq!(snap.branch.as_deref(), Some("main"));
    assert!(snap.head.is_some());
    let keys: Vec<(&str, GitStatus)> = snap.status.iter().map(|(k, v)| (k.as_str(), *v)).collect();
    assert_eq!(
        keys,
        [
            ("a.txt", GitStatus::M),
            ("gerado/", GitStatus::A),
            ("novo.txt", GitStatus::A)
        ]
    );
    // A bancada que é ela mesma pasta nova vê os arquivos um a um.
    let loose = git::status(&g, &root.join("solta"), None);
    let keys: Vec<&str> = loose.status.keys().map(String::as_str).collect();
    assert_eq!(
        (loose.prefix.as_deref(), keys),
        (Some("solta/"), vec!["c.txt"])
    );
    assert!(git::last_commit_at(&g, &app, "a.txt").is_some());
    assert_eq!(git::last_commit_at(&g, &app, "novo.txt"), None);
    let log = git::log(&g, &app, "a.txt");
    assert_eq!(log.len(), 1);
    let FileHistory::Commit {
        author,
        mine,
        subject,
        ..
    } = &log[0].1
    else {
        panic!("{log:?}");
    };
    assert_eq!(
        (author.as_str(), *mine, subject.as_str()),
        ("Eu", true, "primeiro")
    );

    let (_out, plain) = sandbox();
    let none = git::status(&g, &plain, None);
    assert!(!none.repo && none.branch.is_none() && none.status.is_empty());
}

#[test]
fn pasta_nova_vale_para_tudo_dentro() {
    let status = BTreeMap::from([
        ("gerado/".to_owned(), GitStatus::A),
        ("gerado/fundo/".to_owned(), GitStatus::A),
        ("a.txt".to_owned(), GitStatus::M),
    ]);
    assert_eq!(git::status_of(&status, "a.txt"), Some(GitStatus::M));
    assert_eq!(git::status_of(&status, "gerado/x.ts"), Some(GitStatus::A));
    assert_eq!(
        git::status_of(&status, "gerado/fundo/y/z.ts"),
        Some(GitStatus::A)
    );
    assert_eq!(git::status_of(&status, "geradox/y.ts"), None);
    assert_eq!(git::status_of(&status, "b.txt"), None);
    // O pendente do arquivo criado na pasta nova sai pela letra da pasta, e só
    // depois de datado.
    let commits = HashMap::from([
        ("gerado/x.ts".to_owned(), None),
        ("a.txt".to_owned(), None),
        ("limpo.txt".to_owned(), None),
    ]);
    let want = BTreeMap::from([
        ("a.txt".to_owned(), GitStatus::M),
        ("gerado/x.ts".to_owned(), GitStatus::A),
    ]);
    assert_eq!(git::dated(&status, &commits), want);
}

// ---- atribuição ----

#[test]
fn linhas_ancoradas_pelo_conteudo_a_mais_nova_vence() {
    let claude = [
        turn(
            "u1",
            0,
            vec![edit(
                "/repo/src/a.ts",
                &[
                    "@@ -1,2 +1,3 @@",
                    " import x",
                    "-let a = 1",
                    "+let a = 2",
                    "+let b = 3",
                ],
            )],
        ),
        turn("u3", 20, vec![read("/repo/src/a.ts")]),
    ];
    let revisor = [turn(
        "u2",
        10,
        vec![edit(
            "/repo/src/a.ts",
            &["-let b = 9", "+let b = 3", " fim", "+  "],
        )],
    )];
    let agents = vec![
        AgentTurns {
            node: node("claude"),
            turns: claude.iter().collect(),
            live: None,
            working: false,
        },
        AgentTurns {
            node: node("revisor"),
            turns: revisor.iter().collect(),
            live: None,
            working: false,
        },
    ];
    let touches = attribution::touches(&agents, &roots());
    // Alguém pôs duas linhas no topo depois: o trecho anda junto.
    let text = "// novo\n// topo\nimport x\nlet a = 2\nlet b = 3  \nfim\n";
    let file = attribution::file(&touches, "src/a.ts", Some(text));
    assert_eq!(
        file.lines,
        [
            LineOwner {
                from: 4,
                to: 4,
                node: node("claude")
            },
            LineOwner {
                from: 5,
                to: 5,
                node: node("revisor")
            },
        ]
    );
    let last = file.last.unwrap();
    assert_eq!((last.node, last.kind), (node("claude"), TouchKind::Read));
    assert_eq!(file.locked_by, None);
    let kinds: Vec<String> = file
        .history
        .iter()
        .map(|(_, h)| match h {
            FileHistory::Edit { node, from, to, .. } => format!("edit {node} {from:?} {to:?}"),
            FileHistory::Read { node, message, .. } => {
                format!("read {node} {}", message.as_deref().unwrap_or(""))
            }
            FileHistory::Commit { .. } => "commit".into(),
        })
        .collect();
    assert_eq!(
        kinds,
        [
            "read claude r|u3",
            // O bloco só de espaço não se procura.
            "edit revisor Some(5) Some(5)",
            "edit claude Some(4) Some(5)",
        ]
    );
}

/// Bloco genérico: `}` sozinho não pinta nada, e o `return` que se repete
/// fica onde o `@@` o pôs, não no primeiro do arquivo.
#[test]
fn bloco_generico_fica_perto_do_cabecalho() {
    let text = "fn a() {\n    return x;\n}\n\nfn b() {\n    let y = 1;\n    return x;\n}\n";
    let claude = [turn(
        "u1",
        0,
        vec![
            edit(
                "/repo/src/a.rs",
                &[
                    "@@ -5,3 +5,4 @@",
                    " fn b() {",
                    "     let y = 1;",
                    "+    return x;",
                    " }",
                ],
            ),
            edit("/repo/src/a.rs", &["@@ -1,2 +1,3 @@", " fn a() {", "+}"]),
        ],
    )];
    let agents = vec![AgentTurns {
        node: node("claude"),
        turns: claude.iter().collect(),
        live: None,
        working: false,
    }];
    let touches = attribution::touches(&agents, &roots());
    let got = attribution::file(&touches, "src/a.rs", Some(text));
    let lines: Vec<(usize, usize)> = got.lines.iter().map(|l| (l.from, l.to)).collect();
    assert_eq!(lines, [(7, 7)]);
}

#[test]
fn write_marca_tudo_e_trecho_reescrito_nao_marca() {
    let turns = [
        turn("u1", 0, vec![write("/repo/n.md")]),
        turn("u2", 10, vec![edit("/repo/n.md", &["+sumiu daqui"])]),
    ];
    let agents = vec![AgentTurns {
        node: node("codex"),
        turns: turns.iter().collect(),
        live: None,
        working: false,
    }];
    let touches = attribution::touches(&agents, &roots());
    let file = attribution::file(&touches, "n.md", Some("a\nb\nc"));
    assert_eq!(
        file.lines,
        [LineOwner {
            from: 1,
            to: 3,
            node: node("codex")
        }]
    );
    let FileHistory::Edit { from, to, .. } = &file.history[0].1 else {
        panic!();
    };
    assert_eq!((*from, *to), (None, None));
    // Arquivo apagado: nada a marcar, mas a história fica.
    let gone = attribution::file(&touches, "n.md", None);
    assert!(gone.lines.is_empty());
    assert_eq!(gone.history.len(), 2);
}

#[test]
fn trava_so_no_turno_em_curso() {
    let live = turn(
        "u9",
        30,
        vec![edit("/repo/a.ts", &["+x"]), read("/repo/b.ts")],
    );
    let agents = |working| {
        vec![AgentTurns {
            node: node("claude"),
            turns: Vec::new(),
            live: Some(&live),
            working,
        }]
    };
    let busy = agents(true);
    let touches = attribution::touches(&busy, &roots());
    assert_eq!(
        attribution::file(&touches, "a.ts", Some("x\n")).locked_by,
        Some(node("claude"))
    );
    // Só leu: não trava.
    assert_eq!(
        attribution::file(&touches, "b.ts", Some("")).locked_by,
        None
    );
    let done = agents(false);
    let touches = attribution::touches(&done, &roots());
    assert_eq!(
        attribution::file(&touches, "a.ts", Some("x\n")).locked_by,
        None
    );
}

#[test]
fn mudancas_pendentes_leitores_e_quem_tocou() {
    let claude = [
        turn(
            "u1",
            0,
            vec![
                edit("/repo/cart.ts", &["-a", "+b", "+c"]),
                edit("/repo/velho.ts", &["+x"]),
            ],
        ),
        turn(
            "u2",
            100,
            vec![
                edit("/repo/cart.ts", &["+d"]),
                edit("/repo/test.ts", &["+t"]),
            ],
        ),
        // Passo que falhou não conta; caminho fora da raiz também não.
        turn("u3", 110, {
            let mut failed = edit("/repo/falhou.ts", &["+f"]);
            failed.is_error = true;
            vec![failed, edit("/fora/z.ts", &["+z"])]
        }),
    ];
    let codex = [turn("c1", 50, vec![edit("/repo/README.md", &["+r", "+s"])])];
    let revisor = [turn(
        "r1",
        200,
        vec![
            read("/repo/types.ts"),
            read("/repo/cart.ts"),
            read("/repo/types.ts"),
        ],
    )];
    let agents = vec![
        AgentTurns {
            node: node("claude"),
            turns: claude.iter().collect(),
            live: None,
            working: false,
        },
        AgentTurns {
            node: node("codex"),
            turns: codex.iter().collect(),
            live: None,
            working: false,
        },
        AgentTurns {
            node: node("revisor"),
            turns: revisor.iter().collect(),
            live: None,
            working: false,
        },
    ];
    let touches = attribution::touches(&agents, &roots());
    let status: BTreeMap<String, GitStatus> = [
        ("cart.ts", GitStatus::M),
        ("test.ts", GitStatus::A),
        ("README.md", GitStatus::M),
    ]
    .into_iter()
    .map(|(k, v)| (k.to_owned(), v))
    .collect();
    // O cart.ts foi commitado entre as duas edições do claude.
    let commits = HashMap::from([("cart.ts".to_owned(), at(50))]);
    let got = attribution::bench(&touches, &status, &commits);
    type Summary = Vec<(String, Vec<(String, usize, usize)>)>;
    let changes: Summary = got
        .changes
        .iter()
        .map(|c| {
            (
                c.node.to_string(),
                c.files
                    .iter()
                    .map(|f| (f.path.clone(), f.added, f.removed))
                    .collect(),
            )
        })
        .collect();
    assert_eq!(
        changes,
        [
            (
                "claude".to_owned(),
                vec![("test.ts".to_owned(), 1, 0), ("cart.ts".to_owned(), 1, 0)]
            ),
            ("codex".to_owned(), vec![("README.md".to_owned(), 2, 0)]),
        ]
    );
    assert_eq!(got.changes[0].files[0].at, "2027-01-15T08:01:41.000Z");
    assert_eq!(got.read_only.len(), 1);
    assert_eq!(got.read_only[0].node, node("revisor"));
    assert_eq!(got.read_only[0].files, ["types.ts", "cart.ts"]);
    assert_eq!(got.touched["cart.ts"], [node("revisor"), node("claude")]);
    assert_eq!(got.touched["velho.ts"], [node("claude")]);
    assert!(!got.touched.contains_key("falhou.ts"));
    assert!(!got.touched.keys().any(|k| k.contains("z.ts")));
}

#[test]
fn raiz_pelo_caminho_dado_ou_pelo_real() {
    let roots = Roots(vec!["/var/x/repo".into(), "/private/var/x/repo".into()]);
    assert_eq!(
        roots.relative("/var/x/repo/a/b.ts").as_deref(),
        Some("a/b.ts")
    );
    assert_eq!(
        roots.relative("/private/var/x/repo/./a/../c.ts").as_deref(),
        Some("c.ts")
    );
    assert_eq!(roots.relative("/var/x/repo2/a.ts"), None);
    assert_eq!(roots.relative("/var/x/repo"), None);
}

// ---- símbolos, citação, linguagem e layout ----

#[test]
fn simbolos_por_linguagem() {
    let rust = "pub struct Cart {\n}\nimpl Cart {\n    pub fn subtotal(&self) -> u32 {\n    }\n}\nconst MAX_ITEMS: usize = 3;\npub(crate) async fn carregar() {}\n// fn comentada()\n";
    let got: Vec<(String, SymbolKind, usize)> = symbols::symbols("rust", rust)
        .into_iter()
        .map(|s| (s.name, s.kind, s.line))
        .collect();
    assert_eq!(
        got,
        [
            ("Cart".into(), SymbolKind::Type, 1),
            ("subtotal".into(), SymbolKind::Method, 4),
            ("MAX_ITEMS".into(), SymbolKind::Const, 7),
            ("carregar".into(), SymbolKind::Function, 8),
        ]
    );

    let ts = "export const MAX = 3;\nexport class Cart {\n  subtotal(): Money {\n    if (x) {\n    }\n  }\n}\nexport type CartItem = {};\nexport function emptyCart() {}\nexport const sum = (a: number) => a;\n";
    let got: Vec<(String, SymbolKind)> = symbols::symbols("typescript", ts)
        .into_iter()
        .map(|s| (s.name, s.kind))
        .collect();
    assert_eq!(
        got,
        [
            ("MAX".into(), SymbolKind::Const),
            ("Cart".into(), SymbolKind::Class),
            ("subtotal".into(), SymbolKind::Method),
            ("CartItem".into(), SymbolKind::Type),
            ("emptyCart".into(), SymbolKind::Function),
            ("sum".into(), SymbolKind::Function),
        ]
    );

    let py = "MAX = 3\nclass Cart:\n    def total(self):\n        pass\ndef vazio():\n    pass\n";
    let got: Vec<(String, SymbolKind)> = symbols::symbols("python", py)
        .into_iter()
        .map(|s| (s.name, s.kind))
        .collect();
    assert_eq!(
        got,
        [
            ("MAX".into(), SymbolKind::Const),
            ("Cart".into(), SymbolKind::Class),
            ("total".into(), SymbolKind::Method),
            ("vazio".into(), SymbolKind::Function),
        ]
    );

    let dart = "const kMax = 3;\nclass CartPage extends StatelessWidget {\n  Widget build(BuildContext context) {\n    return Foo(\n      a: setState(() {\n    );\n  }\n}\nvoid main() {\n}\n";
    let got: Vec<(String, SymbolKind)> = symbols::symbols("dart", dart)
        .into_iter()
        .map(|s| (s.name, s.kind))
        .collect();
    assert_eq!(
        got,
        [
            ("kMax".into(), SymbolKind::Const),
            ("CartPage".into(), SymbolKind::Class),
            ("build".into(), SymbolKind::Method),
            ("main".into(), SymbolKind::Function),
        ]
    );
    let md = "# Egeon\nTexto\n## Instalar ##\n```sh\n# não é título\n```\n### Linux\n#sem-espaco\n    # indentado demais\n";
    let got: Vec<(String, SymbolKind, usize)> = symbols::symbols("markdown", md)
        .into_iter()
        .map(|s| (s.name, s.kind, s.line))
        .collect();
    assert_eq!(
        got,
        [
            ("Egeon".into(), SymbolKind::Class, 1),
            ("Instalar".into(), SymbolKind::Class, 3),
            ("Linux".into(), SymbolKind::Function, 7),
        ]
    );

    let css = "/* .comentado {\n} */\n:root {\n  --cor: red;\n}\n.card, .card--ativo {\n  color: red;\n}\n@media (max-width: 600px) {\n  .card {\n  }\n}\nbody > main {}\n";
    let got: Vec<(String, usize)> = symbols::symbols("css", css)
        .into_iter()
        .map(|s| (s.name, s.line))
        .collect();
    assert_eq!(
        got,
        [
            (":root".into(), 3),
            (".card, .card--ativo".into(), 6),
            ("body > main".into(), 13),
        ]
    );

    let html = "<main id=\"topo\">\n  <a href=\"#x\" ID='rodape'>a</a><p id=\"p1\"></p>\n  <div data-id=\"nao\">\n";
    let got: Vec<(String, SymbolKind, usize)> = symbols::symbols("html", html)
        .into_iter()
        .map(|s| (s.name, s.kind, s.line))
        .collect();
    assert_eq!(
        got,
        [
            ("topo".into(), SymbolKind::Const, 1),
            ("rodape".into(), SymbolKind::Const, 2),
            ("p1".into(), SymbolKind::Const, 2),
        ]
    );
}

#[test]
fn citacao_com_o_trecho_e_a_linguagem() {
    let text = "a\nb\nlet x = 1;\nlet y = 2;\nc\n";
    assert_eq!(
        service::quote_block("src/checkout/cart.ts", 3, 4, text),
        "Em `src/checkout/cart.ts` (linhas 3–4):\n```typescript\nlet x = 1;\nlet y = 2;\n```"
    );
    assert_eq!(
        service::quote_block("notas.txt", 2, 2, "a\r\nb\r\n"),
        "Em `notas.txt` (linha 2):\n```\nb\n```"
    );
    assert_eq!(
        service::quote_block("README.md", 1, 1, "```sh\n"),
        "Em `README.md` (linha 1):\n````markdown\n```sh\n````"
    );
    let blocks = vec!["A".to_owned(), "B".to_owned()];
    assert_eq!(service::with_quotes(&blocks, "isto"), "A\n\nB\n\nisto");
    assert_eq!(service::with_quotes(&blocks, " "), "A\n\nB");
    assert_eq!(service::with_quotes(&[], "isto"), "isto");
}

#[test]
fn citacao_com_comentario_e_trecho_da_previa() {
    let file = service::quote_block("a.md", 1, 1, "frete\n");
    assert_eq!(
        service::cited(Some(file.clone()), None, Some("  grátis?  ")).as_deref(),
        Some("Em `a.md` (linha 1):\n```markdown\nfrete\n```\n\ngrátis?")
    );
    assert_eq!(
        service::cited(None, Some(("<b>```</b>\n", "html; rm")), Some(" ")).as_deref(),
        Some("Na prévia web:\n````htmlrm\n<b>```</b>\n````")
    );
    assert_eq!(
        service::cited(Some(file), Some(("<b>", "html")), None).as_deref(),
        Some("Em `a.md` (linha 1):\n```markdown\nfrete\n```\n\nNa prévia web:\n```html\n<b>\n```")
    );
    assert_eq!(
        service::cited(None, Some(("# a.md\n-x\n+y", "diff")), None).as_deref(),
        Some("Neste diff:\n```diff\n# a.md\n-x\n+y\n```")
    );
    assert_eq!(
        service::cited(None, Some((" \n", "html")), Some("só isso")),
        None
    );
    // Tudo nos comentários: o texto vazio não deixa linha sobrando.
    let blocks = vec!["A\n\nc1".to_owned(), "B\n\nc2".to_owned()];
    assert_eq!(service::with_quotes(&blocks, ""), "A\n\nc1\n\nB\n\nc2");
}

#[test]
fn linguagem_pela_extensao() {
    let cases = [
        ("lib/main.dart", "dart"),
        ("src/a.rs", "rust"),
        ("a.TSX", "typescript"),
        ("a.mjs", "javascript"),
        ("Cargo.lock", "toml"),
        ("a.yml", "yaml"),
        ("README.md", "markdown"),
        ("x.hpp", "cpp"),
        ("x.h", "c"),
        ("run.sh", "shell"),
        (".zshrc", "shell"),
        ("Makefile", "plaintext"),
        ("logo.png", "plaintext"),
    ];
    for (path, want) in cases {
        assert_eq!(language_of(path), want, "{path}");
    }
}

#[test]
fn link_local_abre_na_previa_do_grupo_em_foco() {
    for url in [
        "http://localhost:5173/",
        "https://127.0.0.1:8443/x?y",
        "http://0.0.0.0",
        "HTTP://LOCALHOST:3000",
        "http://user@localhost:80/a",
    ] {
        assert!(model::local_url(url), "{url}");
    }
    for url in [
        "https://egeon.dev/",
        "http://localhost.evil.com/",
        "http://evil.com/?h=localhost",
        "ftp://localhost/",
        "localhost:3000",
        "http://localhost@evil.com/",
    ] {
        assert!(!model::local_url(url), "{url}");
    }
    let layout = EditorLayout {
        focused: 1,
        groups: vec![
            EditorGroup::default(),
            EditorGroup {
                tabs: vec!["a.ts".into()],
                active: Some("a.ts".into()),
            },
        ],
        ..EditorLayout::default()
    }
    .open_tab("http://localhost:5173/", "front");
    assert!(layout.side);
    assert_eq!(layout.groups[1].tabs, ["a.ts", "http://localhost:5173/"]);
    assert_eq!(
        layout.groups[1].active.as_deref(),
        Some("http://localhost:5173/")
    );
    assert_eq!(layout.opened_by["http://localhost:5173/"], "front");
    // De novo, por outro terminal: a aba é a mesma, e quem abriu é o último.
    let again = layout.open_tab("http://localhost:5173/", "back");
    assert_eq!(again.groups[1].tabs.len(), 2);
    assert_eq!(again.opened_by["http://localhost:5173/"], "back");

    // Aberta em outro grupo: ativa lá e o foco vai para ele, sem duplicar.
    let split = EditorLayout {
        focused: 0,
        ..again
    }
    .open_tab("a.ts", "front");
    assert_eq!(split.focused, 1);
    assert!(split.groups[0].tabs.is_empty());
    assert_eq!(split.groups[1].tabs, ["a.ts", "http://localhost:5173/"]);
    assert_eq!(split.groups[1].active.as_deref(), Some("a.ts"));
    assert_eq!(split.opened_by["a.ts"], "front");
}

/// O `egeon preview` abre na janela de prévia (decisão 101): os grupos do
/// editor ficam como estavam.
#[test]
fn a_previa_do_agente_abre_na_janela_a_parte() {
    let editor = EditorLayout {
        groups: vec![EditorGroup {
            tabs: vec!["a.ts".into(), "preview:docs/b.md".into()],
            active: Some("a.ts".into()),
        }],
        ..EditorLayout::default()
    };
    let opened = editor
        .clone()
        .open_preview("preview:docs/b.md", "claude")
        .open_preview("http://localhost:5173/", "front");
    assert!(!opened.side, "a prévia não abre o painel Arquivos");
    assert_eq!(opened.pane, EditorPane::Preview);
    assert_eq!(opened.groups, editor.groups);
    assert_eq!(
        opened.preview.tabs,
        ["preview:docs/b.md", "http://localhost:5173/"]
    );
    assert_eq!(
        opened.preview.active.as_deref(),
        Some("http://localhost:5173/")
    );
    assert_eq!(opened.opened_by["preview:docs/b.md"], "claude");

    // A que já está na janela só fica ativa, sem repetir.
    let again = opened.open_preview("preview:docs/b.md", "claude");
    assert_eq!(again.preview.tabs.len(), 2);
    assert_eq!(again.preview.active.as_deref(), Some("preview:docs/b.md"));

    // Sem abas na janela, o painel mostra o editor; `pane` desconhecido também.
    let mut empty = again.clone();
    empty.preview = PreviewTabs::default();
    assert_eq!(empty.normalized().pane, EditorPane::Editor);
    let read: EditorLayout = serde_json::from_str(
        r#"{"pane": "mosaico", "preview": {"tabs": ["a.md"], "active": "a.md"}}"#,
    )
    .unwrap();
    assert_eq!(read.pane, EditorPane::Editor);
    assert_eq!(read.preview.tabs, ["a.md"]);

    // Gravado e lido de volta, igual.
    let back: EditorLayout = serde_json::from_value(serde_json::to_value(&again).unwrap()).unwrap();
    assert_eq!(back, again);
    let value = serde_json::to_value(&again).unwrap();
    assert_eq!(value["pane"], "preview");
    assert_eq!(
        value["preview"],
        serde_json::json!({"tabs": ["preview:docs/b.md", "http://localhost:5173/"],
            "active": "preview:docs/b.md"})
    );
}

/// O × da prévia no celular (decisão 152): o mesmo que o da janela.
#[test]
fn fechar_a_aba_da_previa_mostra_a_vizinha_e_a_ultima_fecha_a_janela() {
    let (a, b, c) = ("preview:a.md", "preview:b.md", "http://localhost:5173/");
    let open = EditorLayout::default()
        .open_tab(a, "back")
        .open_preview(a, "claude")
        .open_preview(b, "claude")
        .open_preview(c, "front")
        .open_preview(b, "claude");
    let shown = |l: &EditorLayout| l.preview.active.clone();

    let other = open.clone().close_preview(a);
    assert_eq!(other.preview.tabs, [b, c]);
    assert_eq!(shown(&other).as_deref(), Some(b), "a que se lê fica");
    assert_eq!(other.groups, open.groups, "a do editor é outra aba");
    assert_eq!(other.opened_by[a], open.opened_by[a]);

    let next = open.clone().close_preview(b);
    assert_eq!(shown(&next).as_deref(), Some(c), "a vizinha da direita");
    assert!(!next.opened_by.contains_key(b));
    let last = next.clone().close_preview(c);
    assert_eq!(shown(&last).as_deref(), Some(a), "a do fim volta uma");

    let none = last.close_preview(a);
    assert!(none.preview.tabs.is_empty());
    assert_eq!(none.preview.active, None);
    assert_eq!(none.pane, EditorPane::Editor);
    assert!(none.side, "o painel Arquivos não é dela");
    assert_eq!(open.clone().close_preview("preview:nada.md"), open);
}

#[test]
fn layout_aparado_e_editor_ilegivel_vira_ausente() {
    let layout = EditorLayout {
        side: true,
        side_width: -3.0,
        focused: 7,
        history: false,
        groups: vec![
            EditorGroup {
                tabs: vec!["a".into(), "a".into(), "".into(), "b".into()],
                active: Some("z".into()),
            },
            EditorGroup::default(),
            EditorGroup::default(),
        ],
        opened_by: BTreeMap::from([
            ("b".to_owned(), "claude".to_owned()),
            ("sumiu".to_owned(), "claude".to_owned()),
            ("a".to_owned(), String::new()),
            ("c".to_owned(), "sh".to_owned()),
        ]),
        pane: EditorPane::Preview,
        preview_width: 560.0,
        preview: PreviewTabs {
            tabs: vec!["c".into(), "".into(), "c".into()],
            active: Some("z".into()),
        },
    }
    .normalized();
    // "Quem abriu" só das abas que ficaram, no editor ou na janela de prévia.
    assert_eq!(
        layout.opened_by,
        BTreeMap::from([
            ("b".to_owned(), "claude".to_owned()),
            ("c".to_owned(), "sh".to_owned()),
        ])
    );
    assert_eq!(layout.preview.tabs, ["c"]);
    assert_eq!(layout.preview.active.as_deref(), Some("c"));
    assert_eq!(layout.pane, EditorPane::Preview);
    assert_eq!(layout.groups.len(), 2);
    assert_eq!(layout.focused, 1);
    assert_eq!(layout.side_width, 760.0);
    assert_eq!(layout.groups[0].tabs, ["a", "b"]);
    assert_eq!(layout.groups[0].active.as_deref(), Some("a"));
    assert_eq!(layout.groups[1].active, None);
    assert_eq!(layout.open_tabs(), ["a", "b"]);
    assert_eq!(
        EditorLayout {
            groups: Vec::new(),
            ..EditorLayout::default()
        }
        .normalized()
        .groups
        .len(),
        1
    );

    // As três espécies de aba (decisão 98); a que não se lê cai fora sozinha.
    let tabs = [
        "src/a.ts",
        "preview:docs/spec.md",
        "http://localhost:5173/",
        "HTTPS://exemplo.dev/x?y=1",
        "preview:../fora.md",
        "../fora.ts",
        "/etc/passwd",
        "C:/x.txt",
        "c:x.txt",
        "preview:",
        "http://",
        "ftp://x",
        "http://a b",
        "notas:velhas.txt",
    ];
    let layout = EditorLayout {
        groups: vec![EditorGroup {
            tabs: tabs.iter().map(|t| (*t).to_owned()).collect(),
            active: Some("../fora.ts".into()),
        }],
        ..EditorLayout::default()
    }
    .normalized();
    assert_eq!(
        layout.groups[0].tabs,
        [
            "src/a.ts",
            "preview:docs/spec.md",
            "http://localhost:5173/",
            "HTTPS://exemplo.dev/x?y=1",
            "notas:velhas.txt"
        ]
    );
    assert_eq!(layout.groups[0].active.as_deref(), Some("src/a.ts"));
    assert_eq!(
        Tab::of("preview:docs/spec.md"),
        Some(Tab::Preview("docs/spec.md"))
    );
    assert_eq!(
        Tab::of(&format!("http://x/{}", "a".repeat(3000))),
        None,
        "URL grande demais"
    );
    // O ⌘P vê os arquivos: a prévia pelo dela, sem repetir; a web some.
    let layout = EditorLayout {
        groups: vec![EditorGroup {
            tabs: vec![
                "preview:docs/spec.md".into(),
                "docs/spec.md".into(),
                "http://localhost:5173/".into(),
            ],
            active: Some("http://localhost:5173/".into()),
        }],
        ..EditorLayout::default()
    };
    assert_eq!(layout.open_tabs(), ["docs/spec.md"]);

    use crate::features::workbench::model::WorkbenchConfig;
    let bench: WorkbenchConfig =
        serde_json::from_str(r#"{"name":"a","path":"/t","editor":{"groups":"lixo"}}"#).unwrap();
    assert_eq!(bench.editor, None);
    let bench: WorkbenchConfig = serde_json::from_str(
        r#"{"name":"a","path":"/t","editor":{"side":true,"sideWidth":900,"groups":[{"tabs":["x.ts"],"active":"x.ts"}]}}"#,
    )
    .unwrap();
    let editor = bench.editor.clone().unwrap();
    assert!(editor.side);
    assert_eq!(editor.groups[0].active.as_deref(), Some("x.ts"));
    let saved = serde_json::to_value(&bench).unwrap();
    assert_eq!(saved["editor"]["sideWidth"], 900.0);
    let plain: WorkbenchConfig = serde_json::from_str(r#"{"name":"a","path":"/t"}"#).unwrap();
    assert!(
        serde_json::to_value(&plain)
            .unwrap()
            .get("editor")
            .is_none()
    );
}
