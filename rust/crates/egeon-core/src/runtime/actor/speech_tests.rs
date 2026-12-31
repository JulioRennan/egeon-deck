use std::sync::Arc;
use std::time::{Duration, SystemTime};

use super::super::processes_commands::support::{Rig, request};
use super::IDLE;
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::commons::paths::Flavor;
use crate::features::agent::model::AgentProfile;
use crate::features::chat::runtime::Said;
use crate::features::duo::model::{DuoId, Profile};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::speech::mode::Phase;
use crate::features::speech::{BRIEF, Delta};
use crate::features::workbench::model::WorkbenchConfig;
use crate::ports::voice::{VoiceEvent, VoiceOrder};
use crate::protocol::dictation::{DictationKey, DictationPhase};
use crate::protocol::duo::{DuoRef, DuoTone};
use crate::protocol::message::{CommandKind, Reply};
use crate::protocol::node::NodeTarget;
use crate::protocol::routes::FeatureRoute;
use crate::protocol::voice_mode::{VoiceChoice, VoiceMode, VoiceMute};
use crate::protocol::voice_words::{TryVoiceWord, VoiceWord};
use crate::runtime::fakes::FakeVoice;

fn heard(text: String) -> VoiceEvent {
    VoiceEvent::Heard {
        text,
        late: Duration::from_secs(1),
    }
}

struct Deck {
    rig: Rig,
    voice: Arc<FakeVoice>,
    bench: WorkbenchId,
}

/// A bancada "deck" com os agentes `a` e `b`, o `mudo`, de um CLI que só
/// responde na tela, e o shell `sh`.
fn deck(flavor: Flavor, installed: bool) -> Deck {
    let mut rig = Rig::with_flavor(flavor);
    let voice = Arc::new(FakeVoice {
        installed,
        ..FakeVoice::default()
    });
    rig.actor.drivers.voice = voice.clone();
    let agent = |id: &str| {
        let mut node = NodeConfig::new(NodeKind::Agent, id);
        node.agent = Some("voz".into());
        node
    };
    let mut mute = agent("mudo");
    mute.agent = Some("so-tela".into());
    let bench = WorkbenchConfig::new(
        "deck",
        rig.dir.path().to_string_lossy(),
        vec![
            agent("a"),
            agent("b"),
            mute,
            NodeConfig::new(NodeKind::Shell, "sh"),
        ],
    );
    let id = WorkbenchId::new(&bench.id).unwrap();
    rig.actor.org.state.workbenches.push(bench);
    let plain = AgentProfile::new("Agente", &["/bin/zsh"]);
    let profiles = &mut rig.actor.org.profiles;
    profiles.insert("so-tela".into(), plain.clone());
    profiles.insert(
        "voz".into(),
        AgentProfile {
            config_env: Some("CLAUDE_CONFIG_DIR".into()),
            ..plain
        },
    );
    rig.actor.open_terminals(id.as_str());
    rig.actor.dispatch_tick(SystemTime::now());
    Deck {
        rig,
        voice,
        bench: id,
    }
}

impl Deck {
    fn run(&mut self, kind: CommandKind) -> Option<String> {
        let reply: Reply = self.rig.actor.speech_command(1, kind);
        serde_json::to_value(reply).unwrap()["error"]
            .as_str()
            .map(str::to_owned)
    }

    fn enter(&mut self, node: &str) -> Option<String> {
        self.run(CommandKind::VoiceModeStart(NodeTarget {
            workbench: self.bench.clone(),
            node: NodeId::new(node).unwrap(),
        }))
    }

    fn said(&mut self, node: &str, turn: &str, text: &str) {
        self.rig.actor.speech_said(&Said {
            workbench: self.bench.to_string(),
            node: node.into(),
            turn: turn.into(),
            text: text.into(),
        });
    }

    fn told(&mut self, event: VoiceEvent) {
        let generation = self.rig.actor.speech.generation;
        self.rig.actor.speech_event(generation, event);
    }

    fn state(&self) -> VoiceMode {
        self.rig.actor.speech_state().expect("no modo")
    }

    fn last(&self) -> VoiceOrder {
        self.voice.orders(0).last().cloned().unwrap()
    }
}

