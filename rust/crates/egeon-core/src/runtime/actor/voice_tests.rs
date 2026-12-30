use std::collections::HashSet;
use std::time::{Duration, SystemTime};

use serde_json::{Value, json};
use tokio::sync::{mpsc, oneshot};

use super::super::Client;
use super::super::processes_commands::support::Rig;
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::agent::model::AgentProfile;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::voice::HOLD_SPACE;
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::chat::VoiceTarget;
use crate::protocol::message::{CommandKind, Reply, Topic};
use crate::runtime::org::screen_id;

const RULE: &str = "────────────────────────────────────────";

/// A bancada "deck" com o agente `a` (perfil com voz, config própria), o
/// agente `x` (perfil sem voz) e o shell `sh`, e um cliente assinando o chat.
struct Deck {
    rig: Rig,
    bench: String,
    events: mpsc::Receiver<crate::runtime::actor::WireLine>,
    config: std::path::PathBuf,
}

fn deck() -> Deck {
    let mut rig = Rig::new();
    let config = rig.dir.path().join("claude-config");
    std::fs::create_dir_all(&config).unwrap();
    let mut a = NodeConfig::new(NodeKind::Agent, "a");
    a.agent = Some("voz".into());
    a.config = Some(config.to_string_lossy().into_owned());
    let mut x = NodeConfig::new(NodeKind::Agent, "x");
    x.agent = Some("muda".into());
    let bench = WorkbenchConfig::new(
        "deck",
        rig.dir.path().to_string_lossy(),
        vec![a, x, NodeConfig::new(NodeKind::Shell, "sh")],
    );
    let id = bench.id.clone();
    rig.actor.org.state.workbenches.push(bench);
    let mut voz = AgentProfile::new("Claude Code", &["/bin/zsh"]);
    voz.voice = Some(HOLD_SPACE.into());
    rig.actor.org.profiles.insert("voz".into(), voz);
    rig.actor
        .org
        .profiles
        .insert("muda".into(), AgentProfile::new("Codex", &["/bin/zsh"]));
    rig.actor.open_terminals(&id);
    rig.actor.dispatch_tick(SystemTime::now());
    let (queue, events) = mpsc::channel(256);
    let (alive, _) = oneshot::channel();
    rig.actor.clients.insert(
        900,
        Client {
            window: true,
            queue,
            _alive: alive,
            topics: HashSet::from([Topic::Chat(WorkbenchId::new(&id).unwrap())]),
            resync: HashSet::new(),
        },
    );
    Deck {
        rig,
        bench: id,
        events,
        config,
    }
}

impl Deck {
    fn target(&self, node: &str) -> VoiceTarget {
        VoiceTarget {
            workbench: WorkbenchId::new(&self.bench).unwrap(),
            to: NodeId::new(node).unwrap(),
            private: false,
        }
    }

    fn hold(&mut self, node: &str) -> Reply {
        let target = self.target(node);
        self.rig
            .actor
            .voice_command(900, 1, CommandKind::VoiceHold(target))
    }

    fn release(&mut self, node: &str) -> Reply {
        let target = self.target(node);
        self.rig
            .actor
            .voice_command(900, 2, CommandKind::VoiceRelease(target))
    }

    fn id(&self) -> NodeId {
        screen_id(&self.bench, "a").unwrap()
    }

    /// O que o core escreveu no pty de `a` desde a última leitura.
    fn written(&self) -> Vec<u8> {
        let (log, _, _) = self.rig.pty.child(0);
        std::mem::take(&mut *log.writes.lock().unwrap())
    }

    /// Uma caixa de prompt nova embaixo da tela, como o CLI redesenha.
    fn show(&mut self, prompt: &str, footer: &str) {
        let id = self.id();
        let generation = self.rig.actor.nodes[&id].generation;
        let text = format!("{RULE}\n❯ {prompt}\n{RULE}\n  {footer}\n");
        self.rig.actor.output(id, generation, text.as_bytes());
    }

