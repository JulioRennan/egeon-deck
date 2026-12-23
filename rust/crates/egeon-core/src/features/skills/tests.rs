use std::fs;
use std::io;
use std::path::Path;

use super::model::*;
use super::service::*;
use super::store::Library;
use crate::features::agent::store::default_profiles;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::skills::{Delivery, SkillNodeKind, SkillOrigin, SkillSource};

fn md(text: &str) -> Vec<SkillFile> {
    vec![SkillFile {
        path: SKILL_FILE.into(),
        text: text.into(),
    }]
}

fn name(raw: &str) -> SkillName {
    SkillName::new(raw).unwrap()
}

fn library(dir: &Path) -> Library {
    Library::new(dir.join("skills"))
}

fn save(lib: &Library, n: &str, global: bool) {
    lib.save(
        &name(n),
        None,
        &format!("sobre {n}"),
        global,
        &md("# corpo\n"),
    )
    .unwrap();
}

fn agent(id: &str) -> NodeConfig {
    let mut node = NodeConfig::new(NodeKind::Agent, id);
    node.agent = Some("claude".into());
    node
}

fn bench(nodes: Vec<NodeConfig>) -> WorkbenchConfig {
    let mut b = WorkbenchConfig::new("deck", "/nao/existe", nodes);
    b.id = "wb1".into();
    b
}

fn names(list: &[EffectiveSkill]) -> Vec<(&str, SkillOrigin)> {
    list.iter().map(|e| (e.name.as_str(), e.from)).collect()
}

use crate::protocol::skills::EffectiveSkill;

#[test]
fn nome_segue_a_regra_do_cli() {
    for ok in ["a", "revisao-de-pr", "0x", &"a".repeat(64)] {
        assert!(SkillName::new(ok).is_ok(), "{ok}");
    }
    for bad in ["", "-a", "A", "com espaço", "a_b", "ç", &"a".repeat(65)] {
        assert!(SkillName::new(bad).is_err(), "{bad}");
    }
}

#[test]
fn frontmatter_escrito_e_lido() {
    let text = render_skill(&name("x"), "usa: quando # houver", "corpo\n");
    let parsed = parse_skill(&text);
    assert_eq!(parsed.name.as_deref(), Some("x"));
    assert_eq!(parsed.description.as_deref(), Some("usa: quando # houver"));
    assert_eq!(parsed.body, "corpo\n");

    let block = "---\nname: y\ndescription: >\n  linha um\n  linha dois\nother: 1\n---\ncorpo";
    assert_eq!(
        parse_skill(block).description.as_deref(),
        Some("linha um linha dois")
    );
    let quoted = "---\ndescription: 'it''s'\n---\n";
    assert_eq!(parse_skill(quoted).description.as_deref(), Some("it's"));
    assert_eq!(parse_skill("sem frontmatter").body, "sem frontmatter");
}

#[test]
fn biblioteca_cria_le_edita_e_recusa_repetida() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    let files = vec![
        SkillFile {
            path: SKILL_FILE.into(),
            text: "Siga o checklist.md.\n".into(),
        },
        SkillFile {
            path: "ref/checklist.md".into(),
            text: "- testes\n".into(),
        },
    ];
    lib.save(&name("revisao"), None, "Revisa PR", true, &files)
        .unwrap();
    let written = fs::read_to_string(lib.folder("revisao").join(SKILL_FILE)).unwrap();
    assert!(written.starts_with("---\nname: revisao\ndescription: \"Revisa PR\"\n---\n"));
    let (description, read) = lib.read("revisao").unwrap();
    assert_eq!(description, "Revisa PR");
    assert_eq!(read, files);
    assert!(lib.is_global("revisao"));

    assert_eq!(
        lib.save(&name("revisao"), None, "x", false, &md("")),
        Err(SkillsError::Exists("revisao".into()))
    );
    // Editar com a lista nova: o arquivo que não veio sai.
    lib.save(&name("revisao"), Some("revisao"), "Nova", false, &md("só"))
        .unwrap();
    let (description, read) = lib.read("revisao").unwrap();
    assert_eq!(description, "Nova");
    assert_eq!(read, md("só"));
    assert!(!lib.folder("revisao").join("ref").exists());
    assert!(!lib.is_global("revisao"));

    let bad = vec![SkillFile {
        path: "../fora.md".into(),
        text: String::new(),
    }];
    assert!(matches!(
        lib.save(&name("outra"), None, "", false, &bad),
        Err(SkillsError::FilePath(_))
    ));
    assert_eq!(
        lib.read("nada").unwrap_err().to_string(),
        "skill desconhecida 'nada'"
    );
}

