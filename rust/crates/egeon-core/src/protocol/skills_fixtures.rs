//! Exemplos do contrato das skills (decisão 93) que vão para as fixtures do
//! `/ui`.

use super::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use super::skills::*;
use crate::commons::ids::{NodeId, WorkbenchId};

fn wb() -> WorkbenchId {
    WorkbenchId::new("7f3c2a").unwrap()
}

fn node(id: &str) -> NodeId {
    NodeId::new(id).unwrap()
}

fn names(list: &[&str]) -> Vec<String> {
    list.iter().map(|s| (*s).to_owned()).collect()
}

fn file(path: &str, text: &str) -> SkillFile {
    SkillFile {
        path: path.into(),
        text: text.into(),
    }
}

fn look(item: &str, color: &str) -> SkillLook {
    SkillLook {
        item: item.into(),
        color: color.into(),
    }
}

pub fn commands() -> Vec<(&'static str, Command)> {
    let c = |id, kind| Command { id, kind };
    vec![
        (
            "subscribe_skills",
            c(
                500,
                CommandKind::Subscribe {
                    topic: Topic::Skills(wb()),
                },
            ),
        ),
        (
            "skill_read",
            c(
                501,
                CommandKind::SkillRead(SkillRef {
                    name: "revisao-de-pr".into(),
                }),
            ),
        ),
        (
            "skill_save",
            c(
                502,
                CommandKind::SkillSave(SkillSave {
                    name: "revisao-de-pr".into(),
                    previous: None,
                    description: "Revisa diffs antes de abrir PR".into(),
                    global: false,
                    files: vec![
                        file("SKILL.md", "# Revisão de PR\n\nSiga o checklist.md.\n"),
                        file("checklist.md", "- testes\n- changelog\n"),
                    ],
                    look: Some(look("lupa", "sand")),
                }),
            ),
        ),
        (
            "skill_save_renomeia",
            c(
                503,
                CommandKind::SkillSave(SkillSave {
                    name: "revisar-pr".into(),
                    previous: Some("revisao-de-pr".into()),
                    description: "Revisa diffs antes de abrir PR".into(),
                    global: true,
                    files: vec![file("SKILL.md", "# Revisão de PR\n")],
                    look: None,
                }),
            ),
        ),
        (
            "skill_look",
            c(
                511,
                CommandKind::SkillLook(SkillLookSet {
                    name: "revisao-de-pr".into(),
                    look: look("pena", "iris"),
                }),
            ),
        ),
        (
            "skill_delete",
            c(
                504,
                CommandKind::SkillDelete(SkillRef {
                    name: "revisao-de-pr".into(),
                }),
            ),
        ),
        (
            "skill_link_bancada",
            c(
                505,
                CommandKind::SkillLink(SkillLink {
                    workbench: wb(),
                    name: "flutter-widgets-egeon".into(),
                    node: None,
                }),
            ),
        ),
        (
            "skill_link_no",
            c(
                506,
                CommandKind::SkillLink(SkillLink {
                    workbench: wb(),
                    name: "revisao-de-pr".into(),
                    node: Some(node("claude")),
                }),
            ),
        ),
        (
            "skill_unlink",
            c(
                507,
                CommandKind::SkillUnlink(SkillLink {
                    workbench: wb(),
                    name: "revisao-de-pr".into(),
                    node: Some(node("claude")),
                }),
            ),
        ),
        (
            "skill_toggle_bancada",
            c(
                508,
                CommandKind::SkillToggle(SkillToggle {
                    workbench: wb(),
                    name: "docs-pt-br".into(),
                    node: None,
                    on: false,
                }),
            ),
        ),
        (
            "skill_toggle_no",
            c(
                509,
                CommandKind::SkillToggle(SkillToggle {
                    workbench: wb(),
                    name: "commits-convencionais".into(),
                    node: Some(node("claude")),
                    on: true,
                }),
            ),
        ),
    ]
}

pub fn replies() -> Vec<(&'static str, Reply)> {
    vec![
        (
            "chat_complete_skills",
            Reply::with(
                510,
                // A lista de `/` com as skills na frente: as do agente (`skill`)
                // e as da biblioteca que ele não tem (`skill:library`); depois,
                // os comandos do CLI.
                &serde_json::json!({"items": [
                    {"label": "revisao-de-pr", "insert": "/revisao-de-pr ",
                     "detail": "Revisa diffs antes de abrir PR", "kind": "skill"},
                    {"label": "rust-ffi", "insert": "/rust-ffi ",
                     "detail": "FFI no Rust", "kind": "skill"},
                    {"label": "docs-pt-br", "insert": "/docs-pt-br ",
                     "detail": "Docs em português", "kind": "skill:library"},
                    {"label": "review", "insert": "/review ",
                     "detail": "Review a pull request", "kind": "builtin"}],
                    "range": [0, 4]}),
            ),
        ),
        (
            "skill_read",
            Reply::with(
                501,
                &SkillDetail {
                    name: "revisao-de-pr".into(),
                    description: "Revisa diffs antes de abrir PR".into(),
                    global: false,
                    source: SkillSource::Egeon,
                    files: vec![
                        file("SKILL.md", "# Revisão de PR\n\nSiga o checklist.md.\n"),
                        file("checklist.md", "- testes\n- changelog\n"),
                    ],
                    look: Some(look("lupa", "sand")),
                },
            ),
        ),
        ("skill_ok", Reply::ok(505)),
        (
            "skill_erro_existe",
            Reply::err(502, "já existe uma skill 'revisao-de-pr'"),
        ),
        (
            "skill_erro_shell",
            Reply::err(506, "terminal shell não recebe skill"),
        ),
        (
            "skill_erro_desconhecida",
            Reply::err(501, "skill desconhecida 'nao-existe'"),
        ),
        (
            "skill_erro_nao_global",
            Reply::err(
                508,
                "a skill 'rust-ffi' não se desliga aqui: na bancada só a global; no agente, também a da bancada, a importada e a do repositório",
            ),
        ),
    ]
}

