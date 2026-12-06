//! O cliente contra um agente ACP de mentira, que responde como o `agy acp`
//! respondeu nos testes reais (`docs/migracao/agy-paridade.md`), e contra as
//! linhas que o `agy` 1.5.24 mandou de verdade (`fixtures/acp`).

use std::collections::{HashSet, VecDeque};
use std::path::PathBuf;

use serde_json::{Value, json};

use super::model::{PermissionKind, RequestId, SESSION_NOT_FOUND, SessionUpdate, StopReason};
use super::service::{AcpClient, AcpError, AcpEvent, OpenSession};

/// O que o agente falso faz com cada pedido e o que guardou deles.
struct FakeAgent {
    /// Anuncia `session/resume`. Sem ele o cliente retoma por `session/load`.
    resume: bool,
    /// As conversas que ele tem.
    known: HashSet<String>,
    next_session: u32,
    /// O prompt à espera de permissão ou de cancelamento: o id dele.
    waiting: Option<Value>,
    /// Tudo o que chegou do cliente, na ordem.
    seen: Vec<Value>,
    /// A conversa do último prompt.
    current: String,
}

impl FakeAgent {
    fn new() -> Self {
        Self {
            resume: false,
            known: HashSet::from(["s-velha".to_owned()]),
            next_session: 0,
            waiting: None,
            seen: Vec::new(),
            current: String::new(),
        }
    }

    fn methods(&self) -> Vec<String> {
        self.seen
            .iter()
            .filter_map(|m| m["method"].as_str().map(str::to_owned))
            .collect()
    }

    fn last(&self, method: &str) -> Value {
        self.seen
            .iter()
            .rev()
            .find(|m| m["method"] == method)
            .cloned()
            .unwrap_or(Value::Null)
    }

