//! A conversa e a memória de um Duo, e se há uma fala sua esperando resposta.

use super::super::talk::{Fact, Line, Speaker};
use super::LINES;

/// Quantas vezes ele pode ir olhar antes de responder à mesma fala.
const MAX_LOOKS: u32 = 3;
const MAX_FACT: usize = 280;

#[derive(Debug, Clone, Default)]
pub struct Room {
    pub lines: Vec<Line>,
    pub facts: Vec<Fact>,
    /// Há fala sua sem resposta.
    pending: bool,
    /// A resposta falhou uma vez e está sendo refeita.
    retried: bool,
    /// O que ele foi olhar para responder a esta fala.
    seen: Option<Seen>,
}

#[derive(Debug, Clone, Default)]
struct Seen {
    rounds: u32,
    text: String,
    /// O runtime ainda está lendo.
    reading: bool,
}

/// No que deu uma chamada de conversa.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Reply {
    Said,
    /// Foi olhar bancadas de perto antes de responder.
    Looking,
    /// Falhou: tentar mais uma vez.
    Again,
}

impl Room {
    /// Como estava no disco. A fala sua que ficou sem resposta com o app
    /// fechado ainda pede uma.
    pub fn remembering(lines: Vec<Line>, facts: Vec<Fact>) -> Self {
        let pending = lines.last().is_some_and(|l| l.by == Speaker::You);
        Room {
            lines,
            facts,
            pending,
            ..Room::default()
        }
    }

    // ── As falas ───────────────────────────────────────────────────────────

    pub(super) fn add(&mut self, line: Line) {
        self.lines.push(line);
        let extra = self.lines.len().saturating_sub(LINES);
        self.lines.drain(..extra);
    }

    pub(super) fn last_said(&self) -> Option<&Line> {
        self.lines.iter().rev().find(|l| l.by == Speaker::You)
    }

    // ── A resposta que ele deve ────────────────────────────────────────────

    /// Você falou: ele deve uma resposta.
    pub(super) fn hear(&mut self) {
        self.pending = true;
        self.retried = false;
        // O que ele já leu serve ainda, e a pergunta nova pode pedir mais.
        if let Some(seen) = &mut self.seen {
            seen.rounds = 0;
        }
    }

    /// Ele não deve mais resposta nenhuma: o "para tudo" já respondeu.
    pub(super) fn drop_reply(&mut self) {
        self.pending = false;
        self.retried = false;
        self.seen = None;
    }

    /// Se há resposta a dar; quem pergunta a dá, até [`Room::settle`].
    pub(super) fn take_pending(&mut self) -> bool {
        std::mem::take(&mut self.pending)
    }

    pub(super) fn has_failed(&self) -> bool {
        self.retried
    }

    /// A chamada de conversa terminou.
    pub(super) fn settle(&mut self, reply: Reply) {
        self.retried = reply == Reply::Again;
        self.pending |= self.retried;
        // O que ele leu serve a esta resposta, e envelhece logo.
        if reply == Reply::Said {
            self.seen = None;
        }
    }

    // ── O que ele foi olhar ────────────────────────────────────────────────

    pub(super) fn is_reading(&self) -> bool {
        self.seen.as_ref().is_some_and(|s| s.reading)
    }

    pub(super) fn seen(&self) -> Option<&str> {
        self.seen.as_ref().map(|s| s.text.as_str())
    }

    pub(super) fn may_look(&self) -> bool {
        self.seen.as_ref().is_none_or(|s| s.rounds < MAX_LOOKS)
    }

    /// Foi olhar. `missing` é o que não achou; sem nada a ler, já responde.
    pub(super) fn look(&mut self, reading: bool, missing: &[String]) {
        let seen = self.seen.get_or_insert_default();
        seen.rounds += 1;
        seen.reading = reading;
        for why in missing {
            seen.text.push_str(why);
            seen.text.push('\n');
        }
        self.pending |= !reading;
    }

    /// O que o runtime leu. Falso se ele não esperava leitura nenhuma.
    pub(super) fn read(&mut self, text: &str) -> bool {
        let Some(seen) = self.seen.as_mut().filter(|s| s.reading) else {
            return false;
        };
        seen.reading = false;
        seen.text.push_str(text);
        seen.text.push_str("\n\n");
        self.pending = true;
        true
    }

    // ── A memória ──────────────────────────────────────────────────────────

    pub(super) fn fact(&self, number: u32) -> Option<&Fact> {
        self.facts.iter().find(|f| f.number == number)
    }

    /// Guarda e devolve o que ficou; nada, se já estava lá.
    pub(super) fn remember(&mut self, text: &str, now: u64) -> Result<Option<&Fact>, String> {
        let text: String = text.trim().chars().take(MAX_FACT).collect();
        if text.is_empty() {
            return Err("o que guardar veio vazio".to_owned());
        }
        if self.facts.iter().any(|f| !f.gone && f.text == text) {
            return Ok(None);
        }
        let number = self.facts.iter().map(|f| f.number).max().unwrap_or(0) + 1;
        self.facts.push(Fact {
            number,
            at: now,
            text,
            gone: false,
        });
        Ok(self.facts.last())
    }

    /// Tira da memória ou, com `back`, põe de novo o que saiu.
    pub(super) fn forget(&mut self, number: u32, back: bool) -> Result<(), String> {
        let mut facts = self.facts.iter_mut();
        let fact = facts
            .find(|f| f.number == number && f.gone == back)
            .ok_or_else(|| not_kept(number))?;
        fact.gone = !back;
        Ok(())
    }
}

pub(super) fn not_kept(number: u32) -> String {
    format!("isto não está na memória: {number}")
}
