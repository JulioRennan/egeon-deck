//! `egeon hook <evento>` — porte do `agent-hook.sh` que o Swift instalava.
//!
//! Conta ao app o que acabou de acontecer neste terminal. Três regras, e as
//! três mordem se ignoradas:
//!
//! - o **stdout do `UserPromptSubmit` entra no contexto do prompt**: o gancho
//!   não escreve nada, salvo a decisão do `permission`;
//! - **exit 2 apaga o prompt** e **impede o agente de parar**: aqui nada
//!   devolve erro, o processo sempre sai com 0;
//! - o gancho **roda síncrono e segura a TUI**: cada aviso tem teto de 1s.
//!
//! O `transcript_path` carrega a pasta do usuário, então a query é montada
//! aqui, com cada campo escapado — um home com espaço não vira dois campos.
//!
//! Divergências aceitas do python, só com tipos que o Claude Code não manda:
//! `background_tasks` ou `session_crons` que não seja lista valem lista vazia
//! (o python contava o `len` de dict e texto, e estourava em número); `type`
//! ou `description` que não seja texto não esvazia a query (o python estourava);
//! o `str()` de valor que não é texto sai em JSON (`true`, `["a"]`) e não em
//! Python (`True`, `['a']`); `NaN` é recusado. Payload que não é JSON, ou cujo
//! `session_id` e `transcript_path` são verdadeiros e não texto, esvazia a
//! query, como lá.

use std::io::Write;
use std::path::Path;
use std::time::{Duration, Instant};

use serde_json::{Map, Value, json};

use crate::encode::{quote, quote_all};
use crate::http::{self, Limit};
use crate::pyjson::Json;

/// Teto de cada aviso ao app.
const POST_LIMIT: Duration = Duration::from_secs(1);

/// Quanto do prompt vai ao app: o core usa os primeiros 1500 caracteres para
/// dar nome à bancada.
const PROMPT_BODY_CHARS: usize = 2000;

/// Prazo de cada operação da conversa do gancho de permissão.
const PERMISSION_OP_LIMIT: Duration = Duration::from_secs(3);

/// Quanto o gancho de permissão espera a resposta do chat: sem prazo. Quem o
/// encerra é o app (`gone`, quando a pergunta fecha em outro lugar) ou o
/// timeout do CLI (`hooks::PERMISSION_WAIT` no core).
pub const PERMISSION_WAIT: Duration = Duration::MAX;

/// De quanto em quanto o gancho de permissão pergunta se o chat respondeu.
pub const PERMISSION_POLL: Duration = Duration::from_millis(400);

/// O que o gancho pode relatar na rota `/activity` — o contrato (ADR-014,
/// ADR-024, ADR-072). O desconhecido morre na borda, não num `default`
/// silencioso.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ActivityEvent {
    /// `Stop`: o turno acabou.
    Stop,
    /// `UserPromptSubmit`: diz qual conversa está aberta.
    Prompt,
    /// `Notification`: pedido de permissão.
    Ask,
    /// `SessionStart`: a TUI subiu e está pronta para receber prompt.
    Start,
    /// `StopFailure`: o turno morreu por erro da API.
    Failure,
}

impl ActivityEvent {
    pub const ALL: [ActivityEvent; 5] = [
        ActivityEvent::Stop,
        ActivityEvent::Prompt,
        ActivityEvent::Ask,
        ActivityEvent::Start,
        ActivityEvent::Failure,
    ];

    pub fn raw(self) -> &'static str {
        match self {
            ActivityEvent::Stop => "stop",
            ActivityEvent::Prompt => "prompt",
            ActivityEvent::Ask => "ask",
            ActivityEvent::Start => "start",
            ActivityEvent::Failure => "failure",
        }
    }

    pub fn parse(raw: &str) -> Option<ActivityEvent> {
        Self::ALL.into_iter().find(|e| e.raw() == raw)
    }

    /// Para a mensagem de erro da rota: o que ela aceita, por extenso.
    pub fn expected() -> String {
        Self::ALL.map(ActivityEvent::raw).join("|")
    }
}

/// O relógio do gancho de permissão, para o teste avançar o tempo.
pub trait Clock {
    fn now(&self) -> Instant;
    fn sleep(&self, duration: Duration);
}

pub struct SystemClock;

impl Clock for SystemClock {
    fn now(&self) -> Instant {
        Instant::now()
    }

    fn sleep(&self, duration: Duration) {
        std::thread::sleep(duration);
    }
}

