//! Testes portados de `ClaudeTranscriptTests`, `ChatThreadTests`,
//! `ChatBlocksTests`, `ChatStepTests`, `ChatHistoryTests`, `ChatClearTests`,
//! `ChatLazyLoadTests`, `ChatThreadReuseTests`, `ChatStepToggleTests` (a regra,
//! sem a view), `ChatBlockLayoutTests` (o texto, sem a medida),
//! `ClaudeTranscriptLiveTests`, `ContextTokensTests`, `LastModelSinceTests`,
//! `TranscriptModelTests` e `UsageTests.testTurnCarriesItsUsage` — mais o
//! contrato do diff de blocos que a UI lê.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::io::Write;
use std::path::Path;
use std::sync::LazyLock;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde_json::{Value, json};

use super::blocks::{self, BlockKind, BuildInput, ChatBlock, ChatGroupLevel, ChatLive, LiveStatus};
use super::image_cache::{ImageCache, ImageError, MAX_IMAGE_BYTES};
use super::layout;
use super::model::{
    ChatAnswer, ChatAnswers, ChatPart, ChatRecord, ChatSendMark, ChatStep, ChatTurn, FileQuote,
    Quoted,
};
use super::store::{ChatHistory, read as read_history, read_from};
use super::thread::{
    ChatMessage, ChatParticipant, Pending, build, build_with_pending, still_pending,
};
use super::time::{format_clock, format_iso, parse_clock, parse_iso, utc};
use super::view::{BlockOp, ChatView, ThreadInput, WINDOW_STEP, apply_ops, diff_blocks};
use crate::features::activity::model::Activity;
use crate::features::agent::claude::transcript::{
    self, Context, LastBlock, LiveTurn, agent_envelope, context_tokens, heredoc_body, last_model,
    send_target,
};
use crate::features::dispatch::Hold;
use crate::features::dispatch::marker::Marker;
use crate::features::queue::chat::ChatQueue;
use crate::features::usage::{PriceTable, TokenUsage};
use crate::protocol::replies::{PermissionCard, QuestionCard};

/// Brasília, sem verão: -03:00 em qualquer data.
fn brt(_: SystemTime) -> i64 {
    -3 * 3600
}

fn at(secs: f64) -> SystemTime {
    UNIX_EPOCH + Duration::from_secs_f64(secs)
}

static PRICES: LazyLock<PriceTable> = LazyLock::new(PriceTable::from_built_in);

fn ctx() -> Context<'static> {
    Context {
        now: at(1_000.0),
        prices: &PRICES,
        images: None,
        known: None,
    }
}

fn agent(id: &str, activity: Activity) -> ChatParticipant {
    ChatParticipant {
        id: id.to_owned(),
        address: format!("deck/{id}"),
        is_agent: true,
        role: None,
        activity,
        screen: Some(format!("w1.{id}")),
        voice: false,
        face: Default::default(),
    }
}

fn ready(id: &str) -> ChatParticipant {
    agent(id, Activity::Ready)
}

fn temp() -> tempfile::TempDir {
    tempfile::tempdir().expect("pasta temporária")
}

fn write(path: &Path, text: &str) {
    fs::create_dir_all(path.parent().expect("pai")).expect("pasta");
    fs::write(path, text).expect("grava");
}

// ===========================================================================
// ClaudeTranscriptTests
// ===========================================================================

const SAMPLE: &str = r#"{"type":"attachment","timestamp":"2026-08-24T23:13:11.000Z","message":{"content":"x"}}
{"parentUuid":"a1","isSidechain":false,"userType":"external","cwd":"/x","sessionId":"s","version":"2.1","gitBranch":"main","type":"user","timestamp":"2026-08-24T23:13:27.000Z","message":{"role":"user","content":"echo egeon-chat-ok"}}
{"type":"assistant","timestamp":"2026-08-24T23:13:31.000Z","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"echo egeon-chat-ok","description":"Ecoa a marca"}}]}}
{"type":"user","timestamp":"2026-08-24T23:13:32.000Z","message":{"content":[{"type":"tool_result","content":"egeon-chat-ok"}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:33.000Z","message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"/a/b/app/Main.swift"}}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:35.000Z","message":{"content":[{"type":"text","text":"`egeon-chat-ok`\n\n[[ED:ok]]"}]}}
{"type":"user","timestamp":"2026-08-24T23:14:00.000Z","message":{"content":"<command-name>/clear</command-name>"}}
{"type":"user","timestamp":"2026-08-24T23:15:00.000Z","message":{"content":[{"type":"text","text":"oi"}]}}"#;

#[test]
fn transcript_vira_prompt_passos_e_resposta() {
    let turns = transcript::parse(SAMPLE, &ctx());
    assert_eq!(turns.len(), 2);

    let first = &turns[0];
    assert_eq!(first.prompt, "echo egeon-chat-ok");
    let steps: Vec<String> = first
        .steps
        .iter()
        .map(|s| format!("{} {}", s.glyph, s.text))
        .collect();
    assert_eq!(steps, ["$ Ecoa a marca", "± app/Main.swift"]);
    assert_eq!(first.steps[0].detail.as_deref(), Some("echo egeon-chat-ok"));
    // Marcador do protocolo é do app, não da bolha.
    assert_eq!(first.reply_text, "`egeon-chat-ok`");
    assert!(first.reply_at.is_some());
    assert!(first.has_reply());

    // Comando de barra não é prompt; o "oi" em bloco de texto é.
    assert_eq!(turns[1].prompt, "oi");
    assert!(!turns[1].has_reply());
}

/// A cadeia guarda a ORDEM: prosa, passos, prosa — é ela que a bolha desenha, e
/// não "todos os passos, depois todo o texto" (ADR-039).
#[test]
fn cadeia_guarda_prosa_e_passos_em_ordem() {
    let jsonl = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-24T23:13:27.000Z","message":{"content":"faz"}}
{"type":"assistant","timestamp":"2026-08-24T23:13:28.000Z","message":{"content":[{"type":"text","text":"Vou olhar."}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:29.000Z","message":{"content":[{"type":"thinking","thinking":"hmm"}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:30.000Z","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"ls","description":"Lista"}}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:31.000Z","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"/a/b.swift"}}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:32.000Z","message":{"content":[{"type":"text","text":"Achei.\n\n[[ED:ok]]"}]}}"#;
    let (turns, last) = transcript::parse_detailed(jsonl, &ctx());
    let turn = &turns[0];
    let mut ls = ChatStep::new("$", "Lista");
    ls.detail = Some("ls".into());
    // O pensamento entra na cadeia como passo, com o texto para abrir.
    let mut thought = ChatStep::new(ChatStep::THINKING, "Pensou");
    thought.output = Some("hmm".into());
    let mut read = ChatStep::new("→", "read a/b.swift");
    read.path = Some("/a/b.swift".into());
    assert_eq!(
        turn.parts,
        [
            ChatPart::Text("Vou olhar.".into()),
            ChatPart::Step(thought),
            ChatPart::Step(ls),
            ChatPart::Step(read),
            ChatPart::Text("Achei.".into()),
        ]
    );
    assert_eq!(turn.chain(), turn.parts);
    assert_eq!(turn.last_text().as_deref(), Some("Achei."));
    // As somas continuam valendo para citação, troca e histórico antigo.
    assert_eq!(turn.reply_text, "Vou olhar.\n\nAchei.");
    assert_eq!(turn.steps.len(), 3);
    assert_eq!(last, Some(LastBlock::Text));
}

/// Registro gravado antes da cadeia existir: a bolha reconstrói na forma antiga —
/// passos, depois o texto — e o decode não derruba a linha.
#[test]
fn turno_sem_parts_decodifica_e_reconstroi_a_cadeia() {
    let json = r#"{"id":"t1","prompt":"oi","promptAt":"2026-08-24T23:13:27.000Z","steps":[{"glyph":"$","text":"ls"}],"replyText":"feito","exchanges":[]}"#;
    let turn: ChatTurn = serde_json::from_str(json).expect("lê");
    assert!(turn.parts.is_empty());
    assert_eq!(
        turn.chain(),
        [
            ChatPart::Step(ChatStep::new("$", "ls")),
            ChatPart::Text("feito".into())
        ]
    );
    let back: ChatTurn =
        serde_json::from_str(&serde_json::to_string(&turn).expect("grava")).expect("relê");
    assert_eq!(back, turn);
}

#[test]
fn elos_da_cadeia_voltam_do_disco_com_o_destino_do_envio() {
    let mut turn = ChatTurn::new("t1", "oi", at(1_000.0), None);
    let mut send = ChatStep::new("⇄", "egeon send deck/b");
    send.send_to = Some("deck/b".into());
    turn.parts = vec![ChatPart::Text("vou mandar".into()), ChatPart::Step(send)];
    let text = serde_json::to_string(&turn).expect("grava");
    assert!(text.contains("\"kind\":\"step\""));
    let back: ChatTurn = serde_json::from_str(&text).expect("relê");
    assert_eq!(back.parts, turn.parts);
}

/// O leitor ao vivo: a cadeia até onde o CLI gravou, e o que ele fazia no fim —
/// ferramenta em curso ou raciocínio. Turno mais velho que o prompt deste é o
/// turno passado: `None`, e a bolha fica em "trabalhando…".
#[test]
fn turno_ao_vivo_diz_o_que_acontece_agora() {
    let dir = temp();
    let url = dir.path().join("live.jsonl");
    let jsonl = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"faz"}}
{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"content":[{"type":"text","text":"Vou olhar."}]}}
{"type":"assistant","timestamp":"2026-08-25T17:00:02.000Z","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"swift test","description":"Roda os testes"}}]}}"#;
    write(&url, jsonl);
    let iso = |s: &str| parse_iso(s);
    let live = transcript::live_turn(&url, iso("2026-08-25T17:00:03Z"), 0, 4 << 20, &ctx())
        .expect("ao vivo");
    assert_eq!(live.turn.id, "u1");
    assert_eq!(live.last, Some(LastBlock::Tool));
    assert_eq!(live.turn.parts.len(), 2);

    // Prompt novo veio depois do que o arquivo tem: é o turno passado.
    assert!(transcript::live_turn(&url, iso("2026-08-25T17:05:00Z"), 0, 4 << 20, &ctx()).is_none());

    write(
        &url,
        &format!(
            "{jsonl}\n{}",
            r#"{"type":"assistant","timestamp":"2026-08-25T17:00:03.000Z","message":{"content":[{"type":"thinking","thinking":"…"}]}}"#
        ),
    );
    let thinking = transcript::live_turn(&url, None, 0, 4 << 20, &ctx()).map(|l| l.last);
    assert_eq!(thinking, Some(Some(LastBlock::Thinking)));

    // Pensamento só com a assinatura: segue "pensando…" ao vivo, sem passo.
    write(
        &url,
        &format!(
            "{jsonl}\n{}",
            r#"{"type":"assistant","timestamp":"2026-08-25T17:00:03.000Z","message":{"content":[{"type":"thinking","thinking":"","signature":"abc"}]}}"#
        ),
    );
    let blank = transcript::live_turn(&url, None, 0, 4 << 20, &ctx()).expect("ao vivo");
    assert_eq!(blank.last, Some(LastBlock::Thinking));
    assert!(
        blank
            .turn
            .steps
            .iter()
            .all(|s| s.glyph != ChatStep::THINKING)
    );
}

#[test]
fn historico_com_pensamento_vazio_nao_mostra_o_passo() {
    let line = r#"{"id":"t","prompt":"p","promptAt":"2026-08-25T17:00:00Z","steps":[{"glyph":"✻","text":"Pensou"},{"glyph":"$","text":"ls"}],"parts":[{"kind":"step","step":{"glyph":"✻","text":"Pensou"}},{"kind":"step","step":{"glyph":"$","text":"ls"}}],"replyText":""}"#;
    let turn: ChatTurn = serde_json::from_str(line).expect("turno");
    assert_eq!(turn.steps.len(), 1);
    assert_eq!(turn.parts.len(), 1);
}

/// Mensagem de outro agente chega envelopada pelo Dispatcher: sai o remetente e
/// só o texto, sem o cabeçalho.
#[test]
fn envelope_de_agente_e_desembrulhado() {
    let wrapped = "[ED] mensagem de deck/front\n\no /nodes devolve o estado calculado?";
    let envelope = agent_envelope(wrapped).expect("envelope");
    assert_eq!(envelope.0, "deck/front");
    assert_eq!(envelope.1, "o /nodes devolve o estado calculado?");
    assert_eq!(agent_envelope("oi"), None);
}

/// `[egeon]` foi a marca até a ADR-055, e o histórico do chat e os transcripts do
/// CLI já gravados estão cheios dela: quem parar de reconhecê-la faz a bolha
/// antiga perder o remetente.
#[test]
fn marca_antiga_ainda_e_desembrulhada() {
    let envelope = agent_envelope("[egeon] mensagem de deck/front\n\ne a mensagem de ontem?")
        .expect("envelope");
    assert_eq!(envelope.0, "deck/front");
    assert_eq!(envelope.1, "e a mensagem de ontem?");
}

/// O histórico gravado antes de o embrulho com id no fechamento ser reconhecido
/// guardou o prompt cru e sem remetente: ao ler, o turno recupera quem mandou, e
/// a troca entre agentes volta a ser troca, não fala sua (decisão 83).
#[test]
fn historico_com_embrulho_cru_recupera_o_remetente() {
    let line = json!({"node": "claude-2", "turn": {
        "id": "u1", "promptAt": "2026-12-09T18:10:27.463Z",
        "prompt": "<pasted_content id=\"75bf\">\n[ED] mensagem de lote-4/revisor\n\naprovado\n</pasted_content id=\"75bf\">",
        "parts": [], "steps": [], "replyText": ""}});
    let record: super::model::ChatRecord = serde_json::from_value(line).unwrap();
    assert_eq!(record.turn.from.as_deref(), Some("lote-4/revisor"));
    assert_eq!(record.turn.prompt, "aprovado");
    let mine = json!({"node": "claude", "turn": {
        "id": "u2", "promptAt": "2026-12-09T18:10:27.463Z",
        "prompt": "<pasted_content id=\"1\">\ncolei isto\n</pasted_content id=\"1\">",
        "parts": [], "steps": [], "replyText": ""}});
    let record: super::model::ChatRecord = serde_json::from_value(mine).unwrap();
    assert_eq!(record.turn.from, None);
}

/// A mensagem longa de outro agente chega embrulhada em `<pasted_content>`: o
/// envelope ainda é lido, e o embrulho não aparece no prompt.
#[test]
fn mensagem_de_agente_colada_ainda_e_do_agente() {
    let jsonl = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-24T23:13:27.000Z","message":{"content":"<pasted_content id=\"e0f1\">\n[ED] mensagem de deck/rev\n\nReview rápido.\n</pasted_content>"}}"#;
    let turns = transcript::parse(jsonl, &ctx());
    assert_eq!(turns[0].from.as_deref(), Some("deck/rev"));
    assert_eq!(turns[0].prompt, "Review rápido.");
    let mine = r#"{"type":"user","uuid":"u2","timestamp":"2026-08-24T23:13:27.000Z","message":{"content":"<pasted_content id=\"a\">um</pasted_content> e <pasted_content id=\"b\">dois</pasted_content>"}}"#;
    let turns = transcript::parse(mine, &ctx());
    assert!(
        turns[0].prompt.starts_with("<pasted_content"),
        "dois embrulhos ficam"
    );
}

/// A pergunta do AskUserQuestion respondida aparece na bolha com o que você
/// escolheu, e não como um passo recolhido.
#[test]
fn pergunta_respondida_fica_a_vista_com_a_resposta() {
    let jsonl = [
        r#"{"type":"user","uuid":"u1","timestamp":"2026-12-11T10:00:00.000Z","message":{"content":"monta"}}"#,
        r#"{"type":"assistant","timestamp":"2026-12-11T10:00:01.000Z","message":{"id":"m1","content":[{"type":"tool_use","id":"q1","name":"AskUserQuestion","input":{"questions":[{"question":"Qual banco?","options":[{"label":"Postgres"},{"label":"SQLite"}]},{"question":"Quais telas?","multiSelect":true,"options":[{"label":"Login"},{"label":"Home"}]}]}}]}}"#,
        r#"{"type":"user","timestamp":"2026-12-11T10:00:09.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"q1","content":"User has answered your questions"}]},"toolUseResult":{"questions":[{"question":"Qual banco?","multiSelect":false},{"question":"Quais telas?","multiSelect":true}],"answers":{"Qual banco?":"SQLite","Quais telas?":"Login, Home"}}}"#,
        r#"{"type":"assistant","timestamp":"2026-12-11T10:00:10.000Z","message":{"id":"m2","content":[{"type":"text","text":"Fechado."}]}}"#,
    ]
    .join("\n");
    let turns = transcript::parse(&jsonl, &ctx());
    let turn = &turns[0];
    assert!(turn.steps.is_empty(), "não conta como ferramenta");
    let ChatPart::Answer(answered) = &turn.parts[0] else {
        panic!("a pergunta virou resposta: {:?}", turn.parts[0]);
    };
    assert!(!answered.refused);
    let got: Vec<(&str, bool, Option<&str>)> = answered
        .items
        .iter()
        .map(|a| (a.question.as_str(), a.multi, a.answer.as_deref()))
        .collect();
    assert_eq!(
        got,
        [
            ("Qual banco?", false, Some("SQLite")),
            ("Quais telas?", true, Some("Login, Home")),
        ]
    );
    assert_eq!(
        turn.reply_text, "Fechado.",
        "a fala do agente fica só a dele"
    );

    let refused = jsonl.replace(
        r#""content":"User has answered your questions"}]},"toolUseResult":{"questions":[{"question":"Qual banco?","multiSelect":false},{"question":"Quais telas?","multiSelect":true}],"answers":{"Qual banco?":"SQLite","Quais telas?":"Login, Home"}}"#,
        r#""content":"The user doesn't want to proceed","is_error":true}]}"#,
    );
    let turns = transcript::parse(&refused, &ctx());
    let ChatPart::Answer(answered) = &turns[0].parts[0] else {
        panic!("recusada também é resposta");
    };
    assert!(answered.refused);
    let questions: Vec<&str> = answered.items.iter().map(|a| a.question.as_str()).collect();
    assert_eq!(
        questions,
        ["Qual banco?", "Quais telas?"],
        "do próprio passo"
    );
    assert!(answered.items.iter().all(|a| a.answer.is_none()));
}

/// A resposta é balão seu no meio do turno dele: a pergunta fica na bolha do
/// agente, a resposta à direita, e o que ele diz depois abre outra bolha.
#[test]
fn resposta_a_pergunta_e_balao_seu_entre_as_falas_do_agente() {
    let front = agent("front", Activity::Ready);
    let mut turn = ChatTurn::new("u1", "monta", at(1_000.0), None);
    turn.parts = vec![
        ChatPart::Answer(ChatAnswers {
            at: at(1_005.0),
            refused: false,
            items: vec![ChatAnswer {
                question: "Qual banco?".into(),
                header: Some("Banco".into()),
                multi: false,
                answer: Some("SQLite".into()),
            }],
        }),
        ChatPart::Text("Fechado.".into()),
    ];
    turn.reply_at = Some(at(1_009.0));
    let messages = vec![
        ChatMessage::prompt(&front, "u1", "monta", at(1_000.0)),
        ChatMessage::reply(&front, turn),
    ];
    let rows = plain(&messages);
    let kinds: Vec<(&str, u16, bool)> = rows
        .iter()
        .map(|b| {
            let kind = match &b.kind {
                BlockKind::Prompt { .. } => "prompt",
                BlockKind::Header { .. } => "header",
                BlockKind::Prose { .. } => "prose",
                BlockKind::Answer { .. } => "answer",
                _ => "outro",
            };
            (kind, b.bubble, b.aligns_right())
        })
        .collect();
    assert_eq!(
        kinds,
        [
            ("prompt", 0, true),
            ("header", 0, false),
            ("prose", 0, false),
            ("answer", 1, true),
            ("prose", 2, false),
        ]
    );
    let BlockKind::Prose { blocks: asked, .. } = &rows[2].kind else {
        unreachable!()
    };
    assert_eq!(asked.len(), 2, "a abertura e a pergunta: {asked:?}");
}

/// O Claude Code mais novo fecha o embrulho repetindo o id: sem reconhecer esse
/// fim, o pedido aparecia no chat com as marcas cruas.
#[test]
fn embrulho_que_fecha_com_id_tambem_sai() {
    let jsonl = r#"{"type":"user","uuid":"u1","timestamp":"2026-12-05T23:13:27.000Z","message":{"content":"<pasted_content id=\"5d2e\">\nQuero filtro por categoria.\n</pasted_content id=\"5d2e\">"}}"#;
    let turns = transcript::parse(jsonl, &ctx());
    assert_eq!(turns[0].prompt, "Quero filtro por categoria.");
    let agent = r#"{"type":"user","uuid":"u2","timestamp":"2026-12-05T23:13:27.000Z","message":{"content":"<pasted_content id=\"e0f1\">\n[ED] mensagem de deck/rev\n\nAprovado.\n</pasted_content id=\"e0f1\">"}}"#;
    let turns = transcript::parse(agent, &ctx());
    assert_eq!(turns[0].from.as_deref(), Some("deck/rev"));
    assert_eq!(turns[0].prompt, "Aprovado.");
    let two = r#"{"type":"user","uuid":"u3","timestamp":"2026-12-05T23:13:27.000Z","message":{"content":"<pasted_content id=\"a\">um</pasted_content id=\"a\"> e <pasted_content id=\"b\">dois</pasted_content id=\"b\">"}}"#;
    let turns = transcript::parse(two, &ctx());
    assert!(
        turns[0].prompt.starts_with("<pasted_content"),
        "dois embrulhos ficam"
    );
}

#[test]
fn passo_de_envio_leva_o_destino() {
    assert_eq!(
        send_target("egeon send deck/back <<'MB'\nveja isso\nMB").as_deref(),
        Some("deck/back")
    );
    assert_eq!(send_target("egeon peers"), None);
    assert_eq!(
        send_target("egeon send \"bot afiliados/rev\" <<'MB'\noi\nMB").as_deref(),
        Some("bot afiliados/rev"),
        "bancada com espaço vem entre aspas"
    );
    assert_eq!(
        send_target("egeon send 'bot afiliados/rev' <<'MB'").as_deref(),
        Some("bot afiliados/rev")
    );
}

#[test]
fn assistente_antes_de_qualquer_prompt_e_ignorado() {
    let orphan = r#"{"type":"assistant","timestamp":"2026-08-24T23:13:35.000Z","message":{"content":[{"type":"text","text":"solto"}]}}"#;
    assert!(transcript::parse(orphan, &ctx()).is_empty());
}

#[test]
fn alvo_do_envio_ignora_ruido_de_heredoc() {
    assert_eq!(
        send_target("egeon send deck/b <<'MB'\noi\nMB").as_deref(),
        Some("deck/b")
    );
    assert_eq!(
        send_target("egeon   send\tback <<'MB'\nMB").as_deref(),
        Some("back")
    );
    assert_eq!(send_target("egeon send <<'MB'\nsend\nMB"), None);
    // Citado numa frase (o corpo de um `egeon trace`, um JSON) não é envio;
    // depois de `&&` ou `;`, é.
    assert_eq!(send_target("rode `egeon send claude`, depois"), None);
    assert_eq!(
        send_target("egeon trace <<'MB'\nentrega: via egeon send claude.\nMB"),
        None
    );
    assert_eq!(
        send_target("cd x && egeon send papo, <<'MB'\noi\nMB").as_deref(),
        Some("papo")
    );
    assert_eq!(
        heredoc_body(
            "egeon send papo <<'MB'\noi\ntudo bem?\nMB\negeon trace <<'MB'\npedido: x\nMB"
        )
        .as_deref(),
        Some("oi\ntudo bem?")
    );
    assert_eq!(send_target("egeon send\ndeck/b"), None);
}

// ===========================================================================
// ClaudeTranscriptLiveTests
// ===========================================================================

const U1: &str = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"olá, ação"}}"#;
const A1: &str = r#"{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"content":[{"type":"text","text":"Vou olhar."}]}}"#;
const U2: &str = r#"{"type":"user","uuid":"u2","timestamp":"2026-08-25T17:01:00.000Z","message":{"content":"faz"}}"#;
const A2: &str = r#"{"type":"assistant","timestamp":"2026-08-25T17:01:01.000Z","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"ls","description":"Lista"}}]}}"#;
const A3: &str = r#"{"type":"assistant","timestamp":"2026-08-25T17:01:02.000Z","message":{"content":[{"type":"thinking","thinking":"…"}]}}"#;

#[test]
fn varredura_guarda_o_byte_de_cada_prompt() {
    let jsonl = format!("{}\n", [U1, A1, U2, A2].join("\n"));
    let scanned = transcript::scan(jsonl.as_bytes(), &ctx());
    let ids: Vec<&str> = scanned.turns.iter().map(|t| t.id.as_str()).collect();
    assert_eq!(ids, ["u1", "u2"]);
    // "olá, ação" tem acentos: o offset conta bytes, não caracteres.
    let second_line = format!("{U1}\n{A1}\n").len();
    assert_eq!(scanned.prompt_offsets, [0, second_line]);
    assert_eq!(scanned.last, Some(LastBlock::Tool));
}

