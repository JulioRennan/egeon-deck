//! Um aperto do botão de voz num terminal, do apertar ao Enter.

use std::time::{Duration, SystemTime};

use super::screen::{self, Probe, VoiceScreen};
use super::settings::VoiceSetting;

/// Entre dois Espaços: a repetição de tecla do macOS fica entre 30 e 80 ms, e
/// o CLI zera a contagem passados ~120 ms sem Espaço.
pub const REPEAT: Duration = Duration::from_millis(40);
/// Quantos Espaços seguidos o CLI conta antes de gravar.
const WARM_COUNT: u32 = 5;
/// Quantos desses ele escreve no prompt antes de começar a engolir.
const TYPED_IN_WARMUP: u32 = 2;
/// O prazo em que o CLI zera a contagem, com folga: depois dele, os Espaços
/// escritos no aquecimento ficam no prompt e podem ser apagados.
const RESET: Duration = Duration::from_millis(200);
/// Entre o texto do `/voice hold` e o Enter, para o menu de comandos de barra
/// não ficar com o Enter.
const SUBMIT_DELAY: Duration = Duration::from_millis(150);
/// O `/voice hold` da primeira vez pode esperar o pedido de microfone do
/// macOS.
const ENABLE_TIMEOUT: Duration = Duration::from_secs(30);
/// Depois do "Turned on voice mode", o módulo de voz ainda carrega: segurar
/// antes disso dá "voice mode isn't ready yet".
const ENABLE_SETTLE: Duration = Duration::from_millis(600);
/// Segurando sem a tela mostrar gravação nem aquecimento: o voice mode não
/// está valendo, e os Espaços estão indo para o prompt.
const START_TIMEOUT: Duration = Duration::from_secs(3);
/// O texto do prompt parado esse tempo, sem aviso de voz, é a transcrição
/// pronta.
const STABLE: Duration = Duration::from_millis(400);
/// Sem aviso de voz e com o prompt igual por esse tempo: nada foi transcrito.
const QUIET: Duration = Duration::from_millis(2500);
/// Segurando há tanto tempo, o botão ficou preso (a UI perdeu o soltar):
/// solta sozinho.
const HOLD_CAP: Duration = Duration::from_secs(300);
/// O teto da espera depois de soltar.
const TRANSCRIBE_TIMEOUT: Duration = Duration::from_secs(20);

const NOTHING: &str = "Nada foi transcrito: segure o botão enquanto fala";

pub use crate::protocol::chat::{VoiceEvent, VoiceState};

impl VoiceEvent {
    fn state(state: VoiceState) -> Self {
        Self {
            state,
            text: None,
            message: None,
        }
    }

    fn error(message: impl Into<String>) -> Self {
        Self {
            state: VoiceState::Error,
            text: None,
            message: Some(message.into()),
        }
    }
}

/// O que o ator faz.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Effect {
    Write(Vec<u8>),
    /// Apagar no máximo tantos Espaços que o CLI deixou no prompt. Quem apaga
    /// mede antes na tela: se a gravação começou e o CLI já os tirou, um DEL
    /// às cegas comeria o texto que você tinha escrito.
    Erase(u32),
    Emit(VoiceEvent),
}

const ENABLING: &str = "Ligando o voice mode do Claude com /voice hold: fica ligado \
                        nesse Claude também fora do Egeon (desliga com /voice off)";
const NO_BOX: &str = "A caixa do prompt do Claude não está na tela";
pub const DIALOG: &str = "Abriu um diálogo no terminal: a voz parou";

#[derive(Debug, Clone, PartialEq)]
enum Phase {
    /// Esperando o `settings.json` ser lido.
    Checking,
    /// O `/voice hold` escrito; o Enter sai em `at`.
    Typing {
        at: SystemTime,
        baseline: Marks,
    },
    /// Esperando a resposta do `/voice hold` na conversa.
    Enabling {
        since: SystemTime,
        baseline: Marks,
    },
    Settling {
        until: SystemTime,
    },
    Holding(Hold),
    /// Soltou antes de gravar: os Espaços que o CLI escreveu saem em `at`.
    Cleanup {
        at: SystemTime,
        count: u32,
    },
    Transcribing(Wait),
    Done,
}