    /// Os `voice` publicados no chat da bancada desde a última leitura.
    fn voice(&mut self) -> Vec<Value> {
        let mut out = Vec::new();
        while let Ok(line) = self.events.try_recv() {
            let value: Value = serde_json::from_slice(&line).unwrap();
            assert_eq!(value["topic"], format!("chat/{}", self.bench));
            out.push(value["voice"].clone());
        }
        out
    }

    /// Tudo o que chegou ao cliente desde a última leitura, cru.
    fn lines(&mut self) -> Vec<String> {
        let mut out = Vec::new();
        while let Ok(line) = self.events.try_recv() {
            out.push(String::from_utf8_lossy(&line).into_owned());
        }
        out
    }

    fn settings(&self, value: Value) {
        std::fs::write(self.config.join("settings.json"), value.to_string()).unwrap();
    }
}

fn error(reply: &Reply) -> Option<String> {
    let value = serde_json::to_value(reply).unwrap();
    value["error"].as_str().map(str::to_owned)
}

#[tokio::test]
async fn segurar_repete_o_espaco_soltar_para_e_o_enter_espera_o_texto() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true, "mode": "hold"}}));
    d.show("", "? for shortcuts");
    d.written();
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);

    assert_eq!(error(&d.hold("a")), None);
    assert_eq!(d.written(), b" ", "o primeiro Espaço sai no aperto");
    assert_eq!(d.voice(), vec![json!({"node": "a", "state": "warming"})]);
    for step in 1..=4 {
        d.rig.actor.voice_tick(at(step * 60));
    }
    assert_eq!(d.written(), b"    ", "um Espaço por pulso vencido");
    d.show("", "listening…");
    d.rig.actor.voice_tick(at(300));
    assert_eq!(d.voice(), vec![json!({"node": "a", "state": "recording"})]);
    d.written();

    assert_eq!(error(&d.release("a")), None);
    assert_eq!(
        d.voice(),
        vec![json!({"node": "a", "state": "transcribing"})]
    );
    d.rig.actor.voice_tick(at(400));
    d.show("abre o", "Transcribing…");
    d.rig.actor.voice_tick(at(500));
    assert_eq!(d.written(), b"", "soltou: nem Espaço nem Enter");
    d.show("abre o arquivo", "? for shortcuts");
    d.rig.actor.voice_tick(at(600));
    assert_eq!(d.written(), b"", "o texto acabou de chegar");
    d.rig.actor.voice_tick(at(1_100));
    assert_eq!(d.written(), b"\r");
    assert_eq!(
        d.voice(),
        vec![json!({"node": "a", "state": "sent", "text": "abre o arquivo"})]
    );
    assert!(d.rig.actor.voice.sessions.is_empty(), "a sessão acabou");
}

#[tokio::test]
async fn sem_texto_nao_manda_enter_e_avisa() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.show("", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    for step in 1..=5 {
        d.rig.actor.voice_tick(at(step * 60));
    }
    d.release("a");
    d.written();
    d.voice();
    for step in 1..=10 {
        d.rig.actor.voice_tick(at(300 + step * 400));
    }
    assert_eq!(d.written(), b"");
    let last = d.voice().pop().unwrap();
    assert_eq!(last["state"], "error");
    assert!(
        last["message"]
            .as_str()
            .unwrap()
            .starts_with("Nada foi transcrito")
    );
}

/// Sem `voice` ligado no `settings.json` da config do nó, o app liga com o
/// `/voice hold`.
#[tokio::test]
async fn voz_desligada_liga_pelo_voice_hold() {
    let mut d = deck();
    d.show("", "? for shortcuts");
    d.written();
    assert_eq!(error(&d.hold("a")), None);
    assert_eq!(d.written(), b"/voice hold");
    let enabling = d.voice().pop().unwrap();
    assert_eq!(enabling["state"], "enabling");
    assert!(
        enabling["message"]
            .as_str()
            .unwrap()
            .contains("fora do Egeon"),
        "avisa que vale fora do app"
    );
}