/// Onde o gancho roda: o socket do app, se estamos dentro do Egeon, e quanto
/// o `permission` espera.
pub struct Setup<'a> {
    pub sock: &'a Path,
    /// `EGEON_TARGET` presente. Fora do Egeon (claude aberto num terminal
    /// comum) não há a quem contar. A variável NÃO diz quem somos: o app
    /// descobre pelo processo que abriu a conexão (ADR-040).
    pub in_egeon: bool,
    pub clock: &'a dyn Clock,
    pub permission_wait: Duration,
}

/// Roda o gancho. Só o `permission` escreve em `out`.
pub fn run(event: &[u8], payload: &[u8], setup: &Setup, out: &mut dyn Write) {
    if !setup.in_egeon {
        return;
    }
    // O shell guardava o payload em `$(cat)`, que tira as quebras de linha do
    // fim; o corpo do `permission` seguia assim.
    let trimmed = trim_newlines(payload);
    let sock = setup.sock;
    match event {
        b"prompt" => {
            let query = prompt_query(trimmed);
            if !query.is_empty() {
                // O texto vai no corpo: é o que dá nome à bancada sem
                // adivinhar pelas teclas, e o core que não o lê o ignora.
                // Só o começo: o nome sai dele, e um colado de megabytes não
                // pode gastar o segundo do gancho nem atrasar o registro da
                // conversa.
                let prompt: String = parse_object(trimmed)
                    .and_then(|d| {
                        d.get("prompt")
                            .and_then(Value::as_str)
                            .map(|p| p.chars().take(PROMPT_BODY_CHARS).collect())
                    })
                    .unwrap_or_default();
                let _ = http::request(
                    sock,
                    "POST",
                    format!("/conversation?{query}").as_bytes(),
                    (!prompt.is_empty()).then_some(prompt.as_bytes()),
                    Limit::Total(POST_LIMIT),
                );
            }
        }
        b"stop" => post(
            sock,
            &format!("/activity?event=stop&{}", stop_query(trimmed)),
        ),
        b"start" => {
            // O `/clear` abre outra conversa sem passar pelo gancho de prompt,
            // e até o próximo prompt o app seguiria apontando para a velha.
            // Só esse caso: no arranque, quem decide a conversa ainda é o app.
            let query = start_query(trimmed);
            if !query.is_empty() {
                post(sock, &format!("/conversation?{query}&noturn=1"));
            }
            post(sock, "/activity?event=start");
        }
        b"say" => {
            if let Some(body) = said_line(trimmed) {
                let _ = http::request(
                    sock,
                    "POST",
                    b"/activity?event=say",
                    Some(&body),
                    Limit::Total(POST_LIMIT),
                );
            }
        }
        b"ask" => post(sock, "/activity?event=ask"),
        b"failure" => {
            let query = failure_query(trimmed);
            let query = if query.is_empty() {
                "error=unknown"
            } else {
                &query
            };
            post(sock, &format!("/activity?event=failure&{query}"));
        }
        b"permission" => {
            if let Some(decision) = permission(trimmed, setup) {
                let _ = writeln!(out, "{decision}");
            }
        }
        _ => {}
    }
}

/// `egeon hook limits`, a linha de status do Claude Code: conta ao app os
/// limites da conta e depois roda a linha de status que você configurou, que a
/// nossa encobriu. `claude_dir` é a pasta de configuração do Claude.
pub fn limits(payload: &[u8], sock: &Path, claude_dir: &Path, out: &mut dyn Write) {
    let Some(status) = parse_object(payload) else {
        return;
    };
    if let Some(report) = limits_report(&status, claude_dir) {
        let _ = http::request(
            sock,
            "POST",
            b"/limits",
            Some(report.to_string().as_bytes()),
            Limit::Total(POST_LIMIT),
        );
    }
    if let Some(command) = own_statusline(&status, claude_dir)
        && let Some(line) = run_statusline(&command, payload)
    {
        let _ = out.write_all(&line);
    }
}

