//! O nó de agente que fala ACP, pelo socket: o teste faz o papel do `agy acp`
//! do outro lado dos canos ([`FakePipes`](crate::runtime::fakes::FakePipes)).

use std::time::Duration;

use serde_json::{Value, json};

use super::{Harness, TempHome, eventually, saved_eventually};
use crate::ports::pipe::{PipeEvent, PipeExit};
use crate::ports::voice::VoiceOrder;

const BENCH: &str = "1a2b3c4d";

async fn start(project: &TempHome) -> Harness {
    Harness::start_with_files(&[("workbenches.json", benches(project))]).await
}

fn benches(project: &TempHome) -> String {
    let benches = json!([{
        "id": BENCH, "name": "deck", "path": project.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "agy", "agent": "antigravity",
                   "prompt": "você revisa o core"}],
        "tabOrder": 0, "tabActive": true
    }]);
    benches.to_string()
}

/// O que o core já escreveu no stdin do agente.
async fn written(h: &Harness, count: usize) -> Vec<Value> {
    let pipes = h.pipes.clone();
    for _ in 0..500 {
        let lines = pipes.lines(0);
        if lines.len() >= count {
            return lines;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    panic!("o core não escreveu {count} linhas: {:?}", pipes.lines(0));
}

async fn agent_says(h: &Harness, message: Value) {
    let mut line = message.to_string().into_bytes();
    line.push(b'\n');
    h.pipes
        .events(0)
        .send(PipeEvent::Stdout(line))
        .await
        .unwrap();
}

fn update(update: Value) -> Value {
    json!({"jsonrpc": "2.0", "method": "session/update",
           "params": {"sessionId": "s1", "update": update}})
}

/// Sobe o nó e abre a conversa: o `initialize` e o `session/new` com o papel.
async fn opened(h: &Harness) -> Vec<Value> {
    opened_with(h, json!({"sessionId": "s1"})).await
}

/// Como [`opened`], com a resposta do `session/new` que o teste quer.
async fn opened_with(h: &Harness, setup: Value) -> Vec<Value> {
    let pipes = h.pipes.clone();
    eventually(|| {
        let pipes = pipes.clone();
        async move { pipes.count() == 1 }
    })
    .await;
    let lines = written(h, 1).await;
    assert_eq!(lines[0]["method"], "initialize");
    agent_says(
        h,
        json!({"jsonrpc": "2.0", "id": lines[0]["id"], "result": {
            "protocolVersion": 1,
            "agentCapabilities": {"loadSession": true,
                "sessionCapabilities": {"resume": {}},
                "_meta": {"antigravity": {"systemPrompt": {"append": true}}}},
            "authMethods": [{"id": "oauth-personal", "name": "Log in with Google"}]}}),
    )
    .await;
    let lines = written(h, 2).await;
    assert_eq!(lines[1]["method"], "session/new");
    agent_says(
        h,
        json!({"jsonrpc": "2.0", "id": lines[1]["id"], "result": setup}),
    )
    .await;
    lines
}

async fn prompt(h: &Harness, text: &str) {
    let (status, body) = h.post("/message?target=deck/agy", text).await;
    assert_eq!(status, 200, "{body}");
}

/// O papel vai no `_meta` do `session/new`, sem gastar turno; a conversa fica
/// gravada no nó; a mensagem vira `session/prompt`; o turno ao vivo e o
/// fechado chegam ao chat, e o marcador do fim do turno vale.
#[tokio::test]
async fn no_acp_abre_a_conversa_entrega_e_grava_o_turno() {
    let project = TempHome::new();
    let h = start(&project).await;
    let lines = opened(&h).await;
    let spec_args = h.pipes.spawned.lock().unwrap()[0].spec.args.clone();
    assert_eq!(spec_args, ["acp"]);
    let meta = &lines[1]["params"]["_meta"]["antigravity"]["systemPrompt"]["append"];
    assert!(
        meta.as_str()
            .is_some_and(|t| t.contains("você revisa o core")),
        "{meta}"
    );

    let data = h._home.0.join("data");
    eventually(|| {
        let data = data.clone();
        async move {
            std::fs::read_to_string(data.join("workbenches.json"))
                .is_ok_and(|t| t.contains("\"conversationId\": \"s1\""))
        }
    })
    .await;

    // A vista do nó: sem tela, com a conexão pronta.
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": format!("workbench/{BENCH}/nodes")}))
        .await;
    let nodes = ui
        .until(|v| v["topic"] == format!("workbench/{BENCH}/nodes") && v["nodes"].is_array())
        .await;
    let node = &nodes["nodes"][0];
    assert_eq!(node["transport"], "acp", "{node}");
    assert_eq!(node["acp"]["state"], "ready", "{node}");
    assert!(node.get("screen").is_none(), "{node}");

    prompt(&h, "olha o core").await;
    let lines = written(&h, 3).await;
    assert_eq!(lines[2]["method"], "session/prompt");
    assert_eq!(lines[2]["params"]["prompt"][0]["text"], "olha o core");

    agent_says(
        &h,
        update(
            json!({"sessionUpdate": "tool_call", "toolCallId": "c1", "name": "run_command",
            "kind": "execute", "status": "completed", "title": "ls",
            "rawInput": {"CommandLine": "ls"},
            "rawOutput": {"output": "a.rs\r\n", "exit_code": 0}}),
        ),
    )
    .await;
    agent_says(
        &h,
        update(json!({"sessionUpdate": "agent_message_chunk",
            "content": {"type": "text", "text": "tudo certo\n[[ED:ok]]"}})),
    )
    .await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn"}}),
    )
    .await;

    let chat = data.join("workbenches").join(BENCH).join("chat.jsonl");
    eventually(|| {
        let chat = chat.clone();
        async move {
            std::fs::read_to_string(&chat)
                .is_ok_and(|t| t.contains("tudo certo") && t.contains("olha o core"))
        }
    })
    .await;
    let text = std::fs::read_to_string(&chat).unwrap();
    assert!(text.contains("\"glyph\":\"$\""), "{text}");

    let (status, body) = h.get("/peek?target=deck/agy&lines=5").await;
    assert_eq!(status, 200, "{body}");
    assert!(body["lines"].to_string().contains("tudo certo"), "{body}");

    // Sem turno não há o que interromper.
    ui.send(json!({"id": 2, "cmd": "node_cancel", "workbench": BENCH, "node": "agy"}))
        .await;
    assert_eq!(ui.reply(2).await["error"], "não há turno em curso");
    h.stop().await.unwrap();
}

/// O pedido de permissão do agente entra na mesa de hoje (sem "sempre"), a
/// resposta pela rota volta ao agente como a opção escolhida, e o turno segue
/// até o fim (o e2e real do `agy` pede este caminho inteiro).
#[tokio::test]
async fn permissao_do_acp_passa_pela_mesa_e_volta_ao_agente() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened(&h).await;
    prompt(&h, "roda o teste").await;
    let lines = written(&h, 3).await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": "1", "method": "session/request_permission",
            "params": {"sessionId": "s1",
                "toolCall": {"toolCallId": "c9", "name": "run_command", "kind": "execute",
                    "title": "cargo test", "status": "pending",
                    "rawInput": {"CommandLine": "cargo test"},
                    "args": {"CommandLine": "cargo test", "toolSummary": "roda os testes"}},
                "options": [{"optionId": "allow", "name": "Allow", "kind": "allow_once"},
                            {"optionId": "deny", "name": "Deny", "kind": "reject_once"}]}}),
    )
    .await;
    let mut open = Value::Null;
    for _ in 0..200 {
        let (_, body) = h.get("/permissions").await;
        if body["open"].as_array().is_some_and(|a| !a.is_empty()) {
            open = body["open"][0].clone();
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert_eq!(open["tool"], "run_command", "{open}");
    assert_eq!(open["summary"], "cargo test", "{open}");
    assert_eq!(open["detail"], "roda os testes", "{open}");
    assert_eq!(open["always"], false, "{open}");
    let id = open["id"].as_str().unwrap().to_owned();
    let (status, body) = h
        .post(&format!("/permission/answer?id={id}&answer=allow"), "")
        .await;
    assert_eq!(status, 200, "{body}");
    let lines = written(&h, lines.len() + 1).await;
    let answer = lines.last().unwrap();
    assert_eq!(answer["id"], "1", "{answer}");
    assert_eq!(answer["result"]["outcome"]["optionId"], "allow", "{answer}");

    // Depois do allow o turno continua: o comando acaba, o agente fala e
    // responde o prompt; o card sai de "precisa de você" e volta a pronto.
    agent_says(
        &h,
        update(
            json!({"sessionUpdate": "tool_call_update", "toolCallId": "c9",
            "name": "run_command", "status": "completed",
            "rawOutput": {"output": "ok\n", "exit_code": 0}}),
        ),
    )
    .await;
    agent_says(
        &h,
        update(json!({"sessionUpdate": "agent_message_chunk",
            "content": {"type": "text", "text": "testes passaram\n[[ED:ok]]"}})),
    )
    .await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn"}}),
    )
    .await;
    let mut chat = Value::Null;
    for _ in 0..300 {
        let (_, body) = h.get("/chat?target=deck&focus=agy").await;
        let me = body["participants"]
            .as_array()
            .and_then(|p| p.iter().find(|p| p["id"] == "agy"))
            .cloned()
            .unwrap_or_default();
        chat = body;
        if me["activity"] == "ready" {
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    let reply = chat["messages"]
        .as_array()
        .and_then(|m| m.iter().find(|m| m["kind"] == "reply"))
        .cloned()
        .unwrap_or_default();
    assert!(
        reply["text"]
            .as_str()
            .is_some_and(|t| t.contains("testes passaram")),
        "{chat}"
    );
    assert_eq!(reply["steps"], json!(["$ cargo test"]), "{reply}");
    let me = chat["participants"]
        .as_array()
        .and_then(|p| p.iter().find(|p| p["id"] == "agy"))
        .cloned()
        .unwrap_or_default();
    assert_eq!(me["activity"], "ready", "{chat}");

    // Interromper manda o `session/cancel` sem matar o agente.
    prompt(&h, "roda de novo").await;
    let lines = written(&h, lines.len() + 1).await;
    assert_eq!(lines.last().unwrap()["method"], "session/prompt");
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "node_cancel", "workbench": BENCH, "node": "agy"}))
        .await;
    assert_eq!(ui.reply(1).await["ok"], true);
    let lines = written(&h, lines.len() + 1).await;
    assert_eq!(lines.last().unwrap()["method"], "session/cancel");
    assert!(
        h.pipes.spawned.lock().unwrap()[0]
            .signals
            .lock()
            .unwrap()
            .is_empty()
    );
    h.stop().await.unwrap();
}

