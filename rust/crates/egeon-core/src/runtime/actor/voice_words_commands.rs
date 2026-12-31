//! O dicionário de pronúncia dentro do ator: guardar, e ouvir uma palavra pela
//! mesma sessão de áudio da conversa, sem abrir o microfone.

use super::{Actor, HttpReply, Replier};
use crate::features::speech::lexicon::{self, Lexicon, VoiceWord};
use crate::features::speech::{self};
use crate::log;
use crate::ports::voice::{VoiceEvent, VoiceOrder};
use crate::protocol::handler::RouteRequest;
use crate::protocol::message::{Event, EventBody, Reply, Topic};
use crate::protocol::route_replies::Pronunciation;
use crate::protocol::voice_mode::VoiceOption;
use crate::protocol::voice_words::{TryVoiceWord, VoiceTrying, VoiceWordsState};

/// Longe das falas da conversa, que contam de 1: o fim atrasado de uma não
/// passa pelo da outra.
const FIRST: u64 = 1_000_000_000;

#[derive(Default)]
pub(super) struct WordsDesk {
    /// Lido no primeiro uso.
    lexicon: Option<Lexicon>,
    trying: Option<(u64, VoiceTrying)>,
    tries: u64,
    notice: Option<String>,
}

impl Actor {
    pub(super) fn lexicon(&mut self) -> &Lexicon {
        let file = self.config.paths.config(lexicon::FILE);
        self.words
            .lexicon
            .get_or_insert_with(|| Lexicon::load(&file))
    }

    pub(super) fn words_set(&mut self, re: u64, words: Vec<VoiceWord>) -> Reply {
        let kept = self
            .lexicon()
            .with(words)
            .map_err(|error| error.to_string())
            .and_then(|lexicon| self.words_keep(lexicon));
        match kept {
            Ok(()) => Reply::ok(re),
            Err(error) => Reply::err(re, error),
        }
    }

    pub(super) fn words_allow(&mut self, re: u64, on: bool) -> Reply {
        let mut lexicon = self.lexicon().clone();
        lexicon.agents = on;
        match self.words_keep(lexicon) {
            Ok(()) => Reply::ok(re),
            Err(error) => Reply::err(re, error),
        }
    }

    fn words_keep(&mut self, lexicon: Lexicon) -> Result<(), String> {
        lexicon
            .save(&self.config.paths.config(lexicon::FILE))
            .map_err(|error| {
                log!("dicionário da voz: {error}");
                "Não consegui guardar o dicionário; o motivo está no log.".to_owned()
            })?;
        self.words.lexicon = Some(lexicon);
        self.words_publish();
        Ok(())
    }

    /// `egeon pronounce`: ler é de todos; mudar, só de um terminal daqui e com a
    /// sua permissão.
    pub(super) fn words_route(&mut self, request: &RouteRequest, reply: Replier) {
        let answer = match self.words_asked(request) {
            Ok(()) => {
                let lexicon = self.lexicon();
                HttpReply::ok(Pronunciation {
                    ok: true,
                    editable: lexicon.agents,
                    words: lexicon.words().to_vec(),
                })
            }
            Err((status, error)) => HttpReply::err(status, error),
        };
        let _ = reply.send(answer);
    }

    fn words_asked(&mut self, request: &RouteRequest) -> Result<(), (u16, String)> {
        if !self.speech_installed() {
            return Err((404, "a voz não está instalada neste computador".into()));
        }
        if request.method != "POST" {
            return Ok(());
        }
        let Some(who) = &request.origin else {
            return Err((403, "esta conexão não veio de um terminal".into()));
        };
        if !self.lexicon().agents {
            return Err((
                403,
                "o usuário não deixou os agentes corrigirem a pronúncia; quem libera é ele, em \
                 Configurações > Voz"
                    .into(),
            ));
        }
        let word = request.param("word").unwrap_or_default();
        let spoken = request.query.get("spoken").map(String::as_str);
        let lexicon = self
            .lexicon()
            .fixed(word, spoken)
            .map_err(|error| (400, error.to_string()))?;
        self.words_keep(lexicon).map_err(|error| (500, error))?;
        log!("dicionário da voz: {who} mudou \"{word}\"");
        Ok(())
    }

    pub(super) fn words_try(&mut self, re: u64, attempt: TryVoiceWord) -> Reply {
        let spoken = attempt.spoken.trim().to_owned();
        let refusal = if !self.speech_installed() {
            Some("A voz não está instalada")
        } else if let Some(busy) = self.speech_busy() {
            Some(busy)
        } else if !speech::is_voice(&attempt.voice) {
            Some("Voz desconhecida")
        } else if !spoken.chars().any(char::is_alphanumeric) {
            Some("Escreva como a palavra se fala")
        } else {
            None
        };
        if let Some(refusal) = refusal {
            return Reply::err(re, refusal);
        }
        if self.words.trying.is_some() {
            self.speech_tell(VoiceOrder::Hush);
        }
        self.words.tries += 1;
        let id = FIRST + self.words.tries;
        self.words.notice = None;
        self.words.trying = Some((
            id,
            VoiceTrying {
                spoken: spoken.clone(),
                playing: false,
            },
        ));
        self.speech_stays();
        self.speech_tell(VoiceOrder::Word {
            id,
            voice: attempt.voice,
            word: spoken,
        });
        self.words_publish();
        Reply::ok(re)
    }

    pub(super) fn words_event(&mut self, event: &VoiceEvent) {
        let Some((current, trying)) = &mut self.words.trying else {
            return;
        };
        match event {
            VoiceEvent::Playing(id) if id == current => trying.playing = true,
            VoiceEvent::Said(id) if id == current => self.words.trying = None,
            VoiceEvent::SayFailed { id, reason } if id == current => {
                let reason = reason.clone();
                self.words_over(Some(&reason));
                return;
            }
            _ => return,
        }
        self.words_publish();
    }

    /// A sessão acabou, ou o microfone vai abrir: não se ouve mais a palavra.
    pub(super) fn words_over(&mut self, notice: Option<&str>) {
        if self.words.trying.take().is_some() {
            self.words.notice = notice.map(str::to_owned);
            self.words_publish();
        }
    }

    pub(super) fn words_hush(&mut self) {
        if self.words.trying.is_some() {
            self.speech_tell(VoiceOrder::Hush);
            self.words_over(None);
        }
    }

    pub(super) fn words_snapshot(&mut self) -> Event {
        let lexicon = self.lexicon();
        let (words, agents) = (lexicon.words().to_vec(), lexicon.agents);
        Event {
            topic: Topic::VoiceWords,
            body: EventBody::VoiceWords {
                voice_words: VoiceWordsState {
                    available: self.speech_installed(),
                    words,
                    agents,
                    options: speech::VOICES
                        .iter()
                        .map(|(value, label)| VoiceOption {
                            value: (*value).to_owned(),
                            label: (*label).to_owned(),
                        })
                        .collect(),
                    trying: self.words.trying.as_ref().map(|(_, t)| t.clone()),
                    notice: self.words.notice.clone(),
                },
            },
        }
    }

    fn words_publish(&mut self) {
        let event = self.words_snapshot();
        self.publish(&event);
    }
}
