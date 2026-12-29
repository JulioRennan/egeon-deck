//! A documentação que sai do catálogo: `docs/api/openapi.json` (HTTP),
//! `docs/api/asyncapi.json` (canal ao vivo) e `docs/catalogo-socket.html`, a
//! página para gente ler. Os três são regravados com `EGEON_UPDATE_FIXTURES=1`;
//! sem ela, arquivo velho derruba o teste.

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;

use schemars::generate::SchemaSettings;
use serde_json::{Map, Value, json};

use super::commands::COMMANDS;
use super::fields::{EVENT, INPUT, OUTPUT};
use super::routes::ROUTES;
use super::topics::TOPICS;
use super::{
    Audience, Body, Effect, Example, Method, Param, ParamKind, RouteSpec, Subject, check, shape,
};
use crate::protocol::message::CommandKind;
use crate::protocol::route_replies::Failure;

const PAGE: &str = include_str!("page.html");

fn fixture(name: &str) -> Value {
    let path = format!("{}/fixtures/{name}.json", env!("CARGO_MANIFEST_DIR"));
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}

// ── Os esquemas ────────────────────────────────────────────────────────────

struct Schemas {
    /// Os tipos com nome, dos dois lados; o de entrada que difere do de saída
    /// homônimo leva `Input` no fim.
    defs: BTreeMap<String, Value>,
    inputs: BTreeMap<String, Value>,
    outputs: BTreeMap<&'static str, Value>,
    routes: BTreeMap<(&'static str, &'static str), Value>,
    bodies: BTreeMap<&'static str, Value>,
    events: BTreeMap<&'static str, Value>,
}

const REF: &str = "#/$defs/";

fn each_ref(value: &mut Value, change: &mut impl FnMut(&mut String)) {
    match value {
        Value::Object(map) => {
            for (key, inner) in map {
                match inner {
                    Value::String(text) if key == "$ref" => change(text),
                    other => each_ref(other, change),
                }
            }
        }
        Value::Array(list) => list.iter_mut().for_each(|v| each_ref(v, change)),
        _ => {}
    }
}

fn schemas() -> Schemas {
    let mut out = check::output_generator();
    let outputs = COMMANDS
        .iter()
        .map(|c| (c.name, (c.reply)(&mut out).to_value()))
        .collect();
    let routes = ROUTES
        .iter()
        .filter_map(|r| {
            let schema = r.reply?(&mut out).to_value();
            Some(((r.method.as_str(), r.path), schema))
        })
        .collect();
    let events = TOPICS
        .iter()
        .map(|t| (t.pattern, (t.event)(&mut out).to_value()))
        .collect();
    shape::<Failure>(&mut out);
    let mut defs: BTreeMap<String, Value> = out.take_definitions(true).into_iter().collect();

    let mut input = SchemaSettings::draft2020_12()
        .for_deserialize()
        .into_generator();
    let bodies: BTreeMap<&str, Value> = ROUTES
        .iter()
        .filter_map(|r| match r.body {
            Body::Json(_, shape) => Some((r.path, shape(&mut input).to_value())),
            _ => None,
        })
        .collect();
    let kinds = input.root_schema_for::<CommandKind>().to_value();
    let asked: BTreeMap<String, Value> = input
        .take_definitions(true)
        .into_iter()
        .chain(kinds["$defs"].as_object().unwrap().clone())
        .collect();

    // Quem difere muda de nome, e quem aponta para ele passa a diferir também.
    let mut renamed: BTreeSet<String> = asked
        .iter()
        .filter(|(name, schema)| defs.get(*name).is_some_and(|d| d != *schema))
        .map(|(name, _)| name.clone())
        .collect();
    loop {
        let more: Vec<String> = asked
            .iter()
            .filter(|(name, _)| defs.contains_key(*name) && !renamed.contains(*name))
            .filter(|(_, schema)| {
                let mut hit = false;
                each_ref(&mut (*schema).clone(), &mut |r| {
                    hit |= renamed.contains(r.trim_start_matches(REF));
                });
                hit
            })
            .map(|(name, _)| name.clone())
            .collect();
        if more.is_empty() {
            break;
        }
        renamed.extend(more);
    }
    let fix = |mut schema: Value| {
        each_ref(&mut schema, &mut |r| {
            if renamed.contains(r.trim_start_matches(REF)) {
                r.push_str("Input");
            }
        });
        schema
    };
    for (name, schema) in asked {
        let name = if renamed.contains(&name) {
            format!("{name}Input")
        } else {
            name
        };
        defs.entry(name).or_insert_with(|| fix(schema));
    }
    let inputs = kinds["oneOf"]
        .as_array()
        .unwrap()
        .iter()
        .map(|one| {
            let name = one["properties"]["cmd"]["const"].as_str().unwrap();
            (name.to_owned(), fix(one.clone()))
        })
        .collect();
    Schemas {
        defs,
        inputs,
        outputs,
        routes,
        bodies: bodies.into_iter().map(|(k, v)| (k, fix(v))).collect(),
        events,
    }
}