#[test]
fn renomear_leva_os_vinculos_e_apagar_tira() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "velha", true);
    save(&lib, "outra", false);
    let mut node = agent("claude");
    node.skills.linked.push("velha".into());
    let mut b = bench(vec![node]);
    b.skills.off.push("velha".into());
    let mut benches = vec![b];

    assert_eq!(
        lib.save(&name("outra"), Some("velha"), "", true, &md("")),
        Err(SkillsError::Exists("outra".into()))
    );
    lib.save(&name("nova"), Some("velha"), "d", true, &md("x"))
        .unwrap();
    assert!(!lib.exists("velha"));
    assert!(lib.is_global("nova") && !lib.is_global("velha"));
    assert!(rename_everywhere(&mut benches, "velha", "nova"));
    assert_eq!(benches[0].skills.off, ["nova"]);
    assert_eq!(benches[0].nodes[0].skills.linked, ["nova"]);

    lib.delete("nova").unwrap();
    assert!(remove_everywhere(&mut benches, "nova"));
    assert!(benches[0].skills.is_empty() && benches[0].nodes[0].skills.is_empty());
    assert!(lib.index().global.is_empty());
    assert_eq!(lib.delete("nova"), Err(SkillsError::Unknown("nova".into())));
}

#[test]
fn o_item_e_a_cor_seguem_a_skill_e_saem_com_ela() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "a", false);
    let look = SkillLook {
        item: "lupa".into(),
        color: "sand".into(),
    };
    assert_eq!(
        lib.set_look("nao-existe", look.clone()),
        Err(SkillsError::Unknown("nao-existe".into()))
    );
    lib.set_look("a", look.clone()).unwrap();
    // Editar não mexe neles; renomear leva.
    lib.save(&name("a"), Some("a"), "d", true, &md("x"))
        .unwrap();
    lib.save(&name("b"), Some("a"), "d", true, &md("x"))
        .unwrap();
    assert_eq!(lib.index().looks.get("b"), Some(&look));
    assert_eq!(lib.index().looks.len(), 1);
    assert!(lib.is_global("b"));
    lib.delete("b").unwrap();
    assert!(lib.index().looks.is_empty());
}

#[test]
fn library_json_de_antes_dos_itens_abre() {
    let index: LibraryIndex = serde_json::from_str(r#"{"global":["a"]}"#).unwrap();
    assert_eq!(index.global, ["a"]);
    assert!(index.looks.is_empty());
}

#[test]
fn o_que_vale_e_globais_menos_off_mais_vinculos() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    for (n, g) in [
        ("g1", true),
        ("g2", true),
        ("g3", true),
        ("b", false),
        ("n", false),
    ] {
        save(&lib, n, g);
    }
    let catalog = Catalog::load(&lib);
    let bench_links = SkillLinks {
        linked: vec!["b".into(), "sumiu".into()],
        off: vec!["g1".into()],
    };
    let node_links = SkillLinks {
        linked: vec!["n".into(), "b".into()],
        off: vec!["g2".into()],
    };
    assert_eq!(
        names(&egeon_effective(&catalog, &bench_links, &node_links)),
        [
            ("n", SkillOrigin::Node),
            ("b", SkillOrigin::Node),
            ("g3", SkillOrigin::Global),
        ]
    );
    // Vincular uma global desligada na bancada a traz de volta.
    let node_links = SkillLinks {
        linked: vec!["g1".into()],
        off: Vec::new(),
    };
    assert_eq!(
        names(&egeon_effective(&catalog, &bench_links, &node_links)),
        [
            ("g1", SkillOrigin::Node),
            ("b", SkillOrigin::Workbench),
            ("g2", SkillOrigin::Global),
            ("g3", SkillOrigin::Global),
        ]
    );
}

