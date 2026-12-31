//! O modo voz e o ditado (docs/05-voz.md) dentro do ator: ligam a conversa
//! ([`Mode`]) ao agente, ou ao Duo, e o ditado ([`Dictation`]) ao campo que o pediu, sobre a
//! mesma sessão de áudio do driver (`ports::voice`).
//!
//! Aparece onde a voz está instalada (`scripts/voice/setup.sh`).

use std::collections::HashMap;
use std::time::{Duration, SystemTime};

use tokio::sync::mpsc;

use super::{Actor, ClientId, Msg};
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::chat::runtime::{Out, Said};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::speech::mode::With;
use crate::features::speech::{self, Delta, Dictation, Lap, Mode, Order, Writing};
use crate::features::workspace::routes::OrgEffect;
use crate::log;
use crate::ports::voice::{VoiceEvent, VoiceOrder, VoiceSession};
use crate::protocol::dictation::{DictationState, DictationText};
use crate::protocol::duo::DuoRef;
use crate::protocol::message::{CommandKind, Event, EventBody, Reply, Topic};
use crate::protocol::node::NodeTarget;
use crate::protocol::voice_mode::{VoiceDuo, VoiceMode, VoiceOption};

/// Fora do modo por este tempo, a sessão se encerra e devolve a memória, que
/// passa de 2 GB. Curto porque voltar custa pouco: o microfone abre antes de os
/// modelos carregarem.
const IDLE: Duration = Duration::from_secs(30);
const SILENT: &str = "O microfone não manda som. Confira a permissão em Ajustes › Privacidade e \
                      Segurança › Microfone, ou o botão de mudo do próprio microfone.";

#[derive(Default)]
pub(super) struct SpeechDesk {
    mode: Option<Mode>,
    dictation: Option<Dictation>,
    /// Quem dita: se a conexão cair, o microfone fecha.
    dictating: Option<ClientId>,
    /// A instrução de falar curto já foi nesta conversa.
    briefed: bool,
    /// O que o agente escreve, quando chega em pedaços soltos.
    writing: Writing,
    /// O tempo da resposta em curso.
    lap: Option<Lap>,
    engine: Option<Engine>,
    generation: u64,
    quiet_since: Option<SystemTime>,
    /// O último turno fechado de cada agente: o histórico relê o mesmo turno, e
    /// ele não se fala duas vezes.
    closed: HashMap<(String, String), (String, String)>,
}

struct Engine {
    session: Box<dyn VoiceSession>,
    generation: u64,
}

impl Actor {
    pub(super) fn speech_installed(&self) -> bool {
        self.drivers.voice.installed()
    }

    /// Se a resposta deste agente chega ao app em texto. Sem isso ele ouviria
    /// você e ninguém ouviria a resposta.
    fn speech_hears(&self, node: &NodeConfig) -> bool {
        node.kind == NodeKind::Agent
            && self
                .profile_of(node)
                .is_some_and(|profile| profile.replies_in_text())
    }

    /// No cabeçalho do agente: `None` onde não há voz instalada, ou o CLI dele
    /// não entrega a resposta; senão, se a conversa é com ele.
    pub(super) fn speech_with(&self, bench: &WorkbenchId, node: &NodeId) -> Option<bool> {
        if !self.speech_installed() {
            return None;
        }
        let (_, config) = self.config_of(bench, node)?;
        if !self.speech_hears(&config) {
            return None;
        }
        let mode = self.speech.mode.as_ref();
        Some(mode.is_some_and(|m| m.is_with(bench.as_str(), node.as_str())))
    }

    pub(super) fn speech_snapshot(&self) -> Event {
        Event {
            topic: Topic::VoiceMode,
            body: EventBody::VoiceMode {
                voice_mode: self.speech_state(),
            },
        }
    }