#[tokio::test]
async fn so_o_cli_com_voz_e_o_terminal_de_pe() {
    let mut d = deck();
    assert_eq!(error(&d.hold("x")).as_deref(), Some("O Codex não tem voz"));
    assert_eq!(error(&d.hold("sh")).as_deref(), Some("Só agente tem voz"));
    assert!(error(&d.hold("zz")).unwrap().starts_with("nó desconhecido"));
    assert_eq!(error(&d.release("zz")), None, "soltar sem aperto é nada");

    let id = d.id();
    if let Some(node) = d.rig.actor.nodes.get_mut(&id) {
        node.info.alive = false;
    }
    assert_eq!(
        error(&d.hold("a")).as_deref(),
        Some("O terminal está parado")
    );
    assert_eq!(d.written(), b"", "recusa não escreve nada");
}

/// Com um diálogo do CLI aberto o Espaço escolheria opção: recusa. Com o
/// `[[ED:ask]]` escrito a voz passa, como o chat.
#[tokio::test]
async fn dialogo_aberto_recusa() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.rig
        .actor
        .dispatch
        .coordination
        .dispatcher
        .dialog_opened("deck/a", false);
    assert_eq!(
        error(&d.hold("a")).as_deref(),
        Some("Há um diálogo aberto no terminal: responda por ele")
    );
}

/// A conexão que apertou caiu segurando: o botão solta sozinho, sem esperar o
/// teto.
#[tokio::test]
async fn conexao_que_cai_solta_o_botao() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.show("", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    for step in 1..=5 {
        d.rig.actor.voice_tick(at(step * 60));
    }
    d.voice();
    d.rig.actor.voice_client_gone(900, at(320));
    assert_eq!(
        d.voice(),
        vec![json!({"node": "a", "state": "transcribing"})]
    );
    d.written();
    d.rig.actor.voice_tick(at(400));
    assert_eq!(d.written(), b"", "solto: sem Espaço");
}

/// Do chat privado, o eco entra na thread privada na hora, como o
/// `chat_send`.
#[tokio::test]
async fn soltar_no_privado_marca_o_eco() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    let wb = WorkbenchId::new(&d.bench).unwrap();
    d.rig.actor.chat_subscribe(&wb, None);
    d.show("", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    for step in 1..=5 {
        d.rig.actor.voice_tick(at(step * 60));
    }
    d.lines();
    let mut target = d.target("a");
    target.private = true;
    d.rig
        .actor
        .voice_command(900, 2, CommandKind::VoiceRelease(target));
    d.show("faz o deploy", "? for shortcuts");
    d.rig.actor.voice_tick(at(500));
    d.rig.actor.voice_tick(at(1_000));
    assert!(d.written().ends_with(b"\r"));
    let lines = d.lines();
    let echo = lines
        .iter()
        .find(|l| l.contains("faz o deploy") && l.contains("\"pending\":true"))
        .unwrap_or_else(|| panic!("sem eco no chat: {lines:?}"));
    assert!(echo.contains("\"private\":true"), "{echo}");
}

/// O participante do chat diz se tem voz: o composer esconde o botão de quem
/// não tem.
#[tokio::test]
async fn o_participante_diz_quem_tem_voz() {
    let mut d = deck();
    let wb = WorkbenchId::new(&d.bench).unwrap();
    d.rig.actor.chat_subscribe(&wb, None);
    let mut found: Vec<(String, Value)> = Vec::new();
    fn walk(v: &Value, out: &mut Vec<(String, Value)>) {
        match v {
            Value::Object(map) => {
                if let (Some(id), Some(_)) = (map.get("id"), map.get("activity")) {
                    out.push((id.as_str().unwrap_or("").to_owned(), v.clone()));
                }
                map.values().for_each(|x| walk(x, out));
            }
            Value::Array(list) => list.iter().for_each(|x| walk(x, out)),
            _ => {}
        }
    }
    for line in d.lines() {
        walk(&serde_json::from_str(&line).unwrap(), &mut found);
    }
    let of = |id: &str| {
        found
            .iter()
            .rev()
            .find(|(i, _)| i == id)
            .map(|(_, v)| v.clone())
    };
    assert_eq!(of("a").expect("participante a")["voice"], true);
    assert!(of("x").expect("participante x").get("voice").is_none());
    assert!(of("sh").expect("participante sh").get("voice").is_none());
}