    fn handle(&mut self, line: &str) -> Vec<String> {
        let message: Value = serde_json::from_str(line).expect("o cliente mandou JSON");
        assert!(line.ends_with('\n') && !line[..line.len() - 1].contains('\n'));
        self.seen.push(message.clone());
        let id = message["id"].clone();
        let params = &message["params"];
        let reply = |result: Value| json!({"jsonrpc": "2.0", "result": result, "id": id});
        let update = |session: &str, update: Value| {
            json!({"jsonrpc": "2.0", "method": "session/update",
                   "params": {"sessionId": session, "update": update}})
        };
        let mut out: Vec<Value> = Vec::new();
        match message["method"].as_str() {
            Some("initialize") => {
                let mut session = json!({"load": {}, "list": {}});
                if self.resume {
                    session["resume"] = json!({});
                }
                out.push(reply(json!({
                    "protocolVersion": 1,
                    "agentCapabilities": {
                        "loadSession": true, "load_session": true,
                        "promptCapabilities": {"image": true, "audio": false},
                        "sessionCapabilities": session.clone(),
                        "session_capabilities": session,
                        "_meta": {"antigravity": {"systemPrompt": {"append": true}}},
                    },
                    "agentInfo": {"name": "Falso", "version": "1"},
                    "authMethods": [{"id": "oauth-personal", "name": "Log in"}],
                })));
            }
            Some("session/new") => {
                self.next_session += 1;
                let session = format!("s-nova-{}", self.next_session);
                self.known.insert(session.clone());
                out.push(reply(json!({
                    "sessionId": session,
                    "modes": {"currentModeId": "default",
                              "availableModes": [{"id": "default", "name": "Default"}]},
                    "configOptions": [
                        {"id": "model", "name": "Model", "type": "select",
                         "currentValue": "gemini-4-neon",
                         "options": [{"value": "gemini-4-neon", "name": "Neon"},
                                     {"group": "claude", "name": "Claude",
                                      "options": [{"value": "claude-opus-5-5", "name": "Opus"}]}]},
                        {"id": "thought_level", "name": "Thinking", "type": "select",
                         "currentValue": "high",
                         "options": [{"value": "low", "name": "Low"},
                                     {"value": "high", "name": "High"}]},
                    ],
                })));
                out.push(update(
                    &session,
                    json!({"sessionUpdate": "available_commands_update",
                    "availableCommands": [{"name": "compact", "description": "Compactar"}]}),
                ));
                out.push(update(
                    &session,
                    json!({"sessionUpdate": "usage_update", "used": 0, "size": 1_048_576}),
                ));
            }
            Some(method @ ("session/load" | "session/resume")) => {
                let session = params["sessionId"].as_str().unwrap_or_default().to_owned();
                if !self.known.contains(&session) {
                    out.push(json!({"jsonrpc": "2.0", "id": id, "error": {
                        "code": SESSION_NOT_FOUND,
                        "message": format!("Session not found: {session}")}}));
                } else {
                    if method == "session/load" {
                        out.push(update(
                            &session,
                            json!({"sessionUpdate": "user_message_chunk",
                            "content": {"type": "text", "text": "pergunta antiga"}}),
                        ));
                        out.push(update(
                            &session,
                            json!({"sessionUpdate": "agent_message_chunk",
                            "content": {"type": "text", "text": "resposta antiga"}}),
                        ));
                    }
                    out.push(reply(json!({"sessionId": session, "configOptions": []})));
                }
            }
            Some("session/set_config_option") => {
                out.push(reply(json!({"configOptions": [
                    {"id": "thought_level", "name": "Thinking",
                     "currentValue": params["value"],
                     "options": [{"value": "low", "name": "Low"}, {"value": "high", "name": "High"}]},
                ]})));
            }
            Some("session/prompt") => {
                let session = params["sessionId"].as_str().unwrap_or_default().to_owned();
                let text = params["prompt"][0]["text"].as_str().unwrap_or_default();
                self.current = session.clone();
                match text {
                    "rode" => {
                        out.push(update(&session, tool_call("tool_call", "in_progress")));
                        out.push(
                            json!({"jsonrpc": "2.0", "method": "session/request_permission",
                            "id": "1", "params": {"sessionId": session,
                            "toolCall": tool_call("tool_call", "pending"),
                            "options": [
                                {"optionId": "allow", "name": "Allow", "kind": "allow_once"},
                                {"optionId": "deny", "name": "Deny", "kind": "reject_once"}]}}),
                        );
                        self.waiting = Some(id);
                    }
                    "longo" => {
                        out.push(update(&session, tool_call("tool_call", "in_progress")));
                        self.waiting = Some(id);
                    }
                    "quebra" => {
                        out.push(json!({"jsonrpc": "2.0", "id": id,
                            "error": {"code": -32603, "message": "quota exceeded"}}));
                    }
                    _ => {
                        out.push(update(
                            &session,
                            json!({"sessionUpdate": "agent_message_chunk",
                            "content": {"type": "text", "text": "olá"}}),
                        ));
                        out.push(update(
                            &session,
                            json!({"sessionUpdate": "session_info_update",
                            "title": "Saudação"}),
                        ));
                        out.push(reply(end_turn()));
                    }
                }
            }
            Some("session/cancel") => {
                if let Some(waiting) = self.waiting.take() {
                    // Como o `agy` real: a ferramenta em curso falha e o turno
                    // acaba como cancelado, com o consumo, sem o processo cair.
                    out.push(update(
                        &self.current,
                        tool_call("tool_call_update", "failed"),
                    ));
                    out.push(json!({"jsonrpc": "2.0", "id": waiting,
                        "result": {"stopReason": "cancelled", "usage": {"totalTokens": 42}}}));
                }
            }
            // A resposta do cliente a um pedido nosso.
            None if message.get("result").is_some() => {
                let outcome = &message["result"]["outcome"];
                if let Some(waiting) = self.waiting.take() {
                    if outcome["outcome"] == "selected" && outcome["optionId"] == "allow" {
                        let session = "s-nova-1";
                        out.push(update(session, tool_call("tool_call_update", "completed")));
                        out.push(update(
                            session,
                            json!({"sessionUpdate": "agent_message_chunk",
                            "content": {"type": "text", "text": "egeon-teste"}}),
                        ));
                        out.push(json!({"jsonrpc": "2.0", "id": waiting, "result": end_turn()}));
                    } else {
                        self.waiting = Some(waiting);
                    }
                }
            }
            _ => {}
        }
        out.iter()
            .map(|m| format!("{}\n", serde_json::to_string(m).unwrap()))
            .collect()
    }
}

