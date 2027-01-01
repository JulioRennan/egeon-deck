//! Testes do runtime do chat com um `ChatHost` de mentira: o que sai (respostas,
//! linhas do canal, jobs) para cada comando, e o ciclo job → `done`.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::{Duration, UNIX_EPOCH};

use serde_json::{Value, json};

use super::model::{ChatRecord, ChatTurn};
use super::runtime::{
    Answer, BenchInfo, ChatHost, ChatJob, ChatRuntime, Complete, Identity, JobKind, Out,
    SlashInputs, Source,
};
use super::store::ChatHistory;
use super::thread::{ChatMessage, ChatParticipant, build};
use super::time::utc;
use crate::features::activity::model::Activity;
use crate::features::dispatch::Hold;
use crate::features::dispatch::marker::Marker;
use crate::features::node::model::NodeConfig;
use crate::features::queue::chat::ChatQueue;
use crate::features::usage::PriceTable;
use crate::features::usage::store::UsageStore;
use crate::protocol::handler::wire;
use crate::protocol::replies::PermissionCard;

struct Fake {
    queues: Vec<ChatQueue>,
    mode: &'static str,
    activity: BTreeMap<String, Activity>,
    sources: BTreeMap<String, Source>,
    held: Vec<(String, Hold)>,
}

impl Fake {
    fn new(mode: &'static str) -> Fake {
        Fake {
            queues: Vec::new(),
            mode,
            activity: BTreeMap::new(),
            sources: BTreeMap::new(),
            held: Vec::new(),
        }
    }
}

impl ChatHost for Fake {
    fn benches(&self) -> Vec<BenchInfo> {
        let nodes: Vec<NodeConfig> = [
            r#"{"type":"agent","id":"front","agent":"claude"}"#,
            r#"{"type":"agent","id":"back","agent":"claude"}"#,
        ]
        .iter()
        .map(|j| serde_json::from_str(j).expect("nó"))
        .collect();
        vec![BenchInfo {
            id: "w1".into(),
            name: "deck".into(),
            mode: self.mode.into(),
            nodes,
            roots: vec!["/repo".into()],
        }]
    }

    fn held(&self, _address: &str) -> Vec<(String, Hold)> {
        self.held.clone()
    }

    fn activity(&self, address: &str) -> Option<Activity> {
        self.activity.get(address).cloned()
    }

    fn source(&self, _workbench: &str, node: &str) -> Option<Source> {
        self.sources.get(node).cloned()
    }

    fn identity(&self, _workbench: &str, _node: &str) -> Identity {
        Identity::default()
    }

    fn permissions(&self, _workbench: &str) -> Vec<PermissionCard> {
        Vec::new()
    }

    fn queues(&self, _workbench: &str) -> Vec<ChatQueue> {
        self.queues.clone()
    }

    fn slash(&self, _workbench: &str, _node: &str) -> Option<SlashInputs> {
        None
    }

    fn prices(&self) -> PriceTable {
        PriceTable::from_built_in()
    }
}

fn runtime(dir: &std::path::Path) -> ChatRuntime {
    let usage = UsageStore::new(dir.to_path_buf(), dir.to_path_buf());
    ChatRuntime::new(
        dir.join("workbenches"),
        dir.join("cache/chat-images"),
        utc,
        usage,
    )
}

fn at(secs: u64) -> std::time::SystemTime {
    UNIX_EPOCH + Duration::from_secs(secs)
}

fn run_jobs(rt: &mut ChatRuntime, host: &Fake, out: Out, now: u64) -> Out {
    let mut all = Out::default();
    all.replies.extend(out.replies);
    all.publish.extend(out.publish);
    all.usage.extend(out.usage);
    for (token, job) in out.jobs {
        let done = job.run();
        let next = rt.done(host, token, done, at(now));
        all.replies.extend(next.replies);
        all.publish.extend(next.publish);
        all.usage.extend(next.usage);
    }
    all
}

/// Quantos jobs de leitura do chat o tique pediu (o de consumo é à parte).
fn refreshes(out: &Out) -> usize {
    out.jobs
        .iter()
        .filter(|(_, job)| matches!(job, ChatJob::Refresh(_)))
        .count()
}

fn record(node: &str, id: &str) -> ChatRecord {
    let mut turn = ChatTurn::new(id, "faz", at(1_000), None);
    turn.reply_text = "feito".into();
    turn.reply_at = Some(at(1_005));
    ChatRecord::new(node, turn)
}

#[test]
fn assinar_bancada_desconhecida_e_none_e_a_conhecida_recebe_o_reset() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut rt = runtime(dir.path());
    let host = Fake::new("chat");
    assert!(rt.subscribe(&host, "nao-existe", None, at(10)).is_none());

    let out = rt.subscribe(&host, "w1", None, at(10)).expect("bancada");
    let lines: Vec<&(String, String)> =
        out.publish.iter().filter(|(t, _)| t == "chat/w1").collect();
    assert_eq!(lines.len(), 1, "um reset, sem os eventos de sincronização");
    let value: Value = serde_json::from_str(&lines[0].1).expect("json");
    assert_eq!(value["topic"], "chat/w1");
    assert_eq!(value["ops"][0]["op"], "reset");
    assert_eq!(value["ops"][1]["op"], "participants");
    assert_eq!(value["ops"][2]["op"], "queues");
    assert_eq!(value["ops"][3]["op"], "permissions");
    assert!(lines[0].1.ends_with('\n'), "NDJSON");
    // E uma leitura do histórico para trazer o que está em disco.
    assert!(matches!(out.jobs.as_slice(), [(_, ChatJob::Refresh(_))]));
}

