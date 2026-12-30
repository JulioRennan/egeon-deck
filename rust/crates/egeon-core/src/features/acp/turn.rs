//! O turno do chat montado do que o agente manda pelo ACP, ao vivo: prosa,
//! pensamento e ferramentas na ordem em que chegaram, no mesmo [`ChatTurn`] que
//! o transcript do Claude dá. Sem disco: quem chama guarda e grava.
//!
//! Lê o que o protocolo padroniza (`kind`, `title`, `content` de `diff`,
//! `rawOutput`) e, por tolerância, os nomes que o `agy` manda além dele
//! (`CommandLine`, `Path`, `output`).

use std::collections::HashMap;
use std::time::SystemTime;

use serde_json::Value;

use super::model::{Content, PromptResponse, SessionUpdate, StopReason, ToolCall};
use crate::features::agent::claude::transcript::{diff, heredoc_body, send_target, short_path};
use crate::features::chat::model::{ChatPart, ChatStep, ChatTurn};
use crate::features::dispatch::marker::{MarkerConfig, stripping_markers};
use crate::features::permission::egeon_command;

/// O passo de um comando de barra que o agente executa sem responder (o
/// `/compact` do `agy` fecha o turno sem uma palavra).
pub const COMPACTED: &str = ChatStep::COMPACTED;

/// Um turno em curso. O id é o de quem o abriu (o ator), estável do primeiro
/// pedaço ao registro no histórico.
#[derive(Debug, Clone)]
pub struct TurnBuilder {
    turn: ChatTurn,
    /// Posição de cada ferramenta em `turn.parts`, pelo `toolCallId`.
    tools: HashMap<String, usize>,
    /// As ferramentas como chegaram por último: a `ask_question` pendente no
    /// fim do turno é lida daqui.
    calls: Vec<ToolCall>,
    /// A fala em curso como o agente a mandou, com o marcador `[[ED:…]]`: a
    /// bolha mostra sem ele, como a do Claude, e o fim do turno o lê daqui.
    speech: String,
    /// Onde a fala em curso mora (ou vai morar) em `turn.parts`.
    speech_at: Option<usize>,
    /// Quantas falas o turno já teve.
    speeches: usize,
}

/// A fala mais recente do turno, para quem a acompanha enquanto é escrita.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Speech<'a> {
    pub number: usize,
    pub text: &'a str,
    /// Um passo veio depois dela: não cresce mais.
    pub closed: bool,
}

impl TurnBuilder {
    pub fn new(id: &str, prompt: &str, at: SystemTime, from: Option<String>) -> Self {
        Self {
            turn: ChatTurn::new(id, prompt, at, from),
            tools: HashMap::new(),
            calls: Vec::new(),
            speech: String::new(),
            speech_at: None,
            speeches: 0,
        }
    }

    pub fn turn(&self) -> &ChatTurn {
        &self.turn
    }

    pub fn id(&self) -> &str {
        &self.turn.id
    }

    /// As ferramentas do turno, no estado mais recente de cada uma.
    pub fn calls(&self) -> &[ToolCall] {
        &self.calls
    }

    /// Um `session/update` do turno. Devolve se o turno mudou.
    pub fn apply(&mut self, update: &SessionUpdate) -> bool {
        match update {
            SessionUpdate::AgentMessageChunk(Content::Text(text)) => {
                self.push_text(text);
                true
            }
            SessionUpdate::AgentThoughtChunk(Content::Text(text)) => {
                self.push_thought(text);
                true
            }
            SessionUpdate::ToolCall(call) | SessionUpdate::ToolCallUpdate(call) => {
                self.tool(call);
                true
            }
            _ => false,
        }
    }

    /// O fim do turno: a resposta do `session/prompt`.
    pub fn finish(&mut self, response: &PromptResponse, now: SystemTime) {
        self.turn.reply_at = Some(now);
        if response.stop_reason == StopReason::Cancelled {
            self.turn
                .parts
                .push(ChatPart::Step(ChatStep::new("→", "Interrompido")));
        } else if self.turn.parts.is_empty()
            && let Some(command) = self.turn.prompt.trim_start().strip_prefix('/')
        {
            // Comando de barra que só age (`/compact`): sem isto o chat mostraria
            // um turno vazio, como se o agente não tivesse feito nada.
            let name = command.split_whitespace().next().unwrap_or_default();
            let text = if name == "compact" {
                COMPACTED.to_owned()
            } else {
                format!("/{name} executado")
            };
            self.turn
                .parts
                .push(ChatPart::Step(ChatStep::new("→", &text)));
        }
        self.sync();
    }

