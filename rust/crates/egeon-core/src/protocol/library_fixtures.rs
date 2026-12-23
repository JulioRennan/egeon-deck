//! Exemplos do contrato da biblioteca (decisão 116) que vão para as fixtures
//! do `/ui`.

use serde_json::json;

use super::library::*;
use super::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use super::org::{FormName, NodeFormScreen};
use super::org_fixtures::{component_view, draft, shown, submit, template_view};

pub fn commands() -> Vec<(&'static str, Command)> {
    let c = |id, kind| Command { id, kind };
    let named = |name: &str| LibraryRef { name: name.into() };
    vec![
        (
            "subscribe_library",
            c(
                600,
                CommandKind::Subscribe {
                    topic: Topic::Library,
                },
            ),
        ),
        (
            "component_form_novo",
            c(
                601,
                CommandKind::ComponentForm(ComponentForm { name: None }),
            ),
        ),
        (
            "component_form",
            c(
                602,
                CommandKind::ComponentForm(ComponentForm {
                    name: Some("revisor".into()),
                }),
            ),
        ),
        (
            "component_form_screen",
            c(
                603,
                CommandKind::NodeFormScreen(Box::new(NodeFormScreen {
                    workbench: None,
                    node: None,
                    template: draft(),
                    shown: Some(shown()),
                    cli: Some("codex".into()),
                    config: None,
                })),
            ),
        ),
        (
            "component_form_name",
            c(
                604,
                CommandKind::FormName(FormName {
                    workbench: None,
                    component: Some("revisor".into()),
                    node: None,
                    fields: submit().fields,
                }),
            ),
        ),
        (
            "save_component_novo",
            c(
                605,
                CommandKind::SaveComponent(Box::new(SaveComponent {
                    name: None,
                    form: submit(),
                })),
            ),
        ),
        (
            "save_component",
            c(
                606,
                CommandKind::SaveComponent(Box::new(SaveComponent {
                    name: Some("revisor".into()),
                    form: submit(),
                })),
            ),
        ),
        (
            "duplicate_component",
            c(607, CommandKind::DuplicateComponent(named("revisor"))),
        ),
        (
            "remove_component",
            c(608, CommandKind::RemoveComponent(named("revisor"))),
        ),
        (
            "duplicate_template",
            c(609, CommandKind::DuplicateTemplate(named("dupla"))),
        ),
        (
            "remove_template",
            c(610, CommandKind::RemoveTemplate(named("dupla"))),
        ),
    ]
}

pub fn replies() -> Vec<(&'static str, Reply)> {
    vec![
        (
            "save_component",
            Reply::with(606, &json!({"name": "revisor"})),
        ),
        (
            "duplicate_component",
            Reply::with(607, &json!({"name": "revisor-2"})),
        ),
    ]
}

pub fn events() -> Vec<(&'static str, Event)> {
    vec![(
        "library",
        Event {
            topic: Topic::Library,
            body: EventBody::Library(LibraryState {
                components: vec![component_view()],
                templates: vec![template_view()],
            }),
        },
    )]
}