fn tool_call(kind: &str, status: &str) -> Value {
    json!({"sessionUpdate": kind, "toolCallId": "call_1", "name": "run_command",
           "args": {"CommandLine": "echo egeon-teste"}, "status": status,
           "kind": "execute", "title": "echo egeon-teste"})
}

fn end_turn() -> Value {
    json!({"stopReason": "end_turn", "usage": {"inputTokens": 11594, "outputTokens": 106,
           "cachedReadTokens": 7381, "thoughtTokens": 53, "totalTokens": 19081}})
}

/// Cliente e agente ligados: o que o cliente manda vai ao agente, e o que o
/// agente responde volta ao cliente em pedaços de 7 bytes (linha cortada no
/// meio, como um cano entrega).
struct Wire {
    client: AcpClient,
    agent: FakeAgent,
}

impl Wire {
    fn new(agent: FakeAgent) -> Self {
        Self {
            client: AcpClient::new(),
            agent,
        }
    }

    fn send(&mut self, lines: impl IntoIterator<Item = String>) -> Vec<AcpEvent> {
        let mut queue: VecDeque<String> = lines.into_iter().collect();
        let mut events = Vec::new();
        while let Some(line) = queue.pop_front() {
            let answer = self.agent.handle(&line).concat();
            for chunk in answer.as_bytes().chunks(7) {
                let received = self.client.receive(chunk);
                events.extend(received.events);
                queue.extend(received.replies);
            }
        }
        events
    }

    fn ready(agent: FakeAgent) -> Self {
        let mut wire = Self::new(agent);
        let line = wire.client.initialize("egeon", "2.0.0");
        let events = wire.send([line]);
        assert!(matches!(events.as_slice(), [AcpEvent::Ready(_)]));
        wire
    }

    fn opened(agent: FakeAgent) -> Self {
        let mut wire = Self::ready(agent);
        let line = wire.client.open(open(None)).unwrap();
        wire.send([line]);
        wire
    }
}

fn open(previous: Option<&str>) -> OpenSession {
    OpenSession {
        cwd: "/tmp/ws".into(),
        previous: previous.map(str::to_owned),
        meta: Some(json!({"antigravity": {"systemPrompt": {"append": "PAPEL"}}})),
    }
}

fn texts(events: &[AcpEvent]) -> Vec<(String, bool)> {
    events
        .iter()
        .filter_map(|e| match e {
            AcpEvent::Update {
                update:
                    SessionUpdate::AgentMessageChunk(content) | SessionUpdate::UserMessageChunk(content),
                replay,
            } => content.text().map(|t| (t.to_owned(), *replay)),
            _ => None,
        })
        .collect()
}

#[test]
fn handshake_le_as_capacidades_nas_duas_grafias_e_o_meta() {
    let wire = Wire::ready(FakeAgent::new());
    let capabilities = wire.client.capabilities().unwrap();
    assert!(capabilities.load_session);
    assert!(capabilities.session.load && capabilities.session.list);
    assert!(!capabilities.session.resume);
    assert!(capabilities.prompt.image);
    assert_eq!(
        capabilities.meta.as_ref().unwrap()["antigravity"]["systemPrompt"]["append"],
        true
    );
    let init = &wire.agent.last("initialize")["params"];
    assert_eq!(init["clientCapabilities"]["terminal"], false);
    assert_eq!(init["clientCapabilities"]["fs"]["readTextFile"], false);
}

#[test]
fn nada_antes_do_initialize() {
    let mut client = AcpClient::new();
    assert_eq!(client.open(open(None)), Err(AcpError::NotReady));
    assert_eq!(client.prompt("oi"), Err(AcpError::NoSession));
    assert!(client.cancel().is_empty());
}