/// As referências como o OpenAPI e o AsyncAPI as escrevem.
fn components(mut value: Value) -> Value {
    each_ref(&mut value, &mut |r| {
        *r = r.replace(REF, "#/components/schemas/");
    });
    value
}

fn all_components(defs: &BTreeMap<String, Value>) -> Value {
    Value::Object(
        defs.iter()
            .map(|(name, schema)| (name.clone(), components(schema.clone())))
            .collect(),
    )
}

fn audience(audience: Audience) -> &'static str {
    match audience {
        Audience::Public => "public",
        Audience::Internal => "internal",
    }
}

fn effect(effect: Effect) -> &'static str {
    match effect {
        Effect::Reads => "reads",
        Effect::Changes => "changes",
        Effect::Careful => "careful",
    }
}

fn paragraphs(parts: &[&str]) -> String {
    let full: Vec<&str> = parts.iter().copied().filter(|p| !p.is_empty()).collect();
    full.join("\n\n")
}

fn identifier(text: &str) -> String {
    let mut out = String::new();
    for c in text.chars() {
        match c {
            'a'..='z' | 'A'..='Z' | '0'..='9' => out.push(c),
            'ó' => out.push('o'),
            '>' | '<' => {}
            _ if out.is_empty() || out.ends_with('_') => {}
            _ => out.push('_'),
        }
    }
    out
}

// ── OpenAPI ────────────────────────────────────────────────────────────────

fn param_schema(kind: ParamKind) -> Value {
    match kind {
        ParamKind::Text => json!({"type": "string"}),
        ParamKind::Number => json!({"type": "number"}),
        ParamKind::Flag => json!({"type": "string", "enum": ["1"]}),
    }
}

fn operation(spec: &RouteSpec, schemas: &Schemas) -> Value {
    let method = spec.method.as_str();
    let cli = spec
        .cli
        .map(|c| format!("No terminal: `{c}`."))
        .unwrap_or_default();
    let in_path = |p: &Param| spec.path.contains(&format!("<{}>", p.name));
    let parameters: Vec<Value> = spec
        .params
        .iter()
        .map(|p| {
            json!({
                "name": p.name,
                "in": if in_path(p) { "path" } else { "query" },
                "required": p.required || in_path(p),
                "description": p.about,
                "schema": param_schema(p.kind),
            })
        })
        .collect();
    let mut out = json!({
        "operationId": identifier(&format!("{}{}", method.to_lowercase(), spec.path)),
        "tags": [spec.subject.title()],
        "summary": spec.about,
        "description": paragraphs(&[spec.note, &cli]),
        "parameters": parameters,
        "x-egeon-audience": audience(spec.audience),
        "x-egeon-effect": effect(spec.effect),
    });
    let body = match spec.body {
        Body::None => None,
        Body::Text(about) => Some((about, "text/plain", json!({"type": "string"}))),
        Body::Bytes(about) => Some((
            about,
            "application/octet-stream",
            json!({"type": "string", "format": "binary"}),
        )),
        Body::Json(about, _) => Some((
            about,
            "application/json",
            components(schemas.bodies[spec.path].clone()),
        )),
    };
    if let Some((about, kind, schema)) = body {
        out["requestBody"] = json!({"description": about, "content": {kind: {"schema": schema}}});
    }
    if let Some(command) = spec.command {
        out["x-egeon-command"] = json!(command);
    }
    out["responses"] = match schemas.routes.get(&(method, spec.path)) {
        None => json!({"101": {"description": "A conexão vira o canal ao vivo (asyncapi.json)."}}),
        Some(schema) => json!({
            "200": {"description": "Deu certo.", "content": {"application/json": {
                "schema": components(schema.clone()),
                "example": serde_json::from_str::<Value>(spec.response).unwrap(),
            }}},
            "default": {"description": "Não deu: `ok` é false e `error` diz por quê.",
                "content": {"application/json": {
                    "schema": {"$ref": "#/components/schemas/Failure"}}}},
        }),
    };
    out
}