/// Quantas respostas do `/voice` já estavam na tela.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct Marks {
    enabled: usize,
    failed: usize,
}

impl Marks {
    fn of(rows: &[String]) -> Self {
        Self {
            enabled: screen::count_lines(rows, &[screen::ENABLED]),
            failed: screen::count_lines(rows, &screen::ENABLE_ERRORS),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq)]
struct Hold {
    since: SystemTime,
    next: SystemTime,
    sent: u32,
    warmed: bool,
    recording: bool,
}

#[derive(Debug, Clone, PartialEq)]
struct Wait {
    since: SystemTime,
    busy: SystemTime,
    stable: Option<(String, SystemTime)>,
}

/// Um aperto do botão. Nasce no apertar e acaba no `Done`, com o último
/// estado já emitido.
#[derive(Debug, Clone, PartialEq)]
pub struct Session {
    phase: Phase,
    held: bool,
    /// O prompt antes de segurar: a transcrição é o que muda nele.
    before: String,
    /// O erro de voz que já estava na tela ao apertar: é do aperto anterior.
    stale: Option<String>,
    /// A caixa do prompt estava na tela ao apertar. Sem ela, Espaço e Enter
    /// cairiam num diálogo ou menu.
    boxed: bool,
    /// A tela com estilo do último pulso; `None` enquanto o ator não mediu.
    probe: Option<Probe>,
}

impl Session {
    pub fn new(rows: &[String]) -> Self {
        let seen = VoiceScreen::read(rows);
        Self {
            phase: Phase::Checking,
            held: true,
            boxed: seen.prompt.is_some(),
            before: seen.prompt.unwrap_or_default(),
            stale: seen.error,
            probe: None,
        }
    }

    /// O ator mediu a tela com estilo: vale para o próximo `tick`.
    pub fn observe(&mut self, probe: Probe) {
        self.probe = Some(probe);
    }

    /// O texto do prompt mudou desde o apertar: a transcrição parcial do CLI,
    /// que só aparece gravando (os Espaços o `trim` da leitura já tira).
    fn moved(&self, seen: &VoiceScreen) -> bool {
        seen.prompt
            .as_deref()
            .is_some_and(|p| !p.is_empty() && p != self.before)
    }

    /// O erro na tela, se não é o que já estava lá ao apertar.
    fn fresh_error(&self, seen: &VoiceScreen) -> Option<String> {
        seen.error
            .clone()
            .filter(|e| Some(e) != self.stale.as_ref())
    }

    pub fn is_done(&self) -> bool {
        self.phase == Phase::Done
    }

    /// Ainda segurando: um segundo apertar agora não começa outro.
    pub fn held(&self) -> bool {
        self.held
    }

    /// O `settings.json` foi lido: segura já, ou liga o voice mode antes.
    pub fn settings(
        &mut self,
        setting: VoiceSetting,
        now: SystemTime,
        rows: &[String],
    ) -> Vec<Effect> {
        if self.phase != Phase::Checking {
            return Vec::new();
        }
        if !self.boxed {
            self.held = false;
            return self.finish(VoiceEvent::error(NO_BOX));
        }
        if !self.held {
            return self.finish(VoiceEvent::state(VoiceState::Idle));
        }
        if setting == VoiceSetting::Hold {
            return self.start(now);
        }
        // O `/voice hold` vai pelo prompt: com texto nele, viraria parte da
        // mensagem.
        if !self.before.is_empty() {
            return self.finish(VoiceEvent::error(
                "O prompt do terminal tem texto: envie ou apague antes de ligar a voz",
            ));
        }
        self.phase = Phase::Typing {
            at: now + SUBMIT_DELAY,
            baseline: Marks::of(rows),
        };
        vec![
            Effect::Write(b"/voice hold".to_vec()),
            // O `/voice hold` grava no `settings.json` da config do Claude:
            // vale para ele fora do Egeon também, e quem aperta precisa saber.
            Effect::Emit(VoiceEvent {
                message: Some(ENABLING.to_owned()),
                ..VoiceEvent::state(VoiceState::Enabling)
            }),
        ]
    }