#[tokio::test]
async fn a_conversa_so_existe_no_modo() {
    let mut d = deck(Flavor::Dev, true);
    d.said("a", "t0", "Pronto.");
    assert_eq!(d.voice.opened(), 0, "fora do modo ninguém fala");
    assert!(d.rig.actor.speech_state().is_none());

    assert_eq!(d.enter("a"), None);
    assert_eq!(d.voice.orders(0), vec![VoiceOrder::Listen(true)]);
    assert_eq!(d.state().phase, Phase::Loading);
    d.told(VoiceEvent::Ready);
    assert_eq!(d.state().phase, Phase::Listening);
    d.said("a", "t0", "Pronto.");
    assert_eq!(
        d.state().phase,
        Phase::Listening,
        "o turno de antes, relido"
    );

    d.told(VoiceEvent::Hearing);
    d.told(heard("Terminou?".into()));
    assert_eq!(d.state().phase, Phase::Thinking);
    assert_eq!(d.state().heard.as_deref(), Some("Terminou?"));
    assert_eq!(d.state().notice, None, "entregue sem ninguém no chat");

    d.said("b", "t1", "Não é comigo.");
    assert_eq!(d.state().phase, Phase::Thinking, "só fala o da conversa");
    d.said("a", "t1", "Terminei.");
    assert_eq!(
        d.last(),
        VoiceOrder::Say {
            id: 1,
            voice: "female".into(),
            pieces: vec!["Terminei.".into()],
            more: false
        }
    );
    d.told(VoiceEvent::Said(1));
    assert_eq!(d.state().phase, Phase::Listening);
}

#[tokio::test]
async fn sair_fecha_o_microfone_e_voltar_espera_so_ele() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    d.told(VoiceEvent::Ready);
    d.run(CommandKind::VoiceModeStop);
    assert!(d.rig.actor.speech_state().is_none());
    assert_eq!(
        d.voice.orders(0)[1..],
        [VoiceOrder::Listen(false), VoiceOrder::Hush]
    );
    d.enter("b");
    assert_eq!(d.state().phase, Phase::Loading, "o microfone ainda abre");
    d.told(VoiceEvent::Ready);
    assert_eq!(d.state().phase, Phase::Listening);
    assert_eq!(d.voice.opened(), 1, "a mesma sessão");
    d.enter("a");
    d.run(CommandKind::VoiceModeMute(VoiceMute { on: true }));
    assert_eq!(d.state().phase, Phase::Listening, "mudo não espera nada");
}

#[tokio::test]
async fn mensagem_digitada_e_o_botao_calam() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    d.told(VoiceEvent::Ready);
    d.said("a", "t1", "Uma.");
    d.rig.actor.speech_prompted("deck/b");
    assert_eq!(d.state().phase, Phase::Speaking, "mensagem para outro");
    d.rig.actor.speech_prompted("deck/a");
    assert_eq!(d.state().phase, Phase::Thinking);
    assert_eq!(d.last(), VoiceOrder::Hush);
    d.said("a", "t2", "Duas.");
    d.run(CommandKind::VoiceModeInterrupt);
    assert_eq!(d.last(), VoiceOrder::Hush);
    assert_eq!(d.state().phase, Phase::Listening);
}

#[tokio::test]
async fn mudo_voz_e_avisos() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    d.told(VoiceEvent::Ready);
    d.run(CommandKind::VoiceModeMute(VoiceMute { on: true }));
    assert_eq!(d.last(), VoiceOrder::Listen(false));
    assert!(d.state().muted);
    let voice = |v: &str| CommandKind::VoiceModeVoice(VoiceChoice { voice: v.into() });
    assert!(d.run(voice("robô")).is_some());
    assert_eq!(d.run(voice("male")), None);
    d.said("a", "t1", "Oi.");
    assert!(matches!(d.last(), VoiceOrder::Say { voice, .. } if voice == "male"));
    d.told(VoiceEvent::Silent(true));
    assert!(d.state().notice.unwrap().contains("Microfone"));
    d.told(VoiceEvent::Silent(false));
    assert_eq!(d.state().notice, None);
}

#[tokio::test]
async fn queda_se_mostra_e_entrar_de_novo_sobe_outro() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    let generation = d.rig.actor.speech.generation;
    d.rig
        .actor
        .speech_event(generation, VoiceEvent::Closed("saiu".into()));
    assert_eq!(d.state().phase, Phase::Failed);
    assert!(d.state().notice.is_some());
    d.enter("a");
    assert_eq!(d.voice.opened(), 2);
    assert_eq!(d.state().phase, Phase::Loading);
}