#[test]
fn vinculos_recusam_shell_skill_desconhecida_e_off_de_nao_global() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "local", false);
    save(&lib, "geral", true);
    let catalog = Catalog::load(&lib);
    let mut b = bench(vec![
        agent("claude"),
        NodeConfig::new(NodeKind::Shell, "sh"),
        NodeConfig::new(NodeKind::Web, "web"),
    ]);

    let err = link(&mut b, Some("sh"), "local", true, &catalog).unwrap_err();
    assert_eq!(err.to_string(), "terminal shell não recebe skill");
    assert!(matches!(
        link(&mut b, Some("web"), "local", true, &catalog),
        Err(SkillsError::NotAgent(_))
    ));
    assert!(matches!(
        link(&mut b, Some("x"), "local", true, &catalog),
        Err(SkillsError::UnknownNode(_))
    ));
    assert_eq!(
        link(&mut b, None, "nada", true, &catalog),
        Err(SkillsError::Unknown("nada".into()))
    );
    let none = Outside::default();
    assert_eq!(
        toggle(&mut b, None, "local", false, &catalog, &none),
        Err(SkillsError::NotGlobal("local".into()))
    );
    assert_eq!(
        toggle(&mut b, Some("claude"), "local", false, &catalog, &none),
        Err(SkillsError::NotGlobal("local".into())),
        "no nó, só a da bancada, global ou de fora"
    );

    assert!(link(&mut b, Some("claude"), "local", true, &catalog).unwrap());
    assert!(!link(&mut b, Some("claude"), "local", true, &catalog).unwrap());
    assert!(toggle(&mut b, None, "geral", false, &catalog, &none).unwrap());
    assert_eq!(b.nodes[0].skills.linked, ["local"]);
    assert_eq!(b.skills.off, ["geral"]);
    assert!(toggle(&mut b, None, "geral", true, &catalog, &none).unwrap());
    assert!(link(&mut b, Some("claude"), "local", false, &catalog).unwrap());
    assert!(b.skills.is_empty() && b.nodes[0].skills.is_empty());
}

#[test]
fn no_no_desliga_a_da_bancada_e_as_de_fora() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "local", false);
    let catalog = Catalog::load(&lib);
    let mut b = bench(vec![agent("claude"), agent("codex")]);
    let none = Outside::default();
    assert!(link(&mut b, None, "local", true, &catalog).unwrap());
    assert_eq!(
        toggle(&mut b, None, "local", false, &catalog, &none),
        Err(SkillsError::NotGlobal("local".into())),
        "na bancada, a vinculada se desvincula"
    );
    assert!(toggle(&mut b, Some("claude"), "local", false, &catalog, &none).unwrap());
    assert!(egeon_effective(&catalog, &b.skills, &b.nodes[0].skills).is_empty());
    assert_eq!(
        names(&egeon_effective(&catalog, &b.skills, &b.nodes[1].skills)),
        [("local", SkillOrigin::Workbench)],
        "o off é só daquele agente"
    );

    let repo = tmp.path().join("repo/.claude/skills/rust-ffi");
    fs::create_dir_all(&repo).unwrap();
    fs::write(repo.join(SKILL_FILE), "x").unwrap();
    let outside = Outside {
        repo: super::store::scan(repo.parent().unwrap()),
        imported: Vec::new(),
    };
    assert_eq!(
        toggle(
            &mut b,
            Some("claude"),
            "fantasma",
            false,
            &catalog,
            &outside
        ),
        Err(SkillsError::Unknown("fantasma".into()))
    );
    assert!(
        toggle(
            &mut b,
            Some("claude"),
            "rust-ffi",
            false,
            &catalog,
            &outside
        )
        .unwrap()
    );
    let line = node_skills(&b.nodes[0], Delivery::Live, &catalog, &b.skills, &outside).unwrap();
    assert!(line.effective.is_empty(), "a do repositório saiu: {line:?}");
    let line = node_skills(&b.nodes[1], Delivery::Live, &catalog, &b.skills, &outside).unwrap();
    assert_eq!(
        names(&line.effective),
        [
            ("local", SkillOrigin::Workbench),
            ("rust-ffi", SkillOrigin::Repo)
        ]
    );

    assert_eq!(
        toggle(&mut b, None, "fantasma", false, &catalog, &outside),
        Err(SkillsError::Unknown("fantasma".into()))
    );
    assert!(toggle(&mut b, None, "rust-ffi", false, &catalog, &outside).unwrap());
    assert_eq!(b.skills.off, ["rust-ffi"]);
    let line = node_skills(&b.nodes[1], Delivery::Live, &catalog, &b.skills, &outside).unwrap();
    assert_eq!(
        names(&line.effective),
        [("local", SkillOrigin::Workbench)],
        "desligada na bancada, a de fora sai de todos os agentes"
    );
    assert_eq!(
        denied(&catalog, &b.skills, &b.nodes[1].skills),
        ["rust-ffi"]
    );
}