fn limits_report(status: &Map<String, Value>, claude_dir: &Path) -> Option<Value> {
    let account = claude_dir.file_name()?.to_string_lossy();
    let Some(limits) = status.get("rate_limits").and_then(Value::as_object) else {
        // Os limites só vêm depois da primeira resposta: sem eles e já tendo
        // respondido, a conta é de chave de API ou de gateway.
        let answered = status
            .get("cost")?
            .get("total_api_duration_ms")?
            .as_f64()
            .is_some_and(|ms| ms > 0.0);
        if !answered {
            return None;
        }
        // Uma conversa retomada já traz o tempo das respostas de antes, e os
        // limites só voltam na próxima: com assinatura, é só esperar.
        return Some(if has_subscription(claude_dir) {
            serde_json::json!({"account": account, "subscription": true})
        } else {
            serde_json::json!({"account": account, "unlimited_dir": claude_dir})
        });
    };
    let window = |key: &str| {
        let window = limits.get(key)?;
        let used = window.get("used_percentage")?.as_f64()?;
        let resets = window.get("resets_at")?;
        let resets = resets
            .as_u64()
            .or_else(|| resets.as_f64().map(|f| f as u64))?;
        Some(serde_json::json!({"used_percentage": used, "resets_at": resets}))
    };
    let (five_hour, seven_day) = (window("five_hour"), window("seven_day"));
    if five_hour.is_none() && seven_day.is_none() {
        return None;
    }
    Some(serde_json::json!({"account": account, "five_hour": five_hour, "seven_day": seven_day}))
}

/// O que faz o Claude Code deixar a conta logada de lado e cobrar por uso.
const PAID_BY_USE: [&str; 6] = [
    "ANTHROPIC_API_KEY",
    "ANTHROPIC_AUTH_TOKEN",
    "ANTHROPIC_BASE_URL",
    "CLAUDE_CODE_USE_BEDROCK",
    "CLAUDE_CODE_USE_VERTEX",
    "CLAUDE_CODE_USE_FOUNDRY",
];

/// Há uma conta do Claude logada na pasta, e é ela que responde. Do arquivo só
/// interessa se a conta está lá; token ele não guarda.
fn has_subscription(claude_dir: &Path) -> bool {
    let read = |file: &Path| parse_object(&std::fs::read(file).ok()?);
    let logged = [
        Some(claude_dir.join(".claude.json")),
        // A pasta padrão guarda o dela ao lado, na home.
        (claude_dir.file_name() == Some(".claude".as_ref()))
            .then(|| claude_dir.with_file_name(".claude.json")),
    ]
    .into_iter()
    .flatten()
    .filter_map(|file| read(&file))
    .any(|config| config.get("oauthAccount").is_some_and(Value::is_object));
    let settings = read(&claude_dir.join("settings.json")).unwrap_or_default();
    let filled = |v: &Value| v.as_str().is_some_and(|v| !v.is_empty());
    let by_use = settings.get("apiKeyHelper").is_some_and(filled)
        || PAID_BY_USE.iter().any(|key| {
            std::env::var_os(key).is_some_and(|v| !v.is_empty())
                || settings
                    .get("env")
                    .and_then(|env| env.get(key))
                    .is_some_and(filled)
        });
    logged && !by_use
}

/// O comando da linha de status do projeto ou da sua configuração, na ordem em
/// que o Claude Code os lê.
fn own_statusline(status: &Map<String, Value>, claude_dir: &Path) -> Option<String> {
    let project = status
        .get("workspace")
        .and_then(|w| w.get("project_dir"))
        .and_then(Value::as_str)
        .map(|dir| Path::new(dir).join(".claude"));
    let project = project
        .iter()
        .flat_map(|dir| [dir.join("settings.local.json"), dir.join("settings.json")]);
    project
        .chain([claude_dir.join("settings.json")])
        .find_map(|file| {
            let settings = parse_object(&std::fs::read(file).ok()?)?;
            let command = settings.get("statusLine")?.get("command")?.as_str()?;
            Some(command.to_owned())
        })
}

fn run_statusline(command: &str, payload: &[u8]) -> Option<Vec<u8>> {
    let mut child = std::process::Command::new("/bin/sh")
        .args(["-c", command])
        .stdin(std::process::Stdio::piped())
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::null())
        .spawn()
        .ok()?;
    // Quem não lê o stdin fecha o cano: não é erro.
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(payload);
    }
    let done = child.wait_with_output().ok()?;
    done.status.success().then_some(done.stdout)
}

fn trim_newlines(bytes: &[u8]) -> &[u8] {
    let end = bytes.iter().rposition(|&b| b != b'\n').map_or(0, |i| i + 1);
    &bytes[..end]
}