#[test]
fn o_historico_do_disco_entra_pelo_job_de_leitura() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut history = ChatHistory::new(dir.path().join("workbenches"), utc);
    history.append(&record("front", "u1"), "w1");
    let mut rt = runtime(dir.path());
    let host = Fake::new("chat");
    let out = rt.subscribe(&host, "w1", None, at(2_000)).expect("bancada");
    let after = run_jobs(&mut rt, &host, out, 2_000);
    let last: Value = serde_json::from_str(&after.publish.last().expect("evento").1).expect("json");
    assert_eq!(last["topic"], "chat/w1");
    let snapshot = wire(&rt.snapshot("w1", None).expect("retrato"));
    let ids: Vec<&str> = snapshot["blocks"]
        .as_array()
        .expect("blocos")
        .iter()
        .filter_map(|b| b["id"].as_str())
        .collect();
    assert_eq!(ids, ["p|u1", "h|u1", "b|u1|0"]);
}

#[test]
fn limpar_arquiva_e_responde_so_quando_o_job_termina() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut history = ChatHistory::new(dir.path().join("workbenches"), utc);
    history.append(&record("front", "u1"), "w1");
    let mut rt = runtime(dir.path());
    let host = Fake::new("chat");
    let out = rt.subscribe(&host, "w1", None, at(2_000)).expect("bancada");
    run_jobs(&mut rt, &host, out, 2_000);

    let out = rt.clear(7, true, "deck", at(3_000));
    assert!(out.replies.is_empty(), "a resposta espera o disco");
    let done = run_jobs(&mut rt, &host, out, 3_000);
    let (token, answer) = done.replies.first().expect("resposta");
    assert_eq!(*token, 7);
    let Answer::Ok(body) = answer else {
        panic!("esperava ok")
    };
    assert_eq!(body["workbench"], "deck");
    assert!(
        body["archived"]
            .as_str()
            .is_some_and(|p| p.contains("chat-archive"))
    );
    assert!(
        wire(&rt.snapshot("w1", None).expect("retrato"))["blocks"]
            .as_array()
            .is_some_and(Vec::is_empty)
    );
    assert!(
        done.publish.iter().any(|(t, _)| t == "chat/w1"),
        "a UI vê a thread esvaziar"
    );

    let missing = rt.clear(8, true, "nada", at(3_100));
    assert!(matches!(
        missing.replies.as_slice(),
        [(8, Answer::Err { status: 404, .. })]
    ));
}

#[test]
fn enviar_so_para_agente_vivo_e_o_eco_entra_na_thread() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.activity.insert("deck/front".into(), Activity::Waiting);
    host.activity.insert("deck/back".into(), Activity::Dead);
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);

    let to = vec!["front".to_owned(), "back".to_owned()];
    let out = rt.send("w1", &to, "olha isso", false);
    assert_eq!(out.deliveries.len(), 1);
    assert_eq!(out.deliveries[0].node, "front");

    let echo = rt.sent(&host, "w1", "front", "olha isso", false, at(50));
    assert!(echo.publish.iter().any(|(t, _)| t == "chat/w1"));
    assert_eq!(rt.routes().view("w1").map(|v| v.pending_count()), Some(1));
}

#[test]
fn completar_arroba_responde_na_hora_com_os_agentes_vivos() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.activity.insert("deck/front".into(), Activity::Waiting);
    host.activity.insert("deck/back".into(), Activity::Dead);
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);

    // "veja com o @f" com o cursor no fim: o trecho `@f` (11..13) é o que a escolha troca.
    let request = Complete {
        workbench: "w1".into(),
        text: "veja com o @f".into(),
        caret: 13,
        to: None,
        search: None,
        skills: Default::default(),
    };
    let out = rt.complete(&host, 3, &request);
    let [(3, Answer::Ok(body))] = out.replies.as_slice() else {
        panic!("esperava resposta")
    };
    assert_eq!(body["range"], json!([11, 13]));
    assert_eq!(
        body["items"].as_array().map(Vec::len),
        Some(1),
        "só o agente vivo"
    );
    assert_eq!(
        body["items"][0],
        json!({"label": "@front", "insert": "@front ", "detail": "deck/front", "kind": "agent"})
    );

    // Sem gatilho no cursor: vazio, com o range no cursor.
    let none = Complete {
        text: "oi".into(),
        caret: 2,
        ..request.clone()
    };
    let out = rt.complete(&host, 4, &none);
    assert!(matches!(out.replies.as_slice(),
        [(4, Answer::Ok(b))] if b["items"] == json!([]) && b["range"] == json!([2, 2])));
    let unknown = Complete {
        workbench: "x".into(),
        ..request.clone()
    };
    assert!(matches!(
        rt.complete(&host, 5, &unknown).replies.as_slice(),
        [(5, Answer::Err { status: 404, .. })]
    ));

    // `/` no começo: sem lista de comandos (outro CLI), vazio e sem job; o
    // range cobre a palavra inteira.
    let slash = Complete {
        text: "/cle agora".into(),
        caret: 4,
        ..request
    };
    let out = rt.complete(&host, 6, &slash);
    assert!(out.jobs.is_empty());
    assert!(matches!(out.replies.as_slice(),
        [(6, Answer::Ok(b))] if b["items"] == json!([]) && b["range"] == json!([0, 4])));

    // Mesmo sem a lista do CLI, as skills do agente vêm (decisão 93).
    use crate::features::agent::slash::{SlashCommand, SlashSource};
    let skills = Complete {
        text: "/rev".into(),
        caret: 4,
        skills: [(
            "front".to_owned(),
            vec![
                SlashCommand::new("revisao", "revisa", SlashSource::Skill),
                SlashCommand::new("docs", "docs", SlashSource::SkillLibrary),
                SlashCommand::new("rever-tudo", "tudo", SlashSource::SkillLibrary),
            ],
        )]
        .into(),
        ..slash
    };
    let out = rt.complete(&host, 7, &skills);
    let [(7, Answer::Ok(body))] = out.replies.as_slice() else {
        panic!("esperava resposta")
    };
    assert_eq!(
        body["items"],
        json!([
            {"label": "revisao", "insert": "/revisao ", "detail": "revisa", "kind": "skill"},
            {"label": "rever-tudo", "insert": "/rever-tudo ", "detail": "tudo", "kind": "skill:library"}
        ])
    );
}