#[test]
fn leitura_ao_vivo_parte_do_offset_do_prompt() {
    let dir = temp();
    let url = dir.path().join("live.jsonl");
    write(&url, &format!("{}\n", [U1, A1, U2, A2].join("\n")));

    let first = transcript::live_turn(&url, None, 0, 4 << 20, &ctx()).expect("ao vivo");
    assert_eq!(first.turn.id, "u2");
    assert_eq!(first.prompt_offset, format!("{U1}\n{A1}\n").len() as u64);

    // Cauda minúscula: a partir do offset o prompt entra; da cauda, não.
    let mut file = fs::OpenOptions::new()
        .append(true)
        .open(&url)
        .expect("abre");
    file.write_all(format!("{A3}\n").as_bytes()).expect("anexa");
    drop(file);
    let next = transcript::live_turn(&url, None, first.prompt_offset, 64, &ctx())
        .expect("a partir do offset");
    assert_eq!(next.turn.id, "u2");
    assert_eq!(next.turn.parts.len(), 2, "a fala e o pensamento");
    assert_eq!(next.last, Some(LastBlock::Thinking));
    assert_eq!(
        next.prompt_offset, first.prompt_offset,
        "o turno é o mesmo, o offset também"
    );
    assert!(
        transcript::live_turn(&url, None, 0, 64, &ctx()).is_none(),
        "sem o offset, 64 bytes de cauda não trazem o prompt"
    );
}

#[test]
fn offset_velho_volta_para_a_cauda() {
    let dir = temp();
    let url = dir.path().join("live.jsonl");
    write(&url, &format!("{}\n", [U1, A1].join("\n")));
    // Offset de uma conversa maior que já não existe: volta à cauda.
    let live = transcript::live_turn(&url, None, 999_999, 4 << 20, &ctx()).expect("ao vivo");
    assert_eq!(live.turn.id, "u1");
    assert_eq!(live.prompt_offset, 0);
}

// ===========================================================================
// TranscriptLastTurnTests, TranscriptModelTests, LastModelSinceTests, ContextTokensTests
// ===========================================================================

fn user_line(text: &str, id: &str, stamp: &str) -> String {
    format!(
        r#"{{"type":"user","uuid":"{id}","timestamp":"{stamp}","message":{{"content":"{text}"}}}}"#
    )
}

fn assistant_line(text: &str, stamp: &str) -> String {
    format!(
        r#"{{"type":"assistant","timestamp":"{stamp}","message":{{"content":[{{"type":"text","text":"{text}"}}]}}}}"#
    )
}

#[test]
fn ultimo_turno_leva_prompt_e_resposta() {
    let dir = temp();
    let url = dir.path().join("t.jsonl");
    write(
        &url,
        &[
            user_line("um", "u1", "2026-08-25T17:00:00Z"),
            assistant_line("r1 [[ED:ok]]", "2026-08-25T17:00:05Z"),
            user_line("dois", "u2", "2026-08-25T17:01:00Z"),
            assistant_line("r2 [[ED:ask]]", "2026-08-25T17:01:05Z"),
        ]
        .join("\n"),
    );
    let (turn, ended) =
        transcript::last_turn(&url, None, transcript::LAST_TURN_TAIL_BYTES, &ctx()).expect("turno");
    assert_eq!(turn.id, "u2");
    assert_eq!(turn.prompt, "dois");
    assert_eq!(turn.reply_text, "r2");
    assert!(!ended, "o CLI ainda não fechou o turno");
}

/// O gancho `Stop` chega antes de a última fala estar no arquivo; o turno só
/// está fechado quando o CLI grava o resumo dos ganchos (ou a duração).
#[test]
fn o_turno_so_fecha_com_a_linha_de_fim_do_cli() {
    let dir = temp();
    let url = dir.path().join("t.jsonl");
    let end =
        r#"{"type":"system","subtype":"stop_hook_summary","timestamp":"2026-08-25T17:01:06Z"}"#;
    write(
        &url,
        &[
            user_line("um", "u1", "2026-08-25T17:00:00Z"),
            assistant_line("r1", "2026-08-25T17:00:05Z"),
            end.to_owned(),
            user_line("dois", "u2", "2026-08-25T17:01:00Z"),
            assistant_line("r2", "2026-08-25T17:01:05Z"),
        ]
        .join("\n"),
    );
    let read = || transcript::last_turn(&url, None, 1 << 20, &ctx()).expect("turno");
    assert!(!read().1, "o fim do turno anterior não fecha este");
    let mut file = fs::OpenOptions::new()
        .append(true)
        .open(&url)
        .expect("abre");
    writeln!(file, "\n{end}").expect("grava");
    let (turn, ended) = read();
    assert_eq!(turn.id, "u2");
    assert!(ended);
}

/// A cauda corta onde cair: no meio de um "ç", o turno ainda é lido.
#[test]
fn cauda_que_parte_um_caractere_ainda_le_o_turno() {
    let dir = temp();
    let url = dir.path().join("t.jsonl");
    let lines = [
        user_line("ação", "u1", "2026-08-25T17:00:00Z"),
        user_line("dois", "u2", "2026-08-25T17:01:00Z"),
        assistant_line("r2", "2026-08-25T17:01:05Z"),
    ]
    .join("\n");
    write(&url, &lines);
    let after = &lines[lines.find('ç').expect("tem ç")..];
    // Um byte a mais que o resto: o corte cai no segundo byte do "ç".
    let tail = after.len() as u64 - 1;
    let (turn, _) = transcript::last_turn(&url, None, tail, &ctx()).expect("turno");
    assert_eq!(turn.id, "u2");
}

/// A cauda cortou a linha do prompt atual: o parse da cauda devolve o turno
/// ANTERIOR inteiro, e só o instante do prompt desmascara isso.
#[test]
fn cauda_que_perde_o_prompt_volta_ao_arquivo_inteiro() {
    let filler = "x".repeat(300);
    let dir = temp();
    let url = dir.path().join("t.jsonl");
    write(
        &url,
        &[
            user_line("um", "u1", "2026-08-25T17:00:00Z"),
            assistant_line("r1", "2026-08-25T17:00:05Z"),
            user_line(&format!("dois {filler}"), "u2", "2026-08-25T17:01:00Z"),
            assistant_line("r2", "2026-08-25T17:01:05Z"),
        ]
        .join("\n"),
    );
    let started = parse_iso("2026-08-25T17:00:50Z");
    assert_eq!(
        transcript::last_turn(&url, started, 200, &ctx()).map(|(t, _)| t.id),
        Some("u2".to_owned())
    );
    assert_eq!(
        transcript::last_turn(&url, None, 200, &ctx()).map(|(t, _)| t.id),
        Some("u2".to_owned())
    );
}

#[test]
fn ultimo_turno_vazio_ou_ausente() {
    let dir = temp();
    let url = dir.path().join("t.jsonl");
    write(&url, "");
    assert!(transcript::last_turn(&url, None, 1 << 20, &ctx()).is_none());
    assert!(transcript::last_turn(&dir.path().join("nada.jsonl"), None, 1 << 20, &ctx()).is_none());
}

fn model_line(model: &str) -> String {
    format!(
        r#"{{"type":"assistant","message":{{"model":"{model}","content":[{{"type":"text","text":"x"}}]}}}}"#
    )
}

#[test]
fn o_ultimo_modelo_vence() {
    let jsonl = [model_line("claude-sonnet-5"), model_line("claude-fable-5")].join("\n");
    assert_eq!(last_model(&jsonl, None).as_deref(), Some("claude-fable-5"));
}

/// A TUI grava respostas fabricadas com model "<synthetic>": não é modelo.
#[test]
fn sintetico_e_pulado() {
    let jsonl = [model_line("claude-fable-5"), model_line("<synthetic>")].join("\n");
    assert_eq!(last_model(&jsonl, None).as_deref(), Some("claude-fable-5"));
    assert_eq!(last_model(&model_line("<synthetic>"), None), None);
    assert_eq!(last_model("", None), None);
}

#[test]
fn modelo_descarta_resposta_anterior_ao_arranque() {
    let jsonl = r#"{"type":"assistant","timestamp":"2026-09-27T01:06:45.373Z","message":{"model":"claude-haiku-4-5"}}"#;
    let late = parse_iso("2026-09-29T12:00:00Z");
    assert_eq!(last_model(jsonl, late), None);
}

#[test]
fn modelo_mantem_resposta_posterior_ao_arranque() {
    let jsonl = r#"{"type":"assistant","timestamp":"2026-09-27T01:06:45.373Z","message":{"model":"claude-haiku-4-5"}}"#;
    let early = parse_iso("2026-09-27T01:00:00Z");
    assert_eq!(
        last_model(jsonl, early).as_deref(),
        Some("claude-haiku-4-5")
    );
    assert_eq!(
        last_model(jsonl, None).as_deref(),
        Some("claude-haiku-4-5"),
        "sem limite, como antes"
    );
}

/// A cor do agente é identidade: tem de ser a MESMA em todo arranque. Os valores
/// fixos são o FNV-1a de 64 bits do id, módulo 6 — o que o Swift calcula.
#[test]
fn cor_do_agente_e_deterministica() {
    use super::thread::{AGENT_COLORS, agent_color, agent_color_index};
    assert_eq!(agent_color("revisor"), agent_color("revisor"));
    assert!(AGENT_COLORS.contains(&agent_color("x")));
    assert_eq!(agent_color_index("revisor"), 3);
    assert_eq!(agent_color_index("x"), 5);
    assert_eq!(agent_color_index("front"), 4);
    assert_eq!(agent_color_index("back"), 2);
    assert_eq!(
        agent_color_index(""),
        (0xcbf2_9ce4_8422_2325_u64 % 6) as usize
    );
}

fn answer(input: u64, read: u64, write: u64, id: &str, sidechain: bool, model: &str) -> String {
    format!(
        r#"{{"type":"assistant","isSidechain":{sidechain},"message":{{"id":"{id}","model":"{model}","usage":{{"input_tokens":{input},"output_tokens":5,"cache_read_input_tokens":{read},"cache_creation_input_tokens":{write}}}}}}}"#
    )
}

#[test]
fn contexto_conta_o_prompt_da_ultima_resposta_sem_a_saida() {
    let text = [
        answer(1, 0, 0, "m", false, "claude-x"),
        answer(10, 100, 1000, "m", false, "claude-x"),
    ]
    .join("\n");
    assert_eq!(context_tokens(&text), Some(1110));
}

#[test]
fn contexto_pula_subagente_e_resposta_fabricada() {
    let text = [
        answer(10, 0, 0, "m", false, "claude-x"),
        answer(99, 0, 0, "m", true, "claude-x"),
        answer(0, 0, 0, "m", false, "<synthetic>"),
    ]
    .join("\n");
    assert_eq!(context_tokens(&text), Some(10));
}

#[test]
fn compactar_esconde_o_numero_velho_ate_a_proxima_resposta() {
    let boundary = r#"{"type":"system","subtype":"compact_boundary"}"#;
    assert_eq!(
        context_tokens(&format!(
            "{}\n{boundary}",
            answer(500, 0, 0, "m", false, "claude-x")
        )),
        None
    );
    let text = [
        answer(500, 0, 0, "m", false, "claude-x"),
        boundary.to_owned(),
        answer(20, 0, 0, "m", false, "claude-x"),
    ]
    .join("\n");
    assert_eq!(context_tokens(&text), Some(20));
}

/// Uma conversa que só cita o nome do marcador não foi compactada.
#[test]
fn citar_o_marcador_nao_e_compactar() {
    let quote =
        r#"{"type":"user","message":{"content":"o compact_boundary é \"compact_boundary\""}}"#;
    assert_eq!(
        context_tokens(&format!(
            "{}\n{quote}",
            answer(500, 0, 0, "m", false, "claude-x")
        )),
        Some(500)
    );
}