#[test]
fn linha_proibe_as_desligadas_e_restart_e_a_diferenca_das_de_fora() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "global-a", true);
    save(&lib, "local", false);
    let catalog = Catalog::load(&lib);
    let mut b = bench(vec![agent("claude")]);
    b.skills.off = vec!["global-a".into()];
    b.nodes[0].skills.off = vec!["rust-ffi".into(), "local".into()];
    assert_eq!(
        denied(&catalog, &b.skills, &b.nodes[0].skills),
        ["global-a", "local", "rust-ffi"],
        "as do Egeon entram por garantia"
    );
    b.nodes[0].skills.linked = vec!["global-a".into()];
    assert_eq!(
        denied(&catalog, &b.skills, &b.nodes[0].skills),
        ["local", "rust-ffi"],
        "a vinculada no nó vale nele, então não se proíbe"
    );

    let launched = ["local".to_owned(), "velha".to_owned()]
        .into_iter()
        .collect();
    let now = ["local".to_owned(), "rust-ffi".to_owned()];
    assert_eq!(
        restart(&catalog, &launched, &now),
        ["rust-ffi", "velha"],
        "desligar e religar a de fora esperam o reinício; a do Egeon muda pela pasta"
    );
}

#[test]
fn aviso_da_mudanca_na_conversa() {
    use crate::features::chat::notes::SkillsAction;
    assert_eq!(
        note_text(
            SkillsAction::Added,
            "x",
            Some("codex"),
            Some(Delivery::Live),
            false
        ),
        "você adicionou x a codex · vale na próxima mensagem dele"
    );
    assert_eq!(
        note_text(
            SkillsAction::Added,
            "x",
            Some("codex"),
            Some(Delivery::Index),
            false
        ),
        "você adicionou x a codex · vale quando ele reiniciar"
    );
    assert_eq!(
        note_text(SkillsAction::Removed, "x", None, None, false),
        "você tirou x da bancada"
    );
    assert_eq!(
        note_text(
            SkillsAction::Off,
            "x",
            Some("codex"),
            Some(Delivery::Live),
            false
        ),
        "você desligou x em codex"
    );
    assert_eq!(
        note_text(
            SkillsAction::Off,
            "x",
            Some("claude"),
            Some(Delivery::Live),
            true
        ),
        "você desligou x em claude · vale quando ele reiniciar"
    );
    assert_eq!(
        note_text(SkillsAction::Added, "x", None, None, false),
        "você adicionou x à bancada · vale na próxima mensagem de cada agente"
    );
}