#[test]
fn o_tique_so_le_a_cauda_enquanto_um_agente_trabalha_e_no_modo_chat() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript: PathBuf = dir.path().join("t.jsonl");
    std::fs::write(
        &transcript,
        format!(
            "{}\n{}\n",
            r#"{"type":"user","uuid":"u1","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"faz"}}"#,
            r#"{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"content":[{"type":"text","text":"Vou olhar."}]}}"#
        ),
    )
    .expect("grava");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript,
            not_before: None,
        },
    );

    // Ninguém trabalha: o tique não lê nada.
    host.activity.insert("deck/front".into(), Activity::Waiting);
    assert!(refreshes(&rt.tick(&host, at(100))) == 0);

    host.activity.insert("deck/front".into(), Activity::Working);
    let out = rt.tick(&host, at(101));
    assert_eq!(refreshes(&out), 1);
    let after = run_jobs(&mut rt, &host, out, 101);
    let blocks = wire(&rt.snapshot("w1", None).expect("retrato"));
    let ids: Vec<&str> = blocks["blocks"]
        .as_array()
        .expect("blocos")
        .iter()
        .filter_map(|b| b["id"].as_str())
        .collect();
    assert!(
        ids.contains(&"b|u1|0") && !ids.contains(&"s|u1"),
        "a fala ao vivo chega, sem linha de status: {ids:?}"
    );
    assert!(after.publish.iter().all(|(t, _)| t == "chat/w1"));

    // Em modo canvas ninguém olha o chat: o tique não lê.
    let canvas = Fake {
        mode: "canvas",
        ..Fake::new("canvas")
    };
    let mut rt2 = runtime(dir.path());
    let mut canvas = canvas;
    canvas
        .activity
        .insert("deck/front".into(), Activity::Working);
    assert!(refreshes(&rt2.tick(&canvas, at(200))) == 0);
}

#[test]
fn o_stop_grava_o_turno_e_o_consumo_e_o_historico_e_relido() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript: PathBuf = dir.path().join("t.jsonl");
    std::fs::write(
        &transcript,
        format!(
            "{}\n{}\n",
            r#"{"type":"user","uuid":"u9","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"faz"}}"#,
            r#"{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"id":"m1","model":"claude-opus-5-5","content":[{"type":"text","text":"Pronto. [[ED:ok]]"}],"usage":{"input_tokens":1,"output_tokens":2}}}"#
        ),
    )
    .expect("grava");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript,
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);

    let out = rt.turn_ended(&host, "deck/front", at(500));
    assert_eq!(out.jobs.len(), 2, "gravar o turno e reler o consumo");
    let after = run_jobs(&mut rt, &host, out, 500);
    // Gravado em disco…
    let written = ChatHistory::new(dir.path().join("workbenches"), utc).load("w1", None);
    assert_eq!(written.len(), 1);
    assert_eq!(written[0].turn.reply_text, "Pronto.");
    assert_eq!(
        written[0].turn.end,
        Some(Marker::Ok),
        "o marcador antes de sair do texto"
    );
    // …e o job de leitura que o `Record` pede traz o turno para a thread.
    let _ = after;
    let again = rt.tick(&host, at(501));
    let more = run_jobs(&mut rt, &host, again, 501);
    let _ = more;
    // Agente de outro tipo ou endereço malformado não grava nada.
    assert!(rt.turn_ended(&host, "sem-barra", at(502)).jobs.is_empty());
    assert!(rt.turn_ended(&host, "outra/front", at(502)).jobs.is_empty());
}

fn records_planned(out: &Out) -> usize {
    out.jobs
        .iter()
        .filter(|(_, job)| matches!(job, ChatJob::Record(_)))
        .count()
}

/// O `Stop` chega antes de o CLI gravar a última fala. Enquanto o transcript não
/// mostra o turno fechado, o turno é relido; a releitura com a fala nova vale no
/// lugar da gravada, e o turno fechado para de ser relido.
#[test]
fn o_turno_e_relido_ate_o_cli_fechar_e_a_ultima_fala_entra() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript = dir.path().join("t.jsonl");
    let prompt = r#"{"type":"user","uuid":"u9","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"faz"}}"#;
    let first = r#"{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"content":[{"type":"text","text":"Lendo."}]}}"#;
    let last = r#"{"type":"assistant","timestamp":"2026-08-25T17:00:05.000Z","message":{"content":[{"type":"text","text":"Pronto. [[ED:ok]]"}]}}"#;
    let end =
        r#"{"type":"system","subtype":"stop_hook_summary","timestamp":"2026-08-25T17:00:06.000Z"}"#;
    std::fs::write(&transcript, format!("{prompt}\n{first}\n")).expect("grava");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript.clone(),
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);
    let ms = |n: u64| UNIX_EPOCH + Duration::from_millis(500_000 + n);
    let replies = || {
        ChatHistory::new(dir.path().join("workbenches"), utc)
            .load("w1", None)
            .iter()
            .map(|r| r.turn.reply_text.clone())
            .collect::<Vec<_>>()
    };
    let ends = || {
        ChatHistory::new(dir.path().join("workbenches"), utc)
            .load("w1", None)
            .iter()
            .map(|r| r.turn.end)
            .collect::<Vec<_>>()
    };

    let out = rt.turn_ended(&host, "deck/front", ms(0));
    for (token, job) in out.jobs {
        let done = job.run();
        rt.done(&host, token, done, ms(0));
    }
    assert_eq!(replies(), ["Lendo."], "o que havia no Stop");
    assert_eq!(ends(), [None], "a fala do meio não fechou com marcador");
    assert_eq!(records_planned(&rt.tick(&host, ms(300))), 0, "cedo demais");

    std::fs::write(&transcript, format!("{prompt}\n{first}\n{last}\n{end}\n")).expect("grava");
    let out = rt.tick(&host, ms(600));
    assert_eq!(records_planned(&out), 1, "o turno não estava fechado: relê");
    for (token, job) in out.jobs {
        let done = job.run();
        rt.done(&host, token, done, ms(600));
    }
    assert_eq!(replies(), ["Lendo.\n\nPronto."], "a última fala entrou");
    assert_eq!(
        ends(),
        [Some(Marker::Ok)],
        "a última fala decide o marcador"
    );
    assert_eq!(
        records_planned(&rt.tick(&host, ms(5_000))),
        0,
        "fechado, não relê mais"
    );
}