#[test]
fn conversa_nova_leva_o_meta_e_guarda_seletores_comandos_e_contexto() {
    let mut wire = Wire::ready(FakeAgent::new());
    let line = wire.client.open(open(None)).unwrap();
    let events = wire.send([line]);
    assert_eq!(
        events[0],
        AcpEvent::SessionOpened {
            session_id: "s-nova-1".into(),
            reopened: false,
            lost: None,
        }
    );
    let new = &wire.agent.last("session/new")["params"];
    assert_eq!(new["cwd"], "/tmp/ws");
    assert_eq!(
        new["_meta"]["antigravity"]["systemPrompt"]["append"],
        "PAPEL"
    );

    let session = wire.client.session().unwrap();
    assert_eq!(session.id, "s-nova-1");
    assert!(!session.busy);
    let model = &session.config[0];
    assert_eq!(model.current_value.as_deref(), Some("gemini-4-neon"));
    // O grupo de opções é achatado.
    assert_eq!(
        model
            .options
            .iter()
            .map(|c| c.value.as_str())
            .collect::<Vec<_>>(),
        ["gemini-4-neon", "claude-opus-5-5"]
    );
    assert_eq!(session.commands[0].name, "compact");
    assert_eq!(session.usage.map(|u| u.size), Some(1_048_576));
    assert_eq!(
        session.modes.as_ref().unwrap().current_mode_id.as_deref(),
        Some("default")
    );
}

#[test]
fn turno_traz_a_fala_o_titulo_e_o_consumo_e_libera_a_conversa() {
    let mut wire = Wire::opened(FakeAgent::new());
    let line = wire.client.prompt("oi").unwrap();
    assert!(wire.client.session().unwrap().busy);
    assert_eq!(wire.client.prompt("de novo"), Err(AcpError::Busy));
    let events = wire.send([line]);
    assert_eq!(texts(&events), [("olá".to_owned(), false)]);
    let Some(AcpEvent::TurnEnded(end)) = events.last() else {
        panic!("o turno não acabou: {events:?}");
    };
    assert_eq!(end.stop_reason, StopReason::EndTurn);
    assert_eq!(end.usage.unwrap().cached_read_tokens, 7381);
    let session = wire.client.session().unwrap();
    assert!(!session.busy);
    assert_eq!(session.title.as_deref(), Some("Saudação"));
    let prompt = &wire.agent.last("session/prompt")["params"];
    assert_eq!(prompt["sessionId"], "s-nova-1");
    assert_eq!(prompt["prompt"], json!([{"type": "text", "text": "oi"}]));
}

#[test]
fn falha_da_api_no_prompt_libera_a_conversa() {
    let mut wire = Wire::opened(FakeAgent::new());
    let line = wire.client.prompt("quebra").unwrap();
    let events = wire.send([line]);
    let [AcpEvent::Failed { method, error }] = events.as_slice() else {
        panic!("{events:?}");
    };
    assert_eq!(method, "session/prompt");
    assert_eq!(error.message, "quota exceeded");
    assert!(!wire.client.session().unwrap().busy);
}

#[test]
fn pedido_de_permissao_e_respondido_com_a_opcao_escolhida() {
    let mut wire = Wire::opened(FakeAgent::new());
    let line = wire.client.prompt("rode").unwrap();
    let events = wire.send([line]);
    let Some(AcpEvent::PermissionAsked { id, request }) = events.last() else {
        panic!("{events:?}");
    };
    // O id do agente é texto, e a resposta tem de levar o texto.
    assert_eq!(id, &RequestId::Text("1".into()));
    assert_eq!(request.tool_call.name.as_deref(), Some("run_command"));
    assert_eq!(
        request.tool_call.args.as_ref().unwrap()["CommandLine"],
        "echo egeon-teste"
    );
    assert_eq!(
        request.options.iter().map(|o| &o.kind).collect::<Vec<_>>(),
        [&PermissionKind::AllowOnce, &PermissionKind::RejectOnce]
    );
    assert_eq!(wire.client.session().unwrap().permissions.len(), 1);

    let id = id.clone();
    assert_eq!(
        wire.client.answer_permission(&id, "sempre"),
        Err(AcpError::UnknownOption("sempre".into()))
    );
    assert_eq!(
        wire.client
            .answer_permission(&RequestId::Text("9".into()), "allow"),
        Err(AcpError::UnknownPermission)
    );
    let answer = wire.client.answer_permission(&id, "allow").unwrap();
    let events = wire.send([answer]);
    let reply = wire.agent.seen.last().unwrap();
    assert_eq!(reply["id"], "1");
    assert_eq!(
        reply["result"],
        json!({"outcome": {"outcome": "selected", "optionId": "allow"}})
    );
    assert!(events.iter().any(|e| matches!(e,
        AcpEvent::Update { update: SessionUpdate::ToolCallUpdate(call), .. }
            if call.status.as_deref() == Some("completed"))));
    assert_eq!(texts(&events), [("egeon-teste".to_owned(), false)]);
    assert!(matches!(events.last(), Some(AcpEvent::TurnEnded(_))));
    let session = wire.client.session().unwrap();
    assert!(session.permissions.is_empty() && !session.busy);
}