    /// Soltou o botão.
    pub fn release(&mut self, now: SystemTime) -> Vec<Effect> {
        self.held = false;
        let Phase::Holding(hold) = self.phase else {
            return Vec::new();
        };
        if hold.recording || hold.sent >= WARM_COUNT {
            self.phase = Phase::Transcribing(Wait {
                since: now,
                busy: now,
                stable: None,
            });
            return vec![Effect::Emit(VoiceEvent::state(VoiceState::Transcribing))];
        }
        self.phase = Phase::Cleanup {
            at: now + RESET,
            count: hold.sent.min(TYPED_IN_WARMUP),
        };
        Vec::new()
    }

    /// O relógio rápido do ator, com a tela de agora.
    pub fn tick(&mut self, now: SystemTime, rows: &[String]) -> Vec<Effect> {
        match self.phase.clone() {
            Phase::Checking | Phase::Done => Vec::new(),
            Phase::Typing { at, baseline } => {
                if now < at {
                    return Vec::new();
                }
                // O Enter vai para o que estiver na tela: sem a caixa, ele
                // confirmaria a opção padrão de um diálogo.
                if VoiceScreen::read(rows).prompt.is_none() {
                    return self.finish(VoiceEvent::error(NO_BOX));
                }
                self.phase = Phase::Enabling {
                    since: now,
                    baseline,
                };
                vec![Effect::Write(b"\r".to_vec())]
            }
            Phase::Enabling { since, baseline } => self.enabling(since, baseline, now, rows),
            Phase::Settling { until } => {
                if now < until {
                    Vec::new()
                } else if VoiceScreen::read(rows).prompt.is_none() {
                    self.held = false;
                    self.finish(VoiceEvent::error(NO_BOX))
                } else if self.held {
                    self.start(now)
                } else {
                    self.finish(VoiceEvent {
                        message: Some("Voz ligada: segure o botão enquanto fala".to_owned()),
                        ..VoiceEvent::state(VoiceState::Idle)
                    })
                }
            }
            Phase::Holding(hold) => self.holding(hold, now, rows),
            Phase::Cleanup { at, count } => {
                if now < at {
                    return Vec::new();
                }
                let mut out = Vec::new();
                if count > 0 {
                    out.push(Effect::Erase(count));
                }
                out.extend(self.finish(VoiceEvent::state(VoiceState::Idle)));
                out
            }
            Phase::Transcribing(wait) => self.transcribing(wait, now, rows),
        }
    }

    fn enabling(
        &mut self,
        since: SystemTime,
        baseline: Marks,
        now: SystemTime,
        rows: &[String],
    ) -> Vec<Effect> {
        let marks = Marks::of(rows);
        if marks.failed > baseline.failed {
            let message = screen::first_line(rows, &screen::ENABLE_ERRORS)
                .unwrap_or_else(|| "O Claude não ligou a voz".to_owned());
            return self.finish(VoiceEvent::error(message));
        }
        if marks.enabled > baseline.enabled {
            self.phase = Phase::Settling {
                until: now + ENABLE_SETTLE,
            };
            return Vec::new();
        }
        if elapsed(since, now) > ENABLE_TIMEOUT {
            return self.finish(VoiceEvent::error(
                "O Claude não confirmou o /voice hold: veja o terminal",
            ));
        }
        Vec::new()
    }

    fn start(&mut self, now: SystemTime) -> Vec<Effect> {
        self.phase = Phase::Holding(Hold {
            since: now,
            next: now + REPEAT,
            sent: 1,
            warmed: false,
            recording: false,
        });
        vec![
            Effect::Write(b" ".to_vec()),
            Effect::Emit(VoiceEvent::state(VoiceState::Warming)),
        ]
    }

