use std::collections::BTreeSet;

use serde_json::Value;

use super::commands::COMMANDS;
use super::routes::ROUTES;
use super::topics::TOPICS;
use super::{Example, check};
use crate::protocol::handler::RouteReply;

fn fixture(name: &str) -> Value {
    let path = format!(
        "{}/fixtures/protocol/{name}.json",
        env!("CARGO_MANIFEST_DIR")
    );
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}

/// Os nomes que o `CommandKind` aceita, tirados do esquema dele.
fn wire_commands() -> BTreeSet<String> {
    let schema = schemars::schema_for!(crate::protocol::message::CommandKind).to_value();
    schema["oneOf"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v["properties"]["cmd"]["const"].as_str().unwrap().to_owned())
        .collect()
}

#[test]
fn todo_comando_esta_no_catalogo() {
    let listed: BTreeSet<String> = COMMANDS.iter().map(|c| c.name.to_owned()).collect();
    assert_eq!(listed.len(), COMMANDS.len(), "comando repetido na tabela");
    assert_eq!(listed, wire_commands());
}

#[test]
fn o_exemplo_de_cada_comando_e_do_tipo_declarado() {
    let replies = fixture("replies");
    for spec in COMMANDS {
        let mut example = match spec.example {
            Example::Confirmed => continue,
            Example::Json(text) => serde_json::from_str(text).unwrap(),
            Example::Fixture(name) => replies[name].clone(),
        };
        let map = example.as_object_mut().unwrap();
        map.remove("re");
        if !matches!(spec.example, Example::Json(_)) {
            map.remove("ok");
        } else {
            map.insert("ok".into(), Value::Bool(true));
        }
        let first = check::command_example(spec.name, &example);
        example.as_object_mut().unwrap().remove("ok");
        first
            .or_else(|_| check::command_example(spec.name, &example))
            .unwrap();
    }
}

#[test]
fn o_exemplo_de_cada_rota_e_do_tipo_declarado() {
    let wrong: Vec<String> = ROUTES
        .iter()
        .filter(|r| r.reply.is_some())
        .filter_map(|spec| {
            let json: Value = serde_json::from_str(spec.response).unwrap();
            check::route_reply(spec.method.as_str(), spec.path, &RouteReply::ok(json)).err()
        })
        .collect();
    assert!(wrong.is_empty(), "{wrong:#?}");
}

#[test]
fn rota_nao_se_repete_e_o_comando_dela_existe() {
    let mut seen = BTreeSet::new();
    for spec in ROUTES {
        assert!(
            seen.insert((spec.method.as_str(), spec.path)),
            "{}",
            spec.path
        );
        for part in spec.path.split('/').filter_map(|p| p.strip_prefix('<')) {
            let name = part.trim_end_matches('>');
            assert!(
                spec.params.iter().any(|p| p.name == name),
                "{}: `{name}` não está nos parâmetros",
                spec.path
            );
        }
        if let Some(command) = spec.command {
            assert!(super::command(command).is_some(), "{command}");
        }
    }
}

#[test]
fn todo_evento_de_exemplo_e_do_tipo_declarado() {
    let events = fixture("events");
    let mut seen = BTreeSet::new();
    for event in events.as_object().unwrap().values() {
        check::event(event);
        seen.insert(
            super::topic(event["topic"].as_str().unwrap())
                .unwrap()
                .pattern,
        );
    }
    for spec in TOPICS {
        assert!(
            seen.contains(spec.pattern) || spec.pattern.starts_with("chat/"),
            "sem exemplo de {}",
            spec.pattern
        );
    }
}