    fn speech_state(&self) -> Option<VoiceMode> {
        let mode = self.speech.mode.as_ref()?;
        let (mut workbench, mut node, mut bench, mut duo) = (None, None, None, None);
        match &mode.with {
            With::Agent {
                workbench: id,
                node: agent,
            } => {
                let benches = &self.org.state.workbenches;
                bench = Some(benches.iter().find(|b| b.id == *id)?.name.clone());
                workbench = Some(WorkbenchId::new(id).ok()?);
                node = Some(NodeId::new(agent).ok()?);
            }
            With::Duo(id) => {
                duo = Some(VoiceDuo {
                    id: id.clone(),
                    name: self.duo_profile_of(id)?.name.clone(),
                });
            }
        }
        Some(VoiceMode {
            workbench,
            node,
            bench,
            duo,
            phase: mode.phase,
            muted: mode.muted,
            voice: self.speech_voice(),
            options: speech::VOICES
                .iter()
                .map(|(value, label)| VoiceOption {
                    value: (*value).to_owned(),
                    label: (*label).to_owned(),
                })
                .collect(),
            heard: mode.heard.clone(),
            reply: mode.reply.clone(),
            notice: mode.notice.clone(),
        })
    }

    /// O agente da conversa, se é com um e ele ainda existe.
    fn speech_node(&self) -> Option<&NodeConfig> {
        let With::Agent { workbench, node } = &self.speech.mode.as_ref()?.with else {
            return None;
        };
        let benches = &self.org.state.workbenches;
        let bench = benches.iter().find(|b| b.id == *workbench)?;
        let mut nodes = bench.nodes.iter();
        nodes.find(|n| n.id == *node && n.kind == NodeKind::Agent)
    }

    /// Com quem se fala ainda está aqui.
    fn speech_there(&self) -> bool {
        match self.speech.mode.as_ref().map(|m| &m.with) {
            Some(With::Duo(id)) => self.duo_profile_of(id).is_some(),
            Some(With::Agent { .. }) => self.speech_node().is_some(),
            None => false,
        }
    }

    fn speech_voice(&self) -> String {
        let chosen = match self.speech.mode.as_ref().map(|m| &m.with) {
            Some(With::Duo(id)) => self.duo_profile_of(id).and_then(|p| p.voice.clone()),
            _ => self.speech_node().and_then(|n| n.voice.clone()),
        };
        chosen
            .filter(|v| speech::is_voice(v))
            .unwrap_or_else(|| speech::DEFAULT_VOICE.to_owned())
    }

    pub(super) fn speech_command(&mut self, re: u64, kind: CommandKind) -> Reply {
        let outcome = match kind {
            CommandKind::VoiceModeStart(at) => self.speech_enter(&at),
            CommandKind::VoiceModeDuo(who) => self.speech_enter_duo(&who),
            CommandKind::VoiceModeStop => {
                self.speech_leave();
                Ok(())
            }
            CommandKind::VoiceModeInterrupt => {
                let order = self.speech.mode.as_mut().and_then(Mode::interrupt);
                self.speech_do(order);
                Ok(())
            }
            CommandKind::VoiceModeMute(mute) => {
                let mut order = None;
                if let Some(mode) = &mut self.speech.mode {
                    mode.muted = mute.on;
                    mode.notice = None;
                    if mute.on {
                        // Sem microfone a abrir, não há o que esperar.
                        mode.ready();
                        // A fala pela metade não chega mais: a vez não pode
                        // esperar por ela.
                        order = mode.heard("");
                    }
                    self.speech_tell(VoiceOrder::Listen(!mute.on));
                }
                self.speech_do(order);
                Ok(())
            }
            CommandKind::VoiceModeVoice(choice) => self.speech_choose(choice.voice),
            other => Err(format!("{} não é do modo voz", other.name())),
        };
        self.speech_publish();
        match outcome {
            Ok(()) => Reply::ok(re),
            Err(error) => Reply::err(re, error),
        }
    }