#[tokio::test]
async fn fora_do_modo_a_sessao_acaba_e_sem_agente_a_conversa_acaba() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    let now = SystemTime::now();
    d.rig.actor.speech_tick(now);
    d.rig.actor.speech_tick(now + IDLE * 2);
    assert!(d.rig.actor.speech.engine.is_some(), "na conversa não sai");

    d.rig.actor.org.state.workbenches[0].nodes.remove(0);
    d.rig.actor.speech_tick(now);
    assert!(d.rig.actor.speech.mode.is_none());
    d.rig.actor.speech_tick(now + IDLE - Duration::from_secs(1));
    assert!(d.rig.actor.speech.engine.is_some());
    d.rig.actor.speech_tick(now + IDLE);
    assert!(d.rig.actor.speech.engine.is_none());
}

#[tokio::test]
async fn a_voz_instalada_vale_no_dev_e_no_estavel() {
    let node = NodeId::new("a").unwrap();
    for flavor in [Flavor::Dev, Flavor::Stable] {
        let mut d = deck(flavor, true);
        assert_eq!(d.enter("a"), None);
        assert_eq!(d.rig.actor.speech_with(&d.bench, &node), Some(true));
    }
}

#[tokio::test]
async fn sem_instalar_ou_num_shell_nao_ha_modo() {
    let mut d = deck(Flavor::Stable, false);
    assert!(d.enter("a").is_some());
    let node = NodeId::new("a").unwrap();
    assert_eq!(d.rig.actor.speech_with(&d.bench, &node), None);
    let mut d = deck(Flavor::Dev, true);
    assert!(d.enter("sh").is_some());
    assert!(d.enter("mudo").is_some(), "a resposta dele não chega");
    let mute = NodeId::new("mudo").unwrap();
    assert_eq!(d.rig.actor.speech_with(&d.bench, &mute), None);
    assert_eq!(d.voice.opened(), 0);
    assert!(BRIEF.starts_with("\n\n"), "separada do que você disse");
}

#[tokio::test]
async fn agente_fechado_avisa_em_vez_de_esperar_para_sempre() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    d.told(VoiceEvent::Ready);
    let terminal = crate::runtime::org::screen_id(d.bench.as_str(), "a").unwrap();
    d.rig.actor.close(&terminal).unwrap();
    d.rig.actor.dispatch_tick(SystemTime::now());
    d.told(VoiceEvent::Hearing);
    d.told(heard("Oi?".into()));
    assert_eq!(d.state().phase, Phase::Listening);
    assert!(d.state().notice.is_some());
}

impl Deck {
    fn dictate(&mut self, kind: fn(DictationKey) -> CommandKind, key: &str) -> Option<String> {
        let kind = kind(DictationKey { key: key.into() });
        let reply = self.rig.actor.dictation_command(7, 1, kind);
        serde_json::to_value(reply).unwrap()["error"]
            .as_str()
            .map(str::to_owned)
    }

    fn dictated(&self) -> (DictationPhase, String) {
        let d = self.rig.actor.speech.dictation.as_ref().expect("ditando");
        (d.phase, d.text.clone())
    }
}

#[tokio::test]
async fn o_ditado_vira_texto_sem_mandar_nem_falar() {
    let mut d = deck(Flavor::Dev, true);
    assert_eq!(d.dictate(CommandKind::DictationStart, "k"), None);
    d.told(VoiceEvent::Ready);
    d.told(VoiceEvent::Hearing);
    d.told(heard("Dois campos.".into()));
    d.said("a", "t1", "Resposta de outro assunto.");
    d.dictate(CommandKind::DictationFinish, "outro");
    assert_eq!(d.dictated().0, DictationPhase::Recording, "não é o dele");
    let now = SystemTime::now();
    d.rig.actor.speech_tick(now);
    d.rig.actor.speech_tick(now + IDLE * 2);
    assert!(d.rig.actor.speech.engine.is_some(), "ditando não sai");
    d.dictate(CommandKind::DictationFinish, "k");
    d.told(heard("E um botão.".into()));
    d.told(VoiceEvent::Finished);
    assert_eq!(
        d.dictated(),
        (DictationPhase::Done, "Dois campos. E um botão.".into())
    );
    assert_eq!(
        d.voice.orders(0),
        vec![VoiceOrder::Dictate, VoiceOrder::Finish]
    );
}