fn tags(used: &BTreeSet<&'static str>) -> Vec<Value> {
    Subject::ALL
        .iter()
        .filter(|s| used.contains(s.title()))
        .map(|s| json!({"name": s.title(), "description": s.about()}))
        .collect()
}

fn openapi(schemas: &Schemas) -> Value {
    let mut paths = Map::new();
    let mut put = |method: Method, path: &str, operation: Value| {
        let path = path.replace('<', "{").replace('>', "}");
        let item = paths.entry(path).or_insert_with(|| json!({}));
        let key = method.as_str().to_lowercase();
        if item.get(&key).is_none() {
            item[key] = operation;
        }
    };
    for spec in ROUTES {
        put(spec.method, spec.path, operation(spec, schemas));
    }
    for spec in ROUTES {
        for (method, path) in spec.old {
            let mut old = operation(spec, schemas);
            let name = format!("{}{path}", method.as_str().to_lowercase());
            old["operationId"] = json!(identifier(&name));
            old["deprecated"] = json!(true);
            old["description"] = json!(format!(
                "O jeito antigo, que segue valendo. Use {} {}.",
                spec.method.as_str(),
                spec.path
            ));
            put(*method, path, old);
        }
    }
    json!({
        "openapi": "3.1.0",
        "info": {
            "title": "Egeon Deck: HTTP",
            "version": "1",
            "license": {"name": "AGPL-3.0-only", "identifier": "AGPL-3.0-only"},
            "description": "As chamadas HTTP do socket local do Egeon. Os campos com mais de uma palavra ainda vêm também com o nome antigo (`maxSends` ao lado de `max_sends`): use o novo. Gerado do código \
                (`egeon-core::protocol::catalog`); não edite à mão.",
        },
        "servers": [{"url": "http://eg",
            "description": "O socket local: curl --unix-socket ~/.egeon-next/sock http://eg/targets"}],
        "tags": tags(&ROUTES.iter().map(|r| r.subject.title()).collect()),
        "paths": paths,
        "components": {"schemas": all_components(&schemas.defs)},
    })
}

// ── AsyncAPI ───────────────────────────────────────────────────────────────

fn envelope(properties: &Value, required: &[&str], schema: Value) -> Value {
    json!({"allOf": [
        {"type": "object", "properties": properties, "required": required},
        components(schema),
    ]})
}

