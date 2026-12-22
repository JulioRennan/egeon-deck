//! Exemplos do contrato do modo canvas do template (decisão 117) que vão para
//! as fixtures do `/ui`.

use super::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use super::org::{NodesState, Rect};
use super::org_fixtures;
use super::template::*;
use crate::commons::ids::{NodeId, WorkbenchId};

fn draft() -> WorkbenchId {
    WorkbenchId::new("7e3f0a11").unwrap()
}

fn node(id: &str) -> NodeId {
    NodeId::new(id).unwrap()
}

const FRAME: Rect = Rect {
    x: 40.0,
    y: 60.0,
    w: 720.0,
    h: 460.0,
};

pub fn commands() -> Vec<(&'static str, Command)> {
    let open = |template: Option<&str>, workbench: Option<WorkbenchId>| {
        CommandKind::TemplateOpen(TemplateOpen {
            template: template.map(str::to_owned),
            workbench,
        })
    };
    let edit = |edit| {
        CommandKind::TemplateEdit(TemplateEdit {
            draft: draft(),
            edit,
        })
    };
    let (from, to) = (node("claude"), node("sh"));
    let kinds = vec![
        (
            "subscribe_template",
            CommandKind::Subscribe {
                topic: Topic::Template(draft()),
            },
        ),
        ("template_open_novo", open(None, None)),
        ("template_open", open(Some("dupla"), None)),
        (
            "template_open_bancada",
            open(None, Some(WorkbenchId::new("1a2b3c4d").unwrap())),
        ),
        (
            "template_edit_rename",
            edit(TemplateChange::Rename {
                name: "dupla".into(),
            }),
        ),
        (
            "template_edit_add",
            edit(TemplateChange::Add {
                component: Some("revisor".into()),
                frame: FRAME,
            }),
        ),
        (
            "template_edit_add_terminal",
            edit(TemplateChange::Add {
                component: None,
                frame: FRAME,
            }),
        ),
        (
            "template_edit_set_shell",
            edit(TemplateChange::SetShell {
                node: to.clone(),
                name: "dev".into(),
                command: Some("pnpm dev".into()),
                cwd: Some("web".into()),
            }),
        ),
        (
            "template_edit_place",
            edit(TemplateChange::Place {
                frames: vec![PlacedNode {
                    node: to.clone(),
                    frame: FRAME,
                }],
            }),
        ),
        (
            "template_edit_remove",
            edit(TemplateChange::Remove { node: to.clone() }),
        ),
        (
            "template_edit_link",
            edit(TemplateChange::Link {
                from: from.clone(),
                to: to.clone(),
            }),
        ),
        (
            "template_edit_unlink",
            edit(TemplateChange::Unlink {
                from: from.clone(),
                to: to.clone(),
            }),
        ),
        (
            "template_edit_turn",
            edit(TemplateChange::Turn {
                from: from.clone(),
                to: to.clone(),
            }),
        ),
        (
            "template_edit_limit",
            edit(TemplateChange::Limit {
                from,
                to,
                max_sends: Some(5),
            }),
        ),
        (
            "template_save",
            CommandKind::TemplateSave(TemplateSave {
                draft: draft(),
                replace: true,
            }),
        ),
        (
            "template_close",
            CommandKind::TemplateClose(TemplateRef { draft: draft() }),
        ),
        (
            "add_template",
            CommandKind::AddTemplate(AddTemplate {
                workbench: WorkbenchId::new("1a2b3c4d").unwrap(),
                template: "dupla".into(),
                x: 900.0,
                y: 120.0,
            }),
        ),
    ];
    (700..)
        .zip(kinds)
        .map(|(id, (name, kind))| (name, Command { id, kind }))
        .collect()
}

pub fn replies() -> Vec<(&'static str, Reply)> {
    vec![
        (
            "template_open",
            Reply::with(701, &serde_json::json!({"draft": draft()})),
        ),
        (
            "template_saved",
            Reply::with(
                714,
                &TemplateSaved {
                    template: "dupla".into(),
                    exists: false,
                },
            ),
        ),
        (
            "template_saved_exists",
            Reply::with(
                714,
                &TemplateSaved {
                    template: "dupla".into(),
                    exists: true,
                },
            ),
        ),
        (
            "add_template",
            Reply::with(716, &serde_json::json!({"nodes": ["claude", "sh-2"]})),
        ),
    ]
}

pub fn events() -> Vec<(&'static str, Event)> {
    // Os mesmos nós do canvas: o contrato do nó é um só.
    let nodes: NodesState = org_fixtures::events()
        .into_iter()
        .find_map(|(_, event)| match event.body {
            EventBody::Nodes(state) => Some(state),
            _ => None,
        })
        .unwrap();
    vec![(
        "template",
        Event {
            topic: Topic::Template(draft()),
            body: EventBody::Template(TemplateState {
                template: TemplateHead {
                    name: "dupla".into(),
                    origin: Some("dupla".into()),
                    dirty: true,
                },
                nodes: NodesState {
                    workbench: draft(),
                    ..nodes
                },
            }),
        },
    )]
}