/// A `ask_question` que fica aberta no fim do turno vira pergunta na mesa; a
/// escolha vai ao agente como o prompt seguinte.
#[tokio::test]
async fn pergunta_do_agy_vira_botao_e_a_escolha_o_proximo_prompt() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened(&h).await;
    prompt(&h, "escolhe").await;
    let lines = written(&h, 3).await;
    agent_says(
        &h,
        update(
            json!({"sessionUpdate": "tool_call", "toolCallId": "q1", "name": "ask_question",
            "kind": "other", "status": "pending", "title": "Run ask_question",
            "rawInput": {"questions": [{"is_multi_select": false,
                "options": ["Maçã", "Pera"], "question": "Qual fruta?"}]}}),
        ),
    )
    .await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn"}}),
    )
    .await;
    let mut open = Value::Null;
    for _ in 0..200 {
        let (_, body) = h.get("/permissions").await;
        if body["open"].as_array().is_some_and(|a| !a.is_empty()) {
            open = body["open"][0].clone();
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert_eq!(open["tool"], "ask_question", "{open}");
    assert_eq!(
        open["questions"][0]["options"],
        json!(["Maçã", "Pera"]),
        "{open}"
    );
    let id = open["id"].as_str().unwrap().to_owned();
    let (status, body) = h
        .post(&format!("/permission/answer?id={id}&choice=Pera"), "")
        .await;
    assert_eq!(status, 200, "{body}");
    let lines = written(&h, 4).await;
    assert_eq!(lines[3]["method"], "session/prompt", "{:?}", lines[3]);
    assert_eq!(
        lines[3]["params"]["prompt"][0]["text"],
        "Qual fruta? → Pera"
    );
    h.stop().await.unwrap();
}

/// O agente que cai deixa o nó em `exited`, com o fim do log como o porquê.
#[tokio::test]
async fn agente_que_cai_diz_por_que() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened(&h).await;
    let events = h.pipes.events(0);
    events
        .send(PipeEvent::Stderr(b"erro: sem login\n".to_vec()))
        .await
        .unwrap();
    events
        .send(PipeEvent::Exited(PipeExit::Code(1)))
        .await
        .unwrap();
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": format!("workbench/{BENCH}/nodes")}))
        .await;
    let mut node = Value::Null;
    for _ in 0..20 {
        let nodes = ui
            .until(|v| v["topic"] == format!("workbench/{BENCH}/nodes") && v["nodes"].is_array())
            .await;
        node = nodes["nodes"][0].clone();
        if node["acp"]["state"] == "exited" {
            break;
        }
    }
    assert_eq!(node["acp"]["state"], "exited", "{node}");
    assert_eq!(node["acp"]["detail"], "erro: sem login", "{node}");
    assert_eq!(node["alive"], false, "{node}");
    h.stop().await.unwrap();
}