#[tokio::test]
async fn o_microfone_do_ditado_fecha_com_quem_dita_e_ao_conversar() {
    let mut d = deck(Flavor::Dev, true);
    d.dictate(CommandKind::DictationStart, "k");
    d.rig.actor.dictation_client_gone(8);
    assert!(d.rig.actor.speech.dictation.is_some());
    d.rig.actor.dictation_client_gone(7);
    assert!(d.rig.actor.speech.dictation.is_none());
    assert_eq!(d.last(), VoiceOrder::Listen(false));

    d.dictate(CommandKind::DictationStart, "k");
    d.enter("a");
    assert!(d.rig.actor.speech.dictation.is_none());
    assert_eq!(d.last(), VoiceOrder::Listen(true));
    assert!(d.dictate(CommandKind::DictationStart, "k").is_some());
    assert_eq!(d.state().phase, Phase::Loading, "a conversa segue");
}

#[tokio::test]
async fn falha_no_ditado_se_mostra_e_a_proxima_abre_outra_sessao() {
    let mut d = deck(Flavor::Dev, true);
    d.dictate(CommandKind::DictationStart, "k");
    d.told(VoiceEvent::Failed("sem microfone".into()));
    assert_eq!(d.dictated().0, DictationPhase::Failed);
    d.dictate(CommandKind::DictationStart, "k2");
    assert_eq!(d.voice.opened(), 2);
    assert_eq!(d.dictated().0, DictationPhase::Opening);
}

#[tokio::test]
async fn a_linha_escrita_se_fala_na_hora_e_so_a_do_agente_da_conversa() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    d.told(VoiceEvent::Ready);
    let delta = Delta {
        message: "m".into(),
        index: 0,
        last: false,
        text: "Vou olhar.\n".into(),
    };
    d.rig.actor.speech_line("deck/b", delta.clone());
    assert_eq!(d.state().phase, Phase::Listening);
    d.rig.actor.speech_line("deck/a", delta);
    assert_eq!(
        d.last(),
        VoiceOrder::Say {
            id: 1,
            voice: "female".into(),
            pieces: vec!["Vou olhar.".into()],
            more: true
        }
    );
}

#[tokio::test]
async fn o_tempo_da_resposta_se_conta_ate_a_ultima_palavra() {
    let mut d = deck(Flavor::Dev, true);
    d.enter("a");
    d.told(VoiceEvent::Ready);
    d.told(VoiceEvent::Hearing);
    d.told(heard("E aí?".into()));
    assert!(d.rig.actor.speech.lap.is_some());
    d.said("a", "t1", "Pronto.");
    d.told(VoiceEvent::Playing(1));
    let lap = d.rig.actor.speech.lap.as_ref().expect("ainda fala");
    let line = lap.summary();
    assert!(line.starts_with("1º som em 1,"), "{line}");
    assert!(line.contains("resposta gerada em"), "{line}");
    d.told(VoiceEvent::Said(1));
    assert!(d.rig.actor.speech.lap.is_none(), "foi para o log");
}

#[tokio::test]
async fn o_dicionario_vale_na_fala_e_se_ouve_sem_microfone() {
    let mut d = deck(Flavor::Dev, true);
    let word = |word: &str, spoken: &str| VoiceWord {
        word: word.into(),
        spoken: spoken.into(),
    };
    let error = |reply: Reply| {
        serde_json::to_value(reply).unwrap()["error"]
            .as_str()
            .map(str::to_owned)
    };
    let actor = &mut d.rig.actor;
    assert_eq!(
        error(actor.words_set(1, vec![word("cache", "quéche")])),
        None
    );
    assert!(error(actor.words_set(1, vec![word("cache", "")])).is_some());
    let attempt = |spoken: &str| TryVoiceWord {
        spoken: spoken.into(),
        voice: "male".into(),
    };
    assert_eq!(error(actor.words_try(2, attempt("quéche"))), None);
    let id = 1_000_000_001;
    assert_eq!(
        d.voice.orders(0),
        [VoiceOrder::Word {
            id,
            voice: "male".into(),
            word: "quéche".into(),
        }],
        "o microfone não abre"
    );
    let trying = |d: &mut Deck| {
        let event = serde_json::to_value(d.rig.actor.words_snapshot()).unwrap();
        event["voice_words"]["trying"]["playing"].as_bool()
    };
    assert_eq!(trying(&mut d), Some(false));
    d.told(VoiceEvent::Playing(id));
    assert_eq!(trying(&mut d), Some(true));
    d.told(VoiceEvent::Said(id));
    assert_eq!(trying(&mut d), None);

    d.enter("a");
    assert!(error(d.rig.actor.words_try(3, attempt("x"))).is_some());
    d.told(VoiceEvent::Ready);
    d.told(VoiceEvent::Hearing);
    d.run(CommandKind::VoiceModeMute(VoiceMute { on: true }));
    assert_eq!(d.state().phase, Phase::Listening, "a meia fala não prende");
    assert_eq!(error(d.rig.actor.words_try(4, attempt("x"))), None);
    assert!(matches!(d.last(), VoiceOrder::Word { word, .. } if word == "x"));
    d.said("a", "t1", "Limpei o cache.");
    assert!(
        error(d.rig.actor.words_try(5, attempt("x"))).is_some(),
        "não atropela o agente"
    );
    let VoiceOrder::Say { pieces, .. } = d.last() else {
        panic!("não falou");
    };
    assert_eq!(pieces, ["Limpei o quéche."]);
    let reply = d.state().reply;
    assert_eq!(reply.as_deref(), Some("Limpei o cache."), "na tela, normal");
}