    /// O turno caiu com erro do agente (a resposta do prompt foi um erro).
    pub fn fail(&mut self, message: &str, now: SystemTime) {
        self.turn.reply_at = Some(now);
        let mut step = ChatStep::new("→", "Falhou");
        step.output = Some(ChatStep::capped(message)).filter(|o| !o.is_empty());
        step.is_error = true;
        self.turn.parts.push(ChatPart::Step(step));
        self.sync();
    }

    /// O texto final do turno: é nele que o marcador `[[ED:…]]` é lido.
    pub fn last_text(&self) -> Option<String> {
        Some(self.speech.clone()).filter(|s| !s.trim().is_empty())
    }

    pub fn speech(&self) -> Option<Speech<'_>> {
        self.speech_at.map(|at| Speech {
            number: self.speeches,
            text: &self.speech,
            closed: !self.goes_on(at),
        })
    }

    /// O próximo pedaço de texto ainda é da fala em `at`.
    fn goes_on(&self, at: usize) -> bool {
        let len = self.turn.parts.len();
        at == len || (at + 1 == len && matches!(self.turn.parts[at], ChatPart::Text(_)))
    }

    fn push_text(&mut self, text: &str) {
        if text.is_empty() {
            return;
        }
        let len = self.turn.parts.len();
        if !self.speech_at.is_some_and(|at| self.goes_on(at)) {
            self.speech.clear();
            self.speeches += 1;
            self.speech_at = Some(len);
        }
        self.speech.push_str(text);
        let shown = visible(&self.speech);
        match self.speech_at {
            // A fala que já aparecia virou só marcador ("[" e depois "[ED:ok]]"):
            // sai a bolha, e a fala segue invisível no mesmo lugar.
            Some(at) if at < len && shown.is_empty() => self.turn.parts.truncate(at),
            Some(at) if at < len => self.turn.parts[at] = ChatPart::Text(shown),
            _ if !shown.is_empty() => self.turn.parts.push(ChatPart::Text(shown)),
            _ => {}
        }
        self.sync();
    }

    fn push_thought(&mut self, text: &str) {
        if text.trim().is_empty() {
            return;
        }
        if let Some(ChatPart::Step(step)) = self.turn.parts.last_mut()
            && step.glyph == ChatStep::THINKING
        {
            let mut joined = step.output.take().unwrap_or_default();
            joined.push_str(text);
            step.output = Some(joined);
        } else {
            let mut step = ChatStep::new(ChatStep::THINKING, "Pensou");
            step.output = Some(text.to_owned());
            self.turn.parts.push(ChatPart::Step(step));
        }
        self.sync();
    }

    fn tool(&mut self, incoming: &ToolCall) {
        let call = match self
            .calls
            .iter_mut()
            .find(|c| c.tool_call_id == incoming.tool_call_id)
        {
            Some(known) => {
                merge(known, incoming);
                known.clone()
            }
            None => {
                self.calls.push(incoming.clone());
                incoming.clone()
            }
        };
        let step = step_of(&call);
        match self.tools.get(&call.tool_call_id) {
            Some(&at) => {
                if let Some(slot) = self.turn.parts.get_mut(at) {
                    *slot = ChatPart::Step(step);
                }
            }
            None => {
                self.tools
                    .insert(call.tool_call_id.clone(), self.turn.parts.len());
                self.turn.parts.push(ChatPart::Step(step));
            }
        }
        self.sync();
    }

    /// `steps` e `reply_text` acompanham `parts`, como o leitor do transcript
    /// os deixa: o histórico antigo e a bolha leem os dois.
    fn sync(&mut self) {
        self.turn.steps = self
            .turn
            .parts
            .iter()
            .filter_map(|p| match p {
                ChatPart::Step(step) => Some(step.clone()),
                ChatPart::Text(_) | ChatPart::Answer(_) => None,
            })
            .collect();
        self.turn.reply_text = self.turn.last_text().unwrap_or_default();
        // A bolha perde o marcador, mas o chat precisa dele para separar a
        // entrega das idas e vindas entre agentes (decisão 83).
        self.turn.end = MarkerConfig::default().latest(&self.speech);
    }
}