async fn open_permission(h: &Harness, options: Value) -> String {
    agent_says(
        h,
        json!({"jsonrpc": "2.0", "id": "7", "method": "session/request_permission",
            "params": {"sessionId": "s1",
                "toolCall": {"toolCallId": "c7", "name": "run_command", "kind": "execute",
                    "status": "pending", "rawInput": {"CommandLine": "rm -rf build"}},
                "options": options}}),
    )
    .await;
    for _ in 0..200 {
        let (_, body) = h.get("/permissions").await;
        if let Some(id) = body["open"][0]["id"].as_str() {
            return id.to_owned();
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    panic!("o pedido não chegou à mesa");
}

/// Negar um pedido que não traz opção de recusa responde `cancelled`: o
/// agente não fica esperando para sempre.
#[tokio::test]
async fn negar_sem_opcao_de_recusa_responde_cancelado() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened(&h).await;
    prompt(&h, "apaga").await;
    let lines = written(&h, 3).await;
    let id = open_permission(
        &h,
        json!([{"optionId": "allow", "name": "Allow", "kind": "allow_once"}]),
    )
    .await;
    let (status, body) = h
        .post(&format!("/permission/answer?id={id}&answer=deny"), "")
        .await;
    assert_eq!(status, 200, "{body}");
    let lines = written(&h, lines.len() + 1).await;
    let answer = lines.last().unwrap();
    assert_eq!(answer["id"], "7", "{answer}");
    assert_eq!(
        answer["result"]["outcome"]["outcome"], "cancelled",
        "{answer}"
    );
    h.stop().await.unwrap();
}

/// O agente que morre parado não recebe a mensagem seguinte: ela fica na fila
/// até a conversa abrir de novo.
#[tokio::test]
async fn agente_morto_nao_recebe_a_fila() {
    let project = TempHome::new();
    let h = start(&project).await;
    let lines = opened(&h).await;
    // O `Start` já valeu: a conversa ficou gravada no nó.
    let data = h._home.0.join("data");
    eventually(|| {
        let data = data.clone();
        async move {
            std::fs::read_to_string(data.join("workbenches.json"))
                .is_ok_and(|t| t.contains("\"conversationId\": \"s1\""))
        }
    })
    .await;
    h.pipes
        .events(0)
        .send(PipeEvent::Exited(PipeExit::Code(1)))
        .await
        .unwrap();
    prompt(&h, "ainda está aí?").await;
    tokio::time::sleep(Duration::from_millis(700)).await;
    assert_eq!(
        h.pipes.lines(0).len(),
        lines.len(),
        "{:?}",
        h.pipes.lines(0)
    );
    h.stop().await.unwrap();
}

/// Os seletores como o `agy` 1.5.24 os manda, com a família e o nível pedidos.
fn selectors(model: &str, effort: &str) -> Value {
    json!([
        {"id": "model", "name": "Model", "category": "model", "type": "select",
         "currentValue": model, "options": [
            {"value": "gemini-4-neon", "name": "Gemini 4 Neon"},
            {"value": "gemini-pro-orchestrator", "name": "Orchestrator (Carbon)"},
            {"value": "claude-opus-5-5", "name": "Claude Opus 5.5"}]},
        {"id": "thought_level", "name": "Thinking Level", "category": "thought_level",
         "type": "select", "currentValue": effort, "options": [
            {"value": "low", "name": "Low"}, {"value": "medium", "name": "Medium"},
            {"value": "high", "name": "High"}, {"value": "xhigh", "name": "Extra"}]}
    ])
}

fn session_setup() -> Value {
    json!({"sessionId": "s1",
        "models": {"currentModelId": "gemini-4-neon-high", "availableModels": [
            {"modelId": "gemini-4-neon-low", "name": "Gemini 4 Neon (Low)"},
            {"modelId": "gemini-4-neon-medium", "name": "Gemini 4 Neon (Medium)"},
            {"modelId": "gemini-4-neon-high", "name": "Gemini 4 Neon (High)"},
            {"modelId": "gemini-4-neon-xhigh", "name": "Gemini 4 Neon (XHigh)"},
            {"modelId": "gemini-pro-orchestrator", "name": "Orchestrator (Carbon)"},
            {"modelId": "claude-opus-5-5-low", "name": "Claude Opus 5.5 (Low)"},
            {"modelId": "claude-opus-5-5-medium", "name": "Claude Opus 5.5 (Medium)"},
            {"modelId": "claude-opus-5-5-high", "name": "Claude Opus 5.5 (High)"}]},
        "configOptions": selectors("gemini-4-neon", "high")})
}

/// O cabeçalho do nó ACP: o menu são as famílias do agente, o dial os níveis
/// da escolhida e o medidor o `usage_update`. Trocar modelo e esforço vira
/// `session/set_config_option` na conversa aberta, sem outro processo, e a
/// escolha fica gravada no nó.
#[tokio::test]
async fn modelo_e_esforco_trocam_na_conversa_sem_reiniciar() {
    let project = TempHome::new();
    let h = start(&project).await;
    let mut ui = h.ui().await;
    let topic = format!("node/{BENCH}/agy");
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": topic}))
        .await;
    opened_with(&h, session_setup()).await;
    agent_says(
        &h,
        update(json!({"sessionUpdate": "usage_update", "used": 9204, "size": 1_048_576})),
    )
    .await;
    let state = ui
        .until(|v| v["topic"] == topic && v["agent"]["context"]["used"] == 9204)
        .await;
    let agent = &state["agent"];
    assert_eq!(agent["context"]["window"], 1_048_576, "{agent}");
    assert_eq!(agent["model_title"], "Gemini 4 Neon", "{agent}");
    assert!(
        agent["effort_hint"]
            .as_str()
            .is_some_and(|h| h.contains("vale já, na mesma conversa")),
        "{agent}"
    );
    let models: Vec<&Value> = agent["models"]
        .as_array()
        .unwrap()
        .iter()
        .map(|m| &m["value"])
        .collect();
    assert_eq!(
        models,
        [
            &json!("gemini-4-neon"),
            &json!("gemini-pro-orchestrator"),
            &json!("claude-opus-5-5")
        ]
    );
    assert_eq!(agent["models"][0]["selected"], true, "{agent}");
    assert_eq!(agent["offers_effort"], true, "{agent}");
    assert_eq!(
        agent["dial"]["levels"],
        json!(["low", "medium", "high", "xhigh"])
    );
    // Em auto, a barra mostra o nível que o agente diz usar.
    assert_eq!(agent["dial"]["auto"], true, "{agent}");
    assert_eq!(agent["dial"]["index"], 2, "{agent}");

    let before = h.pipes.lines(0).len();
    ui.send(
        json!({"id": 2, "cmd": "set_node", "workbench": BENCH, "node": "agy",
                   "model": "claude-opus-5-5"}),
    )
    .await;
    assert_eq!(ui.reply(2).await["ok"], true);
    let lines = written(&h, before + 1).await;
    let set = &lines[before];
    assert_eq!(set["method"], "session/set_config_option", "{set}");
    assert_eq!(set["params"]["configId"], "model");
    assert_eq!(set["params"]["value"], "claude-opus-5-5");
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": set["id"],
               "result": {"configOptions": selectors("claude-opus-5-5", "high")}}),
    )
    .await;
    let state = ui
        .until(|v| v["topic"] == topic && v["agent"]["model_title"] == "Claude Opus 5.5")
        .await;
    assert_eq!(
        state["agent"]["dial"]["levels"],
        json!(["low", "medium", "high"])
    );
    saved_eventually(&h, |v| v[0]["nodes"][0]["model"] == "claude-opus-5-5").await;

    ui.send(json!({"id": 3, "cmd": "effort_move", "workbench": BENCH, "node": "agy", "index": 0}))
        .await;
    assert_eq!(ui.reply(3).await["ok"], true);
    ui.send(json!({"id": 4, "cmd": "effort_settle", "workbench": BENCH, "node": "agy"}))
        .await;
    assert_eq!(ui.reply(4).await["ok"], true);
    let lines = written(&h, before + 2).await;
    let set = &lines[before + 1];
    assert_eq!(set["params"]["configId"], "thought_level", "{set}");
    assert_eq!(set["params"]["value"], "low");
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": set["id"],
               "result": {"configOptions": selectors("claude-opus-5-5", "low")}}),
    )
    .await;
    saved_eventually(&h, |v| v[0]["nodes"][0]["effort"] == "low").await;
    let state = ui
        .until(|v| {
            v["topic"] == topic
                && v["agent"]["dial"]["label"] != Value::Null
                && v["agent"]["dial"]["auto"] == false
                && v["agent"]["dial"]["pending"] == false
        })
        .await;
    assert_eq!(state["agent"]["dial"]["index"], 0, "{state}");

    // Nenhum processo novo: a conversa é a mesma.
    tokio::time::sleep(Duration::from_millis(300)).await;
    assert_eq!(h.pipes.count(), 1);
    assert_eq!(h.pipes.lines(0).len(), before + 2, "{:?}", h.pipes.lines(0));
    h.stop().await.unwrap();
}