#[test]
fn retomar_por_load_repoe_o_historico_marcado_como_replay() {
    let mut wire = Wire::ready(FakeAgent::new());
    let line = wire.client.open(open(Some("s-velha"))).unwrap();
    let events = wire.send([line]);
    assert_eq!(wire.agent.methods().last().unwrap(), "session/load");
    assert_eq!(
        texts(&events),
        [
            ("pergunta antiga".to_owned(), true),
            ("resposta antiga".to_owned(), true)
        ]
    );
    assert_eq!(
        events.last(),
        Some(&AcpEvent::SessionOpened {
            session_id: "s-velha".into(),
            reopened: true,
            lost: None,
        })
    );
}

#[test]
fn conversa_que_o_agente_nao_tem_cai_numa_nova_com_o_mesmo_papel() {
    let mut wire = Wire::ready(FakeAgent::new());
    let line = wire.client.open(open(Some("s-sumiu"))).unwrap();
    let events = wire.send([line]);
    assert_eq!(
        wire.agent.methods(),
        ["initialize", "session/load", "session/new"]
    );
    assert_eq!(
        wire.agent.last("session/new")["params"]["_meta"]["antigravity"]["systemPrompt"]["append"],
        "PAPEL"
    );
    assert_eq!(
        events[0],
        AcpEvent::SessionOpened {
            session_id: "s-nova-1".into(),
            reopened: false,
            lost: Some("s-sumiu".into()),
        }
    );
}

#[test]
fn com_resume_anunciado_retoma_sem_reenviar_o_historico() {
    let mut agent = FakeAgent::new();
    agent.resume = true;
    let mut wire = Wire::ready(agent);
    let line = wire.client.open(open(Some("s-velha"))).unwrap();
    let events = wire.send([line]);
    assert_eq!(wire.agent.methods().last().unwrap(), "session/resume");
    assert!(texts(&events).is_empty());
    assert!(matches!(
        events.as_slice(),
        [AcpEvent::SessionOpened { reopened: true, .. }]
    ));

    let line = wire.client.open(open(Some("s-sumiu"))).unwrap();
    let events = wire.send([line]);
    assert!(matches!(
        events.first(),
        Some(AcpEvent::SessionOpened { lost: Some(lost), .. }) if lost == "s-sumiu"
    ));
}

#[test]
fn cancelar_manda_o_cancel_e_o_turno_acaba_como_cancelado() {
    let mut wire = Wire::opened(FakeAgent::new());
    let line = wire.client.prompt("longo").unwrap();
    wire.send([line]);
    assert!(wire.client.session().unwrap().busy);
    let lines = wire.client.cancel();
    assert!(wire.client.session().unwrap().cancelling);
    let events = wire.send(lines);
    assert_eq!(
        wire.agent.last("session/cancel")["params"],
        json!({"sessionId": "s-nova-1"})
    );
    let Some(AcpEvent::TurnEnded(end)) = events.last() else {
        panic!("{events:?}");
    };
    assert_eq!(end.stop_reason, StopReason::Cancelled);
    assert_eq!(end.usage.map(|u| u.total_tokens), Some(42));
    assert!(events.iter().any(|e| matches!(e,
        AcpEvent::Update { update: SessionUpdate::ToolCallUpdate(call), .. }
            if call.status.as_deref() == Some("failed"))));
    // A conversa segue usável depois do cancelamento.
    let session = wire.client.session().unwrap();
    assert!(!session.busy && !session.cancelling);
    let line = wire.client.prompt("oi").unwrap();
    assert!(
        matches!(wire.send([line]).last(), Some(AcpEvent::TurnEnded(end))
        if end.stop_reason == StopReason::EndTurn)
    );
}