#[test]
fn entrega_pelo_perfil() {
    let profiles = default_profiles();
    let claude = profiles.get("claude");
    assert_eq!(delivery(&agent("a"), claude), Delivery::Live);
    let mut own = agent("a");
    own.cmd = Some("python agente.py".into());
    assert_eq!(delivery(&own, claude), Delivery::None);
    let mut codex = agent("c");
    codex.agent = Some("codex".into());
    assert_eq!(delivery(&codex, profiles.get("codex")), Delivery::Index);
    assert_eq!(delivery(&agent("a"), None), Delivery::None);
}

#[test]
fn estado_lista_importadas_repo_e_conflitos() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "revisao", false);
    save(&lib, "geral", true);
    let config = tmp.path().join(".claude-x");
    for n in ["egeon", "egeon-maestro", "revisao", "pessoal"] {
        let dir = config.join("skills").join(n);
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join(SKILL_FILE), "---\ndescription: dele\n---\n").unwrap();
    }
    let root = tmp.path().join("repo");
    let dir = root.join(".claude/skills/rust-ffi");
    fs::create_dir_all(&dir).unwrap();
    fs::write(dir.join(SKILL_FILE), "x").unwrap();

    let mut node = agent("claude");
    node.config = Some(config.to_string_lossy().into_owned());
    node.skills.linked.push("revisao".into());
    let mut b = bench(vec![node, NodeConfig::new(NodeKind::Shell, "sh")]);
    b.path = root.to_string_lossy().into_owned();
    let profiles = default_profiles();
    let agents = [
        AgentInfo {
            node: &b.nodes[0],
            profile: profiles.get("claude"),
        },
        AgentInfo {
            node: &b.nodes[1],
            profile: None,
        },
    ];
    let mut other = bench(vec![{
        let mut n = agent("rev");
        n.skills.linked.push("revisao".into());
        n
    }]);
    other.id = "outra".into();
    other.name = "site".into();
    other.skills.linked.push("revisao".into());
    let all = [b.clone(), other];
    let state = state(&b, &all, &agents, &Catalog::load(&lib), tmp.path());

    let library: Vec<(&str, SkillSource, bool)> = state
        .library
        .iter()
        .map(|s| (s.name.as_str(), s.source, s.global))
        .collect();
    assert_eq!(
        library,
        [
            ("geral", SkillSource::Egeon, true),
            ("revisao", SkillSource::Egeon, false),
            ("pessoal", SkillSource::Imported, true),
            ("revisao", SkillSource::Imported, true),
            ("rust-ffi", SkillSource::Repo, false),
        ]
    );
    assert_eq!(
        state.library[2].config.as_deref(),
        Some(config.to_string_lossy().as_ref())
    );
    assert_eq!(state.library[1].elsewhere, ["site", "site/rev"]);
    assert!(state.library[0].elsewhere.is_empty());
    assert_eq!(state.nodes.len(), 2, "o shell entra, sem nada");
    let shell = &state.nodes[1];
    assert_eq!(shell.kind, SkillNodeKind::Shell);
    assert_eq!(shell.delivery, Delivery::None);
    assert!(shell.effective.is_empty());
    let line = &state.nodes[0];
    assert_eq!(line.kind, SkillNodeKind::Agent);
    assert_eq!(line.delivery, Delivery::Live);
    assert_eq!(
        names(&line.effective),
        [
            ("revisao", SkillOrigin::Node),
            ("geral", SkillOrigin::Global),
            ("rust-ffi", SkillOrigin::Repo),
            ("pessoal", SkillOrigin::Imported),
            ("revisao", SkillOrigin::Imported),
        ]
    );
    assert_eq!(line.conflicts, ["revisao"]);
}

#[test]
fn indice_para_quem_nao_tem_pasta() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "revisao", true);
    let catalog = Catalog::load(&lib);
    let names = egeon_effective(&catalog, &SkillLinks::default(), &SkillLinks::default());
    let index = prompt_index(&catalog, &names).unwrap();
    assert!(index.contains("- revisao: sobre revisao ("));
    assert!(index.contains(&lib.folder("revisao").join(SKILL_FILE).display().to_string()));
    assert_eq!(prompt_index(&catalog, &[]), None);
}