/// Nó que sobe com modelo e esforço gravados leva a conversa até eles, um
/// seletor de cada vez; o esforço que o agente recusa não é pedido de novo.
#[tokio::test]
async fn a_escolha_gravada_vale_ao_retomar() {
    let project = TempHome::new();
    let benches = json!([{
        "id": BENCH, "name": "deck", "path": project.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "agy", "agent": "antigravity",
                   "model": "claude-opus-5-5", "effort": "medium"}],
        "tabOrder": 0, "tabActive": true
    }]);
    let h = Harness::start_with_files(&[("workbenches.json", benches.to_string())]).await;
    opened_with(&h, session_setup()).await;
    let lines = written(&h, 3).await;
    assert_eq!(lines[2]["params"]["configId"], "model", "{}", lines[2]);
    assert_eq!(lines[2]["params"]["value"], "claude-opus-5-5");
    // O esforço espera a família responder.
    tokio::time::sleep(Duration::from_millis(200)).await;
    assert_eq!(h.pipes.lines(0).len(), 3);
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"],
               "result": {"configOptions": selectors("claude-opus-5-5", "high")}}),
    )
    .await;
    let lines = written(&h, 4).await;
    assert_eq!(lines[3]["params"]["configId"], "thought_level");
    assert_eq!(lines[3]["params"]["value"], "medium");
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[3]["id"],
               "error": {"code": -32602, "message": "nível inválido"}}),
    )
    .await;
    tokio::time::sleep(Duration::from_millis(300)).await;
    assert_eq!(h.pipes.lines(0).len(), 4, "{:?}", h.pipes.lines(0));
    h.stop().await.unwrap();
}