/// O protocolo manda responder `cancelled` a todo pedido de permissão aberto
/// quando o turno é cancelado.
#[test]
fn cancelar_com_permissao_aberta_responde_cancelled_ao_pedido() {
    let mut wire = Wire::opened(FakeAgent::new());
    let line = wire.client.prompt("rode").unwrap();
    wire.send([line]);
    let lines = wire.client.cancel();
    assert_eq!(lines.len(), 2);
    let answer: Value = serde_json::from_str(&lines[1]).unwrap();
    assert_eq!(answer["id"], "1");
    assert_eq!(
        answer["result"],
        json!({"outcome": {"outcome": "cancelled"}})
    );
    assert!(wire.client.session().unwrap().permissions.is_empty());
    let events = wire.send(lines);
    assert!(matches!(events.last(), Some(AcpEvent::TurnEnded(end))
        if end.stop_reason == StopReason::Cancelled));
}

#[test]
fn trocar_o_esforco_confere_o_valor_e_atualiza_os_seletores() {
    let mut wire = Wire::opened(FakeAgent::new());
    assert_eq!(
        wire.client.set_config("thought_level", "max"),
        Err(AcpError::UnknownValue {
            config: "thought_level".into(),
            value: "max".into()
        })
    );
    assert_eq!(
        wire.client.set_config("velocidade", "x"),
        Err(AcpError::UnknownConfig("velocidade".into()))
    );
    let line = wire.client.set_config("thought_level", "low").unwrap();
    let events = wire.send([line]);
    assert!(
        matches!(events.as_slice(), [AcpEvent::ConfigChanged(options)]
        if options[0].current_value.as_deref() == Some("low"))
    );
    assert_eq!(
        wire.client.session().unwrap().config[0]
            .current_value
            .as_deref(),
        Some("low")
    );
}

/// A resposta do `set_config_option` sem a lista não apaga os seletores.
#[test]
fn resposta_sem_seletores_mantem_os_de_antes() {
    let mut wire = Wire::opened(FakeAgent::new());
    let before = wire.client.session().unwrap().config.clone();
    assert!(!before.is_empty());
    for result in [serde_json::json!({}), serde_json::Value::Null] {
        let line = wire.client.set_config("thought_level", "low").unwrap();
        let id = serde_json::from_str::<serde_json::Value>(&line).unwrap()["id"].clone();
        let reply = format!(
            "{}\n",
            serde_json::json!({"jsonrpc": "2.0", "id": id, "result": result})
        );
        let received = wire.client.receive(reply.as_bytes());
        assert!(
            matches!(received.events.as_slice(), [AcpEvent::ConfigChanged(options)] if *options == before)
        );
        assert_eq!(wire.client.session().unwrap().config, before);
    }
}

#[test]
fn abrir_de_novo_durante_um_turno_ou_uma_abertura_e_recusado() {
    let mut wire = Wire::opened(FakeAgent::new());
    let _prompt = wire.client.prompt("longo").unwrap();
    assert_eq!(wire.client.open(open(None)), Err(AcpError::Busy));
    let mut wire = Wire::ready(FakeAgent::new());
    let _first = wire.client.open(open(None)).unwrap();
    assert_eq!(wire.client.open(open(None)), Err(AcpError::Opening));
}

#[test]
fn linhas_estranhas_nao_derrubam_o_cliente() {
    let mut wire = Wire::opened(FakeAgent::new());
    let received = wire.client.receive(b"isto nao e json\r\n\r\n   \n");
    assert!(matches!(received.events.as_slice(),
        [AcpEvent::Garbled { excerpt, .. }] if excerpt == "isto nao e json"));

    // Pedido que o Egeon não atende recebe erro, com o id como veio.
    let received = wire.client.receive(
        b"{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"fs/read_text_file\",\"params\":{}}\n",
    );
    assert!(received.events.is_empty());
    let reply: Value = serde_json::from_str(&received.replies[0]).unwrap();
    assert_eq!(reply["id"], 7);
    assert_eq!(reply["error"]["code"], -32601);

    // Tipo de atualização desconhecido, chave repetida e resposta sem dono.
    let received = wire.client.receive(
        b"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"s-nova-1\",\
          \"update\":{\"sessionUpdate\":\"novidade\",\"x\":1,\"x\":2}}}\n\
          {\"jsonrpc\":\"2.0\",\"id\":999,\"result\":{}}\n",
    );
    assert!(matches!(received.events.as_slice(),
        [AcpEvent::Update { update: SessionUpdate::Other { kind, raw }, replay: false }]
            if kind == "novidade" && raw["x"] == 1));

    // Atualização de outra conversa não é desta.
    let received = wire.client.receive(
        b"{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"outra\",\
          \"update\":{\"sessionUpdate\":\"usage_update\",\"used\":5,\"size\":9}}}\n",
    );
    assert!(received.events.is_empty());
    assert_eq!(
        wire.client.session().unwrap().usage.map(|u| u.used),
        Some(0)
    );
}