/// `MessageDisplay`: as linhas que o agente acabou de escrever, para a conversa
/// por voz. As de um subagente não são a resposta.
fn said_line(payload: &[u8]) -> Option<Vec<u8>> {
    let d = parse_object(payload)?;
    if d.get("agent_id").is_some_and(truthy) {
        return None;
    }
    serde_json::to_vec(&json!({
        "message": d.get("message_id")?.as_str()?,
        "index": d.get("index")?.as_u64()?,
        "last": d.get("final").is_some_and(truthy),
        "text": d.get("delta")?.as_str()?,
    }))
    .ok()
}

/// Aviso sem resposta que importe: app fora do ar não pode atrasar nem
/// derrubar o gancho.
fn post(sock: &Path, target: &str) {
    let _ = http::request(
        sock,
        "POST",
        target.as_bytes(),
        None,
        Limit::Total(POST_LIMIT),
    );
}

fn parse_object(payload: &[u8]) -> Option<Map<String, Value>> {
    match serde_json::from_slice(payload) {
        Ok(Value::Object(map)) => Some(map),
        _ => None,
    }
}

/// `d.get(chave) or ""`, antes de escapar. `None` quando o valor é verdadeiro e
/// não é texto: a query inteira fica vazia.
fn text_or_empty(map: &Map<String, Value>, key: &str) -> Option<String> {
    match map.get(key) {
        None | Some(Value::Null | Value::Bool(false)) => Some(String::new()),
        Some(Value::String(s)) => Some(s.clone()),
        Some(Value::Number(n)) if n.as_f64() == Some(0.0) => Some(String::new()),
        Some(Value::Array(a)) if a.is_empty() => Some(String::new()),
        Some(Value::Object(o)) if o.is_empty() => Some(String::new()),
        Some(_) => None,
    }
}

/// O texto de um valor que sobrou depois do `or`.
fn display(value: &Value) -> String {
    match value {
        Value::String(s) => s.clone(),
        other => other.to_string(),
    }
}

fn truthy(value: &Value) -> bool {
    match value {
        Value::Null | Value::Bool(false) => false,
        Value::Number(n) => n.as_f64() != Some(0.0),
        Value::String(s) => !s.is_empty(),
        Value::Array(a) => !a.is_empty(),
        Value::Object(o) => !o.is_empty(),
        Value::Bool(true) => true,
    }
}

/// `a or b or ""` sobre os campos de um objeto.
fn first_truthy(map: &Map<String, Value>, keys: &[&str]) -> String {
    keys.iter()
        .filter_map(|k| map.get(*k))
        .find(|v| truthy(v))
        .map(display)
        .unwrap_or_default()
}

fn first_chars(text: &str, count: usize) -> String {
    text.chars().take(count).collect()
}

fn last_chars(text: &str, count: usize) -> String {
    let total = text.chars().count();
    text.chars().skip(total.saturating_sub(count)).collect()
}

/// A conversa aberta. Vazia quando o payload não traz sessão — ou não é o
/// JSON esperado: o gancho nunca falha por isso.
fn prompt_query(payload: &[u8]) -> String {
    conversation_query(payload, |_| true).unwrap_or_default()
}

fn start_query(payload: &[u8]) -> String {
    conversation_query(payload, |d| {
        d.get("source").and_then(Value::as_str) == Some("clear")
    })
    .unwrap_or_default()
}

fn conversation_query(
    payload: &[u8],
    when: impl Fn(&Map<String, Value>) -> bool,
) -> Option<String> {
    let d = parse_object(payload)?;
    let id = text_or_empty(&d, "session_id")?;
    if id.is_empty() || !when(&d) {
        return Some(String::new());
    }
    let transcript = text_or_empty(&d, "transcript_path")?;
    Some(format!(
        "id={}&transcript={}",
        quote(&id),
        quote(&transcript)
    ))
}

/// O transcript vai junto: o histórico do chat lê o turno dele. `bg` é o
/// trabalho de fundo que vai acordar o agente (tarefas mais crons) e `last` o
/// fim da última mensagem, de onde sai o marcador sem esperar o transcript ser
/// gravado (ADR-067). Os dois só vão quando o CLI manda. `bgw` são os vigias
/// de página publicada, que o CLI arma sozinho a cada publicação e nunca
/// terminam (ADR-081).
fn stop_query(payload: &[u8]) -> String {
    stop_query_inner(payload).unwrap_or_default()
}