/// Os seletores com o de modo, como o `agy` 1.5.24 o manda.
fn with_mode(mode: &str) -> Value {
    let mut all = selectors("gemini-4-neon", "high");
    if let Some(list) = all.as_array_mut() {
        list.push(
            json!({"id": "mode", "name": "Mode", "category": "mode", "type": "select",
            "currentValue": mode, "options": [
                {"value": "default", "name": "Default",
                 "description": "Ask before edits and commands, per your permission settings."},
                {"value": "accept-edits", "name": "Accept edits",
                 "description": "Approve file edits in the workspace without asking."},
                {"value": "plan", "name": "Plan",
                 "description": "Plan carefully before executing a task."}]}),
        );
    }
    all
}

/// O modo do nó ACP: o gravado vale ao abrir, o seletor do cabeçalho lista os
/// modos do agente com a descrição de cada um, e trocar vira
/// `set_config_option` na mesma conversa. O modo que o agente troca sozinho
/// aparece no seletor.
#[tokio::test]
async fn o_modo_vale_ao_abrir_e_troca_na_mesma_conversa() {
    let project = TempHome::new();
    let benches = json!([{
        "id": BENCH, "name": "deck", "path": project.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "agy", "agent": "antigravity",
                   "mode": "accept-edits"}],
        "tabOrder": 0, "tabActive": true
    }]);
    let h = Harness::start_with_files(&[("workbenches.json", benches.to_string())]).await;
    let mut ui = h.ui().await;
    let topic = format!("node/{BENCH}/agy");
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": topic}))
        .await;
    let mut setup = session_setup();
    setup["configOptions"] = with_mode("default");
    opened_with(&h, setup).await;
    let lines = written(&h, 3).await;
    assert_eq!(
        lines[2]["method"], "session/set_config_option",
        "{}",
        lines[2]
    );
    assert_eq!(lines[2]["params"]["configId"], "mode");
    assert_eq!(lines[2]["params"]["value"], "accept-edits");
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"],
               "result": {"configOptions": with_mode("accept-edits")}}),
    )
    .await;
    let state = ui
        .until(|v| v["topic"] == topic && v["agent"]["modes"][1]["selected"] == true)
        .await;
    let agent = &state["agent"];
    let modes: Vec<&str> = agent["modes"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|m| m["value"].as_str())
        .collect();
    assert_eq!(modes, ["default", "accept-edits", "plan"], "{agent}");
    assert_eq!(agent["modes"][1]["label"], "Accept edits");
    assert!(
        agent["modes"][0]["description"]
            .as_str()
            .is_some_and(|d| d.contains("Ask before")),
        "{agent}"
    );
    assert!(
        agent["mode_hint"]
            .as_str()
            .is_some_and(|h| h.contains("Accept edits") && h.contains("mesma conversa")),
        "{agent}"
    );

    ui.send(
        json!({"id": 2, "cmd": "set_node", "workbench": BENCH, "node": "agy",
                   "mode": "plan"}),
    )
    .await;
    assert_eq!(ui.reply(2).await["ok"], true);
    let lines = written(&h, 4).await;
    assert_eq!(lines[3]["params"]["configId"], "mode", "{}", lines[3]);
    assert_eq!(lines[3]["params"]["value"], "plan");
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[3]["id"],
               "result": {"configOptions": with_mode("plan")}}),
    )
    .await;
    saved_eventually(&h, |v| v[0]["nodes"][0]["mode"] == "plan").await;

    // O agente sai do plano sozinho: o seletor acompanha.
    agent_says(
        &h,
        update(json!({"sessionUpdate": "current_mode_update", "currentModeId": "default"})),
    )
    .await;
    ui.until(|v| v["topic"] == topic && v["agent"]["modes"][0]["selected"] == true)
        .await;

    tokio::time::sleep(Duration::from_millis(300)).await;
    assert_eq!(h.pipes.count(), 1, "trocar o modo não reinicia");
    assert_eq!(h.pipes.lines(0).len(), 4, "{:?}", h.pipes.lines(0));
    h.stop().await.unwrap();
}