    fn speech_choose(&mut self, voice: String) -> Result<(), String> {
        if !speech::is_voice(&voice) {
            return Err(format!("voz desconhecida '{voice}'"));
        }
        let closed = || "o modo voz não está aberto".to_owned();
        let with = self.speech.mode.as_ref().map(|m| m.with.clone());
        match with.ok_or_else(closed)? {
            With::Duo(id) => self.duo_voice(&id, voice),
            With::Agent { workbench, node } => {
                let benches = &mut self.org.state.workbenches;
                let agent = benches
                    .iter_mut()
                    .find(|b| b.id == workbench)
                    .and_then(|b| b.nodes.iter_mut().find(|n| n.id == node))
                    .ok_or_else(closed)?;
                agent.voice = Some(voice);
                self.apply_org(vec![OrgEffect::PersistWorkbenches]);
                Ok(())
            }
        }
    }

    fn speech_enter(&mut self, at: &NodeTarget) -> Result<(), String> {
        if !self.speech_installed() {
            return Err("A voz não está instalada".to_owned());
        }
        let config = self
            .config_of(&at.workbench, &at.node)
            .map(|(_, config)| config)
            .filter(|config| config.kind == NodeKind::Agent)
            .ok_or_else(|| format!("agente desconhecido '{}'", at.node))?;
        if !self.speech_hears(&config) {
            return Err(
                "O CLI deste agente não entrega a resposta ao Egeon em texto: não há o \
                        que falar"
                    .to_owned(),
            );
        }
        self.speech_open(With::Agent {
            workbench: at.workbench.to_string(),
            node: at.node.to_string(),
        });
        Ok(())
    }

    fn speech_enter_duo(&mut self, who: &DuoRef) -> Result<(), String> {
        if !self.speech_installed() {
            return Err("A voz não está instalada".to_owned());
        }
        self.duo_ready();
        if self.duo_profile_of(&who.duo).is_none() {
            return Err(format!("Duo desconhecido: {}", who.duo));
        }
        self.speech_open(With::Duo(who.duo.clone()));
        Ok(())
    }

    /// Há um microfone só: a conversa que havia e o ditado acabam.
    fn speech_open(&mut self, with: With) {
        self.speech_leave();
        self.dictation_drop();
        self.words_hush();
        self.speech.mode = Some(Mode::talking(with.clone()));
        self.speech.briefed = false;
        self.speech.writing = Writing::default();
        self.speech_tell(VoiceOrder::Listen(true));
        self.speech_header(&with);
    }

    /// Sai do modo: fecha o microfone na hora. A sessão fica um tempo, para
    /// quem volta logo.
    fn speech_leave(&mut self) {
        self.speech_lap_over();
        let Some(mode) = self.speech.mode.take() else {
            return;
        };
        if self.speech.engine.is_some() {
            self.speech_tell(VoiceOrder::Listen(false));
            self.speech_tell(VoiceOrder::Hush);
        }
        self.speech_header(&mode.with);
    }

    /// O botão no cabeçalho do agente acende e apaga com a conversa.
    fn speech_header(&mut self, with: &With) {
        if let With::Agent { workbench, node } = with
            && let (Ok(bench), Ok(node)) = (WorkbenchId::new(workbench), NodeId::new(node))
        {
            self.publish_node(&bench, &node);
        }
    }

    /// Um turno fechou no histórico.
    pub(super) fn speech_said(&mut self, said: &Said) {
        let who = (said.workbench.clone(), said.node.clone());
        let what = (said.turn.clone(), said.text.clone());
        if self.speech.closed.get(&who) == Some(&what) {
            return;
        }
        self.speech.closed.insert(who, what);
        let order = self
            .speech
            .mode
            .as_mut()
            .filter(|m| m.is_with(&said.workbench, &said.node))
            .and_then(|m| m.replied(&said.text, speech::text::pieces(&said.text)));
        self.speech_do(order);
        if let (Some(lap), Some(mode)) = (&mut self.speech.lap, &self.speech.mode)
            && mode.is_with(&said.workbench, &said.node)
            && !mode.owes()
        {
            lap.written(SystemTime::now());
        }
        self.speech_lap_check();
        self.speech_publish();
    }