#[test]
fn contexto_sem_resposta_ainda() {
    assert_eq!(
        context_tokens(r#"{"type":"user","message":{"content":"oi"}}"#),
        None
    );
}

// ===========================================================================
// UsageTests.testTurnCarriesItsUsage
// ===========================================================================

fn usage_line(id: &str, output: u64, write1h: u64, read: u64, text: &str) -> String {
    format!(
        r#"{{"type":"assistant","message":{{"id":"{id}","model":"claude-opus-5-5","content":[{{"type":"text","text":"{text}"}}],"usage":{{"input_tokens":10,"output_tokens":{output},"cache_creation_input_tokens":{write1h},"cache_read_input_tokens":{read},"cache_creation":{{"ephemeral_5m_input_tokens":0,"ephemeral_1h_input_tokens":{write1h}}},"speed":"standard"}}}}}}"#
    )
}

#[test]
fn o_turno_carrega_o_seu_consumo() {
    let jsonl = [
        r#"{"type":"user","uuid":"u1","timestamp":"2026-10-22T10:00:00Z","message":{"content":"faz"}}"#.to_owned(),
        usage_line("m1", 100, 50, 0, "feito"),
        usage_line("m1", 100, 50, 0, "feito"),
        usage_line("m2", 100, 0, 70, "mais"),
        r#"{"type":"user","uuid":"u2","timestamp":"2026-10-22T10:05:00Z","message":{"content":"de novo"}}"#.to_owned(),
        usage_line("m3", 3, 0, 0, "ok"),
    ]
    .join("\n");
    let turns = transcript::parse(&jsonl, &ctx());
    assert_eq!(turns.len(), 2);
    assert_eq!(
        crate::features::usage::total_usage(&turns[0].usage),
        TokenUsage {
            input: 20,
            output: 200,
            cache_write1h: 50,
            cache_read: 70,
            ..TokenUsage::default()
        }
    );
    assert_eq!(
        crate::features::usage::total_usage(&turns[1].usage).output,
        3
    );

    // Vai e volta do histórico do chat com o uso junto.
    let text = serde_json::to_string(&turns[0]).expect("grava");
    let back: ChatTurn = serde_json::from_str(&text).expect("relê");
    assert_eq!(back.usage, turns[0].usage);
}

// ===========================================================================
// ChatStepTests
// ===========================================================================

fn line(kind: &str, stamp: &str, message: &str, extra: &str) -> String {
    format!(
        r#"{{"type":"{kind}","timestamp":"{stamp}","uuid":"{stamp}","message":{message}{extra}}}"#
    )
}

#[test]
fn resultado_do_bash_preenche_comando_saida_e_erro() {
    let jsonl = [
        line("user", "2026-08-25T17:00:00Z", r#"{"content":"faz"}"#, ""),
        line("assistant", "2026-08-25T17:00:01Z", r#"{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"swift test","description":"Roda os testes"}}]}"#, ""),
        line("user", "2026-08-25T17:00:02Z", r#"{"content":[{"type":"tool_result","tool_use_id":"t1","content":"ok\n131 tests"}]}"#, r#","toolUseResult":{"stdout":"ok\n131 tests","stderr":"","interrupted":false}"#),
        line("assistant", "2026-08-25T17:00:03Z", r#"{"content":[{"type":"tool_use","id":"t2","name":"Bash","input":{"command":"cd nope"}}]}"#, ""),
        line("user", "2026-08-25T17:00:04Z", r#"{"content":[{"type":"tool_result","tool_use_id":"t2","is_error":true,"content":"Exit code 1\nno such file"}]}"#, r#","toolUseResult":"Error: Exit code 1\nno such file""#),
    ]
    .join("\n");
    let turns = transcript::parse(&jsonl, &ctx());
    let turn = turns.first().expect("turno");
    assert_eq!(turn.steps.len(), 2);
    let first = &turn.steps[0];
    assert_eq!(first.text, "Roda os testes");
    assert_eq!(first.detail.as_deref(), Some("swift test"));
    assert_eq!(first.output.as_deref(), Some("ok\n131 tests"));
    assert!(!first.is_error);
    let second = &turn.steps[1];
    // Sem description, o comando É a linha: não repete embaixo.
    assert_eq!(second.text, "cd nope");
    assert_eq!(second.detail, None);
    assert!(second.is_error);
    assert_eq!(second.output.as_deref(), Some("Exit code 1\nno such file"));
    // A cadeia carrega o mesmo passo, com o resultado.
    assert_eq!(turn.parts[1], ChatPart::Step(second.clone()));
}

#[test]
fn edicao_mostra_o_diff_no_uso_e_o_patch_quando_o_resultado_chega() {
    let usage = line(
        "assistant",
        "2026-08-25T17:00:01Z",
        r#"{"content":[{"type":"tool_use","id":"e1","name":"Edit","input":{"file_path":"/x/app/A.swift","old_string":"let a = 1","new_string":"let a = 2\nlet b = 3"}}]}"#,
        "",
    );
    let prompt = line("user", "2026-08-25T17:00:00Z", r#"{"content":"faz"}"#, "");
    let before = transcript::parse(&[prompt.clone(), usage.clone()].join("\n"), &ctx());
    assert_eq!(before[0].steps[0].glyph, "±");
    assert_eq!(before[0].steps[0].text, "app/A.swift");
    assert_eq!(
        before[0].steps[0].diff,
        Some(vec![
            "-let a = 1".into(),
            "+let a = 2".into(),
            "+let b = 3".into()
        ])
    );

    let result = line(
        "user",
        "2026-08-25T17:00:02Z",
        r#"{"content":[{"type":"tool_result","tool_use_id":"e1","content":"The file has been updated"}]}"#,
        r#","toolUseResult":{"filePath":"/x/app/A.swift","structuredPatch":[{"oldStart":1,"oldLines":2,"newStart":1,"newLines":3,"lines":[" import Foundation","-let a = 1","+let a = 2","+let b = 3"]}]}"#,
    );
    let after = transcript::parse(&[prompt, usage, result].join("\n"), &ctx());
    let step = &after[0].steps[0];
    // Com o cabeçalho do trecho: é dele que a vista lado a lado numera.
    assert_eq!(
        step.diff,
        Some(vec![
            "@@ -1,2 +1,3 @@".into(),
            " import Foundation".into(),
            "-let a = 1".into(),
            "+let a = 2".into(),
            "+let b = 3".into()
        ])
    );
    // Edição não mostra "The file has been updated": o diff já diz.
    assert_eq!(step.output, None);
    assert_eq!(step.path.as_deref(), Some("/x/app/A.swift"));
    assert!(!step.write);
    assert_eq!(step.diff_counts(), Some((2, 1)));
    // Recolhido, a linha do passo ainda diz o tamanho da mudança.
    assert!(layout::step(step, false).ends_with("+2 −1"));
    assert!(!layout::step(step, false).contains("import"));
}

#[test]
fn write_e_tudo_adicionado_e_read_conta_linhas() {
    let jsonl = [
        line("user", "2026-08-25T17:00:00Z", r#"{"content":"faz"}"#, ""),
        line("assistant", "2026-08-25T17:00:01Z", r#"{"content":[{"type":"tool_use","id":"w1","name":"Write","input":{"file_path":"/x/N.swift","content":"a\nb"}}]}"#, ""),
        line("assistant", "2026-08-25T17:00:02Z", r#"{"content":[{"type":"tool_use","id":"r1","name":"Read","input":{"file_path":"/x/N.swift"}}]}"#, ""),
        line("user", "2026-08-25T17:00:03Z", r#"{"content":[{"type":"tool_result","tool_use_id":"r1","content":"1\ta\n2\tb"}]}"#, r#","toolUseResult":{"type":"text","file":{"filePath":"/x/N.swift","numLines":2,"totalLines":2}}"#),
        line("assistant", "2026-08-25T17:00:04Z", r#"{"content":[{"type":"tool_use","id":"g1","name":"Grep","input":{"pattern":"foo","path":"app/"}}]}"#, ""),
    ]
    .join("\n");
    let turns = transcript::parse(&jsonl, &ctx());
    let turn = &turns[0];
    assert_eq!(turn.steps[0].diff, Some(vec!["+a".into(), "+b".into()]));
    assert_eq!(turn.steps[0].path.as_deref(), Some("/x/N.swift"));
    assert!(turn.steps[0].write);
    assert_eq!(turn.steps[1].output.as_deref(), Some("2 linhas"));
    assert_eq!(turn.steps[1].path.as_deref(), Some("/x/N.swift"));
    assert!(!turn.steps[1].write);
    assert_eq!(turn.steps[2].path, None);
    assert_eq!(turn.steps[2].text, "Grep");
    assert_eq!(
        turn.steps[2].detail.as_deref(),
        Some("path: app/\npattern: foo")
    );
}

/// Leitura mostra o que foi lido: o conteúdo vira a saída do passo (com teto), e
/// a linguagem sai da extensão do arquivo citado no título — sem `content`,
/// continua a conta de linhas.
#[test]
fn leitura_mostra_o_conteudo_do_arquivo() {
    let code = "import Foundation\nlet answer = 42  // nota";
    let jsonl = [
        line("user", "2026-08-25T17:00:00Z", r#"{"content":"faz"}"#, ""),
        line("assistant", "2026-08-25T17:00:01Z", r#"{"content":[{"type":"tool_use","id":"r1","name":"Read","input":{"file_path":"/x/app/N.swift"}}]}"#, ""),
        line("user", "2026-08-25T17:00:02Z", r#"{"content":[{"type":"tool_result","tool_use_id":"r1","content":"lido"}]}"#, r#","toolUseResult":{"type":"text","file":{"filePath":"/x/app/N.swift","content":"import Foundation\nlet answer = 42  // nota","numLines":2,"totalLines":2}}"#),
    ]
    .join("\n");
    let turns = transcript::parse(&jsonl, &ctx());
    let step = &turns[0].steps[0];
    assert_eq!(step.text, "read app/N.swift");
    assert_eq!(step.output.as_deref(), Some(code));
    assert!(step.is_expandable(), "há o que abrir");

    // Recolhido: só o título e a conta. Aberto: o texto.
    let closed = layout::step(step, false);
    assert!(closed.ends_with("⎿ 2 linhas"), "{closed}");
    assert!(!closed.contains("import"));
    let open = layout::step(step, true);
    assert!(open.contains("⎿ import Foundation") && open.contains("   let answer = 42"));
}

#[test]
fn saida_tem_teto_de_linhas_e_de_bytes() {
    let many = (1..=100)
        .map(|n| n.to_string())
        .collect::<Vec<_>>()
        .join("\n");
    let capped = ChatStep::capped(&many);
    assert_eq!(capped.split('\n').count(), ChatStep::MAX_OUTPUT_LINES + 1);
    assert!(capped.ends_with("… +60 linhas"));

    let wide = "x".repeat(5000);
    let cut = ChatStep::capped(&wide);
    assert!(cut.len() < 2200);
    assert!(cut.ends_with("… 5000 bytes ao todo"));
    assert_eq!(ChatStep::capped("  \n"), "");
}

#[test]
fn diff_tem_teto() {
    let big = (1..=300)
        .map(|n| format!("l{n}"))
        .collect::<Vec<_>>()
        .join("\n");
    let diff = transcript::diff("", &big).expect("diff");
    assert_eq!(diff.len(), ChatStep::MAX_DIFF_LINES + 1);
    assert_eq!(diff.last().map(String::as_str), Some("… +100 linhas"));
    assert_eq!(transcript::diff("", ""), None);
}

/// O passo inteiro vai para o histórico aninhado; a forma chata antiga
/// (glyph/text soltos) ainda decodifica.
#[test]
fn passo_de_cadeia_vai_e_volta_e_a_forma_antiga_decodifica() {
    let mut step = ChatStep::new("$", "Roda");
    step.tool_id = Some("t1".into());
    step.detail = Some("swift test".into());
    step.output = Some("ok".into());
    let part = ChatPart::Step(step);
    let back: ChatPart =
        serde_json::from_str(&serde_json::to_string(&part).expect("grava")).expect("relê");
    assert_eq!(back, part);

    let flat = r#"{"kind":"step","glyph":"±","text":"a.swift"}"#;
    assert_eq!(
        serde_json::from_str::<ChatPart>(flat).expect("lê"),
        ChatPart::Step(ChatStep::new("±", "a.swift"))
    );
}

/// Linha antiga com o elo extinto ("exchange") e a chave `exchanges`: o turno
/// decodifica sem tropeçar, e o elo some.
#[test]
fn elo_extinto_decodifica_para_nada() {
    let json = r#"{"id":"t1","prompt":"oi","promptAt":"2026-08-24T23:13:27.000Z","steps":[],"replyText":"feito","exchanges":[{"fromId":"a","toId":"b","text":"x","at":"2026-08-24T23:13:27.000Z","steps":0,"note":""}],"parts":[{"kind":"text","text":"feito"},{"kind":"exchange","exchange":{"fromId":"a","toId":"b","text":"x","at":"2026-08-24T23:13:27.000Z","steps":0,"note":""}}]}"#;
    let turn: ChatTurn = serde_json::from_str(json).expect("lê");
    assert_eq!(turn.parts, [ChatPart::Text("feito".into())]);
    assert!(turn.has_reply());
}

// ===========================================================================
// ChatThreadTests
// ===========================================================================

#[test]
fn thread_intercala_por_tempo() {
    let base = 1_000.0;
    let (front, back) = (ready("front"), ready("back"));
    let mut front_turn = ChatTurn::new("f1", "faz a coluna", at(base), None);
    front_turn.reply_text = "feita".into();
    front_turn.reply_at = Some(at(base + 30.0));
    let back_turn = ChatTurn::new("b1", "expõe /nodes", at(base + 10.0), None);
    let shell = ChatParticipant {
        id: "zsh".into(),
        address: "deck/zsh".into(),
        is_agent: false,
        role: None,
        activity: Activity::Ready,
        screen: None,
        voice: false,
        face: Default::default(),
    };
    // Shell não tem transcript: mesmo que a fechadura devolva algo, fica fora.
    let thread = build(&[front.clone(), back.clone(), shell], |p| {
        match p.id.as_str() {
            "front" => vec![front_turn.clone()],
            "back" => vec![back_turn.clone()],
            _ => vec![ChatTurn::new("z", "nunca", at(base), None)],
        }
    });

    assert_eq!(thread.len(), 3);
    assert_eq!(
        thread[0],
        ChatMessage::prompt(&front, "f1", "faz a coluna", at(base))
    );
    // Prompt ao back logo depois de prompt ao front: o back ainda não falou, não
    // há o que citar.
    assert_eq!(
        thread[1],
        ChatMessage::prompt(&back, "b1", "expõe /nodes", at(base + 10.0))
    );
    // A resposta do front NÃO vem logo depois do prompt dela (o prompt ao back
    // entrou no meio): cita o prompt, estilo WhatsApp.
    let ChatMessage::Reply { from, turn, quote } = &thread[2] else {
        panic!("esperava resposta do front");
    };
    assert_eq!(from, &front);
    assert_eq!(**turn, front_turn);
    let quote = quote.as_ref().expect("citação");
    assert_eq!(quote.author_id, None);
    assert_eq!(quote.text, "faz a coluna");
    assert_eq!(quote.target_key, thread[0].key());
}

/// Consecutivo é limpo: prompt e resposta um atrás do outro, sem citação.
#[test]
fn resposta_consecutiva_nao_cita() {
    let front = ready("front");
    let mut turn = ChatTurn::new("t1", "oi", at(1_000.0), None);
    turn.reply_text = "oi".into();
    turn.reply_at = Some(at(1_005.0));
    let thread = build(&[front], |_| vec![turn.clone()]);
    assert!(thread[1].quote().is_none());
}

/// O prompt do usuário intercalado cita a última fala do agente a quem fala.
#[test]
fn prompt_intercalado_cita_a_ultima_resposta_do_agente() {
    let (front, back) = (ready("front"), ready("back"));
    let base = 1_000.0;
    let mut back_turn = ChatTurn::new("b1", "expõe", at(base), None);
    back_turn.reply_text = "no ar".into();
    back_turn.reply_at = Some(at(base + 5.0));
    let front_turn = ChatTurn::new("f1", "faz", at(base + 10.0), None);
    let later = ChatTurn::new("b2", "adiciona lastActivity", at(base + 20.0), None);

    let thread = build(&[front, back], |p| {
        if p.id == "back" {
            vec![back_turn.clone(), later.clone()]
        } else {
            vec![front_turn.clone()]
        }
    });
    // back: expõe, no ar · front: faz · back: adiciona (intercalado → cita "no ar")
    assert_eq!(thread.len(), 4);
    let quote = thread[3].quote().expect("citação");
    assert_eq!(quote.author_id.as_deref(), Some("back"));
    assert_eq!(quote.text, "no ar");
    assert_eq!(quote.target_key, thread[1].key());
    assert!(
        thread[2].quote().is_none(),
        "front ainda não falou: nada a citar"
    );
}

/// O prompt mandado com duas citações: as linhas de um arquivo com o rótulo e
/// o comentário, e o trecho de uma prévia web.
fn quoted_prompt() -> ChatMessage {
    let quoted = Quoted {
        quotes: vec![
            FileQuote {
                path: Some("docs/spec-checkout.md".into()),
                from: Some(7),
                to: Some(9),
                label: Some("spec-checkout.md › Regras de frete".into()),
                comment: Some("acima de R$ 200 não é grátis?".into()),
            },
            FileQuote {
                label: Some("button.pagar · html".into()),
                ..FileQuote::default()
            },
        ],
        text: "confere as duas".into(),
    };
    ChatMessage::Prompt {
        to: agent("front", Activity::Ready),
        turn_id: "u10".into(),
        text: "Em `docs/spec-checkout.md` (linhas 7–9):\n```markdown\n- frete grátis\n```\n\nacima de R$ 200 não é grátis?\n\nNa prévia web:\n```html\n<button class=\"pagar\">\n```\n\nconfere as duas".into(),
        at: at(1_060.0),
        quote: None,
        from: None,
        attachments: Vec::new(),
        quoted: Some(quoted),
    }
}

#[test]
fn prompt_com_citacoes_vira_chips() {
    let rows = build_blocks(
        &[quoted_prompt()],
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    );
    let wire = serde_json::to_value(&rows[0]).unwrap();
    assert_eq!(wire["kind"], "prompt");
    assert_eq!(wire["text"], "confere as duas");
    assert_eq!(wire["quotes"][0]["path"], "docs/spec-checkout.md");
    assert_eq!(wire["quotes"][0]["from"], 7);
    assert_eq!(wire["quotes"][1]["label"], "button.pagar · html");
    assert!(wire["quotes"][1].get("path").is_none());
    // Sem citação, a bolha não ganha a chave.
    let plain = build_blocks(
        &[ChatMessage::prompt(
            &agent("front", Activity::Ready),
            "u1",
            "oi",
            at(1.0),
        )],
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    );
    assert!(
        serde_json::to_value(&plain[0])
            .unwrap()
            .get("quotes")
            .is_none()
    );
}

#[test]
fn turno_leva_as_citacoes_do_envio_e_as_grava() {
    let quoted = Quoted {
        quotes: vec![FileQuote {
            path: Some("a.ts".into()),
            from: Some(1),
            to: Some(2),
            ..FileQuote::default()
        }],
        text: "olha".into(),
    };
    let sends = [
        ChatSendMark {
            text: "outro".into(),
            private: false,
            quoted: None,
        },
        ChatSendMark {
            text: "Em `a.ts`…\n\nolha".into(),
            private: true,
            quoted: Some(quoted.clone()),
        },
    ];
    let mut turn = ChatTurn::new("u1", " Em `a.ts`…\n\nolha ", at(1.0), None);
    assert_eq!(turn.quoted_by(&sends), Some(quoted.clone()));
    assert!(turn.private_by(&sends));
    turn.quoted = turn.quoted_by(&sends);
    let line = serde_json::to_string(&turn).unwrap();
    let back: ChatTurn = serde_json::from_str(&line).unwrap();
    assert_eq!(back.quoted.as_ref(), Some(&quoted));
    // Linha antiga, ou com o campo ilegível, abre sem chips.
    let mut raw: serde_json::Value = serde_json::from_str(&line).unwrap();
    raw["quoted"] = json!("lixo");
    let back: ChatTurn = serde_json::from_value(raw).unwrap();
    assert_eq!(back.quoted, None);
    // O envio registrado antes de sair marca o eco e a marca do agente.
    let mut view = ChatView::new("w1");
    view.will_send("Em `a.ts`…\n\nolha", quoted.clone());
    view.sent(
        "Em `a.ts`…\n\nolha",
        "front",
        at(2.0),
        BTreeSet::new(),
        false,
    );
    view.sent("outro", "front", at(3.0), BTreeSet::new(), false);
    let marks = view.sends_to("front");
    assert_eq!(
        (marks[0].quoted.as_ref(), marks[1].quoted.as_ref()),
        (Some(&quoted), None)
    );
    // De outro agente não vem do seu envio.
    let relayed = ChatTurn::new("u2", "Em `a.ts`…\n\nolha", at(1.0), Some("w/back".into()));
    assert_eq!(relayed.quoted_by(&sends), None);
}

fn pending(text: &str, target: &str, sent: SystemTime, known: &[&str]) -> Pending {
    Pending {
        text: text.to_owned(),
        target: target.to_owned(),
        sent_at: sent,
        known_turn_ids: known.iter().map(|s| (*s).to_owned()).collect(),
        private: false,
        quoted: None,
    }
}

#[test]
fn eco_sai_quando_o_transcript_confirma() {
    let front = ready("front");
    let now = at(5_000.0);
    let messages = vec![ChatMessage::prompt(&front, "u2", "oi", now)];
    let left = still_pending(
        &[
            pending("oi", "front", now, &["u1"]),
            pending("oi", "back", now, &[]),
            pending("tchau", "front", now, &["u1"]),
        ],
        &messages,
    );
    assert_eq!(
        left.iter().map(|p| p.text.as_str()).collect::<Vec<_>>(),
        ["oi", "tchau"]
    );
    assert_eq!(
        left.iter().map(|p| p.target.as_str()).collect::<Vec<_>>(),
        ["back", "front"]
    );
}

/// Plano como um grupo do WhatsApp: a mensagem do front para o back é uma bolha do
/// front, a resposta do back é do back, e a volta ao front é do back também —
/// tudo na ordem do tempo, sem sub-conversa aninhada.
#[test]
fn mensagens_entre_agentes_sao_bolhas_proprias() {
    let (front, back) = (ready("front"), ready("back"));
    let base = 1_000.0;
    let mut root = ChatTurn::new("f1", "faz a coluna", at(base), None);
    let mut send = ChatStep::new("⇄", "egeon send deck/back");
    send.send_to = Some("deck/back".into());
    root.steps = vec![send];
    root.reply_at = Some(at(base + 5.0));

    let mut back_turn = ChatTurn::new(
        "b1",
        "o estado vem pronto?",
        at(base + 10.0),
        Some("deck/front".into()),
    );
    back_turn.reply_text = "Respondi ao front.".into();
    back_turn.reply_at = Some(at(base + 15.0));

    let mut front_back = ChatTurn::new(
        "f2",
        "vem pronto: state ∈ {…}",
        at(base + 20.0),
        Some("deck/back".into()),
    );
    front_back.reply_text = "Coluna pronta.".into();
    front_back.reply_at = Some(at(base + 30.0));

    let thread = build(&[front, back], |p| {
        if p.id == "front" {
            vec![root.clone(), front_back.clone()]
        } else {
            vec![back_turn.clone()]
        }
    });

    let keys: Vec<String> = thread.iter().map(ChatMessage::key).collect();
    assert_eq!(keys, ["p|f1", "r|f1", "p|b1", "r|b1", "p|f2", "r|f2"]);
    let senders: Vec<Option<&str>> = thread.iter().map(ChatMessage::sender_id).collect();
    assert_eq!(
        senders,
        [None, None, Some("front"), None, Some("back"), None]
    );
    assert_eq!(
        thread[2].prompt_text(),
        Some("o estado vem pronto?"),
        "sem prefixo 'de …': quem mandou vai em `from`"
    );
    // Mensagem de agente para agente não cita: ela já diz de quem é.
    assert!(thread[2].quote().is_none());
    assert!(thread[4].quote().is_none());
    // A resposta logo depois do próprio prompt é limpa.
    assert!(thread[3].quote().is_none());
    let ChatMessage::Reply { turn, .. } = &thread[5] else {
        panic!("esperava resposta")
    };
    assert_eq!(turn.reply_text, "Coluna pronta.");
}

/// A resposta a uma mensagem de outro agente, quando não vem logo depois dela,
/// cita quem perguntou — não "você".
#[test]
fn resposta_a_mensagem_de_agente_cita_o_remetente() {
    let (front, back) = (ready("front"), ready("back"));
    let base = 1_000.0;
    let mut ask = ChatTurn::new("b1", "vem pronto?", at(base), Some("deck/front".into()));
    ask.reply_text = "Vem.".into();
    ask.reply_at = Some(at(base + 20.0));
    let mut other = ChatTurn::new("f9", "e a cor?", at(base + 10.0), None);
    other.reply_text = "azul".into();
    other.reply_at = Some(at(base + 12.0));
    let thread = build(&[front, back.clone()], |p| {
        if p.id == "back" {
            vec![ask.clone()]
        } else {
            vec![other.clone()]
        }
    });
    let Some(ChatMessage::Reply { from, quote, .. }) = thread.last() else {
        panic!("esperava resposta")
    };
    assert_eq!(from, &back);
    let quote = quote.as_ref().expect("citação");
    assert_eq!(quote.author_id.as_deref(), Some("front"));
    assert_eq!(quote.text, "vem pronto?");
}

/// Remetente que não está na bancada: o endereço cru vai em `from`.
#[test]
fn remetente_desconhecido_guarda_o_endereco_cru() {
    let back = ready("back");
    let turn = ChatTurn::new("b1", "oi", at(2_000.0), Some("outra/coisa".into()));
    let thread = build(&[back], |_| vec![turn.clone()]);
    assert_eq!(thread.len(), 1);
    assert_eq!(thread[0].prompt_text(), Some("oi"));
    assert_eq!(thread[0].sender_id(), Some("outra/coisa"));
}

/// O eco entra NA linha do tempo pela hora do envio: resposta que chega depois
/// dele fica embaixo, não em cima de um eco pinado no rodapé.
#[test]
fn eco_pendente_fica_na_linha_do_tempo() {
    let (front, back) = (ready("front"), ready("back"));
    let base = 1_000.0;
    let mut front_turn = ChatTurn::new("f1", "oi", at(base), None);
    front_turn.reply_text = "oi".into();
    front_turn.reply_at = Some(at(base + 8.0));
    let echo = pending("oi", "back", at(base + 3.0), &[]);

    let (messages, left) = build_with_pending(&[front, back], &[echo], |p| {
        if p.id == "front" {
            vec![front_turn.clone()]
        } else {
            vec![]
        }
    });
    assert_eq!(
        left.iter().map(|p| p.text.as_str()).collect::<Vec<_>>(),
        ["oi"]
    );
    // O turno do front foi visto e virou conhecido para o eco do back.
    assert_eq!(left[0].known_turn_ids, BTreeSet::from(["f1".to_owned()]));
    let keys: Vec<String> = messages.iter().map(ChatMessage::key).collect();
    assert_eq!(keys, ["p|f1", "e|back|1003.0", "r|f1"]);
}

/// Dois "oi" seguidos: o primeiro turno novo dá baixa em UM eco, não nos dois.
#[test]
fn um_turno_novo_confirma_um_eco() {
    let front = ready("front");
    let now = at(5_000.0);
    let messages = vec![ChatMessage::prompt(&front, "u2", "oi", now)];
    let left = still_pending(
        &[
            pending("oi", "front", now, &["u1"]),
            pending("oi", "front", now, &["u1"]),
        ],
        &messages,
    );
    assert_eq!(left.len(), 1);
    // Rodada seguinte, mesma lista: o turno já usado não dá baixa de novo.
    assert_eq!(still_pending(&left, &messages).len(), 1);
    // Só o segundo turno novo fecha o segundo eco.
    let mut more = messages;
    more.push(ChatMessage::prompt(&front, "u3", "oi", now));
    assert_eq!(still_pending(&left, &more).len(), 0);
}

/// Um "oi" que JÁ existia na hora do envio não confirma o "oi" novo — nem que
/// tenha sido gravado há um segundo. Só id que o envio ainda não conhecia.
#[test]
fn turno_conhecido_nao_confirma_eco_novo() {
    let front = ready("front");
    let now = at(5_000.0);
    let messages = vec![ChatMessage::prompt(&front, "u1", "oi", now)];
    let left = still_pending(&[pending("oi", "front", now, &["u1"])], &messages);
    assert_eq!(left.len(), 1);
}

#[test]
fn participantes_vem_dos_nos_agentes_e_shells() {
    use crate::features::node::model::NodeConfig;
    let nodes: Vec<NodeConfig> = [
        r#"{"type":"agent","id":"revisor","agent":"claude","prompt":"revise\ntudo","avatar":"juiz","color":"clay","description":"Revisão","maestro":true}"#,
        r#"{"type":"shell","id":"zsh","cmd":"npm run dev"}"#,
        r#"{"type":"web","id":"docs"}"#,
    ]
    .iter()
    .map(|j| serde_json::from_str(j).expect("nó"))
    .collect();
    let participants = ChatParticipant::from_nodes(&nodes, "w1", "deck", |address| {
        (address == "deck/revisor").then_some(Activity::Working)
    });
    assert_eq!(
        participants
            .iter()
            .map(|p| p.id.as_str())
            .collect::<Vec<_>>(),
        ["revisor", "zsh"]
    );
    assert_eq!(participants[0].address, "deck/revisor");
    // A tela é pelo id da bancada, como a do nó no canvas.
    assert_eq!(participants[0].screen.as_deref(), Some("w1.revisor"));
    assert_eq!(participants[1].screen.as_deref(), Some("w1.zsh"));
    // Só a primeira linha do papel: a lista não é lugar de prompt inteiro.
    assert_eq!(participants[0].role.as_deref(), Some("revise"));
    assert_eq!(participants[0].activity, Activity::Working);
    assert!(participants[0].is_agent);
    // O rosto do agente vai solto no participante; no terminal, nada.
    let info = serde_json::to_value(participants[0].info()).expect("json");
    assert_eq!(info["avatar"], "juiz");
    assert_eq!(info["color"], "clay");
    assert_eq!(info["description"], "Revisão");
    assert_eq!(info["maestro"], true);
    let shell = serde_json::to_value(participants[1].info()).expect("json");
    assert!(shell.get("avatar").is_none() && shell.get("maestro").is_none());
    assert_eq!(participants[1].role.as_deref(), Some("npm run dev"));
    // Sem alvo no Dispatcher = terminal morto.
    assert_eq!(participants[1].activity, Activity::Dead);
    assert!(!participants[1].is_agent);
}

/// A UI não mapeia nome em cor: o tom e a atenção vão no participante, pela
/// mesma tabela do `Activity` do Swift.
#[test]
fn participante_leva_o_tom_e_a_atencao_do_estado() {
    let casos = [
        (Activity::Waiting, Some("green"), false),
        (Activity::Asking, Some("orange"), true),
        (Activity::Failed("429".into()), Some("red"), true),
        (Activity::Dead, Some("red"), false),
        (Activity::Working, None, false),
        (Activity::Awaiting(vec![]), None, false),
        (Activity::Ready, None, false),
    ];
    for (activity, tone, attention) in casos {
        let p = ChatParticipant {
            id: "a".into(),
            address: "deck/a".into(),
            is_agent: true,
            role: None,
            activity: activity.clone(),
            screen: None,
            voice: false,
            face: Default::default(),
        };
        let info = p.info();
        assert_eq!(info.tone.as_deref(), tone, "{activity:?}");
        assert_eq!(info.needs_attention, attention, "{activity:?}");
        let json = serde_json::to_value(&info).expect("json");
        assert_eq!(json.get("tone").is_some(), tone.is_some());
        assert_eq!(json["needs_attention"], attention);
    }
}

/// A linha embaixo do nome sai pronta do core, como o `roleText` do Swift: o
/// estado quando diz algo, o papel quando está parado.
#[test]
fn participante_leva_a_linha_de_estado_pronta() {
    use std::time::UNIX_EPOCH;
    let casos = [
        (Activity::Dead, "terminal fechado", None),
        (Activity::Working, "trabalhando…", Some("agent")),
        (Activity::Starting, "preparando…", None),
        (Activity::Asking, "precisa de você", Some("orange")),
        (Activity::Background, "em segundo plano", None),
        (Activity::Awaiting(vec![]), "aguardando vizinho", None),
        (
            Activity::Awaiting(vec!["back".into(), "rev".into()]),
            "aguardando back, rev",
            None,
        ),
        (
            Activity::Retrying {
                attempt: 2,
                at: UNIX_EPOCH,
            },
            "tentando de novo (2ª vez)",
            None,
        ),
        (
            Activity::Failed("problema de cobrança".into()),
            "falhou — problema de cobrança",
            Some("red"),
        ),
        (Activity::Waiting, "revisor", None),
        (Activity::Ready, "revisor", None),
    ];
    for (activity, status, tone) in casos {
        let info = ChatParticipant {
            role: Some("revisor".into()),
            ..agent("a", activity.clone())
        }
        .info();
        assert_eq!(info.status, status, "{activity:?}");
        assert_eq!(info.status_tone.as_deref(), tone, "{activity:?}");
        let json = serde_json::to_value(&info).expect("json");
        assert_eq!(json["status"], status);
        assert_eq!(json.get("status_tone").is_some(), tone.is_some());
    }
    // Parado e sem papel: linha vazia, e a UI não a desenha.
    assert_eq!(agent("a", Activity::Waiting).info().status, "");
}

// ===========================================================================
// ChatBlocksTests
// ===========================================================================

fn block_turn() -> ChatTurn {
    let t0 = 1_000.0;
    let mut turn = ChatTurn::new("u1", "faz", at(t0), None);
    let mut run = ChatStep::new("$", "Roda");
    run.detail = Some("swift test".into());
    let mut edit = ChatStep::new("±", "a.swift");
    edit.diff = Some(vec!["@@ -1 +1 @@".into(), "-a".into(), "+b".into()]);
    edit.path = Some("/repo/app/a.swift".into());
    turn.parts = vec![
        ChatPart::Text("Vou olhar.\n\n```swift\nlet a = 1\n```\n\nDepois disso.".into()),
        ChatPart::Step(run),
        ChatPart::Step(edit),
        ChatPart::Text("Pronto.".into()),
    ];
    turn.reply_at = Some(at(t0 + 9.0));
    turn
}

fn build_blocks(
    messages: &[ChatMessage],
    live: &BTreeMap<String, LiveStatus>,
    typing: &[ChatParticipant],
    expanded: &BTreeSet<String>,
    groups: &BTreeMap<String, ChatGroupLevel>,
) -> Vec<ChatBlock> {
    blocks::build(&BuildInput {
        messages,
        live,
        typing,
        expanded,
        groups,
        prices: &PRICES,
        private: &NO_PRIVATE,
        held: &NO_HOLD,
        talks: true,
        roots: REPO.as_slice(),
    })
}

static NO_PRIVATE: LazyLock<BTreeSet<String>> = LazyLock::new(BTreeSet::new);
static NO_HOLD: LazyLock<BTreeMap<String, Hold>> = LazyLock::new(BTreeMap::new);
static REPO: LazyLock<[String; 1]> = LazyLock::new(|| ["/repo".to_owned()]);

fn plain(messages: &[ChatMessage]) -> Vec<ChatBlock> {
    build_blocks(
        messages,
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    )
}

fn ids(blocks: &[ChatBlock]) -> Vec<&str> {
    blocks.iter().map(|b| b.id.as_str()).collect()
}

#[test]
fn uma_linha_por_bloco_com_id_estavel() {
    let front = agent("front", Activity::Working);
    let messages = vec![
        ChatMessage::prompt(&front, "u1", "faz", at(1_000.0)),
        ChatMessage::reply(&front, block_turn()),
    ];
    let rows = plain(&messages);
    assert_eq!(
        ids(&rows),
        [
            "p|u1", "h|u1", "b|u1|0", "b|u1|1", "b|u1|2", "g|u1|3", "b|u1|5"
        ]
    );
    let keys: Vec<&str> = rows.iter().map(|b| b.message_key.as_str()).collect();
    assert_eq!(
        keys,
        ["p|u1", "r|u1", "r|u1", "r|u1", "r|u1", "r|u1", "r|u1"]
    );
    // Depois de trabalhar, o agente volta a falar num balão novo (decisão 70):
    // a capa do comando e a prosa seguinte são a segunda mensagem do turno.
    assert_eq!(
        rows.iter().map(|b| b.bubble).collect::<Vec<_>>(),
        [0, 0, 0, 0, 0, 1, 1]
    );
    assert_eq!(
        rows.iter().map(|b| b.first).collect::<Vec<_>>(),
        [true, true, false, false, false, true, false]
    );
    assert_eq!(
        rows.iter().map(|b| b.last).collect::<Vec<_>>(),
        [true, false, false, false, true, false, true]
    );
    // Prosa, código, prosa, a capa do comando e da edição, prosa — na ordem da
    // cadeia.
    assert!(matches!(rows[2].kind, BlockKind::Prose { .. }));
    assert!(
        matches!(&rows[3].kind, BlockKind::Code { language: Some(l), code, .. } if l == "swift" && code == "let a = 1")
    );
    assert!(matches!(rows[4].kind, BlockKind::Prose { .. }));
    assert!(
        matches!(&rows[5].kind, BlockKind::Group { count: 2, summary, level: ChatGroupLevel::Summary, .. } if summary == "Executou 1 comando e editou 1 arquivo")
    );
    assert!(matches!(rows[6].kind, BlockKind::Prose { .. }));
    assert!(rows[0].aligns_right());
    assert!(!rows[1].aligns_right());
}

/// Todo passo — comando, edição, até um só — nasce recolhido na capa, como no
/// Claude desktop. Aberta a capa, cada passo abre por id; a edição aberta é o
/// diff dela.
#[test]
fn passos_e_diff_recolhem_na_capa_e_abrem_por_id() {
    let front = agent("front", Activity::Working);
    let mut turn = block_turn();
    turn.parts
        .push(ChatPart::Step(ChatStep::new("→", "só título")));
    let messages = vec![ChatMessage::reply(&front, turn)];
    let closed = plain(&messages);
    assert_eq!(
        ids(&closed),
        [
            "h|u1", "b|u1|0", "b|u1|1", "b|u1|2", "g|u1|3", "b|u1|5", "g|u1|6"
        ],
        "um passo sozinho também ganha capa"
    );

    let cover = BTreeMap::from([("g|u1|3".to_owned(), ChatGroupLevel::Titles)]);
    let titles = build_blocks(&messages, &BTreeMap::new(), &[], &BTreeSet::new(), &cover);
    assert!(
        matches!(&titles[5].kind, BlockKind::Step { step, expanded: false, .. } if step.text == "Roda")
    );
    assert!(
        matches!(&titles[6].kind, BlockKind::Step { step, expanded: false, .. } if step.text == "a.swift" && step.has_diff()),
        "a edição fechada é só o título"
    );

    let open = build_blocks(
        &messages,
        &BTreeMap::new(),
        &[],
        &BTreeSet::from(["b|u1|3".to_owned(), "b|u1|4".to_owned()]),
        &cover,
    );
    assert!(matches!(
        open[5].kind,
        BlockKind::Step { expanded: true, .. }
    ));
    assert!(matches!(&open[6].kind, BlockKind::Diff { file, .. } if file == "a.swift"));
    assert_eq!(ids(&open), ids(&titles), "abrir não muda o id");
    assert_eq!(open[6].depth, 1);
}

/// O resumo diz o que o trecho fez, por tipo, na ordem em que apareceu; arquivo
/// conta uma vez.
#[test]
fn a_capa_resume_o_trecho_por_tipo() {
    let step = |glyph: &str, text: &str| ChatStep::new(glyph, text);
    let steps = [
        step(ChatStep::THINKING, "Pensou"),
        step("$", "ls"),
        step("$", "cargo test"),
        step("±", "a.rs"),
        step("±", "a.rs"),
        step("±", "b.rs"),
        step("→", "read c.rs"),
        step("→", "WebSearch"),
        step("⇄", "egeon send deck/b"),
        step("→", "TodoWrite"),
    ];
    let all: Vec<&ChatStep> = steps.iter().collect();
    assert_eq!(
        blocks::summary(&all),
        "Pensou, executou 2 comandos, editou 2 arquivos, leu 1 arquivo, pesquisou na web, \
         enviou 1 mensagem e usou 1 ferramenta"
    );
    assert_eq!(blocks::summary(&all[..1]), "Pensou");
    // O comando de barra do agente ACP não é ferramenta.
    let compact = step("→", "Conversa compactada");
    assert_eq!(blocks::summary(&[&compact]), "Compactou a conversa");
    let plan = step("→", "/plan executado");
    assert_eq!(blocks::summary(&[&plan]), "Rodou 1 comando de barra");
    assert_eq!(
        blocks::summary(&[&steps[1], &steps[3]]),
        "Executou 1 comando e editou 1 arquivo"
    );
}

fn group_turn() -> ChatTurn {
    let step = |text: &str, detail: &str| {
        let mut s = ChatStep::new("$", text);
        s.detail = Some(detail.into());
        ChatPart::Step(s)
    };
    let mut turn = ChatTurn::new("u1", "faz", at(1_000.0), None);
    turn.parts = vec![
        step("um", "a"),
        step("dois", "b"),
        step("três", "c"),
        ChatPart::Text("No meio.\n\n```swift\nlet a = 1\n```".into()),
        step("quatro", "d"),
    ];
    turn.reply_at = Some(at(1_009.0));
    turn
}

/// Passos seguidos viram uma CAPA — "Executou 3 comandos" — e o clique nela
/// aprofunda: capa, títulos, tudo aberto, capa de novo. Prosa ou código cortam a
/// sequência; o passo que sobra sozinho ganha a sua capa.
#[test]
fn passos_seguidos_viram_uma_capa() {
    let front = agent("front", Activity::Working);
    let messages = vec![ChatMessage::reply(&front, group_turn())];

    let summary = plain(&messages);
    assert_eq!(
        ids(&summary),
        ["h|u1", "g|u1|0", "b|u1|3", "b|u1|4", "g|u1|5"]
    );
    assert!(
        matches!(&summary[1].kind, BlockKind::Group { count: 3, last, level: ChatGroupLevel::Summary, .. } if last == "três")
    );
    assert!(
        matches!(&summary[4].kind, BlockKind::Group { count: 1, last, .. } if last == "quatro")
    );

    // Um clique: a capa e os três títulos, tudo numa caixa só.
    let titles = build_blocks(
        &messages,
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::from([("g|u1|0".to_owned(), ChatGroupLevel::Titles)]),
    );
    assert_eq!(
        ids(&titles),
        [
            "h|u1", "g|u1|0", "b|u1|0", "b|u1|1", "b|u1|2", "b|u1|3", "b|u1|4", "g|u1|5"
        ]
    );
    // A capa fica na raiz; os passos dela entram um tab, cada um na sua caixinha.
    assert_eq!(
        titles[1..=4].iter().map(|b| b.depth).collect::<Vec<_>>(),
        [0, 1, 1, 1]
    );
    assert_eq!(titles.iter().filter(|b| b.depth > 0).count(), 3);
    assert!(
        summary.iter().all(|b| b.depth == 0),
        "sem capa aberta, nada é filho"
    );
    assert!(
        titles[2..=4].iter().all(|b| matches!(
            b.kind,
            BlockKind::Step {
                expanded: false,
                ..
            }
        )),
        "no primeiro clique os passos ainda são só título"
    );

    // Detalhar não é um estado que sobrescreve o passo: quem abre é o `expanded`.
    let details = build_blocks(
        &messages,
        &BTreeMap::new(),
        &[],
        &BTreeSet::from([
            "b|u1|0".to_owned(),
            "b|u1|1".to_owned(),
            "b|u1|2".to_owned(),
        ]),
        &BTreeMap::from([("g|u1|0".to_owned(), ChatGroupLevel::Details)]),
    );
    assert!(
        details[2..=4]
            .iter()
            .all(|b| matches!(b.kind, BlockKind::Step { expanded: true, .. }))
    );
    // Decisão 71: a capa abre ou fecha, sem nível do meio para atravessar.
    assert_eq!(ChatGroupLevel::Summary.next(), ChatGroupLevel::Titles);
    assert_eq!(ChatGroupLevel::Titles.next(), ChatGroupLevel::Summary);
    assert_eq!(ChatGroupLevel::Details.next(), ChatGroupLevel::Summary);
}

#[test]
fn turno_ao_vivo_nao_tem_hora_nem_linha_de_status() {
    let front = agent("front", Activity::Working);
    let messages = vec![ChatMessage::reply(&front, block_turn())];
    let live = BTreeMap::from([(
        "front".to_owned(),
        LiveStatus {
            turn_id: "u1".into(),
            status: ChatLive::Thinking,
        },
    )]);
    let rows = build_blocks(&messages, &live, &[], &BTreeSet::new(), &BTreeMap::new());
    let last = rows.last().expect("linha");
    assert_eq!(
        last.id, "b|u1|5",
        "sem linha de status: o que ele faz é o digitando"
    );
    assert!(
        matches!(&rows[0].kind, BlockKind::Header { at: None, .. }),
        "ao vivo é 'agora'"
    );
    assert!(last.last);

    // Outro turno ao vivo do mesmo agente não pinga aqui.
    let other = BTreeMap::from([(
        "front".to_owned(),
        LiveStatus {
            turn_id: "u9".into(),
            status: ChatLive::Working,
        },
    )]);
    let rows = build_blocks(&messages, &other, &[], &BTreeSet::new(), &BTreeMap::new());
    assert_ne!(rows.last().map(|b| b.id.as_str()), Some("s|u1"));
}

#[test]
fn digitando_e_prompt_de_agente_para_agente() {
    let (front, back) = (
        agent("front", Activity::Working),
        agent("back", Activity::Working),
    );
    let mut message = ChatMessage::prompt(&back, "b1", "oi", at(1_000.0));
    if let ChatMessage::Prompt { from, .. } = &mut message {
        *from = Some("front".into());
    }
    let rows = build_blocks(
        &[message],
        &BTreeMap::new(),
        &[front],
        &BTreeSet::new(),
        &BTreeMap::new(),
    );
    // A mensagem de agente para agente não sai solta: é o bloco da troca.
    assert_eq!(ids(&rows), ["c|p|b1", "t|front"]);
    assert!(
        !rows[0].aligns_right(),
        "mensagem de agente fica à esquerda"
    );
    assert_eq!(rows[0].participant().unwrap().id, "back");
    assert_eq!(rows[1].participant().unwrap().id, "front");
}

/// Consecutivo é limpo, intercalado é marcado: o `@` só entra quando a mensagem
/// anterior não é do mesmo participante.
#[test]
fn mencao_so_quando_nao_e_continua() {
    let (front, back) = (
        agent("front", Activity::Working),
        agent("back", Activity::Working),
    );
    let t0 = 1_000.0;
    let messages = vec![
        ChatMessage::prompt(&front, "f1", "faz", at(t0)),
        ChatMessage::reply(&front, block_turn()),
        ChatMessage::prompt(&front, "f2", "continua", at(t0 + 20.0)),
        ChatMessage::prompt(&back, "b1", "e você?", at(t0 + 30.0)),
        ChatMessage::prompt(&front, "f3", "volta", at(t0 + 40.0)),
    ];
    let rows = plain(&messages);
    let mention = |id: &str| {
        rows.iter()
            .find(|b| b.id == id)
            .and_then(|b| match &b.kind {
                BlockKind::Prompt { mention, .. } => Some(*mention),
                _ => None,
            })
    };
    assert_eq!(mention("p|f1"), Some(false), "primeira mensagem");
    assert_eq!(
        mention("p|f2"),
        Some(false),
        "logo depois da resposta do front"
    );
    assert_eq!(mention("p|b1"), Some(true), "trocou de interlocutor");
    assert_eq!(
        mention("p|f3"),
        Some(true),
        "de volta ao front, depois de uma fala ao back"
    );
}

#[test]
fn atividade_nao_muda_as_linhas() {
    let a = plain(&[ChatMessage::reply(
        &agent("x", Activity::Working),
        block_turn(),
    )]);
    let b = plain(&[ChatMessage::reply(
        &agent("x", Activity::Waiting),
        block_turn(),
    )]);
    assert_eq!(a, b);
}

// ===========================================================================
// ChatBlockLayoutTests — o que a linha DIZ (altura e largura são da UI)
// ===========================================================================

#[test]
fn passo_recolhido_e_uma_linha_e_o_aberto_tem_comando_e_saida() {
    let mut step = ChatStep::new("$", "Roda");
    step.detail = Some("swift test".into());
    step.output = Some("ok\nok\nok".into());
    let closed = layout::step(&step, false);
    assert!(closed.starts_with("▸ $  Roda"), "{closed}");
    assert!(closed.ends_with("⎿ 3 linhas"), "{closed}");
    assert!(!closed.contains("swift test"));
    let open = layout::step(&step, true);
    assert!(open.starts_with("▾ $  Roda\n"), "{open}");
    assert!(open.contains("swift test") && open.contains("⎿ ok"));
    // Sem nada além do título, não há o que abrir — nem chevron.
    assert_eq!(layout::step(&ChatStep::new("→", "Lê"), false), "→  Lê");
}

/// Mensagem de agente para agente: quem mandou em cima, `@destinatário` no texto
/// — sem seta, como no WhatsApp.
#[test]
fn prompt_de_agente_menciona_sem_seta() {
    assert_eq!(
        layout::prompt("vem pronto?", "back", Some("front"), true),
        "✦ front\n@back vem pronto?"
    );
    assert_eq!(layout::prompt("oi", "back", None, true), "@back oi");
    assert_eq!(
        layout::prompt("oi", "back", None, false),
        "oi",
        "mensagem contínua não marca"
    );
}

#[test]
fn capa_status_e_hora_do_cabecalho() {
    assert_eq!(
        layout::group(3, "três", ChatGroupLevel::Summary),
        "▸ ⚙  3 passos  ·  três"
    );
    assert_eq!(
        layout::group(3, "três", ChatGroupLevel::Titles),
        "▾ ⚙  3 passos"
    );
    assert_eq!(
        layout::group(3, "três", ChatGroupLevel::Details),
        "▾ ⚙  3 passos  ·  detalhes"
    );
    assert_eq!(layout::status(&ChatLive::Thinking, '⠋'), "⠋ pensando…");
    assert_eq!(layout::status(&ChatLive::Asking, '⠋'), "● precisa de você");
    // 1_787_678_363 = 2026-08-25T17:19:23Z; em -03:00 são 14:19.
    let when = at(1_787_678_363.0);
    assert_eq!(layout::clock(when, 0), "17:19");
    assert_eq!(layout::clock(when, -3 * 3600), "14:19");
    assert_eq!(layout::header_time(None, None, 0), "agora");
    let cost = blocks::ChatCost {
        text: "US$ 0,42".into(),
        detail: String::new(),
    };
    assert_eq!(
        layout::header_time(Some(when), Some(&cost), 0),
        "US$ 0,42 · 17:19"
    );
}

// ===========================================================================
// ChatHistoryTests
// ===========================================================================

const T0: f64 = 1_787_678_363.25;

fn record(node: &str, id: &str, prompt: &str, reply: &str, reply_after: f64) -> ChatRecord {
    let mut turn = ChatTurn::new(id, prompt, at(T0), None);
    let mut send = ChatStep::new("⇄", "egeon send deck/b");
    send.send_to = Some("deck/b".into());
    turn.steps = vec![ChatStep::new("$", "ls"), send];
    turn.reply_text = reply.to_owned();
    turn.reply_at = Some(at(T0 + reply_after));
    ChatRecord {
        node: node.to_owned(),
        conversation: Some("3C0C394C".into()),
        cli: Some("Claude Code".into()),
        model: Some("claude-opus-5".into()),
        turn,
    }
}

fn simple(node: &str, id: &str) -> ChatRecord {
    record(node, id, "oi", "olá", 3.5)
}

#[test]
fn a_corrente_mora_na_raiz_da_bancada() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    assert_eq!(
        history.current("93cbec07"),
        root.path().join("93cbec07/chat.jsonl")
    );
    history.append(&simple("a", "u1"), "93cbec07");
    assert!(history.current("93cbec07").exists());
    assert!(history.archived("93cbec07").is_empty());
}

/// O que sai é o que entrou: passos, envio, datas com fração de segundo.
#[test]
fn ida_e_volta() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    let r = record("a", "u1", "revisa", "feito", 3.5);
    history.append(&r, "w");
    let back = history.load("w", None);
    assert_eq!(back, vec![r]);
    assert_eq!(back[0].turn.steps[1].send_to.as_deref(), Some("deck/b"));
    let delta = back[0]
        .turn
        .reply_at
        .expect("resposta")
        .duration_since(at(T0))
        .expect("depois");
    assert!((delta.as_secs_f64() - 3.5).abs() < 0.001);
}

/// Duas linhas gravadas por outro processo e o formato do Swift: chaves em ordem,
/// datas ISO com milissegundos, sem barra escapada.
#[test]
fn formato_da_linha_e_o_do_swift() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    history.append(&simple("a", "u1"), "w");
    let text = fs::read_to_string(history.current("w")).expect("lê");
    assert_eq!(text.matches('\n').count(), 1);
    assert!(text.starts_with(r#"{"cli":"Claude Code","conversation":"3C0C394C","model":"claude-opus-5","node":"a","turn":{"#), "{text}");
    assert!(
        text.contains(r#""promptAt":"2026-08-25T17:19:23.250Z""#),
        "{text}"
    );
    assert!(
        text.contains(r#""replyAt":"2026-08-25T17:19:26.750Z""#),
        "{text}"
    );
    assert!(text.contains(r#""sendTo":"deck/b""#));
}

/// Dois Stop do mesmo turno, ou releitura depois do arranque: uma linha só.
#[test]
fn o_mesmo_turno_nao_e_gravado_duas_vezes() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    assert!(history.append(&simple("a", "u1"), "w"));
    assert!(!history.append(&simple("a", "u1"), "w"), "igual: não grava");
    history.append(&simple("b", "u1"), "w"); // outro nó, mesmo uuid: vale
    assert_eq!(
        history
            .load("w", None)
            .iter()
            .map(|r| r.node.as_str())
            .collect::<Vec<_>>(),
        ["a", "b"]
    );
    let lines = fs::read_to_string(history.current("w")).expect("lê");
    assert_eq!(lines.lines().count(), 2);

    // Um processo novo não sabe do anterior: aprende do arquivo.
    let mut again = ChatHistory::new(root.path().to_path_buf(), utc);
    again.append(&simple("a", "u1"), "w");
    again.append(&simple("a", "u2"), "w");
    assert_eq!(
        again
            .load("w", None)
            .iter()
            .map(|r| r.turn.id.as_str())
            .collect::<Vec<_>>(),
        ["u1", "u1", "u2"]
    );
}

/// O `Stop` chega antes de a última fala estar no transcript: a releitura
/// traz o turno maior, e ele vale no lugar do primeiro, mesmo depois de reabrir.
#[test]
fn o_turno_relido_com_mais_fala_substitui_o_gravado() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    history.append(&record("a", "u1", "oi", "lendo", 3.5), "w");
    history.append(&simple("b", "u2"), "w");
    assert!(history.append(&record("a", "u1", "oi", "lendo\n\npronto", 9.0), "w"));
    let replies = |h: &ChatHistory| {
        h.load("w", None)
            .iter()
            .map(|r| (r.node.clone(), r.turn.reply_text.clone()))
            .collect::<Vec<_>>()
    };
    let want = vec![
        ("a".to_owned(), "lendo\n\npronto".to_owned()),
        ("b".to_owned(), "olá".to_owned()),
    ];
    assert_eq!(replies(&history), want);
    let mut again = ChatHistory::new(root.path().to_path_buf(), utc);
    assert!(!again.append(&record("a", "u1", "oi", "lendo\n\npronto", 9.0), "w"));
    assert_eq!(replies(&again), want);
}

fn name_matches_period(name: &str) -> bool {
    // ^chat-\d{8}-\d{6}_\d{8}-\d{6}\.jsonl$
    let Some(body) = name
        .strip_prefix("chat-")
        .and_then(|n| n.strip_suffix(".jsonl"))
    else {
        return false;
    };
    let digits = |s: &str, n: usize| s.len() == n && s.bytes().all(|b| b.is_ascii_digit());
    let Some((a, b)) = body.split_once('_') else {
        return false;
    };
    let stamp = |s: &str| {
        s.split_once('-')
            .is_some_and(|(d, t)| digits(d, 8) && digits(t, 6))
    };
    stamp(a) && stamp(b)
}

/// O nome é o período da conversa: primeiro prompt → última resposta.
#[test]
fn o_arquivo_leva_o_periodo_da_conversa() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), brt);
    let late = record("b", "u2", "oi", "olá", 3_600.0 * 5.0 + 7.0);
    history.append(&simple("a", "u1"), "w");
    history.append(&late, "w");
    let archived = history.archive("w", at(T0 + 86_400.0)).expect("arquivou");
    let (start, end) = history.period_of_file(&archived).expect("período");
    let secs = |t: SystemTime| {
        t.duration_since(UNIX_EPOCH)
            .expect("depois de 1970")
            .as_secs_f64()
    };
    assert!((secs(start) - T0).abs() < 1.0);
    assert!((secs(end) - secs(late.turn.reply_at.expect("resposta"))).abs() < 1.0);
    let name = archived
        .file_name()
        .expect("nome")
        .to_string_lossy()
        .into_owned();
    assert!(name_matches_period(&name), "{name}");
    // O relógio do nome é o do fuso dado (-03:00): 14:19:23.
    assert!(name.starts_with("chat-20260825-141923_"), "{name}");
}

#[test]
fn arquivar_move_a_corrente_e_recomeca() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    history.append(&simple("a", "u1"), "w");
    let archived = history.archive("w", at(T0)).expect("arquivou");
    assert_eq!(
        archived.parent(),
        Some(root.path().join("w/chat-archive").as_path())
    );
    assert_eq!(history.archived("w"), vec![archived.clone()]);
    assert!(history.load("w", None).is_empty());
    assert_eq!(history.load("w", Some(&archived)).len(), 1);
    assert!(!history.current("w").exists());

    // O turno já gravado na arquivada pode entrar na nova: é outra conversa.
    history.append(&simple("a", "u1"), "w");
    assert_eq!(history.load("w", None).len(), 1);
}

/// Limpar sem conversa não deixa arquivo vazio para trás.
#[test]
fn arquivar_sem_conversa_nao_faz_nada() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    assert!(history.archive("w", at(T0)).is_none());
    history.append(&simple("a", "u1"), "w");
    assert!(history.archive("w", at(T0)).is_some());
    assert!(history.archive("w", at(T0 + 60.0)).is_none());
    assert_eq!(history.archived("w").len(), 1);
}

/// Mesmo período duas vezes (os registros têm as mesmas datas): sufixo.
#[test]
fn mesmo_periodo_duas_vezes_tem_nomes_distintos() {
    let root = temp();
    let mut history = ChatHistory::new(root.path().to_path_buf(), utc);
    history.append(&simple("a", "u1"), "w");
    let first = history.archive("w", at(T0)).expect("primeiro");
    history.append(&simple("a", "u2"), "w");
    let second = history.archive("w", at(T0)).expect("segundo");
    assert_ne!(first, second);
    // A mais recente é a última da lista — o sufixo tem que ordenar depois.
    assert_eq!(history.archived("w"), vec![first.clone(), second.clone()]);
    assert_eq!(
        history.period_of_file(&second).map(|p| p.0),
        history.period_of_file(&first).map(|p| p.0)
    );
}

#[test]
fn linha_ruim_e_pulada_e_arquivo_invalido_e_vazio() {
    let root = temp();
    let history = ChatHistory::new(root.path().to_path_buf(), utc);
    let file = history.current("w");
    let good = serde_json::to_string(&simple("a", "u1")).expect("grava");
    let other = serde_json::to_string(&simple("a", "u2")).expect("grava");
    write(
        &file,
        &format!("{good}\nisto não é json\n{{\"node\":\"x\"}}\n{other}\n"),
    );
    assert_eq!(read_history(&file).len(), 2, "só as linhas que decodificam");
    fs::write(&file, [0xff, 0xfe, b'\n']).expect("grava");
    assert!(
        read_history(&file).is_empty(),
        "UTF-8 inválido derruba o arquivo, como no Swift"
    );
}

#[test]
fn datas_iso_e_relogio_do_nome() {
    assert_eq!(format_iso(at(1_787_678_363.25)), "2026-08-25T17:19:23.250Z");
    assert_eq!(format_iso(UNIX_EPOCH), "1970-01-01T00:00:00.000Z");
    let round = parse_iso("2026-08-25T17:19:23.250Z").expect("lê");
    assert_eq!(format_iso(round), "2026-08-25T17:19:23.250Z");
    assert_eq!(format_clock(at(T0), 0), "20260825-171923");
    assert_eq!(
        parse_clock("20260825-141923", brt),
        parse_iso("2026-08-25T17:19:23Z")
    );
    assert_eq!(parse_clock("lixo", utc), None);
}

// ===========================================================================
// ChatClearTests, ChatThreadReuseTests, ChatLazyLoadTests, ChatStepToggleTests
// ===========================================================================

fn view_input<'a>(
    participants: &'a [ChatParticipant],
    records: &'a [ChatRecord],
    live: &'a BTreeMap<String, LiveTurn>,
) -> ThreadInput<'a> {
    ThreadInput {
        participants,
        records,
        live,
        prices: &PRICES,
        notes: &[],
        roots: &[],
    }
}

fn rebuild(
    view: &mut ChatView,
    participants: &[ChatParticipant],
    records: &[ChatRecord],
) -> Option<super::view::ChatUpdate> {
    let live = BTreeMap::new();
    view.rebuild(&view_input(participants, records, &live))
}

/// O canal do turno: o que veio de outro agente é da Geral; o que bate com um
/// envio seu pelo chat segue o canal dele; o digitado no terminal é da Geral
/// (decisão 68).
#[test]
fn o_canal_do_turno_sai_de_quem_mandou() {
    let mark = |text: &str, private: bool| ChatSendMark {
        quoted: None,
        text: text.into(),
        private,
    };
    let sends = [mark("oi", false), mark("só nós", true), mark("oi", true)];
    let turn = |prompt: &str, from: Option<&str>| {
        ChatTurn::new("t", prompt, at(0.0), from.map(str::to_owned))
    };
    assert!(turn("só nós", None).private_by(&sends));
    assert!(
        turn(" oi ", None).private_by(&sends),
        "o envio mais recente vence"
    );
    assert!(!turn("oi", None).private_by(&sends[..1]));
    assert!(
        !turn("digitei no terminal", None).private_by(&sends),
        "do terminal: Geral"
    );
    assert!(
        !turn("só nós", Some("deck/back")).private_by(&sends),
        "de agente: Geral"
    );
}

/// A conversa privada leva a marca em toda linha: o eco do envio, o prompt e a
/// resposta. O histórico antigo, sem a marca, fica na Geral; e o canal vai e
/// volta pelo `chat.jsonl`.
#[test]
fn a_conversa_privada_marca_as_linhas_e_vai_ao_disco() {
    let participants = vec![ready("front")];
    let mut view = ChatView::new("w");
    view.sent(
        "só nós",
        "front",
        at(1_787_679_000.0),
        BTreeSet::new(),
        true,
    );
    let mut old = turn_record("front", 0);
    old.turn.private = false;
    rebuild(&mut view, &participants, &[old.clone()]);
    let echo = view
        .blocks()
        .iter()
        .find(|b| b.message_key.starts_with("e|"))
        .expect("eco");
    assert!(echo.private, "o eco do envio privado já nasce privado");
    assert!(
        view.blocks()
            .iter()
            .filter(|b| b.message_key.ends_with("|u0"))
            .all(|b| !b.private)
    );

    let mut private = turn_record("front", 1);
    private.turn.private = true;
    rebuild(&mut view, &participants, &[old, private.clone()]);
    let marked: Vec<&str> = view
        .blocks()
        .iter()
        .filter(|b| b.private)
        .map(|b| b.id.as_str())
        .collect();
    assert!(marked.contains(&"p|u1") && marked.contains(&"h|u1"));
    let json = serde_json::to_value(
        view.blocks()
            .iter()
            .find(|b| b.id == "p|u1")
            .expect("prompt"),
    )
    .expect("json");
    assert_eq!(json["private"], true);

    let line = serde_json::to_string(&private).expect("grava");
    assert!(line.contains("\"private\":true"));
    let back: ChatRecord = serde_json::from_str(&line).expect("lê");
    assert!(back.turn.private);
    let legacy: ChatRecord =
        serde_json::from_str(&serde_json::to_string(&turn_record("front", 2)).expect("grava"))
            .expect("lê");
    assert!(!legacy.turn.private, "sem a marca: Geral");
}

fn turn_record(node: &str, i: usize) -> ChatRecord {
    let mut turn = ChatTurn::new(
        &format!("u{i}"),
        &format!("pergunta {i}"),
        at(1_787_678_000.0 + i as f64 * 60.0),
        None,
    );
    turn.reply_text = format!("resposta {i}");
    turn.reply_at = Some(at(1_787_678_005.0 + i as f64 * 60.0));
    ChatRecord::new(node, turn)
}

/// A thread não renasce à toa: um refresh sem mudança (o tique de 1 s, o vigia do
/// transcript) não monta nem manda nada.
#[test]
fn refresh_sem_mudanca_nao_renasce() {
    let mut turn = ChatTurn::new("u1", "oi", at(1_787_678_363.0), None);
    turn.reply_text = "olá".into();
    turn.reply_at = Some(at(1_787_678_365.0));
    let records = vec![ChatRecord::new("a", turn)];
    let mut view = ChatView::new("w");

    let participants = vec![agent("a", Activity::Waiting)];
    let first =
        rebuild(&mut view, &participants, &records).expect("prompt + resposta entram uma vez");
    assert_eq!(first.rev, 1);
    assert!(matches!(first.ops.as_slice(), [BlockOp::Reset { blocks }] if !blocks.is_empty()));

    assert!(
        rebuild(&mut view, &participants, &records).is_none(),
        "nada mudou, nada renasce"
    );
    assert!(rebuild(&mut view, &participants, &records).is_none());
    assert_eq!(view.rev(), 1);

    // Agente passou a trabalhar: só a bolha de "trabalhando…" entra.
    let working = vec![agent("a", Activity::Working)];
    let update = rebuild(&mut view, &working, &records).expect("digitando");
    assert_eq!(update.rev, 2);
    assert!(matches!(update.ops.as_slice(), [BlockOp::Insert { block, .. }] if block.id == "t|a"));
    assert!(rebuild(&mut view, &working, &records).is_none());
}

/// Arquivar move um arquivo — e o chat guarda coisa que não está nele: o eco local
/// de um envio que o transcript ainda não confirmou. Sem avisar a thread, esse eco
/// voltava a desenhar sozinho numa conversa vazia (ADR-059).
#[test]
fn limpar_o_historico_leva_o_eco_junto() {
    let participants = vec![agent("front", Activity::Waiting)];
    let mut view = ChatView::new("w");
    view.sent(
        "olha essa melhoria aqui",
        "front",
        at(1_787_678_000.0),
        BTreeSet::new(),
        false,
    );
    assert!(rebuild(&mut view, &participants, &[]).is_some());
    assert_eq!(view.pending_count(), 1, "o envio precisa aparecer na hora");
    assert!(!view.blocks().is_empty());

    let update = view.cleared_history().expect("a thread esvazia");
    assert_eq!(update.ops, vec![BlockOp::Reset { blocks: vec![] }]);
    assert_eq!(view.pending_count(), 0, "o eco sobreviveu à limpeza");
    assert!(
        view.blocks().is_empty(),
        "sobrou bolha órfã na thread limpa"
    );
    assert!(view.messages().is_empty());
    assert!(
        rebuild(&mut view, &participants, &[]).is_none(),
        "e não volta sozinho"
    );
    assert!(
        view.cleared_history().is_none(),
        "limpar o vazio não manda nada"
    );
}

/// O que estava aberto era daquela conversa: a nova nasce fechada, e a janela de
/// rolagem volta ao começo.
#[test]
fn limpar_zera_o_estado_da_thread() {
    let mut view = ChatView::new("w");
    let participants = vec![agent("a", Activity::Waiting)];
    let step = vec![step_record()];
    rebuild(&mut view, &participants, &step);
    view.toggle_step("g|u1|0");
    rebuild(&mut view, &participants, &step);
    view.toggle_step("b|u1|0");
    assert!(!view.expanded_steps().is_empty());
    let records: Vec<ChatRecord> = (100..200).map(|i| turn_record("a", i)).collect();
    rebuild(&mut view, &participants, &records);
    assert!(view.load_more(true, false));
    assert_eq!(view.loaded_messages(), 2 * WINDOW_STEP);
    view.cleared_history();
    assert!(view.expanded_steps().is_empty());
    assert!(view.group_levels().is_empty());
    assert_eq!(view.loaded_messages(), WINDOW_STEP);
}

/// Mensagem que chega não empurra a janela: a primeira carregada continua lá.
#[test]
fn mensagem_nova_alarga_a_janela_em_vez_de_empurrar() {
    let participants = vec![ready("front")];
    let mut records: Vec<ChatRecord> = (0..100).map(|i| turn_record("front", i)).collect();
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records);
    let top = view.blocks()[0].id.clone();
    records.push(turn_record("front", 100));
    rebuild(&mut view, &participants, &records);
    assert_eq!(
        view.blocks()[0].id,
        top,
        "o topo do que está carregado fica"
    );
    assert!(view.blocks().iter().any(|b| b.id == "p|u100"));
}

/// A janela que as mensagens novas alargam tem teto: um passo além do que o
/// usuário pediu. Sem ele, um chat aberto o dia inteiro carregava a conversa
/// toda a cada remontagem.
#[test]
fn mensagens_novas_alargam_a_janela_ate_um_passo_alem_do_pedido() {
    let participants = vec![ready("front")];
    let mut records: Vec<ChatRecord> = (0..100).map(|i| turn_record("front", i)).collect();
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records);
    for i in 100..400 {
        records.push(turn_record("front", i));
        rebuild(&mut view, &participants, &records);
    }
    assert_eq!(view.loaded_messages(), 2 * WINDOW_STEP);
}

/// A thread é preguiçosa: o histórico entra em janelas — o fim primeiro, o resto
/// quando o usuário rola até o começo do que há.
#[test]
fn historico_carrega_em_janelas_ao_rolar_ate_o_topo() {
    let participants = vec![ready("front")];
    let records: Vec<ChatRecord> = (0..100).map(|i| turn_record("front", i)).collect();
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records).expect("monta");
    assert_eq!(view.loaded_messages(), WINDOW_STEP);
    let initial = view.blocks().len();
    assert!(initial <= WINDOW_STEP * 3, "60 mensagens do fim, não 200");
    // O fim primeiro: a última pergunta está na janela, a primeira não.
    assert!(view.blocks().iter().any(|b| b.id == "p|u99"));
    assert!(!view.blocks().iter().any(|b| b.id == "p|u0"));

    assert!(view.load_more(true, false));
    assert_eq!(view.loaded_messages(), 2 * WINDOW_STEP);
    let update = rebuild(&mut view, &participants, &records).expect("o topo trouxe mais histórico");
    assert!(view.blocks().len() > initial);
    // Entrou coisa em cima: as linhas de antes continuam, só chegam inserts.
    assert!(
        update
            .ops
            .iter()
            .all(|op| matches!(op, BlockOp::Insert { .. } | BlockOp::Update { .. })),
        "{:?}",
        update.ops
    );
}

/// Abrir uma conversa de 300 turnos não pode trazer mais de uma janela: a descida
/// animada passando pelo topo não conta como "o usuário rolou até o começo".
#[test]
fn a_descida_animada_nao_carrega_mais() {
    let load = |near_top, descending, loading, total, loaded, has_rows| {
        ChatView::should_load_more(near_top, descending, loading, total, loaded, has_rows)
    };
    assert!(
        load(true, false, false, 100, 60, true),
        "no topo, com mais histórico: carrega"
    );
    assert!(
        !load(true, true, false, 100, 60, true),
        "a descida animada passando pelo topo não conta"
    );
    assert!(!load(false, false, false, 100, 60, true));
    assert!(!load(true, false, true, 100, 60, true));
    assert!(
        !load(true, false, false, 60, 60, true),
        "não há mais o que trazer"
    );
    assert!(!load(true, false, false, 100, 60, false));

    let participants = vec![ready("front")];
    let records: Vec<ChatRecord> = (0..300).map(|i| turn_record("front", i)).collect();
    let mut view = ChatView::new("w");
    assert!(
        !view.load_more(true, false),
        "sem linhas ainda: nada a carregar"
    );
    rebuild(&mut view, &participants, &records);
    assert!(!view.load_more(true, true), "descendo");
    assert_eq!(view.loaded_messages(), WINDOW_STEP);
    assert!(view.load_more(true, false));
    assert!(
        !view.load_more(true, false),
        "carregando: só uma janela por vez"
    );
    rebuild(&mut view, &participants, &records);
    assert!(
        view.load_more(true, false),
        "depois que a montagem chega, outra janela"
    );
}

fn step_record() -> ChatRecord {
    let mut turn = ChatTurn::new("u1", "faz", at(1_787_678_363.0), None);
    let mut run = ChatStep::new("$", "Roda");
    run.detail = Some("swift test".into());
    run.output = Some("ok".into());
    let mut edit = ChatStep::new("±", "a.swift");
    edit.diff = Some(vec!["@@ -1 +1 @@".into(), "-a".into(), "+b".into()]);
    turn.steps = vec![run.clone(), edit.clone()];
    turn.reply_text = "Pronto.".into();
    turn.parts = vec![
        ChatPart::Step(run),
        ChatPart::Step(edit),
        ChatPart::Text("Pronto.".into()),
    ];
    turn.reply_at = Some(at(1_787_678_365.0));
    ChatRecord::new("a", turn)
}

fn is_step(block: &ChatBlock, expanded: bool) -> bool {
    matches!(&block.kind, BlockKind::Step { expanded: e, .. } if *e == expanded)
}

#[test]
fn a_capa_abre_e_cada_passo_abre_o_seu_detalhe() {
    let participants = vec![agent("a", Activity::Waiting)];
    let records = vec![step_record()];
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records);
    let find = |view: &ChatView, id: &str| view.blocks().iter().find(|b| b.id == id).cloned();
    assert!(
        find(&view, "b|u1|0").is_none(),
        "o passo nasce dentro da capa"
    );
    assert!(find(&view, "b|u1|1").is_none(), "o diff também");

    view.toggle_step("g|u1|0");
    rebuild(&mut view, &participants, &records).expect("a capa abriu");
    assert!(is_step(&find(&view, "b|u1|0").expect("passo"), false));
    assert!(is_step(&find(&view, "b|u1|1").expect("edição"), false));

    view.toggle_step("b|u1|1");
    let update = rebuild(&mut view, &participants, &records).expect("a edição abriu");
    assert!(matches!(update.ops.as_slice(), [BlockOp::Update { block }] if block.id == "b|u1|1"));
    assert!(matches!(
        &find(&view, "b|u1|1").expect("diff").kind,
        BlockKind::Diff { file, .. } if file == "a.swift"
    ));
    view.toggle_step("b|u1|0");
    rebuild(&mut view, &participants, &records);
    assert!(is_step(&find(&view, "b|u1|0").expect("passo"), true));
    assert_eq!(
        view.expanded_steps(),
        &BTreeSet::from(["b|u1|0".to_owned(), "b|u1|1".to_owned()])
    );

    view.toggle_step("b|u1|1");
    rebuild(&mut view, &participants, &records);
    assert!(
        is_step(&find(&view, "b|u1|1").expect("edição"), false),
        "fecha de novo"
    );
    view.toggle_step("não existe");
    assert_eq!(
        view.expanded_steps(),
        &BTreeSet::from(["b|u1|0".to_owned()]),
        "id desconhecido não abre nada"
    );
}

fn group_record() -> ChatRecord {
    let mut turn = ChatTurn::new("u1", "faz", at(1_787_678_363.0), None);
    let steps: Vec<ChatStep> = [("um", "a", "1"), ("dois", "b", "2")]
        .iter()
        .map(|(text, detail, output)| {
            let mut s = ChatStep::new("$", text);
            s.detail = Some((*detail).into());
            s.output = Some((*output).into());
            s
        })
        .collect();
    turn.steps = steps.clone();
    turn.parts = steps
        .into_iter()
        .map(ChatPart::Step)
        .chain([ChatPart::Text("ok".into())])
        .collect();
    turn.reply_text = "ok".into();
    turn.reply_at = Some(at(1_787_678_365.0));
    ChatRecord::new("a", turn)
}

fn open_steps(view: &ChatView) -> Vec<String> {
    view.blocks()
        .iter()
        .filter(|b| is_step(b, true))
        .map(|b| b.id.clone())
        .collect()
}

/// O clique na capa abre ou fecha, e fechar esquece o que estava aberto lá
/// dentro.
#[test]
fn clicar_na_capa_abre_e_fecha() {
    let participants = vec![agent("a", Activity::Waiting)];
    let records = vec![group_record()];
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records);
    assert!(view.blocks().iter().any(|b| b.id == "g|u1|0"));
    assert_eq!(
        view.blocks()
            .iter()
            .filter(|b| b.id.starts_with("b|"))
            .count(),
        1,
        "no resumo só a prosa acompanha a capa"
    );
    let level = |view: &ChatView| view.group_levels().get("g|u1|0").copied();

    view.toggle_step("g|u1|0");
    rebuild(&mut view, &participants, &records);
    assert_eq!(level(&view), Some(ChatGroupLevel::Titles));
    assert!(view.blocks().iter().any(|b| b.id == "b|u1|0"));

    // Sem nada aberto à mão, o clique aprofunda — e detalhar é abrir os passos de
    // verdade, não sobrescrevê-los.
    // Um passo aberto à mão, e o segundo clique na capa fecha tudo: não há
    // nível do meio para atravessar (decisão 71).
    view.toggle_step("b|u1|0");
    rebuild(&mut view, &participants, &records);
    assert_eq!(open_steps(&view), ["b|u1|0"]);

    view.toggle_step("g|u1|0");
    rebuild(&mut view, &participants, &records);
    assert_eq!(level(&view), Some(ChatGroupLevel::Summary));
    assert!(
        view.expanded_steps().is_empty(),
        "fechar a capa limpa o que estava aberto dentro"
    );
    assert!(!view.blocks().iter().any(|b| b.id == "b|u1|0"));
}

/// Abrir a capa, abrir um passo dentro dela e clicar na capa de novo: ela FECHA.
/// Aprofundar ali desfazia o que o usuário tinha acabado de abrir (ADR-053).
#[test]
fn a_capa_fecha_quando_um_passo_foi_aberto_a_mao() {
    let participants = vec![agent("a", Activity::Waiting)];
    let records = vec![group_record()];
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records);

    view.toggle_step("g|u1|0");
    rebuild(&mut view, &participants, &records);
    view.toggle_step("b|u1|0");
    rebuild(&mut view, &participants, &records);
    assert!(view.expanded_steps().contains("b|u1|0"));

    view.toggle_step("g|u1|0");
    rebuild(&mut view, &participants, &records);
    assert_eq!(
        view.group_levels().get("g|u1|0"),
        Some(&ChatGroupLevel::Summary)
    );
    assert!(view.expanded_steps().is_empty());
}

/// Turno ao vivo: a bolha ganha a linha de status enquanto o agente trabalha, e
/// some quando o histórico traz o turno gravado.
#[test]
fn bolha_ao_vivo_ate_o_historico_gravar() {
    let participants = vec![agent("a", Activity::Working)];
    let mut live_turn = ChatTurn::new("u1", "faz", at(1_787_678_363.0), None);
    let mut step = ChatStep::new("$", "Roda");
    step.tool_id = Some("t1".into());
    live_turn.parts = vec![
        ChatPart::Text("Vou olhar.".into()),
        ChatPart::Step(step.clone()),
    ];
    live_turn.steps = vec![step];
    live_turn.reply_text = "Vou olhar.".into();
    live_turn.reply_at = Some(at(1_787_678_364.0));
    let live = BTreeMap::from([(
        "a".to_owned(),
        LiveTurn {
            turn: live_turn.clone(),
            last: Some(LastBlock::Tool),
            prompt_offset: 0,
        },
    )]);
    let mut view = ChatView::new("w");
    view.rebuild(&view_input(&participants, &[], &live))
        .expect("monta ao vivo");
    // Ao vivo, o comando em curso não entra no balão nem ganha linha de status:
    // ele é o "digitando" da UI; o balão tem só o que já foi dito (decisão 70).
    let ids: Vec<&str> = view.blocks().iter().map(|b| b.id.as_str()).collect();
    assert_eq!(ids, ["p|u1", "h|u1", "b|u1|0"]);
    assert!(
        !view.blocks().iter().any(|b| b.id.starts_with("t|")),
        "com turno ao vivo não há 'digitando'"
    );

    // Gravado: o histórico traz o mesmo turno, e a linha de status sai.
    let records = vec![ChatRecord::new("a", live_turn)];
    view.rebuild(&view_input(&participants, &records, &live))
        .expect("troca");
    assert!(!view.blocks().iter().any(|b| b.id == "s|u1"));

    // Pedido de permissão: também sem linha de status no balão.
    let asking = vec![agent("a", Activity::Asking)];
    let mut again = ChatView::new("w");
    again.rebuild(&view_input(&asking, &[], &live));
    assert!(!again.blocks().iter().any(|b| b.id == "s|u1"));

    // Trabalhando e ainda sem nada gravado: bolha só de status.
    let mut quiet = ChatView::new("w");
    quiet.rebuild(&view_input(&participants, &[], &BTreeMap::new()));
    assert_eq!(
        quiet
            .blocks()
            .iter()
            .map(|b| b.id.as_str())
            .collect::<Vec<_>>(),
        ["t|a"]
    );
}

#[test]
fn estado_da_rota_de_conferencia() {
    let participants = vec![agent("a", Activity::Waiting)];
    let mut view = ChatView::new("w");
    view.sent("pendente", "a", at(1_787_678_999.0), BTreeSet::new(), false);
    rebuild(&mut view, &participants, &[step_record()]);
    let (pending, blocks, messages) = view.route_rows();
    let state = json!({"blocks": blocks, "messages": messages});
    assert_eq!(pending, 1);
    let blocks = state["blocks"].as_array().expect("blocos");
    assert!(
        blocks
            .iter()
            .any(|b| b["id"] == "g|u1|0" && b["kind"] == "group:0" && b["expanded"] == false)
    );
    let messages = state["messages"].as_array().expect("mensagens");
    let reply = messages
        .iter()
        .find(|m| m["kind"] == "reply")
        .expect("resposta");
    assert_eq!(reply["steps"], json!(["$ Roda", "± a.swift"]));
    assert_eq!(reply["chain"][0], "$ Roda ⎿ 1 linha");
    assert_eq!(reply["chain"][1], "± a.swift (+1 −1)");
    assert_eq!(reply["chain"][2], "¶ Pronto.");
    assert!(
        messages
            .iter()
            .any(|m| m["kind"] == "pending" && m["to"] == "a")
    );
}

// ===========================================================================
// O contrato do diff de blocos (canal /ui)
// ===========================================================================

fn sample_blocks() -> Vec<ChatBlock> {
    let front = agent("front", Activity::Working);
    let mut turn = block_turn();
    turn.usage = {
        let mut usage = crate::features::usage::UsageByPrice::new();
        crate::features::usage::add_entry(
            &mut usage,
            &crate::features::usage::prices::entry(
                "m1",
                "claude-opus-5-5",
                TokenUsage {
                    output: 1_000_000,
                    ..TokenUsage::default()
                },
            ),
            &PRICES,
        );
        usage
    };
    let mut messages = vec![
        ChatMessage::prompt(&front, "u1", "faz", at(1_000.0)),
        ChatMessage::reply(&front, turn),
        // Com a captura colada: na fixture da UI, o prompt com `images`.
        ChatMessage::Pending {
            to: front.clone(),
            text: "eco\n\n'/tmp/Captura de Tela às 15.04.53.png'".into(),
            at: at(1_030.0),
            quote: None,
            quoted: None,
        },
    ];
    messages = ChatMessage::quoting(&messages);
    let live = BTreeMap::from([(
        "front".to_owned(),
        LiveStatus {
            turn_id: "u1".into(),
            status: ChatLive::Thinking,
        },
    )]);
    let mut rows = build_blocks(
        &messages,
        &live,
        &[ready("back")],
        &BTreeSet::from(["b|u1|3".to_owned(), "b|u1|4".to_owned()]),
        // A capa aberta: o passo e o diff entram, um tab para dentro.
        &BTreeMap::from([("g|u1|3".to_owned(), ChatGroupLevel::Titles)]),
    );
    let group = group_turn();
    rows.extend(build_blocks(
        &[ChatMessage::reply(&front, group)],
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    ));
    // Uma mensagem sua pelo chat privado do front: a linha leva a marca.
    let quiet = ChatMessage::prompt(&front, "s1", "só nós", at(1_050.0));
    rows.extend(blocks::build(&BuildInput {
        messages: &[quiet],
        live: &BTreeMap::new(),
        typing: &[],
        expanded: &BTreeSet::new(),
        groups: &BTreeMap::new(),
        prices: &PRICES,
        private: &BTreeSet::from(["p|s1".to_owned()]),
        held: &NO_HOLD,
        talks: true,
        roots: REPO.as_slice(),
    }));
    // O front pediu ao back: a troca recolhida na bolha do front, aberta, com
    // o "ver mais" de uma mensagem; a entrega do back é bolha, com o `to`.
    let talk = talk_thread(vec![
        (
            "front",
            talk_turn(
                "f9",
                None,
                1_060.0,
                &["back"],
                "Pedi ao back.",
                Some(Marker::Wait),
            ),
        ),
        ("back", {
            let mut b8 = talk_turn(
                "b8",
                Some("front"),
                1_062.0,
                &["front"],
                "Lendo o diff.\nVolto já.",
                Some(Marker::Wait),
            );
            let run = ChatStep::new("$", "cargo test");
            b8.steps.insert(0, run.clone());
            b8.parts.insert(0, ChatPart::Step(run));
            b8
        }),
        (
            "back",
            talk_turn(
                "b9",
                Some("front"),
                1_064.0,
                &[],
                "Revisado.",
                Some(Marker::Ok),
            ),
        ),
    ]);
    rows.extend(build_blocks(
        &talk,
        &BTreeMap::new(),
        &[],
        &BTreeSet::from([
            "c|r|f9".to_owned(),
            "cm|r|b8".to_owned(),
            "ct|r|b8".to_owned(),
        ]),
        &BTreeMap::new(),
    ));
    // Entrega de quem trabalhou para um agente fora da janela: sem bolha que
    // acolha a troca, ela é bolha, com o `to`.
    let loose = talk_thread(vec![(
        "qa",
        talk_turn("q1", Some("ops"), 1_070.0, &[], "Feito.", Some(Marker::Ok)),
    )]);
    rows.extend(build_blocks(
        &loose,
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    ));
    rows
}

/// Um turno de troca: do usuário (`from` vazio) ou de outro agente, com os
/// `egeon send`, a fala e o marcador com que fechou.
fn talk_turn(
    id: &str,
    from: Option<&str>,
    at_secs: f64,
    sends: &[&str],
    text: &str,
    end: Option<Marker>,
) -> ChatTurn {
    let mut turn = ChatTurn::new(
        id,
        &format!("pedido {id}"),
        at(at_secs),
        from.map(|f| format!("deck/{f}")),
    );
    for to in sends {
        let mut send = ChatStep::new("⇄", &format!("egeon send deck/{to}"));
        send.send_to = Some(format!("deck/{to}"));
        turn.steps.push(send.clone());
        turn.parts.push(ChatPart::Step(send));
    }
    if !text.is_empty() {
        turn.reply_text = text.into();
        turn.parts.push(ChatPart::Text(text.into()));
    }
    turn.reply_at = Some(at(at_secs + 1.0));
    turn.end = end;
    turn
}

/// A thread de verdade (ordem do relógio, remetente resolvido) com os turnos.
fn talk_thread(turns: Vec<(&str, ChatTurn)>) -> Vec<ChatMessage> {
    let mut names: Vec<&str> = Vec::new();
    for (name, _) in &turns {
        if !names.contains(name) {
            names.push(name);
        }
    }
    let participants: Vec<ChatParticipant> = names.iter().map(|n| ready(n)).collect();
    build(&participants, |p| {
        turns
            .iter()
            .filter(|(name, _)| *name == p.id)
            .map(|(_, t)| t.clone())
            .collect()
    })
}

fn conversation(
    rows: &[ChatBlock],
    id: &str,
) -> (Vec<String>, bool, Vec<super::talk::TalkMessage>) {
    let row = rows
        .iter()
        .find(|b| b.id == id)
        .unwrap_or_else(|| panic!("sem a conversa {id}: {:?}", ids(rows)));
    match &row.kind {
        BlockKind::Conversation {
            keys,
            ongoing,
            messages,
            count,
            ..
        } => {
            assert_eq!(*count, keys.len());
            (keys.clone(), *ongoing, messages.clone())
        }
        other => panic!("{id} não é conversa: {other:?}"),
    }
}

/// Cada mensagem da thread aparece uma vez só: como linha (prompt, ou o
/// cabeçalho da resposta) ou dentro de uma conversa.
fn assert_each_once(rows: &[ChatBlock], messages: &[ChatMessage]) {
    let hidden = super::talk::talks(messages, &BTreeMap::new()).hidden;
    for (index, message) in messages.iter().enumerate() {
        let key = message.key();
        let as_row = rows
            .iter()
            .filter(|b| match (&b.kind, message) {
                (BlockKind::Prompt { .. }, _) => b.id == key,
                (BlockKind::Header { .. }, ChatMessage::Reply { turn, .. }) => {
                    b.id == format!("h|{}", turn.id)
                }
                _ => false,
            })
            .count();
        let inside = rows
            .iter()
            .filter(
                |b| matches!(&b.kind, BlockKind::Conversation { keys, .. } if keys.contains(&key)),
            )
            .count();
        assert_eq!(
            as_row + inside,
            usize::from(!hidden.contains(&index)),
            "{key}: {as_row} linha(s), {inside} conversa(s)"
        );
    }
}

/// O front pede ao back; o back manda um recibo, o front responde, o back
/// entrega. Na linha do tempo fica só o que o front diz a você — o pedido e o
/// fim —; a troca, entrega do back inclusive, vira um bloco recolhido na bolha
/// do front, na ordem, e a volta do front que só mandou a rodada seguinte sai
/// (decisão 83).
#[test]
fn entrega_fica_visivel_e_a_troca_recolhe() {
    let messages = talk_thread(vec![
        (
            "front",
            talk_turn(
                "f1",
                None,
                1_000.0,
                &["back"],
                "Pedi ao back.",
                Some(Marker::Wait),
            ),
        ),
        (
            "back",
            talk_turn(
                "b1",
                Some("front"),
                1_002.0,
                &["front"],
                "Recebi, rodando.",
                Some(Marker::Wait),
            ),
        ),
        (
            "front",
            talk_turn(
                "f2",
                Some("back"),
                1_004.0,
                &["back"],
                "Ok, aguardo.",
                Some(Marker::Wait),
            ),
        ),
        (
            "back",
            talk_turn(
                "b2",
                Some("front"),
                1_006.0,
                &["front"],
                "Dois problemas em blocks.rs.",
                Some(Marker::Ok),
            ),
        ),
        (
            "front",
            talk_turn(
                "f3",
                Some("back"),
                1_008.0,
                &[],
                "Corrigi os dois.",
                Some(Marker::Ok),
            ),
        ),
    ]);
    let rows = plain(&messages);
    assert_each_once(&rows, &messages);

    let (keys, ongoing, listed) = conversation(&rows, "c|r|f1");
    assert_eq!(
        keys,
        ["p|b1", "r|b1", "p|f2", "p|b2", "r|b2", "p|f3"],
        "todas, na ordem da thread"
    );
    assert!(!ongoing, "o back entregou");
    assert!(listed.is_empty(), "fechada, sem as mensagens");
    let block = rows.iter().find(|b| b.id == "c|r|f1").expect("bloco");
    assert_eq!((block.message_key.as_str(), block.depth), ("r|f1", 1));
    assert!(
        matches!(&block.kind, BlockKind::Conversation { summary, peers, .. }
            if summary == "conversa com back · 6 mensagens" && peers == &["back"])
    );
    let bubble: Vec<&str> = rows
        .iter()
        .filter(|b| b.message_key == "r|f1")
        .map(|b| b.id.as_str())
        .collect();
    assert_eq!(bubble.first(), Some(&"h|f1"));
    assert_eq!(
        bubble.last(),
        Some(&"c|r|f1"),
        "a troca fecha a bolha de quem acionou"
    );

    for gone in ["h|b1", "h|b2", "h|f2"] {
        assert!(
            !rows.iter().any(|b| b.id == gone),
            "{gone}: entre agentes, fora da linha do tempo"
        );
    }
    let tops: Vec<&str> = rows
        .iter()
        .filter(|b| matches!(b.kind, BlockKind::Header { .. }))
        .map(|b| b.id.as_str())
        .collect();
    assert_eq!(tops, ["h|f1", "h|f3"], "a linha do tempo na ordem");
}

/// Aberta, a conversa lista todas as mensagens, de quem para quem, com o texto
/// inteiro; o "ver mais" de cada uma é do core.
#[test]
fn conversa_aberta_lista_tudo_e_o_ver_mais_e_por_mensagem() {
    let messages = talk_thread(vec![
        (
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
        ),
        (
            "back",
            talk_turn(
                "b1",
                Some("front"),
                1_002.0,
                &["front"],
                "Linha um.\nLinha dois.\nLinha três.",
                Some(Marker::Wait),
            ),
        ),
        (
            "back",
            talk_turn(
                "b2",
                Some("front"),
                1_004.0,
                &[],
                "Pronto.",
                Some(Marker::Ok),
            ),
        ),
    ]);
    let rows = build_blocks(
        &messages,
        &BTreeMap::new(),
        &[],
        &BTreeSet::from(["c|r|f1".to_owned(), "cm|r|b1".to_owned()]),
        &BTreeMap::new(),
    );
    let (_, _, listed) = conversation(&rows, "c|r|f1");
    let seen: Vec<(&str, &str, &str, bool)> = listed
        .iter()
        .map(|m| (m.key.as_str(), m.from.as_str(), m.to.as_str(), m.full))
        .collect();
    assert_eq!(
        seen,
        [
            ("p|b1", "front", "back", false),
            ("r|b1", "back", "front", true),
            ("p|b2", "front", "back", false),
            ("r|b2", "back", "front", false),
        ]
    );
    assert_eq!(
        listed[1].text, "Linha um.\nLinha dois.\nLinha três.",
        "o texto inteiro"
    );
    assert_eq!(listed[1].id, "cm|r|b1");
    assert_eq!(listed[0].images, 0);

    // A mensagem só de imagem: o texto vazio e a contagem, para não sair muda.
    let mut pictured = talk_turn("b1", Some("front"), 1_002.0, &[], "Vi.", Some(Marker::Wait));
    pictured.prompt = "[Image #1]".into();
    let messages = talk_thread(vec![
        (
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
        ),
        ("back", pictured),
    ]);
    let rows = build_blocks(
        &messages,
        &BTreeMap::new(),
        &[],
        &BTreeSet::from(["c|r|f1".to_owned()]),
        &BTreeMap::new(),
    );
    let (_, _, listed) = conversation(&rows, "c|r|f1");
    assert_eq!((listed[0].text.as_str(), listed[0].images), ("", 1));
    let wire = serde_json::to_value(&listed[1]).expect("json");
    assert!(wire.get("images").is_none(), "sem imagem, sem a chave");
    assert_each_once(&rows, &messages);
}

/// Sem entrega ainda: o turno de quem trabalha fica no bloco, e o bloco diz que
/// está em andamento — com o que ele faz agora, ao vivo; parado num
/// `[[ED:wait]]`, sem o ao vivo.
#[test]
fn troca_sem_entrega_fica_em_andamento() {
    let messages = talk_thread(vec![
        (
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
        ),
        (
            "back",
            talk_turn("b1", Some("front"), 1_002.0, &[], "Lendo o diff.", None),
        ),
    ]);
    let live = BTreeMap::from([(
        "back".to_owned(),
        LiveStatus {
            turn_id: "b1".into(),
            status: ChatLive::Thinking,
        },
    )]);
    let rows = build_blocks(&messages, &live, &[], &BTreeSet::new(), &BTreeMap::new());
    let (keys, ongoing, _) = conversation(&rows, "c|r|f1");
    assert_eq!(keys, ["p|b1", "r|b1"]);
    assert!(ongoing);
    assert!(rows.iter().any(|b| matches!(
        &b.kind,
        BlockKind::Conversation { live: Some(ChatLive::Thinking), live_by: Some(by), .. } if by == "back"
    )));
    assert!(
        !rows.iter().any(|b| b.id == "h|b1"),
        "ao vivo não é entrega"
    );
    assert_each_once(&rows, &messages);

    let parked = talk_thread(vec![
        (
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
        ),
        (
            "back",
            talk_turn(
                "b1",
                Some("front"),
                1_002.0,
                &[],
                "Deixei rodando.",
                Some(Marker::Wait),
            ),
        ),
    ]);
    let rows = plain(&parked);
    let (_, ongoing, _) = conversation(&rows, "c|r|f1");
    assert!(ongoing, "o wait não é entrega");
    assert!(!rows.iter().any(|b| b.id == "h|b1"));
    assert!(
        rows.iter()
            .any(|b| matches!(&b.kind, BlockKind::Conversation { live: None, .. }))
    );

    // Só o prompt chegou e o agente ainda não respondeu.
    let sent = talk_thread(vec![
        (
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
        ),
        (
            "back",
            ChatTurn::new("b1", "revisa", at(1_002.0), Some("deck/front".into())),
        ),
    ]);
    let rows = plain(&sent);
    let (keys, ongoing, _) = conversation(&rows, "c|r|f1");
    assert_eq!((keys, ongoing), (vec!["p|b1".to_owned()], true));
}

/// Histórico gravado antes do marcador: o último turno de cada agente na troca
/// é a entrega — e, entre agentes, ela fica na troca, que fecha.
#[test]
fn turno_sem_marcador_o_ultimo_da_troca_e_a_entrega() {
    let messages = talk_thread(vec![
        (
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", None),
        ),
        (
            "back",
            talk_turn("b1", Some("front"), 1_002.0, &[], "Começando.", None),
        ),
        (
            "back",
            talk_turn("b2", Some("front"), 1_004.0, &[], "Feito.", None),
        ),
    ]);
    let rows = plain(&messages);
    let (keys, ongoing, _) = conversation(&rows, "c|r|f1");
    assert_eq!(keys, ["p|b1", "r|b1", "p|b2", "r|b2"]);
    assert!(!ongoing);
    assert!(!rows.iter().any(|b| b.id == "h|b2"));
    assert_each_once(&rows, &messages);
}

/// A sub-conversa (o back pede ao rev no meio do trabalho para o front) entra
/// no mesmo bloco, na bolha do front, com as entregas do rev ao back e do back
/// ao front. Duas delegações em paralelo ficam cada uma na sua bolha.
#[test]
fn sub_conversa_e_paralelo_ficam_na_bolha_de_quem_acionou() {
    let messages = talk_thread(vec![
        (
            "front",
            talk_turn(
                "f1",
                None,
                1_000.0,
                &["back"],
                "Pedi ao back.",
                Some(Marker::Wait),
            ),
        ),
        (
            "other",
            talk_turn(
                "o1",
                None,
                1_001.0,
                &["rev"],
                "Pedi ao rev.",
                Some(Marker::Wait),
            ),
        ),
        (
            "back",
            talk_turn(
                "b1",
                Some("front"),
                1_002.0,
                &["rev"],
                "Pedi ao rev.",
                Some(Marker::Wait),
            ),
        ),
        (
            "rev",
            talk_turn(
                "r1",
                Some("other"),
                1_003.0,
                &[],
                "Revisado para o other.",
                Some(Marker::Ok),
            ),
        ),
        (
            "rev",
            talk_turn(
                "r2",
                Some("back"),
                1_005.0,
                &[],
                "Revisado para o back.",
                Some(Marker::Ok),
            ),
        ),
        (
            "back",
            talk_turn(
                "b2",
                Some("rev"),
                1_007.0,
                &[],
                "Tudo certo.",
                Some(Marker::Ok),
            ),
        ),
    ]);
    let rows = plain(&messages);
    assert_each_once(&rows, &messages);
    let (keys, ongoing, _) = conversation(&rows, "c|r|f1");
    assert_eq!(keys, ["p|b1", "r|b1", "p|r2", "r|r2", "p|b2", "r|b2"]);
    assert!(!ongoing);
    assert!(rows.iter().any(|b| b.id == "c|r|f1"
        && matches!(&b.kind, BlockKind::Conversation { peers, .. } if peers == &["back", "rev"])));
    let (keys, _, _) = conversation(&rows, "c|r|o1");
    assert_eq!(keys, ["p|r1", "r|r1"]);
    let host = |id: &str| {
        rows.iter()
            .find(|b| b.id == id)
            .map(|b| b.message_key.clone())
    };
    assert_eq!(host("c|r|f1").as_deref(), Some("r|f1"));
    assert_eq!(host("c|r|o1").as_deref(), Some("r|o1"));
    for header in ["h|r1", "h|r2", "h|b2"] {
        assert!(
            !rows.iter().any(|b| b.id == header),
            "{header}: a entrega entre agentes fica na troca"
        );
    }
}

/// Abrir a conversa e o "ver mais" de uma mensagem passam pela view, como o
/// clique num passo; id que não está à vista não muda nada.
#[test]
fn abrir_a_conversa_e_o_ver_mais_pela_view() {
    let participants = vec![ready("front"), ready("back")];
    let records = vec![
        ChatRecord::new(
            "front",
            talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
        ),
        ChatRecord::new(
            "back",
            talk_turn(
                "b1",
                Some("front"),
                1_002.0,
                &[],
                "Um.\nDois.\nTrês.",
                Some(Marker::Wait),
            ),
        ),
        ChatRecord::new(
            "back",
            talk_turn(
                "b2",
                Some("front"),
                1_004.0,
                &[],
                "Pronto.",
                Some(Marker::Ok),
            ),
        ),
    ];
    let mut view = ChatView::new("w");
    rebuild(&mut view, &participants, &records);
    let opened = |view: &ChatView| {
        view.blocks().iter().find_map(|b| match &b.kind {
            BlockKind::Conversation { open, messages, .. } => Some((
                *open,
                messages
                    .iter()
                    .filter(|m| m.full)
                    .map(|m| m.key.clone())
                    .collect::<Vec<_>>(),
            )),
            _ => None,
        })
    };
    assert_eq!(opened(&view), Some((false, vec![])));
    assert!(
        !view.toggle_step("cm|r|b1"),
        "fechada, a mensagem não está à vista"
    );
    assert!(view.toggle_step("c|r|f1"));
    rebuild(&mut view, &participants, &records);
    assert_eq!(opened(&view), Some((true, vec![])));
    assert!(view.toggle_step("cm|r|b1"));
    rebuild(&mut view, &participants, &records);
    assert_eq!(opened(&view), Some((true, vec!["r|b1".to_owned()])));
    assert!(view.toggle_step("cm|r|b1"), "ver menos");
    rebuild(&mut view, &participants, &records);
    assert_eq!(opened(&view), Some((true, vec![])));
}

/// O marcador do fim do turno vai para o `chat.jsonl` como `end`; a linha
/// antiga, sem ele, e a de nome desconhecido abrem sem marcador.
#[test]
fn o_marcador_do_turno_vai_e_volta_do_historico() {
    let mut turn = ChatTurn::new("t1", "oi", at(1_000.0), None);
    turn.end = Some(Marker::Ok);
    let text = serde_json::to_string(&turn).expect("grava");
    assert!(text.contains(r#""end":"ok""#), "{text}");
    let back: ChatTurn = serde_json::from_str(&text).expect("relê");
    assert_eq!(back.end, Some(Marker::Ok));
    let old = r#"{"id":"t1","prompt":"oi","promptAt":"2026-08-24T23:13:27.000Z"}"#;
    assert_eq!(serde_json::from_str::<ChatTurn>(old).expect("lê").end, None);
    let odd = r#"{"id":"t1","prompt":"oi","promptAt":"2026-08-24T23:13:27.000Z","end":"talvez"}"#;
    assert_eq!(serde_json::from_str::<ChatTurn>(odd).expect("lê").end, None);
    let none = serde_json::to_string(&ChatTurn::new("t2", "oi", at(1_000.0), None)).expect("grava");
    assert!(!none.contains("\"end\""), "sem marcador, sem a chave");
}

/// Mensagem de quem não está na janela: a troca vira bloco solto, no lugar da
/// primeira mensagem, com a chave dela — nada some.
#[test]
fn troca_sem_quem_acionou_fica_solta_no_lugar() {
    let messages = talk_thread(vec![(
        "back",
        talk_turn(
            "b1",
            Some("ghost"),
            1_002.0,
            &[],
            "Feito para o ghost.",
            Some(Marker::Wait),
        ),
    )]);
    let rows = plain(&messages);
    let (keys, ongoing, _) = conversation(&rows, "c|p|b1");
    assert_eq!(keys, ["p|b1", "r|b1"]);
    assert!(ongoing);
    let block = rows.iter().find(|b| b.id == "c|p|b1").expect("bloco");
    assert_eq!(
        (
            block.message_key.as_str(),
            block.first,
            block.last,
            block.depth
        ),
        ("c|p|b1", true, true, 0),
        "solto, fora de bolha"
    );
    assert_each_once(&rows, &messages);
}

#[test]
fn o_json_de_um_bloco_e_o_contrato() {
    let rows = sample_blocks();
    let step = rows.iter().find(|b| b.id == "b|u1|3").expect("passo");
    let value = serde_json::to_value(step).expect("json");
    assert_eq!(
        value,
        json!({
            "id": "b|u1|3", "message_key": "r|u1", "kind": "step", "first": false, "last": false, "depth": 1, "bubble": 1,
            "from": {"id": "front", "address": "deck/front", "is_agent": true, "role": null},
            "step": {"glyph": "$", "text": "Roda", "detail": "swift test", "is_error": false},
            "expanded": true
        })
    );
    let header = serde_json::to_value(rows.iter().find(|b| b.id == "h|u1").expect("cabeçalho"))
        .expect("json");
    assert_eq!(header["kind"], "header");
    assert_eq!(header["at"], Value::Null, "ao vivo é agora");
    assert_eq!(header["cost"]["text"], "US$ 20,00");
    let talk = serde_json::to_value(rows.iter().find(|b| b.id == "c|r|f9").expect("conversa"))
        .expect("json");
    let from = json!({"id": "front", "address": "deck/front", "is_agent": true, "role": null});
    assert_eq!(
        talk,
        json!({
            "id": "c|r|f9", "message_key": "r|f9", "kind": "conversation", "first": false, "last": true, "depth": 1,
            "from": from, "peers": ["back"], "count": 4,
            "summary": "conversa com back · 4 mensagens", "ongoing": false, "live": null, "live_by": null,
            "keys": ["p|b8", "r|b8", "p|b9", "r|b9"], "open": true,
            "messages": [
                {"id": "cm|p|b8", "key": "p|b8", "from": "front", "to": "back", "at": "1970-01-01T00:17:42.000Z",
                 "text": "pedido b8", "live": null, "full": false},
                {"id": "cm|r|b8", "key": "r|b8", "from": "back", "to": "front", "at": "1970-01-01T00:17:43.000Z",
                 "text": "Lendo o diff.\nVolto já.", "live": null, "full": true,
                 "track": {"id": "ct|r|b8", "summary": "Executou 1 comando", "open": true,
                           "steps": [{"glyph": "$", "text": "cargo test"}]}},
                {"id": "cm|p|b9", "key": "p|b9", "from": "front", "to": "back", "at": "1970-01-01T00:17:44.000Z",
                 "text": "pedido b9", "live": null, "full": false},
                {"id": "cm|r|b9", "key": "r|b9", "from": "back", "to": "front", "at": "1970-01-01T00:17:45.000Z",
                 "text": "Revisado.", "live": null, "full": false}
            ]
        })
    );
    let delivery =
        serde_json::to_value(rows.iter().find(|b| b.id == "h|q1").expect("entrega")).expect("json");
    assert_eq!(delivery["to"], "ops");
    assert!(header.get("to").is_none(), "fora da entrega, sem o campo");
    let prose =
        serde_json::to_value(rows.iter().find(|b| b.id == "b|u1|0").expect("prosa")).expect("json");
    assert_eq!(prose["blocks"][0]["kind"], "paragraph");
    // Todo bloco volta do JSON igual.
    for block in &rows {
        let back: ChatBlock =
            serde_json::from_value(serde_json::to_value(block).expect("json")).expect("volta");
        assert_eq!(&back, block, "{}", block.id);
    }
}

fn changed(mut block: ChatBlock, last: bool) -> ChatBlock {
    block.last = last;
    block
}

#[test]
fn diff_de_blocos_reconstroi_a_lista_nova() {
    let rows = sample_blocks();
    assert!(diff_blocks(&rows, &rows).is_empty(), "nada mudou, nada vai");

    // Primeira entrega: recarga inteira.
    let first = diff_blocks(&[], &rows);
    assert!(matches!(first.as_slice(), [BlockOp::Reset { blocks }] if blocks == &rows));

    // Linha nova no fim, uma mudada e uma removida: remove, insert, update.
    let mut next = rows.clone();
    let removed = next.remove(2).id;
    let updated = next[0].id.clone();
    next[0] = changed(next[0].clone(), !next[0].last);
    let extra = changed(rows[0].clone(), true);
    next.push(ChatBlock {
        id: "novo".into(),
        ..extra
    });
    let ops = diff_blocks(&rows, &next);
    assert!(
        matches!(&ops[0], BlockOp::Remove { id } if *id == removed),
        "{ops:?}"
    );
    assert!(ops.iter().any(|op| matches!(op, BlockOp::Insert { index, block } if *index == next.len() - 1 && block.id == "novo")));
    assert!(
        ops.iter()
            .any(|op| matches!(op, BlockOp::Update { block } if block.id == updated))
    );
    let mut applied = rows.clone();
    apply_ops(&mut applied, &ops);
    assert_eq!(applied, next);

    // Ordem dos ids comuns mudou (a resposta ao vivo muda de hora): recarga.
    let mut swapped = rows.clone();
    swapped.swap(0, 3);
    let ops = diff_blocks(&rows, &swapped);
    assert!(matches!(ops.as_slice(), [BlockOp::Reset { .. }]));
    let mut applied = rows.clone();
    apply_ops(&mut applied, &ops);
    assert_eq!(applied, swapped);

    // Inserts no meio entram pelo índice da lista FINAL, em ordem crescente.
    let mut grown = rows.clone();
    grown.insert(
        1,
        ChatBlock {
            id: "a".into(),
            ..rows[3].clone()
        },
    );
    grown.insert(
        4,
        ChatBlock {
            id: "b".into(),
            ..rows[3].clone()
        },
    );
    let ops = diff_blocks(&rows, &grown);
    let indexes: Vec<usize> = ops
        .iter()
        .filter_map(|op| match op {
            BlockOp::Insert { index, .. } => Some(*index),
            _ => None,
        })
        .collect();
    assert_eq!(indexes, [1, 4]);
    let mut applied = rows;
    apply_ops(&mut applied, &ops);
    assert_eq!(applied, grown);
}

#[test]
fn o_evento_do_canal_ui_e_uma_linha_ndjson() {
    let participants = vec![agent("a", Activity::Waiting)];
    let mut view = ChatView::new("w1");
    let update = rebuild(&mut view, &participants, &[step_record()]).expect("monta");
    let line = serde_json::to_string(&update).expect("json");
    assert!(!line.contains('\n'));
    let value: Value = serde_json::from_str(&line).expect("lê");
    assert_eq!(value["topic"], "chat/w1");
    assert_eq!(value["workbench"], "w1");
    assert_eq!(value["rev"], 1);
    assert_eq!(value["ops"][0]["op"], "reset");
    let back: super::view::ChatUpdate = serde_json::from_str(&line).expect("volta");
    assert_eq!(back, update);
    assert_eq!(view.snapshot().rev, 1);
    assert_eq!(view.snapshot().blocks.len(), view.blocks().len());
}

/// Fixtures de contrato lidas pelo Dart: a lista de blocos de cada kind e os
/// diffs que a UI aplica. `EGEON_UPDATE_FIXTURES=1 cargo test chat::tests::fixtures`
/// as regrava; sem a variável o teste só confere que o arquivo em disco é o que o
/// código gera hoje.
#[test]
fn fixtures_do_contrato_do_dart() {
    let rows = sample_blocks();
    let mut shorter = rows.clone();
    shorter.remove(2);
    shorter[0] = changed(shorter[0].clone(), !shorter[0].last);
    let mut longer = rows.clone();
    longer.insert(
        1,
        ChatBlock {
            id: "novo|meio".into(),
            ..rows[3].clone()
        },
    );
    longer.push(ChatBlock {
        id: "novo|fim".into(),
        ..rows[3].clone()
    });
    let mut reordered = rows.clone();
    reordered.swap(0, 3);

    let scenario = |name: &str, old: &[ChatBlock], new: &[ChatBlock]| json!({"name": name, "old": old, "new": new, "ops": diff_blocks(old, new)});
    let diffs = json!({"scenarios": [
        scenario("primeira entrega", &[], &rows),
        scenario("nada mudou", &rows, &rows),
        scenario("remove e atualiza", &rows, &shorter),
        scenario("insere no meio e no fim", &rows, &longer),
        scenario("ordem trocada recarrega", &rows, &reordered),
        scenario("limpar a conversa", &rows, &[]),
    ]});
    // A resposta a uma pergunta só existe num turno com AskUserQuestion: entra
    // no fim da lista para a UI ler o kind, sem mexer nos diffs.
    let mut with_answer = rows.clone();
    with_answer.push(ChatBlock {
        id: "b|u9|1".into(),
        message_key: "r|u9".into(),
        kind: BlockKind::Answer {
            to: agent("front", Activity::Ready).who(),
            at: at(1_040.0),
            refused: false,
            items: vec![
                ChatAnswer {
                    question: "Qual banco?".into(),
                    header: Some("Banco".into()),
                    multi: false,
                    answer: Some("SQLite".into()),
                },
                ChatAnswer {
                    question: "Quais telas?".into(),
                    header: None,
                    multi: true,
                    answer: None,
                },
            ],
        },
        first: true,
        last: true,
        depth: 0,
        private: false,
        bubble: 1,
    });
    // O passo de usar uma skill e o aviso de mudança de skills (decisão 93).
    with_answer.push(ChatBlock {
        id: "b|u9|2".into(),
        message_key: "r|u9".into(),
        kind: BlockKind::Skill {
            from: agent("front", Activity::Ready).who(),
            name: "revisao-de-pr".into(),
        },
        first: false,
        last: true,
        depth: 0,
        private: false,
        bubble: 1,
    });
    with_answer.push(ChatBlock {
        id: "n|1".into(),
        message_key: "n|1".into(),
        kind: BlockKind::SkillsNote {
            text: "você adicionou revisao-de-pr a front · vale na próxima mensagem dele".into(),
            action: crate::features::chat::notes::SkillsAction::Added,
            skills: vec!["revisao-de-pr".into()],
            node: Some("front".into()),
            at: at(1_050.0),
        },
        first: true,
        last: true,
        depth: 0,
        private: false,
        bubble: 0,
    });
    // O aviso de que o agente abriu a prévia (decisão 152).
    with_answer.push(ChatBlock {
        id: "n|2".into(),
        message_key: "n|2".into(),
        kind: BlockKind::Preview {
            node: "front".into(),
            tab: "preview:docs/plano.md".into(),
            at: at(1_055.0),
        },
        first: true,
        last: true,
        depth: 0,
        private: false,
        bubble: 0,
    });
    // O prompt com citações de arquivo: chips no lugar dos blocos de código, e
    // o texto só com o que foi digitado (decisão 98).
    with_answer.extend(build_blocks(
        &[quoted_prompt()],
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    ));
    let blocks = json!({"blocks": with_answer});
    let mut envelope = ChatView::new("w1");
    let bar = envelope
        .set_participants(vec![
            ChatParticipant {
                voice: true,
                face: Default::default(),
                ..agent("front", Activity::Working)
            }
            .info(),
            agent("back", Activity::Waiting).info(),
        ])
        .expect("barra");
    let working = ChatQueue {
        id: "fila1".into(),
        pending: 2,
        asking: false,
        working_with: Some("front".into()),
    };
    let asking = ChatQueue {
        id: "fila2".into(),
        pending: 1,
        asking: true,
        working_with: None,
    };
    let queue_one = envelope
        .set_queues(vec![(&working).into()])
        .expect("uma fila");
    let queue_two = envelope
        .set_queues(vec![(&working).into(), (&asking).into()])
        .expect("duas filas");
    let tray = envelope
        .set_permissions(vec![
            card("p1", "Bash", "rm -rf x"),
            PermissionCard {
                questions: vec![QuestionCard {
                    question: "Qual cor?".into(),
                    options: vec!["azul".into(), "verde".into()],
                    details: vec!["a do tema".into(), String::new()],
                    multi_select: false,
                }],
                ..card("p2", "AskUserQuestion", "")
            },
        ])
        .expect("bandeja");
    let closed = envelope.set_permissions(vec![]).expect("bandeja fechada");
    let events = json!({"topic": "chat/w1", "events": [bar, queue_one, queue_two, tray, closed], "subscribe": envelope.reset_update()});

    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("fixtures/chat");
    for (name, value) in [
        ("blocks.json", blocks),
        ("diffs.json", diffs),
        ("events.json", events),
    ] {
        let file = dir.join(name);
        let canonical = crate::features::json_file::canonical(value);
        if std::env::var_os("EGEON_UPDATE_FIXTURES").is_some() || !file.exists() {
            fs::create_dir_all(&dir).expect("pasta");
            let mut text = serde_json::to_string_pretty(&canonical).expect("json");
            text.push('\n');
            fs::write(&file, text).expect("grava");
        }
        let on_disk: Value = serde_json::from_slice(&fs::read(&file).expect("lê")).expect("json");
        assert_eq!(
            on_disk, canonical,
            "{name} está velho: rode com EGEON_UPDATE_FIXTURES=1"
        );
    }
}

// ===========================================================================
// O envelope do canal (decisão 29): tópico por bancada, participantes, permissão
// ===========================================================================

fn infos(list: &[ChatParticipant]) -> Vec<super::thread::ParticipantInfo> {
    list.iter().map(ChatParticipant::info).collect()
}

#[test]
fn o_topico_e_por_bancada_e_a_barra_e_a_bandeja_tem_ops_proprios() {
    let mut view = ChatView::new("w1");
    assert_eq!(view.topic(), "chat/w1");

    let list = infos(&[
        agent("front", Activity::Working),
        agent("back", Activity::Waiting),
    ]);
    let update = view.set_participants(list.clone()).expect("a barra mudou");
    assert_eq!(update.topic, "chat/w1");
    assert_eq!(update.rev, 1);
    let value = serde_json::to_value(&update).expect("json");
    assert_eq!(value["ops"][0]["op"], "participants");
    assert_eq!(
        value["ops"][0]["list"][0],
        json!({"id": "front", "address": "deck/front", "is_agent": true, "role": null, "activity": "working",
               "needs_attention": false, "screen": "w1.front", "status": "trabalhando…",
               "status_tone": "agent"})
    );
    assert_eq!(value["ops"][0]["list"][1]["tone"], "green");
    assert!(view.set_participants(list).is_none(), "igual: nada vai");
    let busy = infos(&[
        agent("front", Activity::Waiting),
        agent("back", Activity::Waiting),
    ]);
    assert_eq!(view.set_participants(busy).expect("estado mudou").rev, 2);

    let ask = card("p1", "Bash", "rm -rf x");
    let update = view
        .set_permissions(vec![ask.clone()])
        .expect("pedido novo");
    assert_eq!(
        serde_json::to_value(&update.ops).expect("json"),
        json!([{"op": "permissions", "list": [ask]}])
    );
    assert!(view.set_permissions(vec![ask.clone()]).is_none());
    // Outro agente pede junto: os dois ficam na bandeja, em ordem.
    let other = card("p2", "Edit", "a.rs");
    let both = view
        .set_permissions(vec![ask.clone(), other.clone()])
        .expect("dois");
    assert_eq!(
        serde_json::to_value(&both.ops).expect("json"),
        json!([{"op": "permissions", "list": [ask, other]}])
    );
    let closed = view.set_permissions(vec![]).expect("fechou");
    assert_eq!(
        serde_json::to_value(&closed.ops).expect("json"),
        json!([{"op": "permissions", "list": []}])
    );
    assert_eq!(closed.rev, 5);
}

fn card(id: &str, tool: &str, detail: &str) -> PermissionCard {
    PermissionCard {
        id: id.into(),
        address: "deck/front".into(),
        tool: tool.into(),
        summary: detail.into(),
        detail: detail.into(),
        always: false,
        questions: vec![],
        opened_at: Some(1_767_000_000),
    }
}

/// Na assinatura (e em `rev` perdido) chega tudo: blocos, barra e bandeja.
#[test]
fn a_assinatura_leva_blocos_barra_e_bandeja() {
    let participants = vec![agent("a", Activity::Waiting)];
    let mut view = ChatView::new("w1");
    rebuild(&mut view, &participants, &[step_record()]);
    view.set_participants(infos(&participants));
    view.set_permissions(vec![card("p1", "Bash", "ls")]);
    let reset = view.reset_update();
    assert_eq!(reset.topic, "chat/w1");
    assert_eq!(reset.rev, view.rev());
    let kinds: Vec<&str> = reset
        .ops
        .iter()
        .map(|op| match op {
            BlockOp::Reset { .. } => "reset",
            BlockOp::Participants { .. } => "participants",
            BlockOp::Queues { .. } => "queues",
            BlockOp::Permissions { .. } => "permissions",
            _ => "outro",
        })
        .collect();
    assert_eq!(kinds, ["reset", "participants", "queues", "permissions"]);
    let snapshot = view.snapshot();
    assert_eq!(snapshot.participants[0].id, "a");
    assert_eq!(snapshot.permissions, [card("p1", "Bash", "ls")]);
    let back: super::view::ChatUpdate =
        serde_json::from_str(&serde_json::to_string(&reset).expect("json")).expect("volta");
    assert_eq!(back, reset);
}

#[test]
fn comandos_do_canal_chegam_aos_handlers() {
    use super::routes::{ChatEffect, ChatRoutes};
    let dir = temp();
    let mut routes = ChatRoutes::new(ChatHistory::new(dir.path().to_path_buf(), utc));
    routes.register("w1", "deck", "chat");
    let participants = vec![
        agent("front", Activity::Waiting),
        agent("back", Activity::Dead),
    ];
    let effects = routes.set_participants("w1", participants.clone());
    assert!(matches!(effects.as_slice(), [ChatEffect::Ui(u)] if u.topic == "chat/w1"));
    assert!(
        routes
            .set_participants("w1", participants.clone())
            .is_empty(),
        "sem mudança, sem evento"
    );

    // chat_send: só para quem está vivo; texto vazio não vai.
    let to = vec![
        "front".to_owned(),
        "back".to_owned(),
        "nao-existe".to_owned(),
    ];
    let sends = routes.send("w1", &to, "  olha isso  ", false);
    assert_eq!(
        sends,
        [ChatEffect::Send {
            workbench: "w1".into(),
            target: "front".into(),
            text: "olha isso".into(),
            private: false,
        }]
    );
    assert!(routes.send("w1", &to, "   ", false).is_empty());
    assert!(
        routes.send("w9", &to, "oi", false).is_empty(),
        "bancada desconhecida"
    );

    // chat_step / chat_more só pedem remontagem quando mudam algo.
    assert!(routes.step("w1", None, "nao existe").is_empty());
    {
        let live = BTreeMap::new();
        let records = vec![step_record_for("front")];
        routes
            .view_mut("w1")
            .expect("view")
            .rebuild(&view_input(&participants, &records, &live));
    }
    assert_eq!(
        routes.step("w1", None, "g|u1|0"),
        [ChatEffect::Rebuild {
            workbench: "w1".into()
        }]
    );
    assert!(
        routes.more("w1", None).is_empty(),
        "não há mais histórico que a janela"
    );

    // chat_snapshot e a assinatura.
    assert_eq!(
        routes.snapshot_of("w1", None).expect("retrato").rev,
        routes.view("w1").expect("view").rev()
    );
    assert!(routes.snapshot_of("w9", None).is_none());
    assert_eq!(
        routes.reset_update("w1", None).expect("reset").topic,
        "chat/w1"
    );

    // chat_clear: arquiva (aqui não havia conversa) e esvazia a thread.
    let (archived, effects) = routes.clear("w1", at(9_000.0)).expect("bancada");
    assert!(archived.is_none());
    assert!(matches!(effects.as_slice(), [ChatEffect::Ui(u)] if u.topic == "chat/w1"));
    assert!(routes.clear("w9", at(9_000.0)).is_none());
    assert!(routes.view("w1").expect("view").blocks().is_empty());

    // permission_answer vai para o dispatch; a bandeja do chat só espelha o pedido.
    let ask = card("p1", "Bash", "ls");
    assert!(matches!(
        routes.set_permissions("w1", vec![ask]).as_slice(),
        [ChatEffect::Ui(_)]
    ));
    assert!(matches!(
        routes.set_permissions("w1", vec![]).as_slice(),
        [ChatEffect::Ui(_)]
    ));
}

fn step_record_for(node: &str) -> ChatRecord {
    let mut record = step_record();
    record.node = node.to_owned();
    record
}

/// O fuso é o de CADA data: com horário de verão, o mesmo relógio de parede cai em
/// instantes diferentes no inverno e no verão, e o nome do arquivo volta ao instante
/// certo nos dois.
#[test]
fn o_relogio_do_nome_usa_o_fuso_de_cada_data() {
    // Nova York: -5 h no inverno (até 2026-03-08), -4 h no verão.
    fn new_york(at: SystemTime) -> i64 {
        let secs = at
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |d| d.as_secs());
        if (1_773_000_000..1_793_000_000).contains(&secs) {
            -4 * 3600
        } else {
            -5 * 3600
        }
    }
    let winter = parse_iso("2026-01-15T17:00:00Z").expect("data");
    let summer = parse_iso("2026-07-15T17:00:00Z").expect("data");
    assert_eq!(format_clock(winter, new_york(winter)), "20260115-120000");
    assert_eq!(format_clock(summer, new_york(summer)), "20260715-130000");
    assert_eq!(parse_clock("20260115-120000", new_york), Some(winter));
    assert_eq!(parse_clock("20260715-130000", new_york), Some(summer));
}

#[test]
fn o_que_ele_faz_agora_no_gerundio() {
    let step = |glyph: &str, text: &str| ChatLive::Step {
        step: Box::new(ChatStep::new(glyph, text)),
    };
    let mut send = ChatStep::new("⇄", "egeon send deck/revisor");
    send.send_to = Some("deck/revisor".into());
    assert_eq!(ChatLive::Thinking.doing(), "pensando…");
    assert_eq!(ChatLive::Working.doing(), "trabalhando…");
    assert_eq!(step(ChatStep::THINKING, "Pensou").doing(), "pensando…");
    assert_eq!(
        ChatLive::Step {
            step: Box::new(send)
        }
        .doing(),
        "consultando o revisor…"
    );
    assert_eq!(step("$", "cargo test").doing(), "executando cargo test…");
    assert_eq!(step("±", "src/a.rs").doing(), "editando src/a.rs…");
    assert_eq!(step("→", "read src/a.rs").doing(), "lendo src/a.rs…");
    assert_eq!(step("→", "Grep").doing(), "procurando no código…");
    assert_eq!(step("→", "WebSearch").doing(), "pesquisando na web…");
}

/// Decisão 72: responder a uma mensagem manda a citação no texto e a thread a
/// mostra como cartão, apontando para a mensagem citada.
#[test]
fn responder_cita_a_mensagem_escolhida() {
    use super::thread::quoted_text;
    let front = agent("front", Activity::Waiting);
    let mut turn = ChatTurn::new("u1", "faz", at(1_000.0), None);
    turn.reply_text = "Pronto, rodei os testes.".into();
    turn.parts = vec![ChatPart::Text(turn.reply_text.clone())];
    turn.reply_at = Some(at(1_001.0));
    let before = vec![
        ChatMessage::prompt(&front, "u1", "faz", at(1_000.0)),
        ChatMessage::reply(&front, turn.clone()),
    ];
    let text = quoted_text(&before, Some("r|u1"), "e o lint?");
    assert_eq!(text, "> front: Pronto, rodei os testes.\n\ne o lint?");
    assert_eq!(quoted_text(&before, None, "oi"), "oi");
    assert_eq!(quoted_text(&before, Some("r|nada"), "oi"), "oi");

    let mut sorted = before;
    sorted.push(ChatMessage::prompt(&front, "u2", &text, at(1_002.0)));
    let out = ChatMessage::quoting(&sorted);
    let ChatMessage::Prompt { text, quote, .. } = &out[2] else {
        panic!("prompt");
    };
    assert_eq!(text, "e o lint?", "o texto sem a citação");
    let quote = quote.as_ref().expect("cartão");
    assert_eq!(quote.target_key, "r|u1");
    assert_eq!(quote.author_id.as_deref(), Some("front"));
    assert_eq!(quote.text, "Pronto, rodei os testes.");
}

/// O eco some quando o transcript confirma, mesmo com a citação já tirada do
/// texto confirmado e com quebras de linha mexidas: antes ficavam os dois.
#[test]
fn eco_casa_com_o_transcript_sem_a_citacao_e_com_espacos_mexidos() {
    use super::thread::still_pending;
    let front = agent("front", Activity::Working);
    let sent = at(1_000.0);
    let item = pending("> front: Oi!\n\nalo", "front", sent, &[]);
    let confirmed = vec![ChatMessage::prompt(&front, "u2", "alo", at(1_001.0))];
    assert!(still_pending(&[item], &confirmed).is_empty(), "citação");
    let item = pending("linha um\n\nlinha  dois", "front", sent, &[]);
    let confirmed = vec![ChatMessage::prompt(
        &front,
        "u3",
        "linha um\nlinha dois",
        at(1_001.0),
    )];
    assert!(still_pending(&[item], &confirmed).is_empty(), "espaços");
}

/// O caso do bug: o chat mandou o texto e a captura colada entre aspas (com
/// espaço e acento no nome); o Claude gravou `[Image #4]` na frente do texto.
/// O eco casa com o transcript, e a bolha confirmada não mostra o token: o
/// texto limpo e a contagem para o chip.
#[test]
fn eco_com_imagem_casa_com_o_image_n_do_transcript() {
    let front = agent("front", Activity::Working);
    let sent = at(1_000.0);
    let text = "beleza agora estruture as urls pensando nesse dominio por favor";
    let echo = format!(
        "{text}\n\n'/var/folders/x1/T/TemporaryItems/NSIRD_screencaptureui_Ab12/\
         Captura de Tela 2026-12-04 às 15.04.53.png'"
    );
    let item = pending(&echo, "front", sent, &["u1"]);
    let confirmed = vec![ChatMessage::prompt(
        &front,
        "u2",
        &format!("[Image #4]{text}"),
        at(1_002.0),
    )];
    assert!(still_pending(std::slice::from_ref(&item), &confirmed).is_empty());

    let bubble = |message: ChatMessage| {
        plain(&[message])
            .into_iter()
            .find_map(|b| match b.kind {
                BlockKind::Prompt { text, images, .. } => Some((text, images)),
                _ => None,
            })
            .expect("bolha")
    };
    assert_eq!(bubble(confirmed[0].clone()), (text.to_owned(), 1));
    // O contrato com a UI (`ChatBlock.fromMap`): `kind` "prompt", `images`
    // número, e sem a chave quando não há imagem.
    let wire = serde_json::to_value(&plain(std::slice::from_ref(&confirmed[0]))[0]).unwrap();
    assert_eq!(wire["kind"], "prompt");
    assert_eq!(wire["images"], 1);
    assert_eq!(wire["text"], text);
    let none = ChatMessage::prompt(&front, "u3", "oi", at(1_003.0));
    let wire = serde_json::to_value(&plain(&[none])[0]).unwrap();
    assert!(wire.get("images").is_none(), "{wire}");
    let echoed = ChatMessage::Pending {
        to: front.clone(),
        text: echo,
        at: sent,
        quote: None,
        quoted: None,
    };
    assert_eq!(
        bubble(echoed.clone()),
        (text.to_owned(), 1),
        "a pendente também"
    );
    // A prévia da pendente é o próprio arquivo colado.
    let wire = serde_json::to_value(&plain(&[echoed])[0]).unwrap();
    assert_eq!(
        wire["attachments"],
        serde_json::json!([{
            "path": "/var/folders/x1/T/TemporaryItems/NSIRD_screencaptureui_Ab12/\
                     Captura de Tela 2026-12-04 às 15.04.53.png",
            "kind": "image",
        }])
    );
}

/// Duas imagens: dois caminhos colados contra dois tokens.
#[test]
fn eco_com_duas_imagens_casa() {
    let front = agent("front", Activity::Working);
    let item = pending(
        "compara as duas\n\n'/Users/j/Desktop/Antes de tudo.png' /Users/j/Desktop/Depois.jpg",
        "front",
        at(1_000.0),
        &[],
    );
    let confirmed = vec![ChatMessage::prompt(
        &front,
        "u2",
        "[Image #1][Image #2]compara as duas",
        at(1_001.0),
    )];
    assert!(still_pending(&[item], &confirmed).is_empty());
}

/// Só imagem, duas seguidas: texto vazio dos dois lados, e cada turno novo
/// dá baixa num eco, na ordem — nenhuma pendente fica órfã.
#[test]
fn so_imagem_casa_por_ordem() {
    let front = agent("front", Activity::Working);
    let echoes = [
        pending("'/tmp/um.png'", "front", at(1_000.0), &["u1"]),
        pending("'/tmp/dois.png'", "front", at(1_001.0), &["u1"]),
    ];
    let first = vec![ChatMessage::prompt(&front, "u2", "[Image #1]", at(1_002.0))];
    let left = still_pending(&echoes, &first);
    assert_eq!(left.len(), 1);
    assert_eq!(left[0].text, "'/tmp/dois.png'", "o mais antigo saiu");
    let mut both = first;
    both.push(ChatMessage::prompt(&front, "u3", "[Image #2]", at(1_003.0)));
    assert!(still_pending(&left, &both).is_empty());
}

/// O prompt só com o bloco de imagem (sem texto) ainda é turno, com o token
/// que o chat conta; o texto que já traz o token não ganha outro.
#[test]
fn prompt_so_com_imagem_e_turno() {
    let jsonl = r#"{"type":"user","uuid":"u1","timestamp":"2026-12-04T15:05:00.000Z","message":{"content":[{"type":"image","source":{"type":"base64","media_type":"image/png","data":"AAAA"}}]}}
{"type":"user","uuid":"u2","timestamp":"2026-12-04T15:06:00.000Z","message":{"content":[{"type":"text","text":"[Image #2]olha isso"},{"type":"image","source":{"type":"base64","media_type":"image/png","data":"AAAA"}}]}}"#;
    let turns = transcript::parse(jsonl, &ctx());
    assert_eq!(turns.len(), 2);
    assert_eq!(turns[0].prompt, "[Image #1]");
    assert_eq!(turns[1].prompt, "[Image #2]olha isso");
}

fn image_line(uuid: &str, data: &[&str]) -> String {
    let mut content = vec![serde_json::json!({"type": "text", "text": "olha"})];
    content.extend(data.iter().map(|data| {
        serde_json::json!({"type": "image",
            "source": {"type": "base64", "media_type": "image/png", "data": data}})
    }));
    serde_json::json!({"type": "user", "uuid": uuid,
        "timestamp": "2026-12-04T15:05:00.000Z", "message": {"content": content}})
    .to_string()
}

fn files_in(dir: &std::path::Path) -> usize {
    std::fs::read_dir(dir).map_or(0, |d| d.count())
}

/// A confirmada: o bloco base64 do transcript vira arquivo no cache, a mesma
/// imagem (no mesmo turno ou em outro) é um arquivo só, e a bolha e o
/// `chat.jsonl` levam o caminho dele.
#[test]
fn imagem_do_transcript_vira_um_arquivo_no_cache() {
    let dir = tempfile::tempdir().unwrap();
    let folder = dir.path().join("chat-images");
    let cache = ImageCache::new(folder.clone());
    let ctx = Context {
        images: Some(&cache),
        ..ctx()
    };
    let url = dir.path().join("t.jsonl");
    // "AQID" e "BAUG": os bytes 1,2,3 e 4,5,6.
    let lines = [
        image_line("u1", &["AQID", "AQID"]),
        image_line("u2", &["AQID", "BAUG"]),
    ];
    std::fs::write(&url, lines.join("\n")).unwrap();
    let (turns, _) =
        transcript::turns_since(&url, None, Some("u1"), 1 << 20, &ctx).expect("turnos");
    assert_eq!(files_in(&folder), 2);
    assert_eq!(turns[0].attachments.len(), 2);
    assert_eq!(turns[0].attachments[0], turns[0].attachments[1]);
    assert_eq!(turns[1].attachments[0], turns[0].attachments[0]);
    assert!(turns[1].attachments[1].ends_with(".png"));
    assert_eq!(std::fs::read(&turns[1].attachments[1]).unwrap(), [4, 5, 6]);

    let live = transcript::live_turn(&url, None, 0, 1 << 20, &ctx).expect("ao vivo");
    assert_eq!(live.turn.attachments, turns[1].attachments);
    assert_eq!(files_in(&folder), 2, "reler não grava de novo");

    let files = ["/ja/resolvido.png".to_owned()];
    let again = Context {
        known: Some(("u2", &files)),
        ..ctx
    };
    let live = transcript::live_turn(&url, None, 0, 1 << 20, &again).expect("ao vivo");
    assert_eq!(
        live.turn.attachments, files,
        "turno conhecido não decodifica"
    );

    let record = ChatRecord::new("front", turns[1].clone());
    let back: ChatRecord = serde_json::from_str(&serde_json::to_string(&record).unwrap()).unwrap();
    assert_eq!(back.turn.attachments, turns[1].attachments);

    let front = agent("front", Activity::Waiting);
    let thread = ChatMessage::thread(std::slice::from_ref(&front), Vec::new(), |_| {
        vec![turns[1].clone()]
    });
    let wire = serde_json::to_value(&plain(&thread)[0]).unwrap();
    assert_eq!(wire["images"], 2);
    assert_eq!(
        wire["attachments"],
        serde_json::json!([
            {"path": turns[1].attachments[0], "kind": "image"},
            {"path": turns[1].attachments[1], "kind": "image"},
        ])
    );
}

/// Grande demais, formato estranho ou fonte que aponta para fora não viram
/// arquivo; a contagem para a pastilha continua. A cauda que não tem o prompt
/// cai no arquivo inteiro, e o offset da imagem é o dele.
#[test]
fn imagem_recusada_fica_sem_previa() {
    let dir = tempfile::tempdir().unwrap();
    let folder = dir.path().join("chat-images");
    let cache = ImageCache::new(folder.clone());
    let huge = "A".repeat(MAX_IMAGE_BYTES / 3 * 4 + 8);
    assert!(matches!(
        cache.store(
            &serde_json::json!({"source":
                {"type": "base64", "media_type": "image/png", "data": huge}}),
            at(0.0)
        ),
        Err(ImageError::TooBig)
    ));
    for source in [
        serde_json::json!({"type": "file", "path": "/etc/hosts"}),
        serde_json::json!({"type": "base64", "media_type": "text/plain", "data": "AQID"}),
        serde_json::json!({"type": "base64", "media_type": "image/png", "data": "!!"}),
    ] {
        assert!(
            cache
                .store(&serde_json::json!({ "source": source }), at(0.0))
                .is_err()
        );
    }
    assert_eq!(files_in(&folder), 0);

    let ctx = Context {
        images: Some(&cache),
        ..ctx()
    };
    let url = dir.path().join("t.jsonl");
    let reply = serde_json::json!({"type": "assistant", "uuid": "a1",
        "timestamp": "2026-12-04T15:05:01.000Z",
        "message": {"content": [{"type": "text", "text": "ã".repeat(400)}]}});
    std::fs::write(&url, format!("{}\n{reply}\n", image_line("u1", &["AQID"]))).unwrap();
    let (turn, _) = transcript::last_turn(&url, None, 201, &ctx).expect("turno");
    assert_eq!(turn.attachments.len(), 1);
}

/// A data do arquivo é a do último uso: o parado há mais de 30 dias sai no
/// arranque; o regravado ou o tocado fica.
#[test]
fn varredura_do_cache_conta_o_ultimo_uso() {
    let dir = tempfile::tempdir().unwrap();
    let folder = dir.path().join("chat-images");
    let cache = ImageCache::new(folder.clone());
    let day = 24.0 * 60.0 * 60.0;
    let now = at(100.0 * day);
    let block = |data: &str| {
        serde_json::json!({"source":
            {"type": "base64", "media_type": "image/png", "data": data}})
    };
    let aged = |data: &str, days: f64| {
        let path = cache.store(&block(data), now).unwrap();
        std::fs::File::options()
            .write(true)
            .open(&path)
            .and_then(|f| f.set_modified(at((100.0 - days) * day)))
            .unwrap();
        path
    };
    let old = aged("AQID", 31.0);
    let recent = aged("BAUG", 29.0);
    let stored = aged("BwgJ", 90.0);
    let touched = aged("CgsM", 90.0);
    cache.store(&block("BwgJ"), now).unwrap();
    cache.touch(&touched, now);
    // Fora da pasta nada é tocado nem apagado.
    let outside = dir.path().join("fora.png");
    std::fs::write(&outside, [1]).unwrap();
    let before = std::fs::metadata(&outside).unwrap().modified().unwrap();
    cache.touch(&outside, now);
    assert_eq!(
        std::fs::metadata(&outside).unwrap().modified().unwrap(),
        before
    );

    assert_eq!(cache.sweep(now), 1);
    assert!(!old.exists());
    assert!(recent.exists() && stored.exists() && touched.exists() && outside.exists());
    assert_eq!(ImageCache::new(dir.path().join("nada")).sweep(now), 0);
}

/// Citar o seu prompt com imagem leva o texto sem o caminho (citado com ele,
/// o Claude anexaria a imagem de novo), e o cartão ainda acha a mensagem.
/// Só imagem é citada como "imagem".
#[test]
fn citar_prompt_com_imagem_nao_leva_o_caminho() {
    use super::thread::quoted_text;
    let front = agent("front", Activity::Waiting);
    let before = vec![
        ChatMessage::prompt(&front, "u1", "[Image #4]olha a tela", at(1_000.0)),
        ChatMessage::prompt(&front, "u2", "[Image #5]", at(1_001.0)),
    ];
    let text = quoted_text(&before, Some("p|u1"), "e agora?");
    assert_eq!(text, "> você: olha a tela\n\ne agora?");
    assert_eq!(
        quoted_text(&before, Some("p|u2"), "e esta?"),
        "> você: imagem\n\ne esta?"
    );

    let mut sorted = before;
    sorted.push(ChatMessage::prompt(&front, "u3", &text, at(1_002.0)));
    let out = ChatMessage::quoting(&sorted);
    let ChatMessage::Prompt { quote, .. } = &out[2] else {
        panic!("prompt");
    };
    let quote = quote.as_ref().expect("cartão");
    assert_eq!(quote.target_key, "p|u1");
    assert_eq!(quote.text, "olha a tela");

    // Citação gravada antes, com o token no trecho: o cartão ainda acha.
    let mut old = sorted[..2].to_vec();
    old.push(ChatMessage::prompt(
        &front,
        "u4",
        "> você: [Image #4]olha a tela\n\ne antes?",
        at(1_003.0),
    ));
    let out = ChatMessage::quoting(&old);
    let ChatMessage::Prompt { quote, .. } = &out[2] else {
        panic!("prompt");
    };
    assert_eq!(quote.as_ref().expect("cartão").target_key, "p|u1");
}

#[test]
fn envio_aberto_mostra_a_mensagem_sem_o_trace_nem_o_recibo() {
    let turn = ChatTurn::new("t1", "pedido", at(1_000.0), Some("deck/papo".into()));
    let mut send = ChatStep::new("⇄", "egeon send papo");
    send.send_to = Some("deck/papo".into());
    send.detail = Some("Boa, papo!\nMB\negeon trace <<'MB'\npedido: x".into());
    send.output = Some(r#"{"ok":true}"#.into());
    let titled = super::blocks::send_titled(send.clone(), &turn);
    assert_eq!(titled.text, "Respondeu ao papo");
    assert_eq!(titled.detail.as_deref(), Some("Boa, papo!"));
    assert_eq!(
        titled.output, None,
        "o recibo de um envio que deu certo sai"
    );

    send.is_error = true;
    send.output = Some("alvo desconhecido".into());
    let failed = super::blocks::send_titled(send, &ChatTurn::new("t2", "x", at(1.0), None));
    assert_eq!(failed.text, "Pediu ao papo");
    assert_eq!(failed.output.as_deref(), Some("alvo desconhecido"));
}

/// A entrega que fala com o usuário ("Respondi e registrei") enquanto o que ela
/// mandou já está na troca como a mensagem que o outro recebeu: a troca mostra
/// a mensagem, sem o texto de fecho repetido; o fim de quem acionou é bolha.
#[test]
fn entrega_cujo_envio_ja_esta_na_troca_nao_se_repete() {
    let detailed = |mut turn: ChatTurn, detail: &str| {
        for step in &mut turn.steps {
            step.detail = Some(detail.to_owned());
        }
        for part in &mut turn.parts {
            if let ChatPart::Step(step) = part {
                step.detail = Some(detail.to_owned());
            }
        }
        turn
    };
    let messages = talk_thread(vec![
        (
            "front",
            detailed(
                talk_turn("f1", None, 1_000.0, &["back"], "Pedi.", Some(Marker::Wait)),
                "pedido b1",
            ),
        ),
        (
            "back",
            detailed(
                talk_turn(
                    "b1",
                    Some("front"),
                    1_002.0,
                    &["front"],
                    "Respondi e registrei.",
                    Some(Marker::Ok),
                ),
                "pedido f2",
            ),
        ),
        (
            "front",
            talk_turn(
                "f2",
                Some("back"),
                1_004.0,
                &[],
                "Pronto.",
                Some(Marker::Ok),
            ),
        ),
    ]);
    let rows = plain(&messages);
    assert_each_once(&rows, &messages);
    let (keys, ongoing, _) = conversation(&rows, "c|r|f1");
    assert_eq!(keys, ["p|b1", "p|f2"]);
    assert!(!ongoing);
    assert!(!rows.iter().any(|b| b.id == "h|b1"));
    assert!(
        rows.iter().any(|b| b.id == "h|f2"),
        "o fim do front é bolha"
    );
}

/// O turno do `agy` que manda a dois vizinhos e registra num comando só,
/// gravado como passo `$` (o envio múltiplo não tinha `sendTo`).
fn acp_multi_send(id: &str, from: Option<&str>, end: Option<Marker>) -> ChatTurn {
    let mut turn = ChatTurn::new(
        id,
        &format!("pedido {id}"),
        at(1_000.0),
        from.map(|f| format!("deck/{f}")),
    );
    let command = "egeon send dev <<'MB'\ncrie ola.txt\nMB\n\negeon send qa <<'MB'\nconte as linhas\nMB\negeon trace <<'MB'\npedido: x — entrega: y\nMB";
    let step = ChatStep::new("$", command);
    turn.steps.push(step.clone());
    turn.parts.push(ChatPart::Step(step));
    turn.reply_text = "Mandei ao dev e ao qa.".into();
    turn.parts.push(ChatPart::Text(turn.reply_text.clone()));
    turn.reply_at = Some(at(1_001.0));
    turn.end = end;
    turn
}

/// Com o maestro `agy`, a troca abre na bolha dele como no Claude: o envio
/// múltiplo vira um envio por vizinho, a troca reúne o pedido e o trabalho de
/// cada consultado (ACP, com o pensamento e os passos), ao vivo e fechada.
#[test]
fn envio_multiplo_do_agy_abre_a_troca_na_bolha_do_maestro() {
    let consulted = |id: &str, who: &str, at_secs: f64, end| {
        let mut turn = talk_turn(id, Some("m"), at_secs, &["m"], "Feito.", end);
        let mut thought = ChatStep::new(ChatStep::THINKING, "Pensou");
        thought.output = Some(format!("o {who} pensa"));
        turn.parts.insert(0, ChatPart::Step(thought.clone()));
        turn.steps.insert(0, thought);
        turn.prompt = format!(
            "[ED] mensagem de deck/m\n\n{}",
            if who == "dev" {
                "crie ola.txt"
            } else {
                "conte as linhas"
            }
        );
        turn
    };
    let records = vec![
        ChatRecord::new("m", acp_multi_send("m1", None, Some(Marker::Wait))),
        ChatRecord::new("dev", consulted("d1", "dev", 1_002.0, Some(Marker::Ok))),
    ];
    // O qa ainda trabalha: o turno dele está ao vivo.
    let mut live_turn = consulted("q1", "qa", 1_003.0, None);
    live_turn.reply_at = None;
    let live = BTreeMap::from([(
        "qa".to_owned(),
        LiveTurn {
            turn: live_turn,
            last: Some(LastBlock::Thinking),
            prompt_offset: 0,
        },
    )]);
    let participants = vec![ready("m"), ready("dev"), agent("qa", Activity::Working)];
    let mut view = ChatView::new("w");
    view.rebuild(&view_input(&participants, &records, &live));
    let rows = view.blocks().to_vec();

    let sends: Vec<String> = rows
        .iter()
        .filter(|b| b.message_key == "r|m1")
        .filter_map(|b| match &b.kind {
            BlockKind::Group { summary, .. } => Some(summary.clone()),
            _ => None,
        })
        .collect();
    assert!(
        sends.iter().any(|s| s.contains("2 mensagens")),
        "os dois envios na bolha do maestro: {sends:?}"
    );
    let (keys, ongoing, _) = conversation(&rows, "c|r|m1");
    assert_eq!(keys, ["p|d1", "r|d1", "p|q1", "r|q1"], "{:?}", ids(&rows));
    assert!(ongoing, "o qa ainda não entregou");
    let block = rows.iter().find(|b| b.id == "c|r|m1").expect("bloco");
    assert_eq!((block.message_key.as_str(), block.depth), ("r|m1", 1));
    assert!(
        matches!(&block.kind, BlockKind::Conversation { live: Some(_), live_by: Some(by), .. } if by == "qa"),
        "ao vivo, o que o qa faz: {:?}",
        block.kind
    );
    for gone in ["h|d1", "h|q1"] {
        assert!(
            !rows.iter().any(|b| b.id == gone),
            "{gone}: dentro da troca"
        );
    }

    // Fechado, a troca continua na bolha do maestro, entregue.
    let mut records = records;
    records.push(ChatRecord::new(
        "qa",
        consulted("q1", "qa", 1_003.0, Some(Marker::Ok)),
    ));
    let mut view = ChatView::new("w");
    rebuild(
        &mut view,
        &[ready("m"), ready("dev"), ready("qa")],
        &records,
    );
    let (keys, ongoing, _) = conversation(view.blocks(), "c|r|m1");
    assert_eq!(keys, ["p|d1", "r|d1", "p|q1", "r|q1"]);
    assert!(!ongoing, "os dois entregaram");
}

/// O card do agente sem terminal (o `agy`) mostra a conversa dele inteira, como
/// o terminal do Claude mostra: o pedido que o maestro mandou, o pensamento e
/// os passos do turno, ao vivo e gravado. Na Geral o mesmo turno fica recolhido
/// na troca da bolha do maestro, e o card, que filtrava a Geral, ficava vazio.
#[test]
fn a_conversa_do_no_consultado_mostra_o_pedido_e_o_turno_inteiro() {
    let consulted = |id: &str, at_secs: f64, end| {
        let mut turn = talk_turn(id, Some("m"), at_secs, &["m"], "Feito.", end);
        let mut thought = ChatStep::new(ChatStep::THINKING, "Pensou");
        thought.output = Some("vou criar o arquivo".into());
        turn.parts.insert(0, ChatPart::Step(thought.clone()));
        turn.steps.insert(0, thought);
        turn
    };
    let records = vec![
        ChatRecord::new("m", acp_multi_send("m1", None, Some(Marker::Wait))),
        ChatRecord::new("dev", consulted("d1", 1_002.0, Some(Marker::Ok))),
    ];
    let mut live_turn = consulted("d2", 1_010.0, None);
    live_turn.reply_at = None;
    let live = BTreeMap::from([(
        "dev".to_owned(),
        LiveTurn {
            turn: live_turn,
            last: Some(LastBlock::Thinking),
            prompt_offset: 0,
        },
    )]);
    let participants = vec![ready("m"), agent("dev", Activity::Working), ready("qa")];
    let input = view_input(&participants, &records, &live);

    let mut bench = ChatView::new("w");
    bench.rebuild(&input);
    assert!(
        !bench.blocks().iter().any(|b| b.id == "h|d1"),
        "na Geral, o turno do dev mora na troca do maestro"
    );

    let mut card = ChatView::for_node("w", "dev");
    assert_eq!(card.topic(), "chat/w/dev");
    card.rebuild(&input);
    let rows = card.blocks();
    let shown: Vec<&str> = rows.iter().map(|b| b.id.as_str()).collect();
    for wanted in ["p|d1", "h|d1", "p|d2", "h|d2"] {
        assert!(shown.contains(&wanted), "{wanted} no card: {shown:?}");
    }
    assert!(
        !rows
            .iter()
            .any(|b| matches!(b.kind, BlockKind::Conversation { .. })),
        "o card não recolhe a troca: {shown:?}"
    );
    assert!(
        !rows.iter().any(|b| b.message_key.ends_with("m1")),
        "só os turnos do dev: {shown:?}"
    );
    let asked = rows.iter().find(|b| b.id == "p|d1").expect("pedido");
    assert!(
        matches!(&asked.kind, BlockKind::Prompt { from: Some(f), .. } if f == "deck/m"),
        "o pedido diz quem mandou: {:?}",
        asked.kind
    );
    assert!(
        rows.iter().any(|b| b.message_key == "r|d1"
            && matches!(&b.kind, BlockKind::Group { summary, .. } if summary.contains("ensou"))),
        "o pensamento e os passos do turno gravado: {shown:?}"
    );
}

// ===========================================================================
// O uso de uma skill (decisão 93)
// ===========================================================================

#[test]
fn a_ferramenta_skill_vira_passo_proprio_fora_da_capa() {
    let jsonl = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-24T23:13:27.000Z","message":{"content":"revisa"}}
{"type":"assistant","timestamp":"2026-08-24T23:13:28.000Z","message":{"content":[{"type":"tool_use","id":"t1","name":"Read","input":{"file_path":"/a/b.rs"}}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:29.000Z","message":{"content":[{"type":"tool_use","id":"t2","name":"Skill","input":{"skill":"revisao-de-pr"}}]}}
{"type":"assistant","timestamp":"2026-08-24T23:13:30.000Z","message":{"content":[{"type":"text","text":"Revisado."}]}}"#;
    let turns = transcript::parse(jsonl, &ctx());
    let step = &turns[0].steps[1];
    assert_eq!(step.glyph, ChatStep::SKILL);
    assert_eq!(step.text, "Usou a skill revisao-de-pr");
    assert_eq!(step.skill.as_deref(), Some("revisao-de-pr"));
    assert_eq!(step.tool_id.as_deref(), Some("t2"));

    let front = agent("front", Activity::Ready);
    let messages = vec![ChatMessage::reply(&front, turns[0].clone())];
    let rows = plain(&messages);
    let kinds: Vec<Value> = rows
        .iter()
        .map(|b| serde_json::to_value(b).unwrap()["kind"].clone())
        .collect();
    assert_eq!(
        kinds,
        [
            json!("header"),
            json!("group"),
            json!("skill"),
            json!("prose")
        ]
    );
    let skill = serde_json::to_value(&rows[2]).unwrap();
    assert_eq!(skill["name"], "revisao-de-pr");
    assert_eq!(skill["from"]["id"], "front");

    // Sem `input.skill`, é uma ferramenta como as outras.
    let blank = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-24T23:13:27.000Z","message":{"content":"x"}}
{"type":"assistant","timestamp":"2026-08-24T23:13:28.000Z","message":{"content":[{"type":"tool_use","name":"Skill","input":{}}]}}"#;
    let turns = transcript::parse(blank, &ctx());
    assert!(turns[0].steps[0].skill.is_none());
}

#[test]
fn aviso_de_skills_entra_pela_hora() {
    use super::notes::{ChatNote, NoteKind, SkillsAction, place};
    let front = agent("front", Activity::Ready);
    let messages = vec![
        ChatMessage::prompt(&front, "u1", "faz", at(1_000.0)),
        ChatMessage::prompt(&front, "u2", "mais", at(1_100.0)),
    ];
    let rows = plain(&messages);
    let note = |id: u64, secs: f64, node: Option<&str>| ChatNote {
        id,
        at: at(secs),
        kind: NoteKind::Skills {
            text: format!("aviso {id}"),
            action: SkillsAction::Added,
            skills: vec!["x".into()],
            node: node.map(str::to_owned),
        },
    };
    let notes = [
        note(1, 1_050.0, None),
        note(2, 1_200.0, Some("back")),
        note(3, 900.0, None),
    ];
    let placed = place(rows.clone(), &messages, &notes[..2], None);
    assert_eq!(ids(&placed), ["p|u1", "n|1", "p|u2", "n|2"]);
    // Na conversa de um nó, só os dele e os da bancada.
    let solo = place(rows.clone(), &messages, &notes[..2], Some("front"));
    assert_eq!(ids(&solo), ["p|u1", "n|1", "p|u2"]);
    // Mais velho que a janela carregada: fica de fora.
    let old = place(rows, &messages, &notes[2..], None);
    assert_eq!(ids(&old), ["p|u1", "p|u2"]);
}

/// O aviso da prévia fecha o turno em que o agente a abriu, e continua ali
/// enquanto a resposta cresce (decisão 152).
#[test]
fn aviso_da_previa_fecha_o_turno_de_quem_abriu() {
    use super::notes::{ChatNote, NoteKind, place};
    let front = agent("front", Activity::Working);
    let back = agent("back", Activity::Ready);
    let reply = |who: &ChatParticipant, id: &str, asked: f64, said: f64| {
        let mut turn = ChatTurn::new(id, "faz", at(asked), None);
        turn.reply_text = "feito".into();
        turn.parts = vec![ChatPart::Text("feito".into())];
        turn.reply_at = Some(at(said));
        ChatMessage::reply(who, turn)
    };
    let opened = |id: u64, secs: f64, node: &str| ChatNote {
        id,
        at: at(secs),
        kind: NoteKind::Preview {
            node: node.into(),
            tab: "preview:docs/plano.md".into(),
        },
    };
    // Só a primeira linha de cada mensagem interessa aqui.
    let order = |messages: &[ChatMessage], notes: &[ChatNote], solo: Option<&str>| {
        let placed = place(plain(messages), messages, notes, solo);
        let mut keys: Vec<String> = placed.into_iter().map(|b| b.message_key).collect();
        keys.dedup();
        keys
    };

    // O front abriu a prévia aos 1.020 e seguiu escrevendo: a resposta anda para
    // depois dela, e o aviso não sobe por isso.
    let asked = ChatMessage::prompt(&front, "f1", "faz", at(1_000.0));
    let note = [opened(1, 1_020.0, "front")];
    let started = [asked.clone()];
    assert_eq!(order(&started, &note, None), ["p|f1", "n|1"]);
    for said in [1_010.0, 1_090.0] {
        let messages = [asked.clone(), reply(&front, "f1", 1_000.0, said)];
        assert_eq!(order(&messages, &note, None), ["p|f1", "r|f1", "n|1"]);
    }

    // Com outro trabalhando junto e um pedido novo depois, ele fica no turno
    // de quem abriu.
    let messages = [
        asked.clone(),
        ChatMessage::prompt(&back, "b1", "faz", at(1_005.0)),
        reply(&front, "f1", 1_000.0, 1_030.0),
        ChatMessage::prompt(&front, "f2", "mais", at(1_060.0)),
        reply(&back, "b1", 1_005.0, 1_070.0),
    ];
    let notes = [opened(1, 1_020.0, "front"), opened(2, 1_065.0, "front")];
    assert_eq!(
        order(&messages, &notes, None),
        ["p|f1", "p|b1", "r|f1", "n|1", "p|f2", "n|2", "r|b1"]
    );

    // Quem não tem turno na conversa (um terminal comum) entra pela hora.
    let shell = [opened(3, 1_020.0, "sh")];
    assert_eq!(
        order(&messages, &shell, None),
        ["p|f1", "p|b1", "n|3", "r|f1", "p|f2", "r|b1"]
    );
    // Na conversa de um nó, só o que ele abriu.
    let both = [opened(1, 1_020.0, "front"), opened(4, 1_066.0, "back")];
    let own: Vec<ChatMessage> = messages
        .iter()
        .filter(|m| m.participant_id() == "back")
        .cloned()
        .collect();
    assert_eq!(order(&own, &both, Some("back")), ["p|b1", "r|b1", "n|4"]);
}

/// A capa do trecho diz os arquivos da bancada que ele editou (decisão 94):
/// só edição, dentro da raiz, relativa a ela, somada por arquivo na ordem do
/// primeiro toque.
#[test]
fn capa_lista_os_arquivos_editados() {
    let step = |glyph: &str, path: &str, diff: &[&str]| {
        let mut s = ChatStep::new(glyph, "x");
        s.path = Some(path.into());
        s.diff = Some(diff.iter().map(|l| (*l).to_owned()).collect());
        s
    };
    let mut failed = step("±", "/repo/falhou.ts", &["+x"]);
    failed.is_error = true;
    let steps = [
        step("±", "/repo/src/b.ts", &["+1", "+2", "-3"]),
        step("→", "/repo/src/lido.ts", &[]),
        step("±", "/repo/src/a.ts", &["+1"]),
        step("±", "/fora/c.ts", &["+1"]),
        failed,
        step("±", "/repo/src/b.ts", &["-1"]),
    ];
    let refs: Vec<&ChatStep> = steps.iter().collect();
    let files = blocks::edited_files(&refs, &["/repo".to_owned()]);
    let got: Vec<(&str, usize, usize)> = files
        .iter()
        .map(|f| (f.path.as_str(), f.added, f.removed))
        .collect();
    assert_eq!(got, [("src/b.ts", 2, 2), ("src/a.ts", 1, 0)]);
    assert!(blocks::edited_files(&refs, &[]).is_empty());
    // O agente escreve o caminho real (/private/var) e a bancada foi dada
    // pelo link (/var): a raiz real também conta.
    let real = [step("±", "/private/var/r/x.ts", &["+1"])];
    let real: Vec<&ChatStep> = real.iter().collect();
    let both = ["/var/r".to_owned(), "/private/var/r".to_owned()];
    assert_eq!(blocks::edited_files(&real, &both)[0].path, "x.ts");

    let rows = build_blocks(
        &[ChatMessage::reply(
            &agent("front", Activity::Ready),
            block_turn(),
        )],
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    );
    let group = rows.iter().find(|b| b.id == "g|u1|3").unwrap();
    let value = serde_json::to_value(group).unwrap();
    assert_eq!(
        value["files"],
        json!([{"path": "app/a.swift", "added": 1, "removed": 1}])
    );
    // Trecho sem edição não leva o campo.
    let plain_group = build_blocks(
        &[ChatMessage::reply(
            &agent("front", Activity::Ready),
            group_turn(),
        )],
        &BTreeMap::new(),
        &[],
        &BTreeSet::new(),
        &BTreeMap::new(),
    );
    let first = plain_group.iter().find(|b| b.id.starts_with("g|")).unwrap();
    assert!(serde_json::to_value(first).unwrap().get("files").is_none());
}

/// A leitura a partir de um byte pega só as linhas inteiras: a que ainda está
/// sendo escrita fica para a próxima, que começa nela.
#[test]
fn leitura_do_fim_deixa_a_linha_pela_metade_para_depois() {
    let dir = temp();
    let mut history = ChatHistory::new(dir.path().to_path_buf(), utc);
    history.append(&turn_record("front", 1), "w");
    let file = dir.path().join("w").join(super::store::CURRENT_NAME);
    let first = std::fs::metadata(&file).expect("arquivo").len();
    history.append(&turn_record("front", 2), "w");
    let whole = std::fs::read_to_string(&file).expect("lê");
    let half = &whole[first as usize..whole.len() - 10];
    std::fs::write(&file, format!("{}{half}", &whole[..first as usize])).expect("grava");

    let (records, next) = read_from(&file, 0).expect("abre");
    assert_eq!(records.len(), 1);
    assert_eq!(next, first, "para no fim da última linha inteira");
    std::fs::write(&file, &whole).expect("grava");
    let (records, next) = read_from(&file, next).expect("abre");
    assert_eq!(
        records
            .iter()
            .map(|r| r.turn.id.as_str())
            .collect::<Vec<_>>(),
        ["u2"]
    );
    assert_eq!(next, whole.len() as u64);
    assert!(read_from(&dir.path().join("nada.jsonl"), 0).is_none());
}

/// A mensagem de um agente sem o `egeon send` de origem gravado cai na troca
/// de onde o remetente estava, e não solta na linha do tempo: o turno do maestro
/// vinha de você, então a bolha dele acolhe, e a volta que só manda a próxima
/// rodada some da linha do tempo.
#[test]
fn mensagem_sem_envio_gravado_entra_na_troca_de_quem_mandou() {
    let thread = talk_thread(vec![
        (
            "maestro",
            talk_turn(
                "m1",
                None,
                1_000.0,
                &[],
                "Mandei ao back.",
                Some(Marker::Wait),
            ),
        ),
        (
            "back",
            talk_turn(
                "b1",
                Some("maestro"),
                1_010.0,
                &[],
                "Feito.",
                Some(Marker::Ok),
            ),
        ),
        (
            "maestro",
            talk_turn(
                "m2",
                Some("back"),
                1_020.0,
                &[],
                "Próxima rodada.",
                Some(Marker::Wait),
            ),
        ),
    ]);
    let talks = super::talk::talks(&thread, &BTreeMap::new());
    let index = |key: &str| thread.iter().position(|m| m.key() == key).unwrap();
    let talk = talks.member_of[&index("p|b1")];
    assert!(
        talks.talks[talk].host.is_some(),
        "a bolha do maestro acolhe"
    );
    assert_eq!(talks.member_of.get(&index("p|m2")), Some(&talk));
    assert!(talks.hidden.contains(&index("r|m2")));
}

/// Um comando com vários `egeon send` vira um envio por vizinho na thread:
/// gravado como envio só ao primeiro, a resposta dos outros caía solta.
#[test]
fn comando_com_varios_envios_vira_um_envio_por_vizinho() {
    let command =
        "egeon send deck/web <<'MB'\\nTela.\\nMB\\negeon send deck/back <<'MB'\\nAPI.\\nMB";
    let jsonl = [
        r#"{"type":"user","uuid":"u1","timestamp":"2026-08-24T23:13:27.000Z","message":{"content":"manda"}}"#.to_owned(),
        format!(
            r#"{{"type":"assistant","uuid":"a1","timestamp":"2026-08-24T23:13:28.000Z","message":{{"content":[{{"type":"tool_use","id":"t1","name":"Bash","input":{{"command":"{command}"}}}}]}}}}"#
        ),
    ]
    .join("\n");
    let mut turn = transcript::parse(&jsonl, &ctx()).remove(0);
    turn.split_sends();
    let sends: Vec<_> = turn
        .steps
        .iter()
        .map(|s| (s.send_to.clone(), s.detail.clone()))
        .collect();
    assert_eq!(
        sends,
        vec![
            (Some("deck/web".into()), Some("Tela.".into())),
            (Some("deck/back".into()), Some("API.".into())),
        ]
    );
    let one = "egeon send deck/web <<'MB'\\nTela.\\nMB";
    let jsonl = jsonl.replace(command, one);
    let turn = transcript::parse(&jsonl, &ctx()).remove(0);
    assert_eq!(turn.steps[0].send_to.as_deref(), Some("deck/web"));
}