/// Proposta 75: a conversa aberta deixa o catálogo do binário guardado no
/// flavor, para o maestro escolher modelo e esforço de um nó que ainda vai subir.
#[tokio::test]
async fn a_conversa_guarda_o_catalogo_para_o_maestro() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened_with(&h, session_setup()).await;
    let found = || {
        walk(&h._home.0)
            .into_iter()
            .find(|p| p.ends_with("acp-models/agy.json"))
    };
    eventually(|| {
        let hit = found().is_some();
        async move { hit }
    })
    .await;
    let file = found().unwrap();
    let saved: Value = serde_json::from_str(&std::fs::read_to_string(&file).unwrap()).unwrap();
    let ids: Vec<&str> = saved["models"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|m| m["id"].as_str())
        .collect();
    assert!(ids.contains(&"gemini-4-neon"), "{saved}");
    h.stop().await.unwrap();
}

fn walk(dir: &std::path::Path) -> Vec<std::path::PathBuf> {
    let mut out = Vec::new();
    for entry in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let path = entry.path();
        if path.is_dir() {
            out.extend(walk(&path));
        } else {
            out.push(path);
        }
    }
    out
}

/// O fim do prompt traz o consumo, que entra no registro da bancada; os
/// comandos anunciados viram a lista do `/` do composer; o `/compact`, que
/// não responde, fica no chat como "Conversa compactada".
#[tokio::test]
async fn consumo_comandos_e_compactacao() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened_with(&h, session_setup()).await;
    agent_says(
        &h,
        update(
            json!({"sessionUpdate": "available_commands_update", "availableCommands": [
            {"name": "goal", "description": "Run until the goal is done."},
            {"name": "compact", "description": "Compact the conversation now."}]}),
        ),
    )
    .await;
    let mut ui = h.ui().await;
    let mut items = Value::Null;
    for id in 1..200 {
        ui.send(json!({"id": id, "cmd": "chat_complete", "workbench": BENCH,
                       "text": "/co", "caret": 3, "to": "agy"}))
            .await;
        let reply = ui.reply(id).await;
        if reply["items"].as_array().is_some_and(|a| !a.is_empty()) {
            items = reply["items"].clone();
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert_eq!(items[0]["insert"], "/compact ", "{items}");
    assert_eq!(items[0]["detail"], "Compact the conversation now.");
    assert_eq!(items.as_array().unwrap().len(), 1, "{items}");

    prompt(&h, "/compact").await;
    let lines = written(&h, 3).await;
    assert_eq!(lines[2]["params"]["prompt"][0]["text"], "/compact");
    agent_says(
        &h,
        update(json!({"sessionUpdate": "usage_update", "used": 0, "size": 1_048_576})),
    )
    .await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn",
            "usage": {"inputTokens": 11594, "outputTokens": 106, "cachedReadTokens": 7381,
                      "cachedWriteTokens": 0, "thoughtTokens": 53, "totalTokens": 19081}}}),
    )
    .await;

    let data = h._home.0.join("data").join("workbenches").join(BENCH);
    let chat = data.join("chat.jsonl");
    eventually(|| {
        let chat = chat.clone();
        async move { std::fs::read_to_string(&chat).is_ok_and(|t| t.contains("Conversa compactada")) }
    })
    .await;
    let usage = data.join("usage.json");
    eventually(|| {
        let usage = usage.clone();
        async move { std::fs::read_to_string(&usage).is_ok_and(|t| t.contains("\"agy\"")) }
    })
    .await;
    let ledger: Value = serde_json::from_str(&std::fs::read_to_string(&usage).unwrap()).unwrap();
    let spent = ledger["byNode"]["agy"].to_string();
    for tokens in ["11594", "106", "7381"] {
        assert!(spent.contains(tokens), "{spent}");
    }
    h.stop().await.unwrap();
}