#[tokio::test]
async fn agente_so_corrige_a_pronuncia_com_a_sua_permissao() {
    let mut d = deck(Flavor::Dev, true);
    let fix = "/pronounce?word=cache&spoken=késh";
    let from = Some("deck/a");
    async fn call(d: &mut Deck, method: &str, target: &str, origin: Option<&str>) -> u16 {
        let request = request(method, target, origin);
        d.rig.call(FeatureRoute::Pronounce, request).await.status
    }
    assert_eq!(call(&mut d, "GET", "/pronounce", from).await, 200);
    d.rig.actor.words_allow(1, false);
    assert_eq!(call(&mut d, "POST", fix, from).await, 403);

    d.rig.actor.words_allow(1, true);
    assert_eq!(
        call(&mut d, "POST", fix, None).await,
        403,
        "só de um terminal"
    );
    assert_eq!(call(&mut d, "POST", fix, from).await, 200);
    assert_eq!(d.rig.actor.lexicon().apply("cache"), "késh");
    let twice = d.rig.actor.lexicon().words().iter();
    assert_eq!(twice.filter(|w| w.word == "cache").count(), 1);
    assert_eq!(
        call(&mut d, "POST", "/pronounce?word=cache&spoken=", from).await,
        400
    );
    assert_eq!(
        call(&mut d, "POST", "/pronounce?word=cache", from).await,
        200
    );
    assert_eq!(d.rig.actor.lexicon().apply("cache"), "cache");
    let words = d.rig.actor.lexicon().words().to_vec();
    d.rig.actor.words_set(2, words);
    assert!(d.rig.actor.lexicon().agents, "salvar a lista não a desliga");

    d.rig.actor.drivers.voice = Arc::new(FakeVoice::default());
    assert_eq!(call(&mut d, "GET", "/pronounce", from).await, 404);
}

/// A mesma bancada, com o Duo "egeon".
fn with_duo() -> Deck {
    let mut d = deck(Flavor::Dev, true);
    // O motor dele; a resposta é o teste quem dá.
    let claude = AgentProfile::new("Claude", &["/bin/zsh"]);
    d.rig.actor.org.profiles.insert("claude".into(), claude);
    let profile = Profile {
        id: DuoId::new("egeon").unwrap(),
        name: "Egeon".into(),
        face: "dragao".into(),
        projects: vec![],
        workspaces: None,
        config: None,
        model: None,
        effort: None,
        voice: None,
        held: false,
        limit: 3,
        routine_model: None,
        maestro_model: None,
        tone: DuoTone::Direct,
    };
    d.rig.actor.duo_born(profile);
    d
}

impl Deck {
    fn enter_duo(&mut self, duo: &str) -> Option<String> {
        self.run(CommandKind::VoiceModeDuo(DuoRef { duo: duo.into() }))
    }

    fn duo_said(&mut self, text: &str, owes: bool) {
        self.rig.actor.speech_duo_said("egeon", text, owes);
    }

    fn spoken(&self) -> (Vec<String>, String) {
        match self.last() {
            VoiceOrder::Say { pieces, voice, .. } => (pieces, voice),
            other => panic!("não falou: {other:?}"),
        }
    }
}