/// O turno gravado no `Stop` leva o canal: o envio privado pelo chat vira turno
/// privado no histórico; o digitado no terminal fica na Geral (decisão 68).
#[test]
fn o_turno_gravado_leva_o_canal_do_envio() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript = dir.path().join("t.jsonl");
    let line = |uuid: &str, text: &str, secs: u32| {
        format!(
            r#"{{"type":"user","uuid":"{uuid}","timestamp":"2026-08-25T17:00:{secs:02}.000Z","message":{{"content":"{text}"}}}}
{{"type":"assistant","timestamp":"2026-08-25T17:00:{:02}.000Z","message":{{"content":[{{"type":"text","text":"ok"}}]}}}}
{{"type":"system","subtype":"turn_duration","timestamp":"2026-08-25T17:00:{:02}.000Z"}}
"#,
            secs + 1,
            secs + 2
        )
    };
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript.clone(),
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);
    let channel = |id: &str| {
        ChatHistory::new(dir.path().join("workbenches"), utc)
            .load("w1", None)
            .into_iter()
            .find(|r| r.turn.id == id)
            .map(|r| r.turn.private)
    };

    rt.sent(&host, "w1", "front", "só nós", true, at(10));
    std::fs::write(&transcript, line("u1", "só nós", 0)).expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(20));
    run_jobs(&mut rt, &host, out, 20);
    assert_eq!(channel("u1"), Some(true), "enviado pelo privado");

    rt.sent(&host, "w1", "front", "pra todos", false, at(30));
    std::fs::write(&transcript, line("u2", "pra todos", 10)).expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(40));
    run_jobs(&mut rt, &host, out, 40);
    assert_eq!(channel("u2"), Some(false), "enviado pela Geral");

    std::fs::write(&transcript, line("u3", "digitei", 20)).expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(50));
    run_jobs(&mut rt, &host, out, 50);
    assert_eq!(channel("u3"), Some(false), "digitado no terminal");
}

/// A seção FILAS: o resumo e a pergunta vêm prontos do core, o op só vai quando a
/// lista muda, e a fila nova nasce ligada ao agente em foco.
#[test]
fn as_filas_vao_no_op_queues_e_a_nova_liga_ao_agente_em_foco() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);
    assert!(
        sink.publish
            .iter()
            .all(|(_, line)| !line.contains("queues")),
        "sem filas: nenhum op queues"
    );

    host.queues = vec![ChatQueue {
        id: "q1".into(),
        pending: 2,
        asking: false,
        working_with: Some("front".into()),
    }];
    let mut out = Out::default();
    rt.sync(&host, &mut out);
    let value: Value = serde_json::from_str(&out.publish[0].1).expect("json");
    assert_eq!(
        value["ops"][0],
        json!({"op": "queues", "list": [{"id": "q1", "summary": "2 pendentes · com front", "asking": false}]})
    );
    let mut again = Out::default();
    rt.sync(&host, &mut again);
    assert!(again.publish.is_empty(), "igual: nada vai");

    host.queues[0].asking = true;
    let mut asked = Out::default();
    rt.sync(&host, &mut asked);
    let value: Value = serde_json::from_str(&asked.publish[0].1).expect("json");
    assert_eq!(value["ops"][0]["list"][0]["summary"], "? pergunta");
    assert_eq!(value["ops"][0]["list"][0]["asking"], true);

    // Sem escolha do usuário o foco é o primeiro agente vivo.
    assert_eq!(rt.new_queue_agent("w1").as_deref(), Some("front"));
    assert_eq!(rt.new_queue_agent("nao-existe"), None);
}

/// O consumo lido no fim do turno chega ao estado que o ator publica; bancada
/// desconhecida não tem estado.
#[test]
fn o_estado_do_consumo_vem_do_registro_lido_e_so_para_bancada_conhecida() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript: PathBuf = dir.path().join("t.jsonl");
    std::fs::write(
        &transcript,
        r#"{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"id":"m1","model":"claude-opus-5-5","content":[{"type":"text","text":"Pronto. [[ED:ok]]"}],"usage":{"input_tokens":1000,"output_tokens":2000}}}
"#,
    )
    .expect("grava");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript,
            not_before: None,
        },
    );
    let (pill, panel) = rt.usage_state(&host, "w1").expect("bancada conhecida");
    assert_eq!(pill.text, "US$ 0,00");
    assert_eq!(panel.heading, "CONSUMO · DECK");
    assert!(panel.agents.is_empty());

    let out = rt.turn_ended(&host, "deck/front", at(500));
    let after = run_jobs(&mut rt, &host, out, 500);
    assert_eq!(
        after.usage,
        ["w1"],
        "o ator publica o painel da bancada que mudou"
    );
    let (pill, panel) = rt.usage_state(&host, "w1").expect("bancada conhecida");
    assert_ne!(pill.text, "US$ 0,00");
    assert_eq!(panel.agents.len(), 1);
    assert_eq!(panel.agents[0].name, "front");
    assert_eq!(panel.total.amount, pill.text);
    assert!(rt.usage_state(&host, "outra").is_none());
}