    /// O Duo falou: responde você, ou avisa algo por conta própria. `owes` diz
    /// que a resposta à sua última mensagem ainda vem.
    pub(super) fn speech_duo_said(&mut self, duo: &str, text: &str, owes: bool) {
        let Some(mode) = self.speech.mode.as_mut().filter(|m| m.is_with_duo(duo)) else {
            return;
        };
        let order = mode.replied(text, speech::text::pieces(text));
        if owes {
            mode.still_owes();
        }
        self.speech_do(order);
        if !owes && let Some(lap) = &mut self.speech.lap {
            lap.written(SystemTime::now());
        }
        self.speech_lap_check();
        self.speech_publish();
    }

    /// O Duo recebeu uma mensagem, daqui ou digitada.
    pub(super) fn speech_duo_prompted(&mut self, duo: &str) {
        let ours = self.speech.mode.as_ref();
        if ours.is_some_and(|m| m.is_with_duo(duo)) {
            self.speech_asked();
        }
    }

    /// Escreve no log o tempo da resposta que acabou, ou que você cortou.
    fn speech_lap_over(&mut self) {
        if let Some(lap) = self.speech.lap.take() {
            log!("modo voz: {}", lap.summary());
        }
    }

    /// Escrita e dita: não há mais o que medir.
    fn speech_lap_check(&mut self) {
        let done = self.speech.lap.as_ref().is_some_and(Lap::is_written);
        let quiet = self
            .speech
            .mode
            .as_ref()
            .is_some_and(|m| m.phase == speech::mode::Phase::Listening);
        if done && quiet {
            self.speech_lap_over();
        }
    }

    /// O gancho do CLI contou mais um lote da mensagem que `address` escreve.
    pub(super) fn speech_line(&mut self, address: &str, delta: Delta) {
        if self.speech_at(address) {
            self.speech_partial(delta);
        }
    }

    /// O protocolo do agente (`(bancada, nó)`) trouxe mais texto: `text` é a
    /// mensagem inteira até aqui, e `closed` diz que não cresce mais.
    pub(super) fn speech_writing(
        &mut self,
        (bench, node): (&str, &str),
        message: &str,
        text: &str,
        closed: bool,
    ) {
        let ours = self.speech.mode.as_ref();
        if ours.is_some_and(|m| m.is_with(bench, node))
            && let Some(delta) = self.speech.writing.follow(message, text, closed)
        {
            self.speech_partial(delta);
        }
    }

    fn speech_partial(&mut self, delta: Delta) {
        let Some(mode) = &mut self.speech.mode else {
            return;
        };
        for order in mode.partial(delta) {
            self.speech_do(Some(order));
        }
        self.speech_publish();
    }

    /// A conversa é com `address`.
    fn speech_at(&self, address: &str) -> bool {
        let Some(With::Agent { workbench, node }) = self.speech.mode.as_ref().map(|m| &m.with)
        else {
            return false;
        };
        self.org.state.workbenches.iter().any(|b| {
            b.id == *workbench
                && b.nodes
                    .iter()
                    .any(|n| n.id == *node && b.address_of(n) == address)
        })
    }

    /// `address` recebeu uma mensagem, daqui ou digitada.
    pub(super) fn speech_prompted(&mut self, address: &str) {
        if self.speech_at(address) {
            self.speech_asked();
        }
    }

    fn speech_asked(&mut self) {
        if let Some(lap) = &mut self.speech.lap {
            lap.accepted(SystemTime::now());
        }
        let order = self.speech.mode.as_mut().and_then(Mode::prompted);
        self.speech_do(order);
        self.speech_publish();
    }