#[tokio::test]
async fn com_o_duo_ele_ouve_responde_falando_e_se_interrompe() {
    let mut d = with_duo();
    assert!(d.enter_duo("ninguem").is_some());
    assert_eq!(d.enter_duo("egeon"), None);
    let state = d.state();
    assert_eq!(state.duo.map(|w| w.name).as_deref(), Some("Egeon"));
    assert_eq!((state.workbench, state.node), (None, None));

    d.told(VoiceEvent::Ready);
    d.told(VoiceEvent::Hearing);
    d.told(heard("Como está o login?".into()));
    assert_eq!(d.state().phase, Phase::Thinking);
    assert_eq!(d.state().notice, None);
    let lines = d.rig.actor.duo_lines("egeon");
    let mine = lines.iter().any(|l| l == "Como está o login?");
    assert!(mine, "entra na conversa como você disse: {lines:?}");

    d.duo_said("Falta um item.", false);
    assert_eq!(d.state().phase, Phase::Speaking);
    assert_eq!(d.spoken().0, ["Falta um item."]);
    d.run(CommandKind::VoiceModeInterrupt);
    assert_eq!(d.last(), VoiceOrder::Hush);
    assert_eq!(d.state().phase, Phase::Listening);

    d.run(CommandKind::VoiceModeMute(VoiceMute { on: true }));
    assert!(d.state().muted);
    d.run(CommandKind::VoiceModeStop);
    assert!(d.rig.actor.speech_state().is_none());
    let before = d.voice.orders(0).len();
    d.duo_said("Pronto.", false);
    assert_eq!(d.voice.orders(0).len(), before, "fora do modo ele não fala");
}

#[tokio::test]
async fn aviso_do_duo_nao_passa_pela_resposta_que_ele_deve() {
    let mut d = with_duo();
    d.enter_duo("egeon");
    d.told(VoiceEvent::Ready);
    d.told(VoiceEvent::Hearing);
    d.told(heard("E o chat?".into()));
    d.duo_said("A tarefa do login ficou pronta.", true);
    let VoiceOrder::Say { id, .. } = d.last() else {
        panic!("não falou o aviso");
    };
    d.told(VoiceEvent::Said(id));
    assert_eq!(d.state().phase, Phase::Thinking, "a resposta ainda vem");
    d.duo_said("O chat está na metade.", false);
    let VoiceOrder::Say { id, .. } = d.last() else {
        panic!("não falou a resposta");
    };
    d.told(VoiceEvent::Said(id));
    assert_eq!(d.state().phase, Phase::Listening);
}

#[tokio::test]
async fn a_voz_do_duo_fica_com_ele() {
    let mut d = with_duo();
    d.enter_duo("egeon");
    let voice = |v: &str| CommandKind::VoiceModeVoice(VoiceChoice { voice: v.into() });
    assert_eq!(d.state().voice, "female");
    assert_eq!(d.run(voice("male")), None);
    d.enter("a");
    assert_eq!(d.state().voice, "female", "a do agente é dele");
    d.enter_duo("egeon");
    assert_eq!(d.state().voice, "male");
    d.told(VoiceEvent::Ready);
    d.duo_said("Oi.", false);
    assert_eq!(d.spoken().1, "male");
}

#[tokio::test]
async fn ha_um_microfone_so_para_o_agente_o_duo_e_o_ditado() {
    let mut d = with_duo();
    d.enter("a");
    d.told(VoiceEvent::Ready);
    d.enter_duo("egeon");
    let node = NodeId::new("a").unwrap();
    assert_eq!(d.rig.actor.speech_with(&d.bench, &node), Some(false));
    let before = d.voice.orders(0).len();
    d.said("a", "t1", "Terminei.");
    assert_eq!(
        d.voice.orders(0).len(),
        before,
        "o agente não fala por cima"
    );

    assert!(d.dictate(CommandKind::DictationStart, "k").is_some());
    assert!(d.state().duo.is_some(), "a conversa segue");

    d.enter("a");
    assert!(d.state().duo.is_none());
    let before = d.voice.orders(0).len();
    d.duo_said("Terminei.", false);
    assert_eq!(d.voice.orders(0).len(), before, "nem o Duo pelo agente");

    d.run(CommandKind::VoiceModeStop);
    d.dictate(CommandKind::DictationStart, "k");
    d.enter_duo("egeon");
    assert!(d.rig.actor.speech.dictation.is_none());
    assert_eq!(d.last(), VoiceOrder::Listen(true));
}

#[tokio::test]
async fn duo_dispensado_encerra_a_conversa_e_sem_instalar_nao_ha() {
    let mut d = with_duo();
    d.enter_duo("egeon");
    d.rig.actor.duo_remove(9, "egeon");
    d.rig.actor.speech_tick(SystemTime::now());
    assert!(d.rig.actor.speech.mode.is_none());
    assert_eq!(d.voice.orders(0).last(), Some(&VoiceOrder::Hush));

    let mut d = deck(Flavor::Dev, false);
    assert!(d.enter_duo("egeon").is_some());
    assert_eq!(d.voice.opened(), 0);
}