/// Um job que dá pânico não pode deixar ninguém esperando nem a bancada presa:
/// quem esperava ganha um erro e a bancada volta a ser lida.
#[test]
fn job_que_da_panico_nao_trava_a_bancada_nem_deixa_ninguem_esperando() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut rt = runtime(dir.path());
    let host = Fake::new("chat");

    // O Refresh em voo segura novos pedidos; se morre, a bancada é liberada.
    let first = rt.subscribe(&host, "w1", None, at(10)).expect("bancada");
    let (_, job) = first.jobs.into_iter().next().expect("job de leitura");
    let kind = job.kind();
    assert_eq!(
        kind,
        JobKind::Refresh {
            workbench: "w1".into()
        }
    );
    let again = rt.subscribe(&host, "w1", None, at(11)).expect("bancada");
    assert!(
        again.jobs.is_empty(),
        "com um Refresh em voo não se pede outro"
    );
    let caught = std::panic::catch_unwind(|| ChatJob::Boom.run());
    assert!(caught.is_err(), "o job de mentira dá pânico");
    let out = rt.failed(&host, 0, &kind, at(12));
    assert!(out.replies.is_empty());
    let later = rt.subscribe(&host, "w1", None, at(13)).expect("bancada");
    assert!(
        later
            .jobs
            .iter()
            .any(|(_, j)| matches!(j, ChatJob::Refresh(_))),
        "a bancada voltou a ser lida"
    );

    // Quem espera `clear` ou `complete` recebe um erro, não silêncio.
    let out = rt.failed(&host, 9, &JobKind::Archive, at(14));
    assert!(matches!(
        out.replies.as_slice(),
        [(9, Answer::Err { status: 500, .. })]
    ));
    let out = rt.failed(&host, 10, &JobKind::Complete, at(14));
    assert!(matches!(
        out.replies.as_slice(),
        [(10, Answer::Err { status: 500, .. })]
    ));

    // O consumo, que andava no job, ganha um registro novo e volta a ser lido.
    let tick = rt.tick(&host, at(20));
    assert!(
        tick.jobs
            .iter()
            .any(|(_, j)| matches!(j, ChatJob::Usage(_)))
    );
    rt.failed(&host, 0, &JobKind::Usage, at(21));
    let tick = rt.tick(&host, at(40));
    assert!(
        tick.jobs
            .iter()
            .any(|(_, j)| matches!(j, ChatJob::Usage(_))),
        "o consumo voltou"
    );
}

/// O `clear_workbench` arquiva sem passar pelo chat e depois avisa a thread: o
/// arquivo vai para `chat-archive/`, e o eco e o que a thread guardava somem.
#[test]
fn arquivar_e_esvaziar_pelo_caminho_do_clear_workbench() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut history = ChatHistory::new(dir.path().join("workbenches"), utc);
    history.append(&record("front", "u1"), "w1");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.activity.insert("deck/front".into(), Activity::Waiting);
    let out = rt.subscribe(&host, "w1", None, at(2_000)).expect("bancada");
    run_jobs(&mut rt, &host, out, 2_000);
    rt.sent(&host, "w1", "front", "eco", false, at(2_001));
    assert_eq!(rt.routes().view("w1").map(|v| v.pending_count()), Some(1));

    let archived = rt.archive_now("w1", at(3_000)).expect("arquivou");
    assert!(archived.to_string_lossy().contains("chat-archive"));
    assert!(rt.archive_now("w1", at(3_001)).is_none(), "já vazia");

    let out = rt.cleared("w1");
    assert!(out.publish.iter().any(|(t, _)| t == "chat/w1"));
    let view = rt.routes().view("w1").expect("view");
    assert_eq!(view.pending_count(), 0);
    assert!(view.blocks().is_empty());
}

/// Uma fala do transcript como o chat deve mostrá-la.
#[derive(Debug, PartialEq)]
enum Said {
    User(String),
    Agent(String),
}

/// O que o transcript diz que foi falado, lido direto do JSON, sem o leitor do
/// core. Fica de fora só o que o produto exclui de propósito:
/// - `tool_use` e `tool_result` (e o pensamento): vão para a linha recolhida
///   dos passos, não são fala;
/// - linha `isMeta`: texto que o CLI injeta (corpo de skill, origem de imagem,
///   aviso de comando local, mensagem de outra sessão);
/// - aviso de tarefa em segundo plano (`origin.kind = task-notification`) e o
///   resumo de compactação (`isCompactSummary`): o CLI escreve, ninguém fala —
///   a resposta que vem depois continua o turno em que o agente estava;
/// - comando de barra (`<command-…>`, `<local-command-…>`), o modo `!`
///   (`<bash-…>`) e a marca do Esc (`[Request interrupted by user…`): não são
///   fala com o agente;
/// - os marcadores `[[ED:…]]`, que saem do texto (e a fala que só tinha o
///   marcador).
fn said(jsonl: &str) -> Vec<Said> {
    use crate::features::dispatch::marker::stripping_markers;
    let mut out = Vec::new();
    for entry in jsonl
        .lines()
        .filter_map(|l| serde_json::from_str::<Value>(l).ok())
    {
        let content = &entry["message"]["content"];
        match entry["type"].as_str() {
            Some("user") => {
                let automatic = entry["isMeta"] == true
                    || entry["isCompactSummary"] == true
                    || entry["origin"]["kind"] == "task-notification";
                let text = match content {
                    Value::String(s) => s.clone(),
                    Value::Array(blocks) => {
                        if blocks.iter().any(|b| b["type"] == "tool_result") {
                            continue;
                        }
                        blocks
                            .iter()
                            .filter(|b| b["type"] == "text")
                            .filter_map(|b| b["text"].as_str())
                            .collect::<Vec<_>>()
                            .join("\n")
                    }
                    _ => continue,
                };
                let text = text.trim();
                let not_speech = [
                    "<command-",
                    "<local-command",
                    "<bash-",
                    "[Request interrupted by user",
                ];
                if automatic || text.is_empty() || not_speech.iter().any(|p| text.starts_with(p)) {
                    continue;
                }
                out.push(Said::User(text.to_owned()));
            }
            Some("assistant") => {
                for block in content.as_array().into_iter().flatten() {
                    if block["type"] != "text" {
                        continue;
                    }
                    let text = stripping_markers(block["text"].as_str().unwrap_or(""));
                    if !text.is_empty() {
                        out.push(Said::Agent(text));
                    }
                }
            }
            _ => {}
        }
    }
    out
}