#[test]
fn linha_longa_demais_e_descartada_ate_a_proxima_quebra() {
    let mut client = AcpClient::new();
    let huge = vec![b'x'; 33 * 1024 * 1024];
    let received = client.receive(&huge);
    assert!(matches!(
        received.events.as_slice(),
        [AcpEvent::Garbled { .. }]
    ));
    let received = client
        .receive(b"resto da linha gigante\n{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"x\"}\n");
    assert_eq!(
        received.replies.len(),
        1,
        "a linha seguinte é lida normalmente"
    );
}

/// As linhas que o `agy acp` 1.5.24 mandou nos testes reais: todas leem, e
/// nenhuma atualização cai em `Other`.
#[test]
fn as_mensagens_reais_do_agy_leem_inteiras() {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("fixtures/acp/agy-1.5.24.jsonl");
    let bytes = std::fs::read(path).unwrap();
    let mut client = AcpClient::new();
    // Sem pedidos nossos em aberto as respostas não têm dono: o que se confere
    // aqui são as notificações e os pedidos, e a leitura de cada resposta.
    let received = client.receive(&bytes);
    assert!(
        !received
            .events
            .iter()
            .any(|e| matches!(e, AcpEvent::Garbled { .. })),
        "{:?}",
        received.events
    );
    let mut kinds = HashSet::new();
    for event in &received.events {
        if let AcpEvent::Update { update, .. } = event {
            assert!(
                !matches!(update, SessionUpdate::Other { .. }),
                "não leu: {update:?}"
            );
            kinds.insert(std::mem::discriminant(update));
        }
    }
    assert!(
        kinds.len() >= 8,
        "tipos de atualização lidos: {}",
        kinds.len()
    );

    for line in bytes.split(|b| *b == b'\n').filter(|l| !l.is_empty()) {
        let message: Value = serde_json::from_slice(line).unwrap();
        let result = &message["result"];
        if result.get("agentCapabilities").is_some() {
            let info: super::model::InitializeResult =
                serde_json::from_value(result.clone()).unwrap();
            assert!(info.agent_capabilities.load_session);
            assert!(info.agent_capabilities.session.resume);
            assert_eq!(info.auth_methods.len(), 4);
        }
        if result.get("sessionId").is_some() && result.get("configOptions").is_some() {
            let setup: super::model::SessionSetup = serde_json::from_value(result.clone()).unwrap();
            let ids: Vec<&str> = setup.config_options.iter().map(|o| o.id.as_str()).collect();
            assert_eq!(ids, ["model", "thought_level", "mode"]);
            assert!(setup.models.unwrap().available_models.len() > 10);
        }
        if result.get("stopReason").is_some() {
            let end: super::model::PromptResponse = serde_json::from_value(result.clone()).unwrap();
            assert_eq!(end.stop_reason, StopReason::EndTurn);
            assert!(end.usage.unwrap().total_tokens > 0);
        }
        if message["method"] == "session/request_permission" {
            let request: super::model::PermissionRequest =
                serde_json::from_value(message["params"].clone()).unwrap();
            assert_eq!(request.options.len(), 2);
            assert_eq!(request.tool_call.kind.as_deref(), Some("execute"));
        }
    }
    // O pergunta-e-resposta do `ask_question` chega como ferramenta comum.
    assert!(received.events.iter().any(|e| matches!(e,
        AcpEvent::Update { update: SessionUpdate::ToolCall(call), .. }
            if call.name.as_deref() == Some("ask_question"))));
}