/// Proposta 78: o `egeon` de vizinho é aprovado sem bandeja, e o que tenta
/// escapar dele vai para a bandeja como qualquer comando.
#[tokio::test]
async fn egeon_de_vizinho_aprova_sozinho_e_o_resto_vai_para_a_bandeja() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened(&h).await;
    prompt(&h, "registra").await;
    written(&h, 3).await;
    let ask = |id: &str, command: &str| {
        json!({"jsonrpc": "2.0", "id": id, "method": "session/request_permission",
            "params": {"sessionId": "s1",
                "toolCall": {"toolCallId": format!("c{id}"), "name": "run_command",
                    "kind": "execute", "status": "pending",
                    "rawInput": {"CommandLine": command}},
                "options": [{"optionId": "allow", "name": "Allow", "kind": "allow_once"},
                            {"optionId": "deny", "name": "Deny", "kind": "reject_once"}]}})
    };
    agent_says(
        &h,
        ask(
            "1",
            "egeon trace <<'MB'\npedido: x — entrega: `echo a > prova.txt`\nMB",
        ),
    )
    .await;
    let lines = written(&h, 4).await;
    assert_eq!(lines[3]["id"], "1", "{}", lines[3]);
    assert_eq!(lines[3]["result"]["outcome"]["optionId"], "allow");
    let (_, body) = h.get("/permissions").await;
    assert_eq!(body["open"], json!([]), "{body}");

    agent_says(&h, ask("2", "egeon send deck/b; rm -rf ~")).await;
    let mut open = Value::Null;
    for _ in 0..200 {
        let (_, body) = h.get("/permissions").await;
        if body["open"].as_array().is_some_and(|a| !a.is_empty()) {
            open = body["open"].clone();
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert_eq!(open.as_array().map(Vec::len), Some(1), "{open}");
    assert_eq!(h.pipes.lines(0).len(), 4, "a bandeja ainda não respondeu");

    // Na bandeja vai o comando inteiro: o `apply` não se esconde atrás do
    // `send` que vem depois dele.
    let both = "egeon apply <<'JSON'\n{}\nJSON\negeon send deck/b <<'MB'\noi\nMB";
    agent_says(&h, ask("3", both)).await;
    let mut summary = Value::Null;
    for _ in 0..200 {
        let (_, body) = h.get("/permissions").await;
        if let Some(found) = body["open"].as_array().and_then(|a| {
            a.iter()
                .find(|p| p["summary"].as_str() != open[0]["summary"].as_str())
        }) {
            summary = found["summary"].clone();
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert_eq!(summary, both, "{summary}");
    h.stop().await.unwrap();
}

#[tokio::test]
async fn o_maestro_acp_aprova_sozinho_os_comandos_de_maestro() {
    let project = TempHome::new();
    let benches = json!([{
        "id": BENCH, "name": "deck", "path": project.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "agy", "agent": "antigravity", "maestro": true}],
        "tabOrder": 0, "tabActive": true
    }]);
    let h = Harness::start_with_files(&[("workbenches.json", benches.to_string())]).await;
    opened(&h).await;
    prompt(&h, "aprova o time").await;
    written(&h, 3).await;
    let ask = |id: &str, command: &str| {
        json!({"jsonrpc": "2.0", "id": id, "method": "session/request_permission",
            "params": {"sessionId": "s1",
                "toolCall": {"toolCallId": format!("c{id}"), "name": "run_command",
                    "kind": "execute", "status": "pending",
                    "rawInput": {"CommandLine": command}},
                "options": [{"optionId": "allow", "name": "Allow", "kind": "allow_once"},
                            {"optionId": "deny", "name": "Deny", "kind": "reject_once"}]}})
    };
    // As formas do log real: aprovar o time e conferir a bandeja num pedido só.
    agent_says(
        &h,
        ask(
            "1",
            "(egeon allow p3-1 --always || true) && echo \"=== BENCH ===\" && egeon bench",
        ),
    )
    .await;
    let lines = written(&h, 4).await;
    assert_eq!(lines[3]["id"], "1", "{}", lines[3]);
    assert_eq!(lines[3]["result"]["outcome"]["optionId"], "allow");
    agent_says(&h, ask("2", "egeon plan <<'JSON'\n{\"nodes\": []}\nJSON")).await;
    let lines = written(&h, 5).await;
    assert_eq!(lines[4]["id"], "2", "{}", lines[4]);
    let (_, body) = h.get("/permissions").await;
    assert_eq!(body["open"], json!([]), "{body}");

    // O `apply` (que cria shell com `cmd` livre) e o pipe para outro
    // programa continuam indo para a bandeja.
    agent_says(&h, ask("3", "egeon apply <<'JSON'\n{}\nJSON")).await;
    agent_says(&h, ask("4", "egeon bench | python3 -c 'print(1)'")).await;
    let mut open = Value::Null;
    for _ in 0..200 {
        let (_, body) = h.get("/permissions").await;
        if body["open"].as_array().is_some_and(|a| a.len() == 2) {
            open = body["open"].clone();
            break;
        }
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    assert_eq!(open.as_array().map(Vec::len), Some(2), "{open}");
    assert_eq!(h.pipes.lines(0).len(), 5, "a bandeja ainda não respondeu");
    h.stop().await.unwrap();
}

/// A conversa retomada não recebe o papel de novo: o lembrete de rodar o
/// `egeon` sem pipe vai junto da primeira mensagem, uma vez, sem turno a
/// mais, e o chat mostra só o que o usuário escreveu.
#[tokio::test]
async fn retomada_leva_o_lembrete_do_egeon_na_primeira_mensagem() {
    let project = TempHome::new();
    let benches = json!([{
        "id": BENCH, "name": "deck", "path": project.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "agy", "agent": "antigravity",
                   "prompt": "você revisa o core", "conversationId": "s1"}],
        "tabOrder": 0, "tabActive": true
    }]);
    let h = Harness::start_with_files(&[("workbenches.json", benches.to_string())]).await;
    let pipes = h.pipes.clone();
    eventually(|| {
        let pipes = pipes.clone();
        async move { pipes.count() == 1 }
    })
    .await;
    let lines = written(&h, 1).await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[0]["id"], "result": {
            "protocolVersion": 1,
            "agentCapabilities": {"loadSession": true,
                "sessionCapabilities": {"resume": {}},
                "_meta": {"antigravity": {"systemPrompt": {"append": true}}}},
            "authMethods": []}}),
    )
    .await;
    let lines = written(&h, 2).await;
    assert_eq!(lines[1]["method"], "session/resume", "{}", lines[1]);
    assert!(lines[1]["params"].get("_meta").is_none(), "{}", lines[1]);
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[1]["id"], "result": {}}),
    )
    .await;

    prompt(&h, "olha o core").await;
    let lines = written(&h, 3).await;
    let sent = lines[2]["params"]["prompt"][0]["text"]
        .as_str()
        .unwrap_or("");
    assert_eq!(lines[2]["method"], "session/prompt");
    assert!(sent.starts_with("olha o core"), "{sent}");
    assert!(sent.contains("sem pipe nem python"), "{sent}");
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn"}}),
    )
    .await;

    prompt(&h, "e agora o driver").await;
    let lines = written(&h, 4).await;
    assert_eq!(
        lines[3]["params"]["prompt"][0]["text"], "e agora o driver",
        "o lembrete vai uma vez só"
    );
    h.stop().await.unwrap();
}