    fn holding(&mut self, mut hold: Hold, now: SystemTime, rows: &[String]) -> Vec<Effect> {
        let seen = VoiceScreen::read(rows);
        let mut out = Vec::new();
        if let Some(message) = self.fresh_error(&seen) {
            self.held = false;
            return self.finish(VoiceEvent::error(message));
        }
        if seen.prompt.is_none() {
            return self.abort(DIALOG);
        }
        // Do quinto Espaço em diante, sem voz eles iriam todos para o prompt;
        // gravando, o CLI engole e só os dois do aquecimento chegam a ficar.
        let swallowed =
            hold.sent >= WARM_COUNT + 2 && self.probe.is_some_and(|p| p.typed <= TYPED_IN_WARMUP);
        hold.warmed |= seen.warming || swallowed;
        if (seen.recording || swallowed || self.moved(&seen)) && !hold.recording {
            hold.recording = true;
            out.push(Effect::Emit(VoiceEvent::state(VoiceState::Recording)));
        }
        if !hold.recording && hold.sent >= WARM_COUNT && elapsed(hold.since, now) > START_TIMEOUT {
            self.held = false;
            // Sem aquecimento na tela, nenhum Espaço foi engolido: todos
            // estão no prompt.
            if !hold.warmed {
                out.push(Effect::Erase(hold.sent));
            }
            out.extend(self.finish(VoiceEvent::error(
                "O Claude não começou a gravar: confira o /voice no terminal",
            )));
            return out;
        }
        if elapsed(hold.since, now) > HOLD_CAP {
            self.phase = Phase::Holding(hold);
            out.extend(self.release(now));
            return out;
        }
        if now >= hold.next {
            out.push(Effect::Write(b" ".to_vec()));
            hold.sent = hold.sent.saturating_add(1);
            hold.next = now + REPEAT;
        }
        self.phase = Phase::Holding(hold);
        out
    }

    fn transcribing(&mut self, mut wait: Wait, now: SystemTime, rows: &[String]) -> Vec<Effect> {
        let seen = VoiceScreen::read(rows);
        if let Some(message) = self.fresh_error(&seen) {
            return self.finish(VoiceEvent::error(message));
        }
        if elapsed(wait.since, now) > TRANSCRIBE_TIMEOUT {
            return self.finish(VoiceEvent::error(NOTHING));
        }
        // A parcial vem esmaecida até a final chegar: Enter nela mandaria o
        // texto pela metade.
        let partial = self.probe.is_some_and(|p| p.dim) && self.moved(&seen);
        if seen.recording || seen.transcribing || seen.warming || partial {
            wait.busy = now;
            wait.stable = None;
            self.phase = Phase::Transcribing(wait);
            return Vec::new();
        }
        let prompt = seen.prompt.unwrap_or_default();
        if prompt.is_empty() || prompt == self.before {
            if elapsed(wait.busy, now) > QUIET {
                return self.finish(VoiceEvent::error(NOTHING));
            }
            wait.stable = None;
            self.phase = Phase::Transcribing(wait);
            return Vec::new();
        }
        match &wait.stable {
            Some((text, since)) if *text == prompt && elapsed(*since, now) >= STABLE => {
                let mut out = vec![Effect::Write(b"\r".to_vec())];
                out.extend(self.finish(VoiceEvent {
                    text: Some(prompt),
                    ..VoiceEvent::state(VoiceState::Sent)
                }));
                out
            }
            Some((text, _)) if *text == prompt => {
                self.phase = Phase::Transcribing(wait);
                Vec::new()
            }
            _ => {
                wait.stable = Some((prompt, now));
                self.phase = Phase::Transcribing(wait);
                Vec::new()
            }
        }
    }

    /// Para de escrever na hora e acaba com o erro: um diálogo abriu no
    /// terminal, e Espaço ou Enter escolheriam opção nele.
    pub fn abort(&mut self, message: &str) -> Vec<Effect> {
        if self.is_done() {
            return Vec::new();
        }
        self.held = false;
        self.finish(VoiceEvent::error(message))
    }

    fn finish(&mut self, event: VoiceEvent) -> Vec<Effect> {
        self.phase = Phase::Done;
        vec![Effect::Emit(event)]
    }
}

fn elapsed(since: SystemTime, now: SystemTime) -> Duration {
    now.duration_since(since).unwrap_or_default()
}