/// A fala sem os marcadores, e sem o começo de um que ainda está chegando
/// (`[[ED:o` no fim de um pedaço): ele piscaria na bolha até o resto vir.
fn visible(raw: &str) -> String {
    let mut text = stripping_markers(raw);
    for marker in ["[[ED:ok]]", "[[ED:ask]]", "[[ED:wait]]"] {
        if let Some(k) = (2..marker.len())
            .rev()
            .find(|k| text.ends_with(&marker[..*k]))
        {
            text.truncate(text.len() - k);
            return text.trim_end().to_owned();
        }
    }
    text
}

/// A atualização traz só o que mudou; o que ela não diz continua valendo.
fn merge(known: &mut ToolCall, update: &ToolCall) {
    macro_rules! keep {
        ($($field:ident),*) => {$(
            if update.$field.is_some() {
                known.$field.clone_from(&update.$field);
            }
        )*};
    }
    keep!(
        title, kind, status, name, args, raw_input, raw_output, content, locations
    );
}

fn text_of<'a>(value: Option<&'a Value>, keys: &[&str]) -> Option<&'a str> {
    let value = value?;
    keys.iter()
        .find_map(|k| value.get(*k).and_then(Value::as_str))
        .filter(|t| !t.is_empty())
}

/// O comando de uma ferramenta que roda shell: `command` do padrão, ou o
/// `CommandLine` do `agy`.
/// A linha de comando inteira que a ferramenta roda, quando é uma.
pub fn command_of(call: &ToolCall) -> Option<String> {
    let input = call.raw_input.as_ref().or(call.args.as_ref());
    if let Some(text) = text_of(input, &["command", "CommandLine", "cmd"]) {
        return Some(text.to_owned());
    }
    // O padrão também aceita o comando como lista de argumentos.
    let list = input?.get("command")?.as_array()?;
    let words: Vec<&str> = list.iter().filter_map(Value::as_str).collect();
    (!words.is_empty()).then(|| words.join(" "))
}

fn path_of(call: &ToolCall) -> Option<String> {
    let located = call
        .locations
        .iter()
        .flatten()
        .find_map(|l| l.get("path").and_then(Value::as_str));
    let input = call.raw_input.as_ref().or(call.args.as_ref());
    located
        .or_else(|| text_of(input, &["path", "Path", "file_path", "AbsolutePath"]))
        .map(str::to_owned)
}

/// O caminho do arquivo, só se absoluto: relativo não diz a que pasta
/// pertence.
fn absolute_path_of(call: &ToolCall) -> Option<String> {
    let in_diff = || {
        call.content
            .iter()
            .flatten()
            .find_map(|i| i.get("path").and_then(Value::as_str).map(str::to_owned))
    };
    path_of(call)
        .or_else(in_diff)
        .filter(|p| std::path::Path::new(p).has_root())
}

/// O diff que cria o arquivo: todo trecho sem o texto de antes.
fn is_new_file(call: &ToolCall) -> bool {
    let mut diffs = call
        .content
        .iter()
        .flatten()
        .filter(|i| i.get("type").and_then(Value::as_str) == Some("diff"))
        .peekable();
    diffs.peek().is_some()
        && diffs.all(|i| {
            i.get("oldText")
                .and_then(Value::as_str)
                .is_none_or(str::is_empty)
        })
}

/// O diff do `content` de tipo `diff`, aparado do que não mudou: o `agy` manda
/// o arquivo inteiro antes e depois, e a bolha quer só a mudança.
fn diff_of(call: &ToolCall) -> Option<Vec<String>> {
    let mut lines = Vec::new();
    for item in call.content.iter().flatten() {
        if item.get("type").and_then(Value::as_str) != Some("diff") {
            continue;
        }
        let old = item.get("oldText").and_then(Value::as_str).unwrap_or("");
        let new = item.get("newText").and_then(Value::as_str).unwrap_or("");
        let (old, new) = trimmed(old, new);
        lines.extend(diff(&old, &new).unwrap_or_default());
    }
    (!lines.is_empty()).then_some(lines)
}