    fn speech_do(&mut self, order: Option<Order>) {
        match order {
            None => {}
            Some(Order::Hush) => self.speech_tell(VoiceOrder::Hush),
            Some(Order::Say { id, pieces, more }) => {
                let lexicon = self.lexicon();
                let pieces: Vec<String> = pieces.iter().map(|p| lexicon.apply(p)).collect();
                if let Some(lap) = &mut self.speech.lap
                    && !pieces.is_empty()
                {
                    lap.text(id, SystemTime::now());
                }
                let voice = self.speech_voice();
                self.speech_tell(VoiceOrder::Say {
                    id,
                    voice,
                    pieces,
                    more,
                });
            }
            Some(Order::Send(mut text)) => {
                let Some(mode) = &self.speech.mode else {
                    return;
                };
                let (bench, node) = match mode.with.clone() {
                    With::Agent { workbench, node } => (workbench, node),
                    // Ele já fala curto e sem formatação: nada a instruir.
                    With::Duo(id) => {
                        if let Err(why) = self.duo_hear(&id, &text)
                            && let Some(mode) = &mut self.speech.mode
                        {
                            mode.undelivered(&format!("Sua mensagem não foi: {why}."));
                        }
                        return;
                    }
                };
                if !std::mem::replace(&mut self.speech.briefed, true) {
                    text.push_str(speech::BRIEF);
                    if self.lexicon().agents {
                        text.push_str(speech::BRIEF_WORDS);
                    }
                }
                let out = self.chat_with(|rt, host| {
                    // Sem ninguém no chat, ele ainda não conhece os agentes da
                    // bancada, e a mensagem não teria para quem ir.
                    rt.sync(host, &mut Out::default());
                    rt.send(&bench, &[node], &text, false)
                });
                if out.deliveries.is_empty()
                    && let Some(mode) = &mut self.speech.mode
                {
                    mode.undelivered("Sua mensagem não foi: o terminal deste agente está fechado.");
                }
                self.chat_out(out);
            }
        }
    }

    /// Um pedido à sessão, que se abre se ainda não houver uma.
    pub(super) fn speech_tell(&mut self, order: VoiceOrder) {
        let sent = match &self.speech.engine {
            Some(_) => Ok(()),
            None => self.speech_start(),
        };
        let sent = sent.and_then(|()| match &self.speech.engine {
            Some(engine) => engine.session.order(order).map_err(|e| e.to_string()),
            None => Err("não abriu".to_owned()),
        });
        if let Err(error) = sent {
            self.speech_failed(&format!("A voz falhou: {error}"));
        }
    }

    fn speech_start(&mut self) -> Result<(), String> {
        let link = self
            .drivers
            .voice
            .open(self.base_environment())
            .map_err(|e| e.to_string())?;
        self.speech.generation += 1;
        let generation = self.speech.generation;
        log!("modo voz: sessão aberta");
        self.speech.engine = Some(Engine {
            session: link.session,
            generation,
        });
        tokio::spawn(forward(generation, link.events, self.inbox.clone()));
        Ok(())
    }