pub fn events() -> Vec<(&'static str, Event)> {
    let view =
        |name: &str, description: &str, source, global, config: Option<&str>, files: &[&str]| {
            SkillView {
                name: name.into(),
                description: description.into(),
                source,
                global,
                config: config.map(str::to_owned),
                files: names(files),
                elsewhere: Vec::new(),
                look: None,
            }
        };
    let effective = |name: &str, from| EffectiveSkill {
        name: name.into(),
        from,
    };
    vec![(
        "skills",
        Event {
            topic: Topic::Skills(wb()),
            body: EventBody::Skills(SkillsState {
                library: vec![
                    view(
                        "commits-convencionais",
                        "Mensagens de commit no padrão",
                        SkillSource::Egeon,
                        true,
                        None,
                        &["SKILL.md"],
                    ),
                    view(
                        "docs-pt-br",
                        "Docs em português",
                        SkillSource::Egeon,
                        true,
                        None,
                        &["SKILL.md"],
                    ),
                    view(
                        "flutter-widgets-egeon",
                        "Widgets do Egeon",
                        SkillSource::Egeon,
                        false,
                        None,
                        &["SKILL.md"],
                    ),
                    SkillView {
                        elsewhere: names(&["egeon-site", "api/claude"]),
                        look: Some(look("lupa", "sand")),
                        ..view(
                            "revisao-de-pr",
                            "Revisa diffs antes de abrir PR…",
                            SkillSource::Egeon,
                            false,
                            None,
                            &["SKILL.md", "checklist.md"],
                        )
                    },
                    view(
                        "escrever-testes",
                        "Testes primeiro…",
                        SkillSource::Imported,
                        true,
                        Some("/Users/x/.claude-personal"),
                        &["SKILL.md"],
                    ),
                    view(
                        "revisao-de-pr",
                        "A versão pessoal",
                        SkillSource::Imported,
                        true,
                        Some("/Users/x/.claude-personal"),
                        &["SKILL.md"],
                    ),
                    view(
                        "rust-ffi",
                        "FFI no Rust",
                        SkillSource::Repo,
                        false,
                        None,
                        &["SKILL.md"],
                    ),
                ],
                workbench: SkillLinks {
                    linked: names(&["flutter-widgets-egeon"]),
                    off: names(&["docs-pt-br"]),
                },
                nodes: vec![
                    NodeSkills {
                        node: node("claude"),
                        kind: SkillNodeKind::Agent,
                        linked: names(&["revisao-de-pr"]),
                        off: names(&["escrever-testes"]),
                        delivery: Delivery::Live,
                        effective: vec![
                            effective("revisao-de-pr", SkillOrigin::Node),
                            effective("flutter-widgets-egeon", SkillOrigin::Workbench),
                            effective("commits-convencionais", SkillOrigin::Global),
                            effective("rust-ffi", SkillOrigin::Repo),
                            effective("revisao-de-pr", SkillOrigin::Imported),
                        ],
                        conflicts: names(&["revisao-de-pr"]),
                        pending: names(&["revisao-de-pr"]),
                        used: names(&["commits-convencionais"]),
                        restart: names(&["escrever-testes"]),
                    },
                    NodeSkills {
                        node: node("codex"),
                        kind: SkillNodeKind::Agent,
                        linked: Vec::new(),
                        off: names(&["commits-convencionais", "flutter-widgets-egeon", "rust-ffi"]),
                        delivery: Delivery::Index,
                        effective: Vec::new(),
                        conflicts: Vec::new(),
                        pending: Vec::new(),
                        used: Vec::new(),
                        restart: Vec::new(),
                    },
                    NodeSkills {
                        node: node("script"),
                        kind: SkillNodeKind::Agent,
                        linked: Vec::new(),
                        off: Vec::new(),
                        delivery: Delivery::None,
                        effective: vec![
                            effective("flutter-widgets-egeon", SkillOrigin::Workbench),
                            effective("commits-convencionais", SkillOrigin::Global),
                            effective("rust-ffi", SkillOrigin::Repo),
                        ],
                        conflicts: Vec::new(),
                        pending: Vec::new(),
                        used: Vec::new(),
                        restart: Vec::new(),
                    },
                    NodeSkills {
                        node: node("sh"),
                        kind: SkillNodeKind::Shell,
                        linked: Vec::new(),
                        off: Vec::new(),
                        delivery: Delivery::None,
                        effective: Vec::new(),
                        conflicts: Vec::new(),
                        pending: Vec::new(),
                        used: Vec::new(),
                        restart: Vec::new(),
                    },
                ],
            }),
        },
    )]
}