fn asyncapi(schemas: &Schemas) -> Value {
    let (mut messages, mut operations) = (Map::new(), Map::new());
    let message = |name: &str| json!({"$ref": format!("#/channels/ui/messages/{name}")});
    let id = json!({"type": "integer", "description": "Número seu; a resposta o repete em `re`."});
    let re = json!({"type": "integer", "description": "O `id` do pedido."});
    messages.insert(
        "failure".to_owned(),
        json!({
            "summary": "O pedido não deu certo.",
            "payload": envelope(
                &json!({"re": re, "ok": {"const": false}}),
                &["re", "ok"],
                json!({"$ref": "#/$defs/Failure"}),
            ),
        }),
    );
    for spec in COMMANDS {
        let (ask, answer) = (
            format!("{}_request", spec.name),
            format!("{}_reply", spec.name),
        );
        messages.insert(
            ask.clone(),
            json!({"payload": envelope(&json!({"id": id}), &["id"],
                schemas.inputs[spec.name].clone())}),
        );
        messages.insert(
            answer.clone(),
            json!({"payload": envelope(&json!({"re": re, "ok": {"const": true}}), &["re", "ok"],
                schemas.outputs[spec.name].clone())}),
        );
        operations.insert(
            spec.name.to_owned(),
            json!({
                "action": "receive",
                "channel": {"$ref": "#/channels/ui"},
                "summary": spec.about,
                "description": spec.note,
                "tags": [{"name": spec.subject.title()}],
                "messages": [message(&ask)],
                "reply": {
                    "channel": {"$ref": "#/channels/ui"},
                    "messages": [message(&answer), message("failure")],
                },
                "x-egeon-audience": audience(spec.audience),
                "x-egeon-effect": effect(spec.effect),
            }),
        );
    }
    for spec in TOPICS {
        let name = format!("topic_{}", identifier(spec.pattern));
        messages.insert(
            name.clone(),
            json!({"payload": envelope(
                &json!({"topic": {"type": "string", "description": spec.pattern}}),
                &["topic"],
                schemas.events[spec.pattern].clone(),
            )}),
        );
        operations.insert(
            name.clone(),
            json!({
                "action": "send",
                "channel": {"$ref": "#/channels/ui"},
                "summary": spec.about,
                "description": format!("Chega a quem assina `{}` com `subscribe`.", spec.pattern),
                "tags": [{"name": spec.subject.title()}],
                "messages": [message(&name)],
                "x-egeon-audience": audience(spec.audience),
            }),
        );
    }
    json!({
        "asyncapi": "3.0.0",
        "info": {
            "title": "Egeon Deck: canal ao vivo",
            "version": "1",
            "license": {"name": "AGPL-3.0-only"},
            "description": "Uma mensagem JSON por linha, nos dois sentidos, depois de GET /ui com \
                `Upgrade: egeon-ndjson`. O que é `internal` só a janela do app usa: os outros recebem erro. Gerado do código (`egeon-core::protocol::catalog`); não \
                edite à mão.",
            "tags": tags(&Subject::ALL.iter().map(|s| s.title()).collect()),
        },
        "defaultContentType": "application/json",
        "channels": {"ui": {"address": "/ui", "messages": messages}},
        "operations": operations,
        "components": {"schemas": all_components(&schemas.defs)},
    })
}

// ── A página ───────────────────────────────────────────────────────────────

/// Um campo como a página o mostra: nome, tipo, se é obrigatório, o que é.
type Field = (String, String, bool, String);

struct Glossary {
    table: &'static [(&'static str, &'static str)],
    used: BTreeSet<&'static str>,
    missing: BTreeSet<String>,
}

impl Glossary {
    fn new(table: &'static [(&'static str, &'static str)]) -> Self {
        Self {
            table,
            used: BTreeSet::new(),
            missing: BTreeSet::new(),
        }
    }

    fn explain(&mut self, owner: &str, field: &str, schema: &Value) -> String {
        let own = format!("{owner}.{field}");
        let found = self
            .table
            .iter()
            .find(|(key, _)| *key == own)
            .or_else(|| self.table.iter().find(|(key, _)| *key == field));
        if let Some((key, text)) = found {
            self.used.insert(key);
            return (*text).to_owned();
        }
        match schema.get("description").and_then(Value::as_str) {
            Some(text) => plain(text),
            None => {
                self.missing.insert(own);
                String::new()
            }
        }
    }

    fn assert_exact(&self, name: &str) {
        let idle: Vec<&str> = self
            .table
            .iter()
            .map(|(key, _)| *key)
            .filter(|key| !self.used.contains(key))
            .collect();
        assert!(
            self.missing.is_empty() && idle.is_empty(),
            "{name}: campos sem explicação {:?}; linhas que não servem a campo nenhum {idle:?}",
            self.missing
        );
    }
}

/// O comentário do campo numa frase corrida, sem os sinais do rustdoc.
fn plain(text: &str) -> String {
    let joined = text.split_whitespace().collect::<Vec<_>>().join(" ");
    let text = joined.replace(['`', '['], "").replace(']', "");
    let text = text.trim_end_matches('.');
    let mut chars = text.chars();
    chars.next().map_or_else(String::new, |first| {
        first.to_lowercase().chain(chars).collect()
    })
}

struct Page<'a> {
    schemas: &'a Schemas,
    input: Glossary,
    output: Glossary,
    event: Glossary,
}

