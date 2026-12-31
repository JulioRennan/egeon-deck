//! Confere, nos testes, o que o ator manda contra o que o catálogo declara: a
//! resposta de cada comando, a de cada rota e o evento de cada tópico. Campo a
//! mais, a menos ou de outro tipo derruba o teste — é o que impede a
//! documentação de ficar para trás.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::OnceLock;

use schemars::SchemaGenerator;
use schemars::generate::SchemaSettings;
use serde::Serialize;
use serde_json::{Map, Value, json};

use super::commands::COMMANDS;
use super::routes::ROUTES;
use super::topics::TOPICS;
use super::{Method, RouteSpec, shape};
use crate::protocol::handler::RouteReply;
use crate::protocol::message::Reply;
use crate::protocol::route_replies::Failure;

/// O gerador das saídas: os campos são os que vão no fio, não os que se aceita.
pub fn output_generator() -> SchemaGenerator {
    SchemaSettings::draft2020_12()
        .for_serialize()
        .into_generator()
}

struct Declared {
    defs: Map<String, Value>,
    commands: BTreeMap<&'static str, Value>,
    routes: BTreeMap<(&'static str, &'static str), Value>,
    topics: BTreeMap<&'static str, Value>,
    failure: Value,
}

fn declared() -> &'static Declared {
    static DECLARED: OnceLock<Declared> = OnceLock::new();
    DECLARED.get_or_init(|| {
        let mut g = output_generator();
        let commands = COMMANDS
            .iter()
            .map(|c| (c.name, (c.reply)(&mut g).to_value()))
            .collect();
        let routes = ROUTES
            .iter()
            .filter_map(|r| Some(((r.method.as_str(), r.path), r.reply?(&mut g).to_value())))
            .collect();
        let topics = TOPICS
            .iter()
            .map(|t| (t.pattern, (t.event)(&mut g).to_value()))
            .collect();
        let failure = shape::<Failure>(&mut g).to_value();
        Declared {
            defs: g.take_definitions(true),
            commands,
            routes,
            topics,
            failure,
        }
    })
}

/// A resposta de um comando, sem o envelope.
pub fn reply(command: &str, reply: &Reply) {
    let schema = declared()
        .commands
        .get(command)
        .unwrap_or_else(|| panic!("comando fora do catálogo: {command}"));
    let mut data = reply.data.clone();
    if known(schema).is_some_and(|k| k.contains("ok")) {
        data.insert("ok".into(), json!(true));
    }
    let result = if reply.ok {
        closed(schema, &Value::Object(data), command)
    } else {
        failure(schema, &data, command)
    };
    if let Err(why) = result {
        panic!("a resposta de `{command}` não é a do catálogo: {why}\n{reply:?}");
    }
}

/// A resposta de uma rota que o catálogo tem; as antigas valem pela nova.
pub fn route(method: &str, path: &str, reply: &RouteReply) {
    if let Err(why) = route_reply(method, path, reply) {
        panic!(
            "a resposta de `{method} {path}` não é a do catálogo: {why}\n{}",
            reply.json
        );
    }
}

pub fn route_reply(method: &str, path: &str, reply: &RouteReply) -> Result<(), String> {
    let Some(spec) = find_route(method, path) else {
        return Ok(());
    };
    let Some(schema) = declared().routes.get(&(spec.method.as_str(), spec.path)) else {
        return Ok(());
    };
    let name = format!("{} {}", spec.method.as_str(), spec.path);
    match &reply.json {
        Value::Object(map) if reply.status >= 400 || map.get("ok") == Some(&json!(false)) => {
            failure(schema, map, &name)
        }
        other => closed(schema, other, &name),
    }
}

fn find_route(method: &str, path: &str) -> Option<&'static RouteSpec> {
    let is = |m: Method, p: &str| m.as_str() == method && p == path;
    ROUTES
        .iter()
        .find(|r| is(r.method, r.path))
        .or_else(|| ROUTES.iter().find(|r| r.old.iter().any(|(m, p)| is(*m, p))))
}

/// Um evento; o que não tem `topic` (as respostas) passa direto.
pub fn event<T: Serialize>(message: &T) {
    let Ok(Value::Object(mut body)) = serde_json::to_value(message) else {
        return;
    };
    let Some(Value::String(name)) = body.remove("topic") else {
        return;
    };
    let spec = super::topic(&name).unwrap_or_else(|| panic!("tópico fora do catálogo: {name}"));
    let body = Value::Object(body);
    if let Err(why) = closed(&declared().topics[spec.pattern], &body, spec.pattern) {
        let text: String = body.to_string().chars().take(2000).collect();
        panic!("o evento de `{name}` não é o do catálogo: {why}\n{text}");
    }
}

pub fn command_example(command: &str, value: &Value) -> Result<(), String> {
    closed(&declared().commands[command], value, command)
}