/// As linhas do meio que mudaram, sem o começo e o fim iguais.
fn trimmed(old: &str, new: &str) -> (String, String) {
    let a: Vec<&str> = old.trim_end_matches('\n').split('\n').collect();
    let b: Vec<&str> = new.trim_end_matches('\n').split('\n').collect();
    let a = if old.is_empty() { Vec::new() } else { a };
    let b = if new.is_empty() { Vec::new() } else { b };
    let head = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    let tail = a[head..]
        .iter()
        .rev()
        .zip(b[head..].iter().rev())
        .take_while(|(x, y)| x == y)
        .count();
    (
        a[head..a.len() - tail].join("\n"),
        b[head..b.len() - tail].join("\n"),
    )
}

/// O que a ferramenta devolveu, em texto: o `output` do `rawOutput` do `agy`,
/// o próprio `rawOutput` quando é texto, ou os blocos de texto do `content`.
fn output_of(call: &ToolCall) -> Option<String> {
    let raw = call.raw_output.as_ref();
    let text = match raw {
        Some(Value::String(text)) => Some(text.clone()),
        Some(object @ Value::Object(_)) => {
            text_of(Some(object), &["output", "stdout", "result"]).map(str::to_owned)
        }
        _ => None,
    }
    .or_else(|| {
        let texts: Vec<&str> = call
            .content
            .iter()
            .flatten()
            .filter(|i| i.get("type").and_then(Value::as_str) == Some("content"))
            .filter_map(|i| i.get("content")?.get("text")?.as_str())
            .collect();
        (!texts.is_empty()).then(|| texts.join("\n"))
    })?;
    let clean = text.replace("\r\n", "\n");
    Some(ChatStep::capped(&clean)).filter(|o| !o.is_empty())
}