impl Page<'_> {
    fn resolve<'b>(&'b self, schema: &'b Value) -> &'b Value {
        match schema.get("$ref").and_then(Value::as_str) {
            Some(reference) => &self.schemas.defs[reference.trim_start_matches(REF)],
            None => schema,
        }
    }

    /// Os campos de um objeto, seguindo as referências e as formas possíveis;
    /// `true` nos que toda forma exige.
    fn properties(&self, schema: &Value) -> BTreeMap<String, (Value, bool)> {
        let mut found: BTreeMap<String, (Value, bool)> = BTreeMap::new();
        if schema.get("$ref").is_some() {
            found.extend(self.properties(self.resolve(schema)));
        }
        let required: Vec<&str> = schema["required"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .collect();
        for (name, one) in schema["properties"].as_object().into_iter().flatten() {
            found.insert(
                name.clone(),
                (one.clone(), required.contains(&name.as_str())),
            );
        }
        for one in schema["allOf"].as_array().into_iter().flatten() {
            found.extend(self.properties(one));
        }
        for branch in ["anyOf", "oneOf"] {
            let Some(list) = schema[branch].as_array() else {
                continue;
            };
            let forms: Vec<_> = list.iter().map(|one| self.properties(one)).collect();
            for form in &forms {
                for (name, (one, _)) in form {
                    let always = forms.iter().all(|f| f.get(name).is_some_and(|(_, r)| *r));
                    found
                        .entry(name.clone())
                        .or_insert_with(|| (one.clone(), always));
                }
            }
        }
        found
    }

    fn kind(&self, schema: &Value) -> &'static str {
        if let Some(reference) = schema.get("$ref").and_then(Value::as_str) {
            let name = reference.trim_start_matches(REF);
            if name.ends_with("Id") {
                return "id";
            }
            return self.kind(self.resolve(schema));
        }
        let list = |schema: &Value| match self.kind(&schema["items"]) {
            "texto" => "lista de textos",
            "número" => "lista de números",
            "id" => "lista de ids",
            _ => "lista",
        };
        let named = |name: &str| match name {
            "string" => "texto",
            "boolean" => "sim ou não",
            "integer" | "number" => "número",
            "array" => list(schema),
            "null" => "null",
            _ => "objeto",
        };
        match &schema["type"] {
            Value::String(name) => return named(name),
            Value::Array(names) => {
                let first = names
                    .iter()
                    .filter_map(Value::as_str)
                    .find(|n| *n != "null");
                return first.map_or("null", named);
            }
            _ => {}
        }
        for branch in ["anyOf", "oneOf", "allOf"] {
            let Some(forms) = schema[branch].as_array() else {
                continue;
            };
            let kinds: BTreeSet<&str> = forms
                .iter()
                .map(|f| self.kind(f))
                .filter(|k| *k != "null")
                .collect();
            return match kinds.len() {
                1 => kinds.first().copied().unwrap_or("qualquer"),
                _ if kinds.contains("texto") => "texto ou objeto",
                _ => "objeto",
            };
        }
        match (schema.get("enum"), schema.get("const")) {
            (None, None) => "qualquer",
            _ => "texto",
        }
    }

    fn fields(&mut self, which: Side, owner: &str, schema: &Value) -> Vec<Field> {
        let mut out: Vec<Field> = Vec::new();
        for (name, (one, required)) in self.properties(schema) {
            if name == "cmd" || name == "ok" {
                continue;
            }
            let kind = self.kind(&one);
            let glossary = match which {
                Side::Input => &mut self.input,
                Side::Output => &mut self.output,
                Side::Event => &mut self.event,
                Side::Route => &mut self.output,
            };
            // Na rota o comentário do tipo é mais certeiro que o glossário.
            let text = match one.get("description").and_then(Value::as_str) {
                Some(text) if matches!(which, Side::Route) => plain(text),
                _ => glossary.explain(owner, &name, &one),
            };
            out.push((name, kind.to_owned(), required, text));
        }
        out.sort_by_key(|(name, _, required, _)| (!required, rank(name), name.clone()));
        out
    }

    fn command(
        &mut self,
        name: &str,
        examples: &BTreeMap<String, Value>,
        replies: &Value,
    ) -> Value {
        let spec = super::command(name).unwrap();
        let mut ask = examples
            .get(name)
            .unwrap_or_else(|| {
                panic!("comando sem exemplo em fixtures/protocol/commands.json: {name}")
            })
            .clone();
        let id = ask["id"].clone();
        ask["cmd"] = json!(name);
        let mut answer = match spec.example {
            Example::Confirmed => json!({}),
            Example::Json(text) => serde_json::from_str(text).unwrap(),
            Example::Fixture(fixture) => replies[fixture].clone(),
        };
        answer["re"] = id;
        answer["ok"] = json!(true);
        let input = self.schemas.inputs[name].clone();
        let output = self.schemas.outputs[name].clone();
        json!({
            "n": name,
            "i": self.fields(Side::Input, name, &input),
            "o": self.fields(Side::Output, name, &output),
            "q": pretty(&cut(&ask)),
            "a": pretty(&cut(&answer)),
            "t": spec.note,
            "eg": "",
        })
    }

    fn route(&mut self, spec: &RouteSpec) -> Value {
        let name = format!("{} {}", spec.method.as_str(), spec.path);
        let mut input: Vec<Field> = spec
            .params
            .iter()
            .map(|p| {
                let kind = match p.kind {
                    ParamKind::Text => "texto",
                    ParamKind::Number => "número",
                    ParamKind::Flag => "1 para sim",
                };
                (
                    p.name.to_owned(),
                    kind.to_owned(),
                    p.required,
                    p.about.to_owned(),
                )
            })
            .collect();
        if let Body::Text(about) | Body::Bytes(about) | Body::Json(about, _) = spec.body {
            let kind = match spec.body {
                Body::Bytes(_) => "bytes",
                Body::Json(..) => "JSON",
                _ => "texto",
            };
            input.push(("corpo".to_owned(), kind.to_owned(), true, about.to_owned()));
        }
        let (query, body) = spec
            .request
            .split_once("\n\n")
            .unwrap_or((spec.request, ""));
        let mut ask = format!(
            "{} {}",
            spec.method.as_str(),
            spec.path.replace("<id>", "t1")
        );
        if !query.is_empty() {
            ask = format!("{ask}?{query}");
        }
        if !body.is_empty() {
            ask = format!("{ask}\n\n{body}");
        }
        let schema = self.schemas.routes.get(&(spec.method.as_str(), spec.path));
        let (output, answer) = match schema.cloned() {
            Some(schema) => {
                let answer: Value = serde_json::from_str(spec.response).unwrap();
                (self.fields(Side::Route, &name, &schema), pretty(&answer))
            }
            None => {
                "GET /ui\nUpgrade: egeon-ndjson".clone_into(&mut ask);
                (Vec::new(), "HTTP/1.1 101".to_owned())
            }
        };
        let old: Vec<String> = spec
            .old
            .iter()
            .map(|(m, p)| format!("{} {p}", m.as_str()))
            .collect();
        let old = if old.is_empty() {
            String::new()
        } else {
            format!("O jeito antigo segue valendo: {}.", old.join(", "))
        };
        json!({
            "n": name,
            "i": input,
            "o": output,
            "q": ask,
            "a": answer,
            "t": format!("{} {old}", spec.note).trim(),
            "eg": spec.cli.unwrap_or_default(),
        })
    }

    fn topic(&mut self, spec: &super::TopicSpec, events: &Value, chat: &Value) -> Value {
        let mut event = match spec.example {
            "CHAT" => chat["subscribe"].clone(),
            name => events[name].clone(),
        };
        if spec.pattern == "chat/<bancada>/<nó>" {
            event["topic"] = json!("chat/w1/front");
        }
        let input: Vec<Field> = spec
            .pattern
            .split('/')
            .filter_map(|part| part.strip_prefix('<')?.strip_suffix('>'))
            .map(|part| match part {
                "caminho" => (
                    part.to_owned(),
                    "texto".to_owned(),
                    true,
                    "no nome do tópico, com / escrita como %2F".to_owned(),
                ),
                _ => (
                    part.to_owned(),
                    "id".to_owned(),
                    true,
                    "no nome do tópico".to_owned(),
                ),
            })
            .collect();
        let schema = self.schemas.events[spec.pattern].clone();
        json!({
            "n": spec.pattern,
            "i": input,
            "o": self.fields(Side::Event, spec.pattern, &schema),
            "q": pretty(&json!({"id": 1, "cmd": "subscribe", "topic": event["topic"]})),
            "a": pretty(&cut(&event)),
            "t": "",
            "eg": "",
        })
    }
}