fn stop_query_inner(payload: &[u8]) -> Option<String> {
    let d = parse_object(payload)?;
    let transcript = text_or_empty(&d, "transcript_path")?;
    let mut query = format!("transcript={}", quote(&transcript));

    if d.contains_key("background_tasks") || d.contains_key("session_crons") {
        let list = |key: &str| match d.get(key) {
            Some(Value::Array(items)) => items.clone(),
            _ => Vec::new(),
        };
        let tasks = list("background_tasks");
        let crons = list("session_crons");
        let objects = |items: &[Value]| -> Vec<Map<String, Value>> {
            items
                .iter()
                .filter_map(|v| v.as_object().cloned())
                .collect()
        };
        let task_objects = objects(&tasks);
        let cron_objects = objects(&crons);

        let watchers = task_objects
            .iter()
            .filter(|x| {
                x.get("type").and_then(Value::as_str) == Some("monitor")
                    && x.get("description")
                        .and_then(Value::as_str)
                        .is_some_and(|d| d.contains("(auto-armed on publish)"))
            })
            .count();
        query.push_str(&format!("&bg={}", tasks.len() + crons.len()));
        query.push_str(&format!("&bgw={watchers}"));

        let mut notes: Vec<String> = task_objects
            .iter()
            .map(|x| {
                let kind = first_truthy(x, &["type"]);
                let what = first_truthy(x, &["description", "command"]);
                first_chars(&format!("{kind}: {what}"), 80)
            })
            .collect();
        notes.extend(cron_objects.iter().map(|c| {
            format!(
                "cron: {}",
                first_chars(&first_truthy(c, &["prompt", "cron"]), 60)
            )
        }));
        query.push_str(&format!("&bgd={}", quote_all(&notes.join(" | "))));
    }

    if let Some(Value::String(last)) = d.get("last_assistant_message")
        && !last.is_empty()
    {
        query.push_str(&format!("&last={}", quote_all(&last_chars(last, 400))));
    }
    Some(query)
}

/// O tipo do erro decide se o app tenta de novo; o detalhe é o que a API
/// disse, para o card e a notificação (ADR-072).
fn failure_query(payload: &[u8]) -> String {
    let Some(d) = parse_object(payload) else {
        return String::new();
    };
    let error = match d.get("error").filter(|v| truthy(v)) {
        Some(v) => display(v),
        None => "unknown".to_owned(),
    };
    let mut query = format!("error={}", quote(&error));
    if let Some(Value::String(detail)) = d.get("error_details")
        && !detail.is_empty()
    {
        query.push_str(&format!("&detail={}", quote_all(&first_chars(detail, 300))));
    }
    query
}