/// O erro traz os campos de [`Failure`], e às vezes parte da resposta.
fn failure(schema: &Value, data: &Map<String, Value>, at: &str) -> Result<(), String> {
    let failure = &declared().failure;
    let names = known(failure).unwrap_or_default();
    let allowed = known(schema);
    let mut fault = Map::from_iter([("ok".to_owned(), json!(false))]);
    for (key, value) in data {
        if names.contains(key) {
            fault.insert(key.clone(), value.clone());
        } else if allowed.as_ref().is_some_and(|a| !a.contains(key)) {
            return Err(format!("{at}: campo `{key}` do erro não está declarado"));
        }
    }
    closed(failure, &Value::Object(fault), at)
}

fn resolve(reference: &str) -> &'static Value {
    let name = reference.trim_start_matches("#/$defs/");
    declared_def(name).unwrap_or_else(|| panic!("tipo sem definição: {reference}"))
}

fn declared_def(name: &str) -> Option<&'static Value> {
    declared().defs.get(name)
}

const BRANCHES: [&str; 3] = ["allOf", "anyOf", "oneOf"];
/// O que diz a forma de um objeto: sem nada disto, só com a descrição, o campo
/// aceita qualquer coisa.
const SHAPE: [&str; 4] = ["type", "properties", "$ref", "additionalProperties"];

/// Os campos que o objeto pode ter; `None` quando ele é aberto.
fn known(schema: &Value) -> Option<BTreeSet<String>> {
    let Value::Object(map) = schema else {
        return None;
    };
    if !SHAPE.iter().chain(&BRANCHES).any(|k| map.contains_key(*k))
        || map
            .get("additionalProperties")
            .is_some_and(|a| a != &json!(false))
    {
        return None;
    }
    let mut names = BTreeSet::new();
    if let Some(Value::Object(properties)) = map.get("properties") {
        names.extend(properties.keys().cloned());
    }
    if let Some(Value::String(reference)) = map.get("$ref") {
        names.extend(known(resolve(reference))?);
    }
    for branch in BRANCHES.iter().filter_map(|b| map.get(*b)?.as_array()) {
        for one in branch {
            names.extend(known(one)?);
        }
    }
    Some(names)
}

/// Vale contra o esquema e não traz campo que ele não declara.
pub fn closed(schema: &Value, value: &Value, at: &str) -> Result<(), String> {
    valid(schema, value, at)?;
    if let (Value::Object(map), Some(names)) = (value, known(schema))
        && let Some(extra) = map.keys().find(|k| !names.contains(*k))
    {
        return Err(format!("{at}: campo `{extra}` não está declarado"));
    }
    Ok(())
}

fn is_type(name: &str, value: &Value) -> bool {
    match name {
        "object" => value.is_object(),
        "array" => value.is_array(),
        "string" => value.is_string(),
        "boolean" => value.is_boolean(),
        "null" => value.is_null(),
        "integer" => value.is_i64() || value.is_u64(),
        "number" => value.is_number(),
        _ => false,
    }
}

fn valid(schema: &Value, value: &Value, at: &str) -> Result<(), String> {
    let Value::Object(map) = schema else {
        return Ok(());
    };
    let types: Vec<&str> = match map.get("type") {
        Some(Value::String(one)) => vec![one],
        Some(Value::Array(many)) => many.iter().filter_map(Value::as_str).collect(),
        _ => Vec::new(),
    };
    if !types.is_empty() && !types.iter().any(|t| is_type(t, value)) {
        return Err(format!("{at}: esperava {types:?}, veio {value}"));
    }
    if map.get("const").is_some_and(|c| c != value) {
        return Err(format!("{at}: esperava {}, veio {value}", map["const"]));
    }
    if let Some(Value::Array(options)) = map.get("enum")
        && !options.contains(value)
    {
        return Err(format!("{at}: {value} não é uma das opções"));
    }
    if let Some(Value::String(reference)) = map.get("$ref") {
        valid(resolve(reference), value, at)?;
    }
    if let Some(all) = map.get("allOf").and_then(Value::as_array) {
        for one in all {
            valid(one, value, at)?;
        }
    }
    for any in ["anyOf", "oneOf"]
        .iter()
        .filter_map(|b| map.get(*b)?.as_array())
    {
        let tried: Vec<String> = any
            .iter()
            .map_while(|one| valid(one, value, at).err())
            .collect();
        if tried.len() == any.len() {
            return Err(format!("{at}: nenhuma forma serve ({})", tried.join("; ")));
        }
    }
    if let Value::Object(object) = value {
        for name in map
            .get("required")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
        {
            if !object.contains_key(name) {
                return Err(format!("{at}: falta `{name}`"));
            }
        }
        let properties = map.get("properties").and_then(Value::as_object);
        for (key, inner) in object {
            let declared = properties.and_then(|p| p.get(key));
            let open = map.get("additionalProperties").filter(|a| a.is_object());
            if let Some(one) = declared.or(open) {
                closed(one, inner, &format!("{at}.{key}"))?;
            }
        }
    }
    if let Value::Array(list) = value {
        let prefix = map.get("prefixItems").and_then(Value::as_array);
        for (i, inner) in list.iter().enumerate() {
            let one = prefix.and_then(|p| p.get(i)).or_else(|| map.get("items"));
            if let Some(one) = one {
                closed(one, inner, &format!("{at}[{i}]"))?;
            }
        }
    }
    Ok(())
}