    pub(super) fn speech_event(&mut self, generation: u64, event: VoiceEvent) {
        // O evento atrasado de uma sessão já encerrada não conta.
        if self
            .speech
            .engine
            .as_ref()
            .is_none_or(|e| e.generation != generation)
        {
            return;
        }
        if let VoiceEvent::Closed(why) = event {
            self.speech.engine = None;
            log!("modo voz: a sessão caiu: {why}");
            self.speech_failed("A voz caiu; o motivo está no log.");
            return;
        }
        if let VoiceEvent::Failed(reason) = event {
            // Quem não ouve não volta a ouvir sozinho: a próxima tentativa abre
            // outra sessão.
            self.speech.engine = None;
            self.speech_failed(&reason);
            return;
        }
        if self.dictation_running() {
            self.dictation_event(event);
            return;
        }
        self.words_event(&event);
        let Some(mode) = &mut self.speech.mode else {
            return;
        };
        let now = SystemTime::now();
        let mut order = None;
        match event {
            VoiceEvent::Ready => mode.ready(),
            VoiceEvent::Hearing => mode.hearing(),
            VoiceEvent::Heard { text, late } => {
                order = mode.heard(&text);
                if matches!(order, Some(Order::Send(_))) {
                    self.speech_lap_over();
                    self.speech.lap = Some(Lap::new(late, now));
                }
            }
            VoiceEvent::Playing(id) => {
                if let Some(lap) = &mut self.speech.lap {
                    lap.playing(id, now);
                }
            }
            VoiceEvent::Said(id) => {
                mode.ended(id);
                if let Some(lap) = &mut self.speech.lap {
                    lap.spoken(id, now);
                }
            }
            VoiceEvent::Silent(on) => mode.notice = on.then(|| SILENT.to_owned()),
            VoiceEvent::SayFailed { id, reason } => {
                log!("modo voz: {reason}");
                mode.notice = Some(reason);
                mode.ended(id);
            }
            VoiceEvent::Finished | VoiceEvent::Failed(_) | VoiceEvent::Closed(_) => {}
        }
        self.speech_do(order);
        self.speech_lap_check();
        self.speech_publish();
    }

    fn speech_failed(&mut self, notice: &str) {
        log!("modo voz: {notice}");
        self.words_over(Some(notice));
        if let Some(mode) = &mut self.speech.mode {
            mode.failed(notice);
            self.speech_publish();
        }
        if let Some(dictation) = &mut self.speech.dictation {
            dictation.failed(notice);
            self.dictation_publish();
        }
    }

    pub(super) fn speech_tick(&mut self, now: SystemTime) {
        // O agente, a bancada ou o Duo saiu: não há mais com quem falar.
        if self.speech.mode.is_some() && !self.speech_there() {
            self.speech_leave();
            self.speech_publish();
        }
        if let Some(order) = self.speech.mode.as_mut().and_then(|m| m.stall(now)) {
            if let (Some(lap), Order::Say { id, .. }) = (&mut self.speech.lap, &order) {
                lap.filler(*id);
            }
            self.speech_do(Some(order));
            self.speech_publish();
        }
        if self.speech.engine.is_none() || self.speech.mode.is_some() || self.dictation_running() {
            self.speech.quiet_since = None;
            return;
        }
        let since = *self.speech.quiet_since.get_or_insert(now);
        if now.duration_since(since).is_ok_and(|quiet| quiet >= IDLE) {
            self.speech.engine = None;
            self.speech.quiet_since = None;
            self.words_over(None);
            log!(
                "modo voz: fechado há {} s; sessão encerrada",
                IDLE.as_secs()
            );
        }
    }