#[derive(Clone, Copy)]
enum Side {
    Input,
    Output,
    Event,
    Route,
}

/// O que se lê primeiro vem primeiro; o resto, em ordem alfabética.
fn rank(name: &str) -> usize {
    const FIRST: [&str; 13] = [
        "id",
        "re",
        "cmd",
        "ok",
        "topic",
        "workbench",
        "node",
        "target",
        "error",
        "op",
        "kind",
        "name",
        "path",
    ];
    FIRST.iter().position(|f| *f == name).unwrap_or(FIRST.len())
}

/// O exemplo encurtado: o primeiro item de cada lista, e texto longo cortado.
fn cut(value: &Value) -> Value {
    match value {
        Value::Object(map) => Value::Object(map.iter().map(|(k, v)| (k.clone(), cut(v))).collect()),
        Value::Array(list) if list.iter().all(Value::is_number) => {
            let mut short: Vec<Value> = list.iter().take(6).cloned().collect();
            if list.len() > 6 {
                short.push(json!("…"));
            }
            Value::Array(short)
        }
        Value::Array(list) => {
            let mut short: Vec<Value> = list.iter().take(1).map(cut).collect();
            if list.len() > 1 {
                short.push(json!("…"));
            }
            Value::Array(short)
        }
        Value::String(text) if text.chars().count() > 71 => {
            json!(format!("{}…", text.chars().take(70).collect::<String>()))
        }
        other => other.clone(),
    }
}