/// Abre o pedido no app e espera a resposta do chat. O diálogo do CLI
/// continua na tela enquanto isto roda, e responder lá também vale: aí o app
/// diz `gone` e o gancho sai sem imprimir nada (ADR-068). Só o que sai no
/// stdout é a decisão, e só quando ela veio daqui.
fn permission(payload: &[u8], setup: &Setup) -> Option<String> {
    // O gancho antigo mandava `Content-Length` em toda requisição, GET também.
    let call = |method: &str, target: &str, body: &[u8]| -> Option<Json> {
        let response = http::request(
            setup.sock,
            method,
            target.as_bytes(),
            Some(body),
            Limit::PerOp(PERMISSION_OP_LIMIT),
        )
        .ok()?;
        let raw: &[u8] = if response.body.is_empty() {
            b"{}"
        } else {
            &response.body
        };
        Json::parse(raw).ok()
    };

    let opened = call("POST", "/permission", payload)?;
    let id = opened.get("id").filter(|v| v.is_truthy())?;
    // O id vai como veio, sem escapar, como no gancho antigo; o que não é
    // texto estourava na concatenação e o gancho saía calado.
    let id = id.as_str()?;

    let end = setup.clock.now().checked_add(setup.permission_wait);
    while end.is_none_or(|end| setup.clock.now() < end) {
        setup.clock.sleep(PERMISSION_POLL);
        let reply = call("GET", &format!("/permission?id={id}"), &[])?;
        match reply.get("state").and_then(Json::as_str) {
            Some("answered") => {
                let output = reply.get("output").filter(|v| v.is_truthy());
                return Some(
                    output
                        .map_or_else(|| Json::Object(Vec::new()), Clone::clone)
                        .dumps(),
                );
            }
            Some("pending") => {}
            _ => return None,
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    // Porte de HookEventTests: o contrato da rota /activity, o que o gancho
    // pode relatar.
    #[test]
    fn os_eventos_conhecidos() {
        assert_eq!(ActivityEvent::parse("start"), Some(ActivityEvent::Start));
        assert_eq!(ActivityEvent::parse("stop"), Some(ActivityEvent::Stop));
        assert_eq!(ActivityEvent::parse("prompt"), Some(ActivityEvent::Prompt));
        assert_eq!(ActivityEvent::parse("ask"), Some(ActivityEvent::Ask));
    }

    // O desconhecido morre na borda do socket, não num default silencioso.
    #[test]
    fn evento_desconhecido_nao_converte() {
        assert_eq!(ActivityEvent::parse("recap"), None);
        assert_eq!(ActivityEvent::parse(""), None);
        assert_eq!(ActivityEvent::parse("Stop"), None);
    }

    #[test]
    fn expected_lista_todos_os_casos() {
        assert_eq!(ActivityEvent::expected(), "stop|prompt|ask|start|failure");
    }

    #[test]
    fn consultas_por_evento() {
        assert_eq!(
            prompt_query(br#"{"session_id":"s 1","transcript_path":"/Users/a b/t.jsonl"}"#),
            "id=s%201&transcript=/Users/a%20b/t.jsonl"
        );
        assert_eq!(prompt_query(br#"{"transcript_path":"/x"}"#), "");
        assert_eq!(prompt_query(b"isto nao e json"), "");
        assert_eq!(prompt_query(b"[1]"), "");
        // Valor verdadeiro que não é texto esvazia a query.
        assert_eq!(prompt_query(br#"{"session_id":5}"#), "");
    }

    #[test]
    fn start_so_leva_a_conversa_no_clear() {
        let clear = br#"{"session_id":"s","transcript_path":"/t","source":"clear"}"#;
        let startup = br#"{"session_id":"s","transcript_path":"/t","source":"startup"}"#;
        assert_eq!(start_query(clear), "id=s&transcript=/t");
        assert_eq!(start_query(startup), "");
    }

    #[test]
    fn stop_sem_trabalho_de_fundo() {
        assert_eq!(
            stop_query(br#"{"transcript_path":"/t.jsonl","last_assistant_message":"fim / ok"}"#),
            "transcript=/t.jsonl&last=fim%20%2F%20ok"
        );
        assert_eq!(stop_query(b"lixo"), "");
    }

    #[test]
    fn stop_com_trabalho_de_fundo() {
        let payload = r#"{"transcript_path":"/t","background_tasks":[
            {"type":"monitor","description":"vigia (auto-armed on publish)"},
            {"type":"bash","command":"sleep 9"}],
          "session_crons":[{"prompt":"olá"}]}"#
            .as_bytes();
        assert_eq!(
            stop_query(payload),
            "transcript=/t&bg=3&bgw=1&bgd=monitor%3A%20vigia%20%28auto-armed%20on%20publish%29\
             %20%7C%20bash%3A%20sleep%209%20%7C%20cron%3A%20ol%C3%A1"
        );
    }

    #[test]
    fn stop_corta_por_caracteres() {
        let longa = "é".repeat(500);
        let payload = format!(
            r#"{{"transcript_path":"","last_assistant_message":"{longa}",
               "background_tasks":[{{"type":"t","description":"{longa}"}}],
               "session_crons":[{{"cron":"{longa}"}}]}}"#
        );
        let q = stop_query(payload.as_bytes());
        // Fim da mensagem: 400 caracteres; tarefa: 80 contando o prefixo;
        // cron: 60 depois do prefixo, que não conta.
        let last = q.split("&last=").nth(1).unwrap();
        assert_eq!(last.matches("%C3%A9").count(), 400);
        let bgd = q.split("&bgd=").nth(1).unwrap().split('&').next().unwrap();
        let (task, cron) = bgd.split_once("%20%7C%20").unwrap();
        assert_eq!(task.matches("%C3%A9").count(), 80 - "t: ".len());
        assert_eq!(cron.matches("%C3%A9").count(), 60);
    }

    #[test]
    fn failure_leva_erro_e_detalhe() {
        assert_eq!(
            failure_query(r#"{"error":"rate_limit","error_details":"muito/rápido"}"#.as_bytes()),
            "error=rate_limit&detail=muito%2Fr%C3%A1pido"
        );
        assert_eq!(failure_query(br#"{"error":""}"#), "error=unknown");
        assert_eq!(failure_query(b"lixo"), "");
    }
}
