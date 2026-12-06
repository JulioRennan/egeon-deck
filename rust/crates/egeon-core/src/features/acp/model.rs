//! As mensagens do ACP (Agent Client Protocol): o envelope JSON-RPC, uma
//! mensagem por linha, e os tipos que o core usa de cada método.
//!
//! A leitura é tolerante como a dos arquivos de `~/.egeon`: chave repetida não
//! derruba a linha (a primeira vence), campo desconhecido é ignorado, e uma
//! `session/update` de tipo novo vira [`SessionUpdate::Other`] em vez de erro.
//! O `agy` manda a mesma capacidade em camelCase e snake_case
//! (`loadSession` e `load_session`) e põe `_meta` de fornecedor em toda parte.

use serde::{Deserialize, Deserializer, Serialize};
use serde_json::{Map, Value, json};

use crate::features::json_file;
use crate::features::usage::TokenUsage;

/// A versão do protocolo que este cliente fala.
pub const PROTOCOL_VERSION: u64 = 1;

/// `session/load` de uma conversa que o agente não tem.
pub const SESSION_NOT_FOUND: i64 = -32002;
pub const METHOD_NOT_FOUND: i64 = -32601;
pub const INVALID_PARAMS: i64 = -32602;

/// Id de pedido JSON-RPC. Os nossos são números; os do agente podem vir como
/// texto (o `agy` pede permissão com `"id":"1"`), e a resposta tem de levar o
/// id exatamente como veio.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(untagged)]
pub enum RequestId {
    Number(i64),
    Text(String),
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RpcError {
    pub code: i64,
    #[serde(default)]
    pub message: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub data: Option<Value>,
}

/// Uma linha do agente, já classificada.
#[derive(Debug, Clone, PartialEq)]
pub enum Incoming {
    /// A resposta a um pedido nosso.
    Response {
        id: RequestId,
        outcome: Result<Value, RpcError>,
    },
    /// Um pedido do agente, que espera resposta (`session/request_permission`).
    Request {
        id: RequestId,
        method: String,
        params: Value,
    },
    /// Uma notificação do agente (`session/update`).
    Notification { method: String, params: Value },
}

/// Classifica uma linha. `Err` diz por que ela não é JSON-RPC.
pub fn parse_line(line: &[u8]) -> Result<Incoming, String> {
    let value: Value = json_file::parse(line).map_err(|e| e.to_string())?;
    let Value::Object(mut message) = value else {
        return Err("não é um objeto".into());
    };
    let id = match message.remove("id") {
        None | Some(Value::Null) => None,
        Some(raw) => Some(serde_json::from_value::<RequestId>(raw).map_err(|e| e.to_string())?),
    };
    let method = match message.remove("method") {
        Some(Value::String(method)) => Some(method),
        Some(_) => return Err("`method` não é texto".into()),
        None => None,
    };
    let params = message.remove("params").unwrap_or(Value::Null);
    match (id, method) {
        (Some(id), Some(method)) => Ok(Incoming::Request { id, method, params }),
        (None, Some(method)) => Ok(Incoming::Notification { method, params }),
        (Some(id), None) => {
            let outcome = match (message.remove("result"), message.remove("error")) {
                (_, Some(error)) if !error.is_null() => {
                    Err(serde_json::from_value(error).map_err(|e| e.to_string())?)
                }
                (result, _) => Ok(result.unwrap_or(Value::Null)),
            };
            Ok(Incoming::Response { id, outcome })
        }
        (None, None) => Err("sem `id` nem `method`".into()),
    }
}

// ── Saída ──────────────────────────────────────────────────────────────────

fn line(message: &Value) -> String {
    // `Value` sempre serializa; o `unwrap_or_default` só cobre o tipo.
    let mut text = serde_json::to_string(message).unwrap_or_default();
    text.push('\n');
    text
}

pub fn encode_request(id: i64, method: &str, params: Value) -> String {
    line(&json!({"jsonrpc": "2.0", "id": id, "method": method, "params": params}))
}

pub fn encode_notification(method: &str, params: Value) -> String {
    line(&json!({"jsonrpc": "2.0", "method": method, "params": params}))
}

pub fn encode_result(id: &RequestId, result: Value) -> String {
    line(&json!({"jsonrpc": "2.0", "id": id, "result": result}))
}

pub fn encode_error(id: &RequestId, code: i64, message: &str) -> String {
    line(&json!({"jsonrpc": "2.0", "id": id, "error": {"code": code, "message": message}}))
}

/// O `initialize` do Egeon: sem `fs` nem `terminal`, o agente usa os próprios
/// arquivos e o próprio shell, e o cliente não precisa implementar nenhum dos
/// dois.
pub fn initialize_params(name: &str, version: &str) -> Value {
    json!({
        "protocolVersion": PROTOCOL_VERSION,
        "clientCapabilities": {
            "fs": {"readTextFile": false, "writeTextFile": false},
            "terminal": false,
        },
        "clientInfo": {"name": name, "version": version},
    })
}

pub fn new_session_params(cwd: &str, meta: Option<&Value>) -> Value {
    let mut params = json!({"cwd": cwd, "mcpServers": []});
    if let (Some(meta), Value::Object(map)) = (meta, &mut params) {
        map.insert("_meta".into(), meta.clone());
    }
    params
}

/// `session/load` e `session/resume` levam os mesmos parâmetros.
pub fn reopen_params(session_id: &str, cwd: &str) -> Value {
    json!({"sessionId": session_id, "cwd": cwd, "mcpServers": []})
}

pub fn prompt_params(session_id: &str, text: &str) -> Value {
    json!({"sessionId": session_id, "prompt": [{"type": "text", "text": text}]})
}

pub fn set_config_params(session_id: &str, config_id: &str, value: &str) -> Value {
    json!({"sessionId": session_id, "configId": config_id, "value": value})
}

pub fn cancel_params(session_id: &str) -> Value {
    json!({"sessionId": session_id})
}

/// A resposta a `session/request_permission`: a opção escolhida, ou
/// `cancelled` quando o turno foi cancelado com o pedido aberto.
pub fn permission_outcome(option_id: Option<&str>) -> Value {
    match option_id {
        Some(option_id) => json!({"outcome": {"outcome": "selected", "optionId": option_id}}),
        None => json!({"outcome": {"outcome": "cancelled"}}),
    }
}

// ── initialize ─────────────────────────────────────────────────────────────

#[derive(Debug, Clone, Default, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct InitializeResult {
    pub protocol_version: Option<u64>,
    pub agent_capabilities: AgentCapabilities,
    pub agent_info: Option<AgentInfo>,
    pub auth_methods: Vec<AuthMethod>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct AgentInfo {
    pub name: String,
    pub version: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct AuthMethod {
    pub id: String,
    pub name: String,
    pub description: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Deserialize)]
#[serde(from = "RawCapabilities")]
pub struct AgentCapabilities {
    pub load_session: bool,
    pub prompt: PromptCapabilities,
    pub session: SessionCapabilities,
    /// O `_meta` do agente, como veio: é por ele que se sabe da extensão de
    /// system prompt do `agy` (`antigravity.systemPrompt.append`).
    pub meta: Option<Value>,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct PromptCapabilities {
    pub image: bool,
    pub audio: bool,
    pub embedded_context: bool,
}

/// Cada capacidade vem como objeto vazio (`"resume": {}`): presente é ter.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct SessionCapabilities {
    pub resume: bool,
    pub load: bool,
    pub list: bool,
    pub fork: bool,
    pub close: bool,
}

impl SessionCapabilities {
    fn from_map(map: &Map<String, Value>) -> Self {
        let has = |key: &str| map.get(key).is_some_and(|v| !v.is_null());
        Self {
            resume: has("resume"),
            load: has("load"),
            list: has("list"),
            fork: has("fork"),
            close: has("close"),
        }
    }
}

/// As duas grafias que o `agy` manda lado a lado. Com `alias` o serde recusaria
/// o objeto inteiro por campo duplicado.
#[derive(Deserialize, Default)]
#[serde(default)]
struct RawCapabilities {
    #[serde(rename = "loadSession")]
    load_session: Option<bool>,
    #[serde(rename = "load_session")]
    load_session_snake: Option<bool>,
    #[serde(rename = "promptCapabilities")]
    prompt: PromptCapabilities,
    #[serde(rename = "sessionCapabilities")]
    session: Option<Map<String, Value>>,
    #[serde(rename = "session_capabilities")]
    session_snake: Option<Map<String, Value>>,
    #[serde(rename = "_meta")]
    meta: Option<Value>,
}

impl From<RawCapabilities> for AgentCapabilities {
    fn from(raw: RawCapabilities) -> Self {
        let session = raw
            .session
            .or(raw.session_snake)
            .map(|map| SessionCapabilities::from_map(&map))
            .unwrap_or_default();
        Self {
            load_session: raw
                .load_session
                .or(raw.load_session_snake)
                .unwrap_or(session.load),
            prompt: raw.prompt,
            session,
            meta: raw.meta,
        }
    }
}

// ── session/new, load, resume ──────────────────────────────────────────────

/// O que `session/new` (e `load`/`resume`) devolve.
#[derive(Debug, Clone, Default, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SessionSetup {
    /// Ausente na resposta de `load` pelo protocolo; o `agy` o manda mesmo assim.
    pub session_id: Option<String>,
    pub models: Option<SessionModels>,
    pub modes: Option<SessionModes>,
    #[serde(deserialize_with = "lenient_list")]
    pub config_options: Vec<ConfigOption>,
    #[serde(rename = "_meta")]
    pub meta: Option<Value>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SessionModels {
    #[serde(deserialize_with = "lenient_list")]
    pub available_models: Vec<ModelInfo>,
    pub current_model_id: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct ModelInfo {
    pub model_id: String,
    pub name: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SessionModes {
    pub current_mode_id: Option<String>,
    #[serde(deserialize_with = "lenient_list")]
    pub available_modes: Vec<SessionMode>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct SessionMode {
    pub id: String,
    pub name: String,
    pub description: Option<String>,
}

/// Um seletor que o agente oferece: no `agy`, `model` (a família),
/// `thought_level` (o esforço) e `mode`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct ConfigOption {
    pub id: String,
    pub name: String,
    pub category: Option<String>,
    #[serde(rename = "type")]
    pub kind: Option<String>,
    #[serde(deserialize_with = "text_or_none")]
    pub current_value: Option<String>,
    #[serde(deserialize_with = "choices")]
    pub options: Vec<ConfigChoice>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct ConfigChoice {
    pub value: String,
    pub name: String,
    pub description: Option<String>,
}

/// A resposta de `session/set_config_option`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct ConfigOptions {
    #[serde(deserialize_with = "lenient_list")]
    pub config_options: Vec<ConfigOption>,
}

// ── session/prompt ─────────────────────────────────────────────────────────

#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PromptResponse {
    pub stop_reason: StopReason,
    #[serde(default)]
    pub usage: Option<PromptUsage>,
}

#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
#[serde(from = "String")]
pub enum StopReason {
    EndTurn,
    MaxTokens,
    MaxTurnRequests,
    Refusal,
    Cancelled,
    Other(String),
}

impl From<String> for StopReason {
    fn from(text: String) -> Self {
        match text.as_str() {
            "end_turn" => Self::EndTurn,
            "max_tokens" => Self::MaxTokens,
            "max_turn_requests" => Self::MaxTurnRequests,
            "refusal" => Self::Refusal,
            "cancelled" => Self::Cancelled,
            _ => Self::Other(text),
        }
    }
}

/// O consumo de um turno.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct PromptUsage {
    pub input_tokens: u64,
    pub output_tokens: u64,
    pub cached_read_tokens: u64,
    pub cached_write_tokens: u64,
    pub thought_tokens: u64,
    pub total_tokens: u64,
}

impl PromptUsage {
    /// Nas tarifas do registro de consumo. Medido no `agy`: entrada, cache e
    /// saída somam o total, com o pensamento dentro da saída e a leitura do
    /// cache fora da entrada, como no Claude.
    pub fn tokens(&self) -> TokenUsage {
        let int = |n: u64| i64::try_from(n).unwrap_or(i64::MAX);
        TokenUsage {
            input: int(self.input_tokens),
            output: int(self.output_tokens),
            cache_write5m: int(self.cached_write_tokens),
            cache_write1h: 0,
            cache_read: int(self.cached_read_tokens),
        }
    }
}

// ── session/update ─────────────────────────────────────────────────────────

#[derive(Debug, Clone, PartialEq)]
pub enum SessionUpdate {
    UserMessageChunk(Content),
    AgentMessageChunk(Content),
    AgentThoughtChunk(Content),
    ToolCall(ToolCall),
    ToolCallUpdate(ToolCall),
    Plan(Vec<PlanEntry>),
    AvailableCommands(Vec<AvailableCommand>),
    CurrentMode(String),
    ConfigOptions(Vec<ConfigOption>),
    /// Contexto usado e a janela do modelo, em tokens.
    Usage {
        used: u64,
        size: u64,
    },
    /// O título que o agente dá à conversa.
    Info {
        title: Option<String>,
    },
    /// Tipo que este cliente não conhece, ou que não leu: o nome e o corpo.
    Other {
        kind: String,
        raw: Value,
    },
}

/// Os parâmetros de `session/update`.
#[derive(Debug, Clone, PartialEq)]
pub struct UpdateNotice {
    pub session_id: Option<String>,
    pub update: SessionUpdate,
}

impl UpdateNotice {
    pub fn from_params(params: Value) -> Option<Self> {
        let Value::Object(mut params) = params else {
            return None;
        };
        let session_id = match params.remove("sessionId") {
            Some(Value::String(id)) => Some(id),
            _ => None,
        };
        let update = SessionUpdate::from_value(params.remove("update")?);
        Some(Self { session_id, update })
    }
}

impl SessionUpdate {
    pub fn from_value(raw: Value) -> Self {
        let kind = raw
            .get("sessionUpdate")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned();
        let parsed = match kind.as_str() {
            "user_message_chunk" => content_of(&raw).map(Self::UserMessageChunk),
            "agent_message_chunk" => content_of(&raw).map(Self::AgentMessageChunk),
            "agent_thought_chunk" => content_of(&raw).map(Self::AgentThoughtChunk),
            "tool_call" => ToolCall::from_value(&raw).map(Self::ToolCall),
            "tool_call_update" => ToolCall::from_value(&raw).map(Self::ToolCallUpdate),
            "plan" => field::<Entries>(&raw).map(|e| Self::Plan(e.entries)),
            "available_commands_update" => {
                field::<Commands>(&raw).map(|c| Self::AvailableCommands(c.available_commands))
            }
            "current_mode_update" => raw
                .get("currentModeId")
                .and_then(Value::as_str)
                .map(|id| Self::CurrentMode(id.to_owned())),
            "config_option_update" => {
                field::<ConfigOptions>(&raw).map(|c| Self::ConfigOptions(c.config_options))
            }
            "usage_update" => field::<UsageNotice>(&raw).map(|u| Self::Usage {
                used: u.used,
                size: u.size,
            }),
            "session_info_update" => Some(Self::Info {
                title: raw.get("title").and_then(Value::as_str).map(str::to_owned),
            }),
            _ => None,
        };
        parsed.unwrap_or(Self::Other { kind, raw })
    }
}

fn field<T: serde::de::DeserializeOwned>(raw: &Value) -> Option<T> {
    serde_json::from_value(raw.clone()).ok()
}

fn content_of(raw: &Value) -> Option<Content> {
    raw.get("content").map(|c| Content::from_value(c.clone()))
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct Entries {
    #[serde(deserialize_with = "lenient_list")]
    entries: Vec<PlanEntry>,
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase", default)]
struct Commands {
    #[serde(deserialize_with = "lenient_list")]
    available_commands: Vec<AvailableCommand>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct UsageNotice {
    used: u64,
    size: u64,
}

/// Um bloco de conteúdo. Só o texto o core lê por ora; o resto (imagem,
/// recurso) segue como veio.
#[derive(Debug, Clone, PartialEq)]
pub enum Content {
    Text(String),
    Other(Value),
}

impl Content {
    pub fn from_value(raw: Value) -> Self {
        let text = (raw.get("type").and_then(Value::as_str) == Some("text"))
            .then(|| raw.get("text").and_then(Value::as_str))
            .flatten();
        match text {
            Some(text) => Self::Text(text.to_owned()),
            None => Self::Other(raw),
        }
    }

    pub fn text(&self) -> Option<&str> {
        match self {
            Self::Text(text) => Some(text),
            Self::Other(_) => None,
        }
    }
}

/// Uma chamada de ferramenta, no `tool_call`, no `tool_call_update` e no pedido
/// de permissão. No update todo campo é opcional: vem só o que mudou.
#[derive(Debug, Clone, Default, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct ToolCall {
    pub tool_call_id: String,
    pub title: Option<String>,
    /// `read`, `edit`, `execute`, `search`, `fetch`, `think`, `other`…
    pub kind: Option<String>,
    /// `pending`, `in_progress`, `completed`, `failed`.
    pub status: Option<String>,
    /// O nome da ferramenta e os argumentos, como o `agy` os manda além do
    /// protocolo (`run_command`, `ask_question`).
    pub name: Option<String>,
    pub args: Option<Value>,
    pub raw_input: Option<Value>,
    pub raw_output: Option<Value>,
    pub content: Option<Vec<Value>>,
    pub locations: Option<Vec<Value>>,
}

impl ToolCall {
    fn from_value(raw: &Value) -> Option<Self> {
        field::<Self>(raw).filter(|call| !call.tool_call_id.is_empty())
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct PlanEntry {
    pub content: String,
    pub priority: Option<String>,
    pub status: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct AvailableCommand {
    pub name: String,
    pub description: String,
}

// ── session/request_permission ─────────────────────────────────────────────

#[derive(Debug, Clone, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PermissionRequest {
    #[serde(default)]
    pub session_id: Option<String>,
    #[serde(default)]
    pub tool_call: ToolCall,
    #[serde(default, deserialize_with = "lenient_list")]
    pub options: Vec<PermissionOption>,
}

#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PermissionOption {
    pub option_id: String,
    #[serde(default)]
    pub name: String,
    pub kind: PermissionKind,
}

#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
#[serde(from = "String")]
pub enum PermissionKind {
    AllowOnce,
    AllowAlways,
    RejectOnce,
    RejectAlways,
    Other(String),
}

impl From<String> for PermissionKind {
    fn from(text: String) -> Self {
        match text.as_str() {
            "allow_once" => Self::AllowOnce,
            "allow_always" => Self::AllowAlways,
            "reject_once" => Self::RejectOnce,
            "reject_always" => Self::RejectAlways,
            _ => Self::Other(text),
        }
    }
}

// ── Leitura tolerante ──────────────────────────────────────────────────────

/// Lista em que o item que não lê sai sozinho, sem levar a lista inteira.
fn lenient_list<'de, D, T>(deserializer: D) -> Result<Vec<T>, D::Error>
where
    D: Deserializer<'de>,
    T: serde::de::DeserializeOwned,
{
    let items = Option::<Vec<Value>>::deserialize(deserializer)?.unwrap_or_default();
    Ok(items
        .into_iter()
        .filter_map(|item| serde_json::from_value(item).ok())
        .collect())
}

/// As opções de um seletor. O protocolo permite agrupá-las
/// (`{group, name, options:[…]}`): os grupos são achatados.
fn choices<'de, D>(deserializer: D) -> Result<Vec<ConfigChoice>, D::Error>
where
    D: Deserializer<'de>,
{
    fn flatten(items: Vec<Value>, into: &mut Vec<ConfigChoice>) {
        for item in items {
            if item.get("value").is_some() {
                if let Ok(choice) = serde_json::from_value(item) {
                    into.push(choice);
                }
            } else if let Some(Value::Array(inner)) = item.get("options") {
                flatten(inner.clone(), into);
            }
        }
    }
    let items = Option::<Vec<Value>>::deserialize(deserializer)?.unwrap_or_default();
    let mut result = Vec::new();
    flatten(items, &mut result);
    Ok(result)
}

/// Texto, ou nada: o valor de um seletor que não é texto não derruba o seletor.
fn text_or_none<'de, D>(deserializer: D) -> Result<Option<String>, D::Error>
where
    D: Deserializer<'de>,
{
    Ok(match Option::<Value>::deserialize(deserializer)? {
        Some(Value::String(text)) => Some(text),
        Some(Value::Bool(b)) => Some(b.to_string()),
        Some(Value::Number(n)) => Some(n.to_string()),
        _ => None,
    })
}