fn pretty(value: &Value) -> String {
    write(value, 0)
}

fn write(value: &Value, indent: usize) -> String {
    const WIDTH: usize = 46;
    let flat = flat(value);
    if flat.chars().count() + indent <= WIDTH || !(value.is_object() || value.is_array()) {
        return flat;
    }
    let pad = " ".repeat(indent + 2);
    let (open, close, lines): (_, _, Vec<String>) = match value {
        Value::Object(map) => (
            '{',
            '}',
            ordered(map)
                .into_iter()
                .map(|(k, v)| format!("{pad}{}: {}", json!(k), write(v, indent + 2)))
                .collect(),
        ),
        Value::Array(list) => (
            '[',
            ']',
            list.iter()
                .map(|v| format!("{pad}{}", write(v, indent + 2)))
                .collect(),
        ),
        _ => return flat,
    };
    format!(
        "{open}\n{}\n{}{close}",
        lines.join(",\n"),
        " ".repeat(indent)
    )
}

fn flat(value: &Value) -> String {
    match value {
        Value::Object(map) => {
            let inner: Vec<String> = ordered(map)
                .into_iter()
                .map(|(k, v)| format!("{}: {}", json!(k), flat(v)))
                .collect();
            format!("{{{}}}", inner.join(", "))
        }
        Value::Array(list) => {
            let inner: Vec<String> = list.iter().map(flat).collect();
            format!("[{}]", inner.join(", "))
        }
        other => other.to_string(),
    }
}

fn ordered(map: &Map<String, Value>) -> Vec<(&String, &Value)> {
    let mut list: Vec<_> = map.iter().collect();
    list.sort_by_key(|(k, _)| rank(k));
    list
}

fn page(schemas: &Schemas) -> String {
    let (replies, events, chat) = (
        fixture("protocol/replies"),
        fixture("protocol/events"),
        fixture("chat/events"),
    );
    // De vários exemplos do mesmo comando, o mais completo.
    let mut examples: BTreeMap<String, Value> = BTreeMap::new();
    for one in fixture("protocol/commands").as_object().unwrap().values() {
        let name = one["cmd"].as_str().unwrap().to_owned();
        let longer = examples
            .get(&name)
            .is_none_or(|e| e.to_string().len() < one.to_string().len());
        if longer {
            examples.insert(name, one.clone());
        }
    }
    let mut page = Page {
        schemas,
        input: Glossary::new(INPUT),
        output: Glossary::new(OUTPUT),
        event: Glossary::new(EVENT),
    };
    let row = |about: &str, a: Audience, e: &str, ways: Vec<Value>| json!({"d": about, "v": if a == Audience::Public { "P" } else { "I" }, "e": e, "w": ways});
    let letter = |e: Effect| match e {
        Effect::Reads => "L",
        Effect::Changes => "F",
        Effect::Careful => "R",
    };
    let mut sections = Vec::new();
    for subject in Subject::ALL {
        let mut rows = Vec::new();
        for spec in COMMANDS.iter().filter(|c| c.subject == subject) {
            let mut ways = vec![page.command(spec.name, &examples, &replies)];
            for route in ROUTES.iter().filter(|r| r.command == Some(spec.name)) {
                ways.push(page.route(route));
            }
            rows.push(row(spec.about, spec.audience, letter(spec.effect), ways));
        }
        for spec in ROUTES
            .iter()
            .filter(|r| r.subject == subject && r.command.is_none())
        {
            let ways = vec![page.route(spec)];
            rows.push(row(spec.about, spec.audience, letter(spec.effect), ways));
        }
        let live: Vec<Value> = TOPICS
            .iter()
            .filter(|t| t.subject == subject)
            .map(|t| {
                let ways = vec![page.topic(t, &events, &chat)];
                row(t.about, t.audience, "L", ways)
            })
            .collect();
        sections.push(json!({"t": subject.title(), "i": subject.about(),
            "rows": rows, "live": live}));
    }
    page.input.assert_exact("INPUT");
    page.output.assert_exact("OUTPUT");
    page.event.assert_exact("EVENT");
    // `</` dentro do <script> fecharia a página.
    let data = Value::Array(sections).to_string().replace("</", "<\\/");
    PAGE.replace("/*DATA*/", &data)
}