fn mount(node: &str, skills: &[&str], lib: &Library) -> Mount {
    Mount {
        workbench: "wb1".into(),
        node: node.into(),
        skills: skills
            .iter()
            .map(|n| ((*n).to_owned(), lib.folder(n)))
            .collect(),
    }
}

#[cfg(unix)]
#[test]
fn mounts_refletem_os_vinculos() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "a", false);
    save(&lib, "b", false);
    let make_link = |t: &Path, l: &Path| std::os::unix::fs::symlink(t, l);
    let folder = |node: &str| lib.mount_of("wb1", node).join(".claude/skills");

    let log = sync_mounts(
        &lib,
        &[mount("n1", &["a", "b"], &lib), mount("n2", &[], &lib)],
        &[],
        &make_link,
    );
    assert!(log.is_empty(), "{log:?}");
    assert_eq!(
        fs::read_link(folder("n1").join("a")).unwrap(),
        lib.folder("a")
    );
    assert!(folder("n2").is_dir(), "agente sem skill ainda tem a pasta");
    // Editar a skill chega pelo link.
    lib.save(&name("a"), Some("a"), "nova", false, &md("x"))
        .unwrap();
    assert!(
        fs::read_to_string(folder("n1").join("a").join(SKILL_FILE))
            .unwrap()
            .contains("nova")
    );

    // Desvincular tira o link; nó removido leva a pasta.
    sync_mounts(&lib, &[mount("n1", &["b"], &lib)], &[], &make_link);
    assert!(fs::symlink_metadata(folder("n1").join("a")).is_err());
    assert!(folder("n1").join("b").exists());
    assert!(!lib.mount_of("wb1", "n2").exists());
    assert!(lib.folder("a").exists(), "o alvo do link não é apagado");

    // Bancada que saiu leva tudo.
    sync_mounts(&lib, &[], &[], &make_link);
    assert!(!lib.mounts_dir().join("wb1").exists());
}

#[test]
fn sem_link_vira_copia_refeita_na_edicao() {
    let tmp = tempfile::tempdir().unwrap();
    let lib = library(tmp.path());
    save(&lib, "a", false);
    let refuse = |_: &Path, _: &Path| Err(io::Error::other("sem permissão"));
    let copied = lib.mount_of("wb1", "n1").join(".claude/skills/a");

    assert!(sync_mounts(&lib, &[mount("n1", &["a"], &lib)], &[], &refuse).is_empty());
    assert!(copied.join(SKILL_FILE).is_file());
    lib.save(&name("a"), Some("a"), "nova", false, &md("x"))
        .unwrap();
    sync_mounts(&lib, &[mount("n1", &["a"], &lib)], &[], &refuse);
    assert!(
        !fs::read_to_string(copied.join(SKILL_FILE))
            .unwrap()
            .contains("nova"),
        "sem a skill em `refresh` a cópia fica"
    );
    sync_mounts(&lib, &[mount("n1", &["a"], &lib)], &["a".into()], &refuse);
    assert!(
        fs::read_to_string(copied.join(SKILL_FILE))
            .unwrap()
            .contains("nova")
    );
    sync_mounts(&lib, &[mount("n1", &[], &lib)], &[], &refuse);
    assert!(!copied.exists());
}

#[test]
fn vinculos_vao_e_voltam_do_disco_e_somem_quando_vazios() {
    let mut b = bench(vec![agent("claude")]);
    let plain = serde_json::to_value(&b).unwrap();
    assert!(plain.get("skills").is_none());
    assert!(plain["nodes"][0].get("skills").is_none());
    b.skills.off.push("g".into());
    b.nodes[0].skills.linked.push("x".into());
    let value = serde_json::to_value(&b).unwrap();
    assert_eq!(
        value["skills"],
        serde_json::json!({"linked": [], "off": ["g"]})
    );
    let back: WorkbenchConfig = serde_json::from_value(value).unwrap();
    assert_eq!(back.nodes[0].skills.linked, ["x"]);
}
