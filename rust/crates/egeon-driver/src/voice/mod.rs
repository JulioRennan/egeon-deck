//! A voz: implementa `ports::voice::VoiceDriver` com um processo à parte
//! (`scripts/voice/speaker.py`), que escuta, transcreve, sintetiza e toca.
//!
//! À parte porque, carregado, ocupa mais de 2 GB: assim a memória volta ao
//! encerrar, e uma queda dele não leva os terminais. A conversa com ele é uma
//! linha JSON por vez, e esse formato não sai daqui: trocar o motor é trocar
//! este módulo.

use std::path::PathBuf;
use std::time::Duration;

use egeon_core::ports::pipe::{PipeDriver, PipeEvent, PipeProcess, PipeSpec};
use egeon_core::ports::voice::{
    VoiceDriver, VoiceError, VoiceEvent, VoiceLink, VoiceOrder, VoiceSession,
};
use serde::Deserialize;
use serde_json::json;
use tokio::sync::mpsc;

use crate::pipe::SystemPipes;

const EVENT_CAPACITY: usize = 64;
/// Quanto do stderr se guarda para dizer por que caiu.
const STDERR_TAIL: usize = 4 * 1024;

/// A voz instalada em `home` por `scripts/voice/setup.sh`.
#[derive(Debug, Clone)]
pub struct SystemVoice {
    python: PathBuf,
    script: PathBuf,
}

impl SystemVoice {
    pub fn new(home: PathBuf) -> Self {
        Self {
            python: home.join(".venv/bin/python"),
            script: home.join("speaker.py"),
        }
    }
}

impl VoiceDriver for SystemVoice {
    fn installed(&self) -> bool {
        self.python.exists() && self.script.exists()
    }

    fn open(&self, env: Vec<(String, String)>) -> Result<VoiceLink, VoiceError> {
        if !self.installed() {
            return Err(VoiceError::NotInstalled);
        }
        let child = SystemPipes
            .spawn(PipeSpec {
                program: self.python.clone(),
                // Isolado: nada do ambiente nem da pasta atual entra no import.
                args: vec!["-I".to_owned(), self.script.to_string_lossy().into_owned()],
                env,
                cwd: self.script.parent().map(PathBuf::from),
            })
            .map_err(|e| VoiceError::Failed(e.to_string()))?;
        let (tx, events) = mpsc::channel(EVENT_CAPACITY);
        tokio::spawn(translate(child.events, tx));
        Ok(VoiceLink {
            session: Box::new(Speaker(child.process)),
            events,
        })
    }
}

/// Largar o processo fecha o stdin dele, que é o pedido de saída.
struct Speaker(Box<dyn PipeProcess>);

impl VoiceSession for Speaker {
    fn order(&self, order: VoiceOrder) -> Result<(), VoiceError> {
        self.0
            .write(line(&order).as_bytes())
            .map_err(|e| VoiceError::Failed(e.to_string()))
    }
}

fn line(order: &VoiceOrder) -> String {
    let value = match order {
        VoiceOrder::Listen(on) => json!({"mic": on}),
        VoiceOrder::Dictate => json!({"mic": true, "talk": false}),
        VoiceOrder::Finish => json!({"finish": true}),
        VoiceOrder::Say {
            id,
            voice,
            pieces,
            more,
        } => {
            json!({"id": id, "voice": voice, "pieces": pieces, "more": more})
        }
        VoiceOrder::Word { id, voice, word } => json!({"id": id, "voice": voice, "word": word}),
        VoiceOrder::Hush => json!({"stop": true}),
    };
    format!("{value}\n")
}

/// O que o processo conta, uma linha JSON por vez.
#[derive(Debug, Deserialize)]
#[serde(tag = "event", rename_all = "snake_case")]
enum Told {
    Ready,
    Hearing,
    Heard {
        text: String,
        #[serde(default)]
        late_ms: u64,
    },
    Finished,
    Playing {
        id: u64,
    },
    End {
        id: u64,
    },
    Silent {
        on: bool,
    },
    Error {
        id: Option<u64>,
        message: String,
    },
}

impl From<Told> for VoiceEvent {
    fn from(told: Told) -> Self {
        match told {
            Told::Ready => Self::Ready,
            Told::Hearing => Self::Hearing,
            Told::Heard { text, late_ms } => Self::Heard {
                text,
                late: Duration::from_millis(late_ms),
            },
            Told::Finished => Self::Finished,
            Told::Playing { id } => Self::Playing(id),
            Told::End { id } => Self::Said(id),
            Told::Silent { on } => Self::Silent(on),
            // Sem `id` não é de uma fala: a escuta não funciona.
            Told::Error { id: None, message } => Self::Failed(message),
            Told::Error {
                id: Some(id),
                message,
            } => Self::SayFailed {
                id,
                reason: message,
            },
        }
    }
}

async fn translate(mut events: mpsc::Receiver<PipeEvent>, to: mpsc::Sender<VoiceEvent>) {
    let (mut stdout, mut stderr) = (Vec::new(), Vec::new());
    while let Some(event) = events.recv().await {
        match event {
            PipeEvent::Stdout(bytes) => {
                stdout.extend(bytes);
                while let Some(end) = stdout.iter().position(|b| *b == b'\n') {
                    let line: Vec<u8> = stdout.drain(..=end).collect();
                    // O que não é evento conhecido (o aviso de uma
                    // biblioteca) não interessa ao core.
                    let Ok(told) = serde_json::from_slice::<Told>(&line) else {
                        continue;
                    };
                    if to.send(told.into()).await.is_err() {
                        return;
                    }
                }
            }
            PipeEvent::Stderr(bytes) => {
                stderr.extend(bytes);
                let extra = stderr.len().saturating_sub(STDERR_TAIL);
                stderr.drain(..extra);
            }
            PipeEvent::Exited(exit) => {
                let tail = String::from_utf8_lossy(&stderr);
                let _ = to
                    .send(VoiceEvent::Closed(format!("{exit:?} {}", tail.trim())))
                    .await;
                return;
            }
        }
    }
}
