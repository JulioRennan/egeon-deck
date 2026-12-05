//! O nó de agente que fala ACP, pelo socket: o teste faz o papel do `agy acp`
//! do outro lado dos canos ([`FakePipes`](crate::runtime::fakes::FakePipes)).

use std::time::Duration;

use serde_json::{Value, json};

use super::{Harness, TempHome, eventually};
use crate::ports::pipe::{PipeEvent, PipeExit};

const BENCH: &str = "1a2b3c4d";

async fn start(project: &TempHome) -> Harness {
    let benches = json!([{
        "id": BENCH, "name": "deck", "path": project.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "agy", "agent": "antigravity",
                   "prompt": "você revisa o core"}],
        "tabOrder": 0, "tabActive": true
    }]);
    Harness::start_with_files(&[("workbenches.json", benches.to_string())]).await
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
        json!({"jsonrpc": "2.0", "id": lines[1]["id"], "result": {"sessionId": "s1"}}),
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