/// O card do nó ACP assina `chat/<bancada>/<nó>`: o `reset` traz a conversa do
/// nó, e o turno ao vivo chega ali também; nó desconhecido é recusado.
#[tokio::test]
async fn o_card_do_no_assina_a_conversa_dele() {
    let project = TempHome::new();
    let h = start(&project).await;
    opened(&h).await;
    prompt(&h, "olha o core").await;
    let lines = written(&h, 3).await;
    agent_says(
        &h,
        update(json!({"sessionUpdate": "agent_message_chunk",
            "content": {"type": "text", "text": "tudo certo\n[[ED:ok]]"}})),
    )
    .await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn"}}),
    )
    .await;
    let chat = h
        ._home
        .0
        .join("data")
        .join("workbenches")
        .join(BENCH)
        .join("chat.jsonl");
    eventually(|| {
        let chat = chat.clone();
        async move { std::fs::read_to_string(&chat).is_ok_and(|t| t.contains("tudo certo")) }
    })
    .await;

    let topic = format!("chat/{BENCH}/agy");
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "chat/1a2b3c4d/ninguem"}))
        .await;
    assert!(
        ui.reply(1).await["error"]
            .as_str()
            .is_some_and(|e| e.contains("nó desconhecido")),
    );
    ui.send(json!({"id": 2, "cmd": "subscribe", "topic": topic}))
        .await;
    let reset = ui
        .until(|v| v["topic"] == topic && v["ops"][0]["op"] == "reset")
        .await;
    let blocks = reset["ops"][0]["blocks"].to_string();
    assert!(
        blocks.contains("olha o core") && blocks.contains("tudo certo"),
        "{blocks}"
    );

    // O turno seguinte, ao vivo, chega ao card.
    prompt(&h, "e o driver?").await;
    written(&h, 4).await;
    agent_says(
        &h,
        update(json!({"sessionUpdate": "agent_message_chunk",
            "content": {"type": "text", "text": "olhando o driver"}})),
    )
    .await;
    ui.until(|v| v["topic"] == topic && v.to_string().contains("olhando o driver"))
        .await;

    // A conversa do nó vive enquanto alguém a assina.
    let snapshot = json!({"id": 3, "cmd": "chat_snapshot", "workbench": BENCH, "node": "agy"});
    ui.send(snapshot).await;
    assert!(ui.reply(3).await["error"].is_null());
    ui.send(json!({"id": 4, "cmd": "unsubscribe", "topic": topic}))
        .await;
    ui.reply(4).await;
    ui.send(json!({"id": 5, "cmd": "chat_snapshot", "workbench": BENCH, "node": "agy"}))
        .await;
    assert!(
        ui.reply(5).await["error"].is_string(),
        "fechado o card, a conversa sai"
    );
    h.stop().await.unwrap();
}

/// A conversa por voz fala com o agente do ACP enquanto ele escreve: os pedaços
/// chegam cortados em qualquer lugar, uma ferramenta no meio separa duas falas,
/// e o fim do turno não repete nada.
#[tokio::test]
async fn a_voz_fala_enquanto_o_acp_escreve() {
    let project = TempHome::new();
    let h = Harness::start_with_voice(&[("workbenches.json", benches(&project))]).await;
    opened(&h).await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "voice_mode_start", "workbench": BENCH, "node": "agy"}))
        .await;
    let reply = ui.reply(1).await;
    assert!(reply.get("error").is_none(), "{reply}");
    prompt(&h, "e aí?").await;
    let lines = written(&h, 3).await;

    let chunk = |text: &str| {
        update(json!({"sessionUpdate": "agent_message_chunk",
            "content": {"type": "text", "text": text}}))
    };
    let spoken = |count: usize| {
        let voice = h.voice.clone();
        async move {
            let said = || -> Vec<(u64, String, bool)> {
                let orders = voice.orders(0).into_iter();
                orders
                    .filter_map(|order| match order {
                        VoiceOrder::Say {
                            id, pieces, more, ..
                        } => Some((id, pieces.join(" "), more)),
                        _ => None,
                    })
                    .collect()
            };
            for _ in 0..200 {
                if said().len() >= count {
                    break;
                }
                tokio::time::sleep(Duration::from_millis(10)).await;
            }
            said()
        }
    };
    agent_says(&h, chunk("Vou ol")).await;
    agent_says(&h, chunk("har o core. Um ins")).await;
    let say = |id: u64, text: &str, more: bool| (id, text.to_owned(), more);
    let first = say(1, "Vou olhar o core.", true);
    assert_eq!(
        spoken(1).await,
        std::slice::from_ref(&first),
        "antes de a fala acabar"
    );
    agent_says(&h, chunk("tante.")).await;
    agent_says(
        &h,
        update(
            json!({"sessionUpdate": "tool_call", "toolCallId": "c1", "name": "run_command",
            "kind": "execute", "status": "pending", "title": "ls",
            "rawInput": {"CommandLine": "ls"}}),
        ),
    )
    .await;
    let second = say(1, "Um instante.", false);
    assert_eq!(spoken(2).await, [first.clone(), second.clone()]);
    agent_says(&h, chunk("Está tudo certo.\n[[ED")).await;
    agent_says(&h, chunk(":ok]]")).await;
    agent_says(
        &h,
        json!({"jsonrpc": "2.0", "id": lines[2]["id"], "result": {"stopReason": "end_turn"}}),
    )
    .await;
    let all = [
        first,
        second,
        say(2, "Está tudo certo.", true),
        say(2, "", false),
    ];
    assert_eq!(spoken(4).await, all);
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert_eq!(spoken(4).await, all, "o fim do turno não repete");
    h.stop().await.unwrap();
}