// ── Os arquivos ────────────────────────────────────────────────────────────

fn keep(name: &str, text: &str) {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../docs")
        .join(name);
    if std::fs::read_to_string(&path).ok().as_deref() == Some(text) {
        return;
    }
    assert!(
        std::env::var_os("EGEON_UPDATE_FIXTURES").is_some(),
        "docs/{name} está velho: rode EGEON_UPDATE_FIXTURES=1 cargo test -p egeon-core catalog::docs"
    );
    std::fs::create_dir_all(path.parent().unwrap()).unwrap();
    std::fs::write(&path, text).unwrap();
}

fn text(value: &Value) -> String {
    let mut text = serde_json::to_string_pretty(value).unwrap();
    text.push('\n');
    text
}

#[test]
fn a_documentacao_sai_do_codigo() {
    let schemas = schemas();
    keep("api/openapi.json", &text(&openapi(&schemas)));
    keep("api/asyncapi.json", &text(&asyncapi(&schemas)));
    keep("catalogo-socket.html", &page(&schemas));
}

/// Toda referência aponta para um tipo que existe no arquivo.
#[test]
fn nenhuma_referencia_fica_solta() {
    let schemas = schemas();
    for mut document in [openapi(&schemas), asyncapi(&schemas)] {
        let whole = document.clone();
        each_ref(&mut document, &mut |r| {
            assert!(whole.pointer(&r[1..]).is_some(), "sem definição: {r}");
        });
    }
}

/// O canal ao vivo fala `snake_case`. As rotas HTTP guardam os nomes que os
/// agentes e scripts já leem.
#[test]
fn o_canal_ao_vivo_fala_snake_case() {
    let schemas = schemas();
    let mut wrong = BTreeSet::new();
    let mut seen = BTreeSet::new();
    let mut open: Vec<(String, Value)> = Vec::new();
    open.extend(schemas.inputs.iter().map(|(n, s)| (n.clone(), s.clone())));
    open.extend(
        schemas
            .outputs
            .iter()
            .map(|(n, s)| ((*n).to_owned(), s.clone())),
    );
    open.extend(
        schemas
            .events
            .iter()
            .map(|(n, s)| ((*n).to_owned(), s.clone())),
    );
    while let Some((at, mut schema)) = open.pop() {
        names(&schema, &mut |name| {
            if name.chars().any(|c| c.is_ascii_uppercase()) {
                wrong.insert(format!("{at}: {name}"));
            }
        });
        each_ref(&mut schema, &mut |r| {
            let name = r.trim_start_matches(REF).to_owned();
            if seen.insert(name.clone()) {
                let inner = schemas.defs[&name].clone();
                open.push((name, inner));
            }
        });
    }
    assert!(wrong.is_empty(), "nomes fora do padrão: {wrong:#?}");
}

fn names(schema: &Value, found: &mut impl FnMut(&str)) {
    match schema {
        Value::Object(map) => {
            for (key, inner) in map {
                if let ("properties", Value::Object(fields)) = (key.as_str(), inner) {
                    fields.keys().for_each(|k| found(k));
                    fields.values().for_each(|v| names(v, found));
                } else {
                    names(inner, found);
                }
            }
        }
        Value::Array(list) => list.iter().for_each(|v| names(v, found)),
        _ => {}
    }
}