/// Garantia de ponta a ponta: toda fala trocada no terminal entra no histórico
/// do chat, na ordem. O transcript é uma cópia reduzida de uma sessão real, com
/// todo tipo de linha que ela tinha — prompt digitado no terminal, prompt
/// digitado enquanto o agente trabalhava, turno interrompido com Esc, aviso de
/// tarefa em segundo plano, resumo de compactação, mensagem de outra sessão,
/// comando de barra, modo `!`, resposta sintética, imagem e turnos que fecham
/// em `[[ED:ask]]` e `[[ED:wait]]`. O CLI grava o arquivo aos poucos e o core
/// grava o histórico a cada `Stop`; aqui o arquivo cresce até cada fim de turno
/// e o `Stop` chega ali. A thread olha os dois canais: o canal (Geral ou
/// privado) é outra regra, e a perda é a que importa aqui.
#[test]
fn toda_fala_do_terminal_entra_no_historico_do_chat_na_ordem() {
    let fixture = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("fixtures/chat/transcript-real.jsonl");
    let jsonl = std::fs::read_to_string(fixture).expect("fixture");
    let dir = tempfile::tempdir().expect("pasta");
    let transcript = dir.path().join("t.jsonl");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript.clone(),
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);
    let mut written = String::new();
    for (n, line) in jsonl.lines().enumerate() {
        written.push_str(line);
        written.push('\n');
        if line.contains(r#""subtype":"stop_hook_summary""#) {
            std::fs::write(&transcript, &written).expect("grava");
            let now = 1_000 + n as u64;
            let out = rt.turn_ended(&host, "deck/front", at(now));
            run_jobs(&mut rt, &host, out, now);
        }
    }

    let records = ChatHistory::new(dir.path().join("workbenches"), utc).load("w1", None);
    let front = ChatParticipant {
        id: "front".into(),
        address: "deck/front".into(),
        is_agent: true,
        role: None,
        activity: Activity::Ready,
        screen: None,
        voice: false,
        face: Default::default(),
    };
    let thread = build(&[front], |p| super::runtime::turns_of(&records, &p.id));
    let shown: Vec<(bool, String)> = thread
        .iter()
        .filter_map(|m| match m {
            ChatMessage::Prompt { text, .. } => Some((true, text.clone())),
            ChatMessage::Reply { turn, .. } => Some((false, turn.reply_text.clone())),
            ChatMessage::Pending { .. } => None,
        })
        .collect();

    let expected = said(&jsonl);
    assert!(
        expected.len() > 40,
        "a fixture tem falas: {}",
        expected.len()
    );
    // Cursor sobre a thread: cada fala tem de aparecer depois da anterior — na
    // mesma bolha de resposta, mais adiante no texto.
    let (mut index, mut offset) = (0usize, 0usize);
    for item in &expected {
        let found = shown
            .iter()
            .enumerate()
            .skip(index)
            .find_map(|(i, (prompt, text))| {
                let from = if i == index { offset } else { 0 };
                match item {
                    Said::User(want) if *prompt && from == 0 => {
                        (text == want).then_some((i, text.len()))
                    }
                    Said::Agent(want) if !*prompt => text
                        .get(from..)
                        .and_then(|rest| rest.find(want.as_str()))
                        .map(|at| (i, from + at + want.len())),
                    _ => None,
                }
            });
        let Some((i, end)) = found else {
            panic!("fora do chat (ou fora de ordem): {item:?}");
        };
        index = i;
        offset = end;
    }
}

/// O caso que sumia da Geral: o agente fecha o turno esperando tarefas em
/// segundo plano, o aviso de cada tarefa chega como linha `user`, e a última
/// fala vem depois dele. O aviso não é prompt: a fala continua o turno do envio
/// pela Geral e fica na Geral, com o marcador fora (decisão 60).
#[test]
fn a_fala_depois_do_aviso_de_tarefa_continua_o_turno_e_fica_na_geral() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript = dir.path().join("t.jsonl");
    let prompt = r#"{"type":"user","uuid":"u1","timestamp":"2026-12-03T19:51:04.000Z","origin":{"kind":"human"},"message":{"role":"user","content":"gera a alpha"}}"#;
    let first = r#"{"type":"assistant","timestamp":"2026-12-03T19:51:59.000Z","message":{"content":[{"type":"text","text":"Vou lançar como alpha.4.\n\n[[ED:wait]]"}]}}"#;
    let end = |secs: u32| {
        format!(
            r#"{{"type":"system","subtype":"stop_hook_summary","timestamp":"2026-12-03T19:5{secs}:00.000Z"}}"#
        )
    };
    let notice = r#"{"type":"user","uuid":"n1","timestamp":"2026-12-03T19:53:32.000Z","origin":{"kind":"task-notification"},"message":{"role":"user","content":"<task-notification>\n<task-id>b1</task-id>\n<status>completed</status>\n</task-notification>"}}"#;
    let last = r#"{"type":"assistant","timestamp":"2026-12-03T19:54:41.000Z","message":{"content":[{"type":"text","text":"A versão está pronta:\n\n```\n! git push\n```\n\n1. confira\n2. publique\n\n[[ED:ask]]"}]}}"#;
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript.clone(),
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);
    rt.sent(&host, "w1", "front", "gera a alpha", false, at(10));
    let records = || ChatHistory::new(dir.path().join("workbenches"), utc).load("w1", None);

    std::fs::write(&transcript, format!("{prompt}\n{first}\n{}\n", end(2))).expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(20));
    run_jobs(&mut rt, &host, out, 20);
    std::fs::write(
        &transcript,
        format!(
            "{prompt}\n{first}\n{}\n{notice}\n{last}\n{}\n",
            end(2),
            end(4)
        ),
    )
    .expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(30));
    run_jobs(&mut rt, &host, out, 30);

    let written = records();
    assert_eq!(written.len(), 1, "o aviso não abre turno: {written:?}");
    let turn = &written[0].turn;
    assert_eq!(turn.prompt, "gera a alpha");
    assert!(!turn.private, "enviado pela Geral, continua na Geral");
    assert_eq!(
        turn.reply_text,
        "Vou lançar como alpha.4.\n\nA versão está pronta:\n\n```\n! git push\n```\n\n1. confira\n2. publique"
    );
}