/// O passo como a bolha o mostra, pelo tipo da ferramenta.
pub fn step_of(call: &ToolCall) -> ChatStep {
    let title = call.title.clone().unwrap_or_default();
    let mut step = if let Some(command) = command_of(call) {
        // Só é envio o pedido que é o `send` (mais o `trace` do fim do turno):
        // um `apply` antes ou depois dele apareceria como mensagem.
        let only_send = egeon_command::egeon_subcommands(&command).is_some_and(|all| {
            all.first().map(String::as_str) == Some("send") && all[1..].iter().all(|s| s == "trace")
        });
        if let Some(target) = send_target(&command).filter(|_| only_send) {
            let mut step = ChatStep::new("⇄", &format!("egeon send {target}"));
            step.send_to = Some(target);
            step.detail = heredoc_body(&command);
            step
        } else {
            let mut step = ChatStep::new("$", &command);
            step.output = output_of(call);
            step
        }
    } else if let Some(lines) = diff_of(call) {
        let mut step = ChatStep::new("±", &short_path(path_of(call).as_deref()));
        step.diff = Some(lines);
        step.path = absolute_path_of(call);
        step.write = is_new_file(call);
        step
    } else if call.kind.as_deref() == Some("edit") {
        let mut step = ChatStep::new("±", &short_path(path_of(call).as_deref()));
        step.path = absolute_path_of(call);
        step
    } else if call.kind.as_deref() == Some("read") {
        let mut step = ChatStep::new(
            "→",
            &format!("read {}", short_path(path_of(call).as_deref())),
        );
        step.output = output_of(call);
        step.path = absolute_path_of(call);
        step
    } else {
        let name = call.name.as_deref().filter(|n| !n.is_empty());
        let label = if title.is_empty() {
            name.unwrap_or("ferramenta").to_owned()
        } else {
            title
        };
        let mut step = ChatStep::new("→", &label);
        step.output = output_of(call);
        step
    };
    step.tool_id = Some(call.tool_call_id.clone());
    step.is_error = call.status.as_deref() == Some("failed");
    step
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;
    use crate::features::dispatch::marker::Marker;

    fn call(raw: Value) -> ToolCall {
        serde_json::from_value(raw).expect("tool_call")
    }

    fn builder(prompt: &str) -> TurnBuilder {
        TurnBuilder::new("t1", prompt, SystemTime::UNIX_EPOCH, None)
    }

    #[test]
    fn edicao_do_agy_mostra_so_a_linha_que_mudou() {
        let edit = call(
            json!({"toolCallId": "e1", "name": "edit_file", "kind": "edit",
            "status": "completed", "locations": [{"path": "/tmp/ws/nota.txt"}],
            "content": [{"type": "diff", "path": "/tmp/ws/nota.txt",
                "oldText": "um\ntres\nfim\n", "newText": "um\ndois\nfim\n"}]}),
        );
        let step = step_of(&edit);
        assert_eq!(step.glyph, "±");
        assert_eq!(step.text, "ws/nota.txt");
        assert_eq!(
            step.diff,
            Some(vec!["-tres".to_owned(), "+dois".to_owned()])
        );
        assert_eq!(step.path.as_deref(), Some("/tmp/ws/nota.txt"));
        assert!(!step.write);

        let write = call(json!({"toolCallId": "w1", "kind": "edit",
            "content": [{"type": "diff", "path": "/a/b.txt", "newText": "um\ntres\n"}]}));
        let step = step_of(&write);
        assert_eq!(step.diff, Some(vec!["+um".to_owned(), "+tres".to_owned()]));
        assert_eq!(step.path.as_deref(), Some("/a/b.txt"));
        assert!(step.write);

        let read = call(json!({"toolCallId": "r1", "kind": "read",
            "locations": [{"path": "/a/c.txt"}]}));
        assert_eq!(step_of(&read).path.as_deref(), Some("/a/c.txt"));
        let relative = call(json!({"toolCallId": "r2", "kind": "read",
            "rawInput": {"path": "c.txt"}}));
        assert_eq!(step_of(&relative).path, None);
    }

    #[test]
    fn comando_traz_a_saida_e_o_egeon_send_o_destino() {
        let run = call(
            json!({"toolCallId": "c1", "name": "run_command", "kind": "execute",
            "rawInput": {"CommandLine": "echo oi"},
            "rawOutput": {"output": "oi\r\n", "exit_code": 0}}),
        );
        let step = step_of(&run);
        assert_eq!((step.glyph.as_str(), step.text.as_str()), ("$", "echo oi"));
        assert_eq!(step.output.as_deref(), Some("oi"));

        let send = call(json!({"toolCallId": "c2", "kind": "execute",
            "rawInput": {"CommandLine": "egeon send ui <<'MB'\nolá\nMB"}}));
        let step = step_of(&send);
        assert_eq!(step.glyph, "⇄");
        assert_eq!(step.send_to.as_deref(), Some("ui"));
        assert_eq!(step.detail.as_deref(), Some("olá"));

        // O `send` depois de um `apply` não faz do pedido uma mensagem.
        let both = call(json!({"toolCallId": "c3", "kind": "execute",
            "rawInput": {"CommandLine": "egeon apply <<'JSON'\n{}\nJSON\negeon send ui <<'MB'\nx\nMB"}}));
        let step = step_of(&both);
        assert_eq!(step.glyph, "$");
        assert!(step.text.starts_with("egeon apply"), "{}", step.text);
        assert_eq!(step.send_to, None);
        let after = call(json!({"toolCallId": "c4", "kind": "execute",
            "rawInput": {"CommandLine": "egeon send ui <<'MB'\nx\nMB\negeon apply <<'JSON'\n{}\nJSON"}}));
        assert_eq!(step_of(&after).glyph, "$");
        let traced = call(json!({"toolCallId": "c5", "kind": "execute",
            "rawInput": {"CommandLine": "egeon send ui <<'MB'\nx\nMB\negeon trace <<'MB'\nt\nMB"}}));
        assert_eq!(step_of(&traced).glyph, "⇄");
    }

    #[test]
    fn atualizacao_completa_o_passo_sem_repetir() {
        let mut turn = builder("roda");
        let start = json!({"toolCallId": "c1", "kind": "execute", "status": "in_progress",
            "rawInput": {"CommandLine": "ls"}});
        turn.apply(&SessionUpdate::ToolCall(call(start)));
        turn.apply(&SessionUpdate::ToolCallUpdate(call(
            json!({"toolCallId": "c1", "status": "failed", "rawOutput": "negado"}),
        )));
        turn.apply(&SessionUpdate::AgentMessageChunk(Content::Text(
            "não ".into(),
        )));
        turn.apply(&SessionUpdate::AgentMessageChunk(Content::Text(
            "deu".into(),
        )));
        let done = turn.turn();
        assert_eq!(done.steps.len(), 1);
        assert!(done.steps[0].is_error);
        assert_eq!(
            done.steps[0].text, "ls",
            "o comando continua da primeira chamada"
        );
        assert_eq!(done.reply_text, "não deu");
        assert_eq!(turn.last_text().as_deref(), Some("não deu"));
    }

    /// O turno real de edição do `agy` 1.5.24: o `write_file` e o `edit_file`
    /// viram passos com diff (só a linha que mudou), a leitura vira `read`, e
    /// o pensamento vira o passo "Pensou", como no Claude.
    #[test]
    fn turno_real_de_edicao_do_agy() {
        let path = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("fixtures/acp/agy-1.5.24-edicao.jsonl");
        let text = std::fs::read_to_string(path).expect("fixture");
        let mut turn = builder("cria e edita a nota");
        for line in text.lines() {
            let message: Value = serde_json::from_str(line).expect("json");
            if let Some(update) = message.pointer("/params/update") {
                let update = SessionUpdate::from_value(update.clone());
                turn.apply(&update);
            } else {
                let response: PromptResponse =
                    serde_json::from_value(message["result"].clone()).expect("resposta");
                turn.finish(&response, SystemTime::UNIX_EPOCH);
            }
        }
        let done = turn.turn();
        let steps: Vec<(&str, &str)> = done
            .steps
            .iter()
            .map(|s| (s.glyph.as_str(), s.text.as_str()))
            .collect();
        assert_eq!(
            steps,
            [
                ("✻", "Pensou"),
                ("±", "ws/nota.txt"),
                ("±", "ws/nota.txt"),
                ("→", "read ws/nota.txt")
            ]
        );
        assert_eq!(
            done.steps[1].diff,
            Some(vec!["+um".to_owned(), "+tres".to_owned()])
        );
        assert_eq!(
            done.steps[2].diff,
            Some(vec!["-tres".to_owned(), "+dois".to_owned()])
        );
        assert!(
            done.reply_text.ends_with("é: um, dois."),
            "{}",
            done.reply_text
        );
        assert!(done.reply_at.is_some());
    }

    #[test]
    fn o_marcador_sai_da_bolha_e_fica_para_o_fim_do_turno() {
        let mut turn = builder("quanto é?");
        for chunk in ["51", "\n[[ED", ":o", "k]]"] {
            turn.apply(&SessionUpdate::AgentMessageChunk(Content::Text(
                chunk.to_owned(),
            )));
            let shown = turn.turn().last_text().unwrap_or_default();
            assert!(!shown.contains("[["), "{shown:?}");
        }
        assert_eq!(turn.turn().parts.len(), 1);
        assert_eq!(turn.turn().reply_text, "51");
        assert_eq!(turn.last_text().as_deref(), Some("51\n[[ED:ok]]"));
        assert_eq!(
            turn.turn().end,
            Some(Marker::Ok),
            "o fim do turno guarda o marcador"
        );

        // A fala que é só o marcador não vira bolha vazia.
        let mut only = builder("e aí?");
        only.apply(&SessionUpdate::AgentMessageChunk(Content::Text(
            "[[ED:ok]]".to_owned(),
        )));
        assert!(only.turn().parts.is_empty());
        assert_eq!(only.last_text().as_deref(), Some("[[ED:ok]]"));

        // Um "[" que aparecia e depois virou marcador some da bolha.
        let mut late = builder("e agora?");
        late.apply(&SessionUpdate::AgentMessageChunk(Content::Text(
            "[".to_owned(),
        )));
        assert_eq!(late.turn().parts.len(), 1);
        late.apply(&SessionUpdate::AgentMessageChunk(Content::Text(
            "[ED:ok]]".to_owned(),
        )));
        assert!(late.turn().parts.is_empty(), "{:?}", late.turn().parts);
        assert_eq!(late.last_text().as_deref(), Some("[[ED:ok]]"));
    }

    #[test]
    fn comando_de_barra_sem_resposta_vira_compactada() {
        let mut turn = builder("/compact");
        let response: PromptResponse =
            serde_json::from_value(json!({"stopReason": "end_turn"})).expect("resposta");
        turn.finish(&response, SystemTime::UNIX_EPOCH);
        assert_eq!(turn.turn().steps[0].text, COMPACTED);
        assert!(turn.turn().reply_at.is_some());

        let mut other = builder("/plan agora");
        other.finish(&response, SystemTime::UNIX_EPOCH);
        assert_eq!(other.turn().steps[0].text, "/plan executado");
    }
}