/// Com a voz no prompt, o que chega pela fila espera: senão o texto injetado
/// se misturaria com a transcrição. Acabou a voz, sai.
#[tokio::test]
async fn a_fila_espera_a_voz() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.show("", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    let bench = d.bench.clone();
    d.rig
        .actor
        .dispatch_send(&bench, "a", "recado do vizinho", false)
        .unwrap();
    d.written();
    for step in 1..=20 {
        d.rig.actor.dispatch_tick(at(10_000 + step * 2_000));
    }
    let held = String::from_utf8_lossy(&d.written()).into_owned();
    assert!(!held.contains("recado"), "a fila esperou: {held:?}");

    d.release("a");
    d.rig.actor.voice_client_gone(900, at(100));
    for step in 1..=10 {
        d.rig.actor.voice_tick(at(60_000 + step * 400));
    }
    assert!(d.rig.actor.voice.sessions.is_empty());
    for step in 1..=20 {
        d.rig.actor.dispatch_tick(at(80_000 + step * 2_000));
    }
    let after = String::from_utf8_lossy(&d.written()).into_owned();
    assert!(
        after.contains("recado do vizinho"),
        "a voz acabou, a fila saiu: {after:?}"
    );
}

/// Um diálogo que o gancho marcou no meio do aperto: o Espaço para na hora.
#[tokio::test]
async fn dialogo_no_meio_do_aperto_para_a_voz() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.show("", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    d.rig.actor.voice_tick(at(60));
    d.written();
    d.voice();
    d.rig
        .actor
        .dispatch
        .coordination
        .dispatcher
        .dialog_opened("deck/a", true);
    d.rig.actor.voice_tick(at(120));
    d.rig.actor.voice_tick(at(180));
    assert_eq!(d.written(), b"", "nem um Espaço no diálogo");
    let last = d.voice().pop().unwrap();
    assert_eq!(last["state"], "error");
    assert!(d.rig.actor.voice.sessions.is_empty());
}

/// Solto no aquecimento, o apagar só tira o que mede na tela; sem o cursor
/// desenhado do Claude para medir, não apaga nada.
#[tokio::test]
async fn sem_medida_nao_apaga() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.show("meu rascunho", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    d.rig.actor.voice_tick(at(60));
    d.release("a");
    d.written();
    d.rig.actor.voice_tick(at(400));
    assert_eq!(d.written(), b"", "nenhum DEL às cegas");
    assert_eq!(d.voice().pop().unwrap()["state"], "idle");
}

/// A bancada renomeada no meio do aperto: o fim da voz ainda solta a fila do
/// alvo, que passou a atender pelo nome novo.
#[tokio::test]
async fn renomear_no_meio_da_voz_nao_prende_a_fila() {
    let mut d = deck();
    d.settings(json!({"voice": {"enabled": true}}));
    d.show("", "? for shortcuts");
    let start = SystemTime::now();
    let at = |ms: u64| start + Duration::from_millis(ms);
    d.hold("a");
    d.rig.actor.dispatch_rename("deck/a", "nova/a");
    let live = d.rig.actor.voice.sessions.values().next().unwrap();
    assert_eq!(live.address, "nova/a");
    d.rig.actor.voice_client_gone(900, at(50));
    for step in 1..=10 {
        d.rig.actor.voice_tick(at(1_000 + step * 400));
    }
    assert!(d.rig.actor.voice.sessions.is_empty());
    let target = d
        .rig
        .actor
        .dispatch
        .coordination
        .dispatcher
        .target("nova/a");
    assert!(
        target.is_some_and(|t| !t.voice_held()),
        "a fila do nome novo está livre"
    );
}