/// Prompt digitado enquanto o agente trabalhava e turno interrompido não têm
/// `Stop` próprio: entram no histórico no `Stop` do turno seguinte.
#[test]
fn turno_sem_stop_proprio_entra_no_stop_do_seguinte() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript = dir.path().join("t.jsonl");
    let turn = |uuid: &str, text: &str, secs: u32| {
        format!(
            r#"{{"type":"user","uuid":"{uuid}","timestamp":"2026-08-25T17:00:{secs:02}.000Z","message":{{"content":"{text}"}}}}
{{"type":"assistant","timestamp":"2026-08-25T17:00:{:02}.000Z","message":{{"content":[{{"type":"text","text":"ok {uuid}"}}]}}}}
"#,
            secs + 1
        )
    };
    let end =
        r#"{"type":"system","subtype":"stop_hook_summary","timestamp":"2026-08-25T17:00:59.000Z"}"#;
    let interrupted = r#"{"type":"user","timestamp":"2026-08-25T17:00:15.000Z","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#;
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript.clone(),
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);

    std::fs::write(&transcript, format!("{}{end}\n", turn("u1", "um", 0))).expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(20));
    run_jobs(&mut rt, &host, out, 20);
    std::fs::write(
        &transcript,
        format!(
            "{}{end}\n{}{}{interrupted}\n{}{end}\n",
            turn("u1", "um", 0),
            turn("u2", "dois", 10),
            turn("u3", "três", 12),
            turn("u4", "quatro", 20)
        ),
    )
    .expect("grava");
    let out = rt.turn_ended(&host, "deck/front", at(30));
    run_jobs(&mut rt, &host, out, 30);

    let ids: Vec<String> = ChatHistory::new(dir.path().join("workbenches"), utc)
        .load("w1", None)
        .into_iter()
        .map(|r| r.turn.id)
        .collect();
    assert_eq!(
        ids,
        ["u1", "u2", "u3", "u4"],
        "a marca do Esc não vira turno"
    );
}

fn block_ids(rt: &ChatRuntime) -> Vec<String> {
    wire(&rt.snapshot("w1", None).expect("retrato"))["blocks"]
        .as_array()
        .expect("blocos")
        .iter()
        .filter_map(|b| b["id"].as_str().map(str::to_owned))
        .collect()
}

/// O histórico que cresce é lido só do ponto em que parou: o começo do arquivo
/// não passa de novo pelo parser. O turno regravado fica no lugar do primeiro,
/// com o texto novo.
#[test]
fn o_historico_que_cresce_e_lido_so_do_fim_e_o_regravado_fica_no_lugar() {
    let dir = tempfile::tempdir().expect("pasta");
    let mut history = ChatHistory::new(dir.path().join("workbenches"), utc);
    history.append(&record("front", "u1"), "w1");
    let mut rt = runtime(dir.path());
    let host = Fake::new("chat");
    let out = rt.subscribe(&host, "w1", None, at(2_000)).expect("bancada");
    run_jobs(&mut rt, &host, out, 2_000);
    assert_eq!(block_ids(&rt), ["p|u1", "h|u1", "b|u1|0"]);

    // O começo do arquivo vira lixo do mesmo tamanho: quem relesse tudo
    // perderia o u1.
    let file = dir.path().join("workbenches/w1/chat.jsonl");
    let size = std::fs::metadata(&file).expect("arquivo").len() as usize;
    std::fs::write(&file, format!("{}\n", "x".repeat(size - 1))).expect("grava");
    let mut history = ChatHistory::new(dir.path().join("workbenches"), utc);
    let mut again = record("front", "u1");
    again.turn.reply_text = "refeito".into();
    history.append(&again, "w1");
    history.append(&record("back", "u2"), "w1");

    let out = rt.subscribe(&host, "w1", None, at(2_010)).expect("bancada");
    run_jobs(&mut rt, &host, out, 2_010);
    let ids = block_ids(&rt);
    assert_eq!(ids.first().map(String::as_str), Some("p|u1"), "{ids:?}");
    assert!(ids.contains(&"p|u2".to_owned()), "{ids:?}");
    let snapshot = wire(&rt.snapshot("w1", None).expect("retrato"));
    assert!(
        snapshot.to_string().contains("refeito"),
        "vale a última versão do u1"
    );
}

/// A leitura que volta igual não remonta a thread nem manda nada à UI: com
/// histórico grande, remontar a cada tique ocupava o core inteiro.
#[test]
fn leitura_sem_novidade_nao_remonta_nem_publica() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript: PathBuf = dir.path().join("t.jsonl");
    std::fs::write(
        &transcript,
        format!(
            "{}\n{}\n",
            r#"{"type":"user","uuid":"u1","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"faz"}}"#,
            r#"{"type":"assistant","timestamp":"2026-08-25T17:00:01.000Z","message":{"content":[{"type":"text","text":"Vou olhar."}]}}"#
        ),
    )
    .expect("grava");
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript,
            not_before: None,
        },
    );
    host.activity.insert("deck/front".into(), Activity::Working);
    let out = rt.tick(&host, at(101));
    let first = run_jobs(&mut rt, &host, out, 101);
    assert!(first.publish.iter().any(|(t, _)| t == "chat/w1"));

    let before = rt.rebuilds;
    let out = rt.tick(&host, at(102));
    assert_eq!(refreshes(&out), 1, "o agente trabalha: a leitura acontece");
    let second = run_jobs(&mut rt, &host, out, 102);
    assert_eq!(rt.rebuilds, before, "a thread não foi remontada");
    assert!(
        !second.publish.iter().any(|(t, _)| t == "chat/w1"),
        "nada mudou: {:?}",
        second.publish
    );
}