    /// O que impede de ouvir uma palavra do dicionário agora. Com a conversa
    /// muda pode: ninguém toma a palavra pela sua fala.
    pub(super) fn speech_busy(&self) -> Option<&'static str> {
        if self.dictation_running() {
            return Some("Termine o ditado para ouvir");
        }
        let mode = self.speech.mode.as_ref()?;
        if !mode.muted {
            Some("Desligue o microfone da conversa para ouvir")
        } else if mode.phase == speech::mode::Phase::Speaking {
            Some("Espere o agente terminar de falar")
        } else {
            None
        }
    }

    /// A sessão acaba de ganhar uso: o prazo de encerrar recomeça.
    pub(super) fn speech_stays(&mut self) {
        self.speech.quiet_since = None;
    }

    fn dictation_running(&self) -> bool {
        self.speech
            .dictation
            .as_ref()
            .is_some_and(Dictation::running)
    }

    pub(super) fn dictation_command(
        &mut self,
        client: ClientId,
        re: u64,
        kind: CommandKind,
    ) -> Reply {
        let outcome = match kind {
            CommandKind::DictationStart(at) => self.dictation_start(client, &at.key),
            CommandKind::DictationFinish(at) => {
                let falls = self
                    .speech
                    .dictation
                    .as_mut()
                    .filter(|d| d.key == at.key && d.running())
                    .map(Dictation::finish);
                match falls {
                    Some(true) => self.speech_tell(VoiceOrder::Finish),
                    Some(false) => self.speech_tell(VoiceOrder::Listen(false)),
                    None => {}
                }
                Ok(())
            }
            CommandKind::DictationCancel(at) => {
                if self
                    .speech
                    .dictation
                    .as_ref()
                    .is_some_and(|d| d.key == at.key)
                {
                    self.dictation_drop();
                }
                Ok(())
            }
            other => Err(format!("{} não é do ditado", other.name())),
        };
        self.dictation_publish();
        match outcome {
            Ok(()) => Reply::ok(re),
            Err(error) => Reply::err(re, error),
        }
    }

    fn dictation_start(&mut self, client: ClientId, key: &str) -> Result<(), String> {
        if !self.speech_installed() {
            return Err("A voz não está instalada".to_owned());
        }
        if self.speech.mode.is_some() {
            return Err("Encerre a conversa por voz para ditar".to_owned());
        }
        self.dictation_drop();
        self.words_hush();
        self.speech.dictation = Some(Dictation::new(key));
        self.speech.dictating = Some(client);
        self.speech_tell(VoiceOrder::Dictate);
        Ok(())
    }

    /// Desiste do ditado e fecha o microfone; o que já se entendeu fica com quem
    /// ditava.
    fn dictation_drop(&mut self) {
        let running = self.dictation_running();
        let had = self.speech.dictation.take().is_some();
        self.speech.dictating = None;
        if running && self.speech.engine.is_some() {
            self.speech_tell(VoiceOrder::Listen(false));
        }
        if had {
            self.dictation_publish();
        }
    }

    pub(super) fn dictation_client_gone(&mut self, client: ClientId) {
        if self.speech.dictating == Some(client) {
            self.dictation_drop();
        }
    }

    fn dictation_event(&mut self, event: VoiceEvent) {
        let Some(dictation) = &mut self.speech.dictation else {
            return;
        };
        match event {
            VoiceEvent::Ready => dictation.ready(),
            VoiceEvent::Heard { text, .. } => dictation.heard(&text),
            VoiceEvent::Finished => dictation.finished(),
            VoiceEvent::Silent(on) => dictation.notice = on.then(|| SILENT.to_owned()),
            _ => return,
        }
        self.dictation_publish();
    }

    pub(super) fn dictation_snapshot(&self) -> Event {
        Event {
            topic: Topic::Dictation,
            body: EventBody::Dictation {
                dictation: DictationState {
                    available: self.speech_installed(),
                    current: self.speech.dictation.as_ref().map(|d| DictationText {
                        key: d.key.clone(),
                        phase: d.phase,
                        text: d.text.clone(),
                        notice: d.notice.clone(),
                    }),
                },
            },
        }
    }

    fn dictation_publish(&mut self) {
        let event = self.dictation_snapshot();
        self.publish(&event);
    }

    fn speech_publish(&mut self) {
        let event = self.speech_snapshot();
        self.publish(&event);
    }
}

async fn forward(
    generation: u64,
    mut events: mpsc::Receiver<VoiceEvent>,
    inbox: mpsc::Sender<Msg>,
) {
    while let Some(event) = events.recv().await {
        let run: Box<dyn FnOnce(&mut Actor) + Send> =
            Box::new(move |actor| actor.speech_event(generation, event));
        if inbox.send(Msg::Run(run)).await.is_err() {
            return;
        }
    }
}

#[cfg(test)]
#[path = "speech_tests.rs"]
mod tests;