/// Você manda com o agente trabalhando: a bolha que ainda não pôde ir diz por
/// quê, a mensagem lida no meio do turno a confirma, e a fala de antes continua
/// na conversa, acima dela.
#[test]
fn a_mensagem_no_meio_do_turno_confirma_o_eco_e_parte_a_resposta() {
    let dir = tempfile::tempdir().expect("pasta");
    let transcript = dir.path().join("t.jsonl");
    let first = r#"{"type":"user","uuid":"u1","timestamp":"2026-08-25T17:00:00.000Z","message":{"content":"faz"}}
{"type":"assistant","timestamp":"2026-08-25T17:00:09.000Z","message":{"content":[{"type":"text","text":"primeira parte"}]}}
"#;
    // A hora é a do envio, anterior à fala que já estava no arquivo.
    let queued = r#"{"type":"attachment","uuid":"q1","timestamp":"2026-08-25T17:00:05.000Z","attachment":{"type":"queued_command","prompt":"muda isso","commandMode":"prompt","origin":{"kind":"human"}}}
{"type":"attachment","uuid":"q2","timestamp":"2026-08-25T17:00:06.000Z","attachment":{"type":"queued_command","prompt":"<task-notification>x</task-notification>","commandMode":"task-notification"}}
"#;
    let second = r#"{"type":"assistant","timestamp":"2026-08-25T17:00:12.000Z","message":{"content":[{"type":"text","text":"mudei"}]}}
{"type":"system","subtype":"stop_hook_summary","timestamp":"2026-08-25T17:00:13.000Z"}
"#;
    let mut rt = runtime(dir.path());
    let mut host = Fake::new("chat");
    host.activity.insert("deck/front".into(), Activity::Working);
    host.sources.insert(
        "front".into(),
        Source {
            path: transcript.clone(),
            not_before: None,
        },
    );
    let mut sink = Out::default();
    rt.sync(&host, &mut sink);
    let blocks = |rt: &ChatRuntime| -> Vec<Value> {
        wire(&rt.routes().snapshot_of("w1", None).expect("chat"))["blocks"]
            .as_array()
            .cloned()
            .unwrap_or_default()
    };
    std::fs::write(&transcript, first).expect("grava");
    let out = rt.tick(&host, at(10));
    run_jobs(&mut rt, &host, out, 10);
    host.held = vec![("muda isso".into(), Hold::Question)];
    rt.sent(&host, "w1", "front", "muda isso", false, at(11));
    let out = rt.tick(&host, at(12));
    run_jobs(&mut rt, &host, out, 12);
    let echo = blocks(&rt)
        .into_iter()
        .find(|b| b["pending"] == true)
        .expect("eco");
    assert_eq!(echo["waits"], "question");
    let key = echo["message_key"].as_str().expect("chave");
    assert_eq!(
        rt.pending_of("w1", key),
        Some(("front".into(), "muda isso".into()))
    );

    host.held.clear();
    let out = rt.tick(&host, at(13));
    run_jobs(&mut rt, &host, out, 13);
    assert!(blocks(&rt).iter().all(|b| b.get("waits").is_none()));

    // O gancho do prompt novo vem antes da linha dele, e o arquivo já andou.
    let began = super::time::parse_iso("2026-08-25T17:00:13.000Z").expect("hora");
    host.sources.get_mut("front").expect("fonte").not_before = Some(began);
    std::fs::write(&transcript, format!("{first}\n")).expect("grava");
    let out = rt.tick(&host, at(14));
    run_jobs(&mut rt, &host, out, 14);
    assert!(
        blocks(&rt).iter().any(|b| b["message_key"] == "r|u1"),
        "o turno de antes não some enquanto o novo não chega"
    );

    std::fs::write(&transcript, format!("{first}\n{queued}")).expect("grava");
    // A leitura ao vivo pede a gravação da parte de antes: roda também o job
    // que nasce de outro.
    let mut jobs = rt.tick(&host, at(15)).jobs;
    while let Some((token, job)) = jobs.pop() {
        jobs.extend(rt.done(&host, token, job.run(), at(15)).jobs);
    }
    let now = blocks(&rt);
    assert!(now.iter().all(|b| b["pending"] != true), "{now:?}");
    let place = |key: &str| now.iter().position(|b| b["message_key"] == key);
    assert!(place("r|u1").is_some(), "a fala de antes fica: {now:?}");
    assert!(place("r|u1") < place("p|q1"), "{now:?}");

    // A releitura parte da linha da mensagem: ela não pode subir.
    std::fs::write(&transcript, format!("{first}\n{queued}\n")).expect("grava");
    let out = rt.tick(&host, at(16));
    run_jobs(&mut rt, &host, out, 16);
    let now = blocks(&rt);
    let place = |key: &str| now.iter().position(|b| b["message_key"] == key);
    assert!(
        place("p|q1").is_some() && place("r|u1") < place("p|q1"),
        "{now:?}"
    );

    std::fs::write(&transcript, format!("{first}\n{queued}\n{second}")).expect("grava");
    host.activity.insert("deck/front".into(), Activity::Waiting);
    let out = rt.turn_ended(&host, "deck/front", at(20));
    run_jobs(&mut rt, &host, out, 20);
    let written: Vec<(String, String)> = ChatHistory::new(dir.path().join("workbenches"), utc)
        .load("w1", None)
        .into_iter()
        .map(|r| (r.turn.prompt, r.turn.reply_text))
        .collect();
    assert_eq!(
        written,
        [
            ("faz".to_owned(), "primeira parte".to_owned()),
            ("muda isso".to_owned(), "mudei".to_owned())
        ]
    );
}
