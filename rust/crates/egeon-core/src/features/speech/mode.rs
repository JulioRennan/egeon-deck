//! De quem é a vez na conversa. Não sabe de processo nem de protocolo: recebe o
//! que aconteceu e devolve o que mandar.

use std::collections::VecDeque;
use std::time::{Duration, SystemTime};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use super::live::{Delta, Live};

/// Pensando em silêncio por este tempo, ele avisa que ouviu.
const STALL: Duration = Duration::from_secs(4);
/// Quantas mensagens anteriores se guardam.
const PAST: usize = 8;
/// O que ele diz então, uma vez por pergunta.
const WAITS: [&str; 3] = ["Só um segundinho.", "Deixa eu ver.", "Um momento."];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum Phase {
    /// O microfone está abrindo: o que você disser agora se perde.
    Loading,
    /// A vez é sua.
    Listening,
    /// Você está falando.
    Hearing,
    /// O agente trabalha na resposta.
    Thinking,
    Speaking,
    /// O processo da voz caiu ou não subiu.
    Failed,
}

/// O que o modo manda fazer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Order {
    /// O que você disse, para o agente.
    Send(String),
    Say {
        id: u64,
        pieces: Vec<String>,
        /// A fala continua num próximo `Say` com o mesmo `id`.
        more: bool,
    },
    /// Cala o que estiver tocando.
    Hush,
}

/// Com quem se fala.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum With {
    Agent {
        workbench: String,
        node: String,
    },
    /// O id do Duo.
    Duo(String),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Mode {
    pub with: With,
    pub phase: Phase,
    pub muted: bool,
    /// O que você disse por último, como foi entendido.
    pub heard: Option<String>,
    /// O que ele respondeu por último.
    pub reply: Option<String>,
    /// O que atrapalha a conversa, para a tela.
    pub notice: Option<String>,
    /// O agente deve uma resposta.
    waiting: bool,
    /// A resposta que chegou enquanto você falava.
    held: Option<Vec<String>>,
    saying: u64,
    /// A mensagem que ele escreve, ou a última.
    live: Option<Live>,
    /// As anteriores: a resposta do turno pode não ser a última mensagem (depois
    /// dela ele registra a trilha e fecha com o marcador).
    past: VecDeque<Live>,
    /// Desde quando ele pensa sem dizer nada.
    silent_since: Option<SystemTime>,
    /// Já disse algo sobre a sua última pergunta.
    answered: bool,
}

impl Mode {
    pub fn new(workbench: &str, node: &str) -> Self {
        Self::talking(With::Agent {
            workbench: workbench.to_owned(),
            node: node.to_owned(),
        })
    }

    pub fn talking(with: With) -> Self {
        Self {
            with,
            phase: Phase::Loading,
            muted: false,
            heard: None,
            reply: None,
            notice: None,
            waiting: false,
            held: None,
            saying: 0,
            live: None,
            past: VecDeque::new(),
            silent_since: None,
            answered: false,
        }
    }

    pub fn is_with(&self, workbench: &str, node: &str) -> bool {
        matches!(&self.with, With::Agent { workbench: w, node: n } if w == workbench && n == node)
    }

    pub fn is_with_duo(&self, duo: &str) -> bool {
        matches!(&self.with, With::Duo(id) if id == duo)
    }

    /// O agente ainda deve a resposta.
    pub fn owes(&self) -> bool {
        self.waiting
    }

    fn rest(&mut self) {
        self.phase = if self.waiting {
            Phase::Thinking
        } else {
            Phase::Listening
        };
    }

    pub fn ready(&mut self) {
        if self.phase == Phase::Loading {
            self.rest();
        }
    }

    /// Você começou a falar; se ele falava, o processo da voz já se calou.
    pub fn hearing(&mut self) {
        if self.phase != Phase::Failed {
            self.cut();
            self.phase = Phase::Hearing;
        }
    }

    /// Você terminou. Sem palavra nenhuma foi barulho: a conversa segue.
    pub fn heard(&mut self, text: &str) -> Option<Order> {
        if self.phase != Phase::Hearing {
            return None;
        }
        let text = text.trim();
        if !text.chars().any(char::is_alphanumeric) {
            self.rest();
            return self.held.take().and_then(|pieces| self.say_held(pieces));
        }
        // A resposta que esperava é da pergunta anterior: fica só no chat.
        self.held = None;
        self.asked();
        self.heard = Some(text.to_owned());
        self.reply = None;
        self.notice = None;
        self.waiting = true;
        self.phase = Phase::Thinking;
        Some(Order::Send(text.to_owned()))
    }

    /// O agente respondeu.
    pub fn replied(&mut self, text: &str, pieces: Vec<String>) -> Option<Order> {
        if let Some(said) = self.past.iter().rev().find(|l| l.covers(text)) {
            if !said.outdated {
                self.waiting = false;
                self.reply = Some(text.to_owned());
                if self.phase == Phase::Thinking {
                    self.rest();
                }
            }
            return None;
        }
        if let Some(live) = self.live.as_mut().filter(|l| l.covers(text)) {
            if live.outdated {
                return None;
            }
            // Já dita linha a linha, ou cortada por você: só falta o que não
            // chegou.
            let rest = if live.closed || live.muted {
                None
            } else {
                Some(live.finish(text))
            };
            self.waiting = false;
            let order = rest.and_then(|rest| self.deliver(rest));
            self.reply = Some(text.to_owned());
            if self.phase == Phase::Thinking {
                self.rest();
            }
            return order;
        }
        self.waiting = false;
        self.reply = Some(text.to_owned());
        match self.phase {
            Phase::Failed => None,
            Phase::Hearing => {
                self.held = Some(pieces);
                None
            }
            _ => self.say(pieces),
        }
    }

    fn say(&mut self, pieces: Vec<String>) -> Option<Order> {
        if pieces.is_empty() {
            self.rest();
            return None;
        }
        self.saying += 1;
        self.phase = Phase::Speaking;
        Some(Order::Say {
            id: self.saying,
            pieces,
            more: false,
        })
    }

    /// Mais um lote de linhas da mensagem que ele está escrevendo.
    pub fn partial(&mut self, delta: Delta) -> Vec<Order> {
        if self.phase == Phase::Failed {
            return Vec::new();
        }
        let mut orders = Vec::new();
        if self
            .live
            .as_ref()
            .is_none_or(|l| l.message != delta.message)
        {
            // A anterior ficou sem o último lote: a fala dela não pode esperar
            // para sempre.
            if let Some(old) = self.live.replace(Live::new(&delta.message)) {
                if !old.closed
                    && !old.muted
                    && let Some(id) = old.utterance
                {
                    orders.push(Order::Say {
                        id,
                        pieces: Vec::new(),
                        more: false,
                    });
                }
                self.past.push_back(old);
                if self.past.len() > PAST {
                    self.past.pop_front();
                }
            }
        }
        let pieces = match &mut self.live {
            Some(live) if !live.closed => live.read(delta),
            _ => return orders,
        };
        orders.extend(self.deliver(pieces));
        orders
    }

    /// Diz, ou guarda enquanto você fala, o que chegou da mensagem.
    fn deliver(&mut self, pieces: Vec<String>) -> Option<Order> {
        let live = self.live.as_mut().filter(|l| !l.muted)?;
        if !live.text().is_empty() {
            self.reply = Some(live.text());
        }
        self.answered |= !pieces.is_empty();
        if self.phase == Phase::Hearing {
            if !pieces.is_empty() {
                self.held.get_or_insert_default().extend(pieces);
            }
            return None;
        }
        let more = !live.closed;
        if pieces.is_empty() && (more || live.utterance.is_none()) {
            return None;
        }
        let id = *live.utterance.get_or_insert_with(|| {
            self.saying += 1;
            self.saying
        });
        self.phase = Phase::Speaking;
        Some(Order::Say { id, pieces, more })
    }

    /// Era barulho: o que chegou nesse meio tempo se fala, e o resto da
    /// mensagem continua na mesma fala.
    fn say_held(&mut self, pieces: Vec<String>) -> Option<Order> {
        let open = self
            .live
            .as_ref()
            .is_some_and(|l| !l.closed && !l.muted && l.utterance.is_none());
        let mut order = self.say(pieces)?;
        if open && let (Some(live), Order::Say { id, more, .. }) = (&mut self.live, &mut order) {
            live.utterance = Some(*id);
            *more = true;
        }
        Some(order)
    }

    /// A mensagem que se ouvia fica só na tela.
    fn cut(&mut self) {
        if self.phase == Phase::Speaking
            && let Some(live) = &mut self.live
            && live.utterance == Some(self.saying)
        {
            live.muted = true;
        }
    }

    /// Uma pergunta nova: o que ele ainda disser da anterior não interessa.
    fn asked(&mut self) {
        for live in self.past.iter_mut().chain(&mut self.live) {
            live.muted = true;
            live.outdated = true;
        }
        // O relógio do silêncio segue: a entrega da pergunta também passa aqui,
        // depois de você ter feito a pergunta.
        self.answered = false;
    }

    /// O relógio: calado há tempo demais, ele diz que está vendo.
    pub fn stall(&mut self, now: SystemTime) -> Option<Order> {
        if self.phase != Phase::Thinking || !self.waiting || self.answered {
            self.silent_since = None;
            return None;
        }
        let since = *self.silent_since.get_or_insert(now);
        if now.duration_since(since).is_ok_and(|quiet| quiet < STALL) {
            return None;
        }
        self.answered = true;
        let words = WAITS[self.saying as usize % WAITS.len()];
        self.say(vec![words.to_owned()])
    }

    /// A fala `id` acabou. O fim atrasado de uma já calada não conta.
    pub fn ended(&mut self, id: u64) {
        if self.phase == Phase::Speaking && self.saying == id {
            self.rest();
        }
    }

    /// Você cortou a fala: a vez volta a ser sua.
    pub fn interrupt(&mut self) -> Option<Order> {
        if self.phase != Phase::Speaking {
            return None;
        }
        self.cut();
        self.rest();
        Some(Order::Hush)
    }

    /// Ele recebeu uma mensagem, daqui ou digitada.
    pub fn prompted(&mut self) -> Option<Order> {
        self.waiting = true;
        let hush = self.interrupt();
        self.asked();
        if self.phase == Phase::Listening {
            self.phase = Phase::Thinking;
        }
        hush
    }

    /// Ele falou de outra coisa: a resposta à sua última pergunta ainda vem.
    pub fn still_owes(&mut self) {
        self.waiting = true;
        if self.phase == Phase::Listening {
            self.phase = Phase::Thinking;
        }
    }

    /// O que você disse não tinha para quem ir.
    pub fn undelivered(&mut self, notice: &str) {
        self.waiting = false;
        self.notice = Some(notice.to_owned());
        self.rest();
    }

    pub fn failed(&mut self, notice: &str) {
        self.phase = Phase::Failed;
        self.notice = Some(notice.to_owned());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn listening() -> Mode {
        let mut mode = Mode::new("w", "a");
        mode.ready();
        assert_eq!(mode.phase, Phase::Listening);
        mode
    }

    #[test]
    fn uma_volta_da_conversa() {
        let mut m = listening();
        m.hearing();
        assert_eq!(m.heard(" Oi. "), Some(Order::Send("Oi.".into())));
        assert_eq!(m.phase, Phase::Thinking);
        assert_eq!(m.prompted(), None, "a própria mensagem");
        let say = m.replied("Olá", vec!["Olá.".into()]);
        assert_eq!(
            say,
            Some(Order::Say {
                id: 1,
                pieces: vec!["Olá.".into()],
                more: false
            })
        );
        m.ended(9);
        assert_eq!(m.phase, Phase::Speaking, "fim de outra fala");
        m.ended(1);
        assert_eq!(m.phase, Phase::Listening);
    }

    #[test]
    fn interromper_falando_e_no_botao() {
        let mut m = listening();
        m.replied("x", vec!["x".into()]);
        m.hearing();
        m.ended(1);
        assert_eq!(m.phase, Phase::Hearing);
        m.heard("espera");
        m.replied("y", vec!["y".into()]);
        assert_eq!(m.interrupt(), Some(Order::Hush));
        assert_eq!(m.phase, Phase::Listening);
        assert_eq!(m.interrupt(), None);
    }

    #[test]
    fn resposta_que_chega_enquanto_voce_fala() {
        let mut m = listening();
        m.hearing();
        m.heard("um");
        m.hearing();
        assert_eq!(m.replied("r", vec!["r".into()]), None);
        assert!(
            matches!(m.heard("…"), Some(Order::Say { .. })),
            "era barulho"
        );

        m.hearing();
        m.heard("dois");
        m.hearing();
        m.replied("velha", vec!["velha".into()]);
        assert_eq!(m.heard("três"), Some(Order::Send("três".into())));
        assert_eq!(m.phase, Phase::Thinking);
    }

    #[test]
    fn mensagem_digitada_cala_e_espera_a_resposta() {
        let mut m = listening();
        m.replied("x", vec!["x".into()]);
        assert_eq!(m.prompted(), Some(Order::Hush));
        assert_eq!(m.phase, Phase::Thinking);
        m.replied("", vec![]);
        assert_eq!(m.phase, Phase::Listening, "nada a falar");
    }

    #[test]
    fn o_que_se_diz_carregando_vale_e_caido_nao() {
        let mut m = Mode::new("w", "a");
        m.hearing();
        m.ready();
        assert_eq!(m.heard("oi"), Some(Order::Send("oi".into())));
        m.failed("caiu");
        assert_eq!(m.replied("x", vec!["x".into()]), None);
        m.hearing();
        m.ready();
        assert_eq!(m.phase, Phase::Failed);
    }

    fn line(message: &str, index: u32, last: bool, text: &str) -> Delta {
        Delta {
            message: message.into(),
            index,
            last,
            text: text.into(),
        }
    }

    fn say(id: u64, piece: &str, more: bool) -> Order {
        let pieces = if piece.is_empty() {
            vec![]
        } else {
            vec![piece.into()]
        };
        Order::Say { id, pieces, more }
    }

    fn asked() -> Mode {
        let mut m = listening();
        m.hearing();
        m.heard("E aí?");
        m
    }

    #[test]
    fn fala_enquanto_ele_escreve_e_o_fim_do_turno_nao_repete() {
        let mut m = asked();
        assert_eq!(
            m.partial(line("1", 0, false, "Vou olhar.\n")),
            [say(1, "Vou olhar.", true)]
        );
        assert_eq!(m.phase, Phase::Speaking);
        assert_eq!(m.partial(line("1", 1, true, "")), [say(1, "", false)]);
        m.ended(1);
        assert_eq!(m.phase, Phase::Thinking, "ainda usa as ferramentas");
        assert_eq!(
            m.partial(line("2", 0, false, "Achei.\n")),
            [say(2, "Achei.", true)]
        );
        assert_eq!(
            m.partial(line("2", 1, true, "Era o cache.")),
            [say(2, "Era o cache.", false)]
        );
        assert_eq!(m.replied("Achei.\nEra o cache.", vec!["x".into()]), None);
        assert_eq!(m.phase, Phase::Speaking);
        m.ended(2);
        assert_eq!(m.phase, Phase::Listening);
    }

    #[test]
    fn o_que_vem_depois_da_resposta_nao_a_repete() {
        let mut m = asked();
        m.partial(line("1", 0, true, "Era o cache."));
        m.ended(1);
        assert!(m.partial(line("2", 0, true, "[[ED:ok]]")).is_empty());
        assert_eq!(m.replied("Era o cache.", vec!["Era o cache.".into()]), None);
        assert_eq!(m.phase, Phase::Listening);
        assert_eq!(m.reply.as_deref(), Some("Era o cache."));
    }

    #[test]
    fn turno_que_fecha_antes_do_ultimo_lote_diz_o_que_faltou() {
        let mut m = asked();
        m.partial(line("1", 0, false, "Um.\n"));
        assert_eq!(
            m.replied("Um.\nDois.", vec![]),
            Some(say(1, "Dois.", false))
        );
        assert!(m.partial(line("1", 1, true, "Dois.")).is_empty());
        let mut m = asked();
        m.partial(line("1", 0, false, "Um.\n"));
        assert_eq!(
            m.partial(line("2", 0, true, "Outra.")),
            [say(1, "", false), say(2, "Outra.", false)]
        );
    }

    #[test]
    fn cortado_no_meio_nao_volta_a_falar() {
        let mut m = asked();
        m.partial(line("1", 0, false, "Um.\n"));
        assert_eq!(m.interrupt(), Some(Order::Hush));
        assert!(m.partial(line("1", 1, true, "Dois.")).is_empty());
        assert_eq!(m.replied("Um.\nDois.", vec!["Um. Dois.".into()]), None);
        assert_eq!(m.phase, Phase::Listening);

        let mut m = asked();
        m.partial(line("1", 0, false, "Um.\n"));
        m.hearing();
        m.heard("Não, outra coisa.");
        assert!(m.partial(line("1", 1, true, "Dois.")).is_empty());
        assert_eq!(m.replied("Um.\nDois.", vec!["Um. Dois.".into()]), None);
        assert_eq!(m.phase, Phase::Thinking, "deve a resposta da nova");
        assert_eq!(
            m.partial(line("2", 0, true, "Certo.")),
            [say(2, "Certo.", false)]
        );
    }

    #[test]
    fn o_que_chega_enquanto_voce_fala_espera() {
        let mut m = asked();
        m.hearing();
        assert!(m.partial(line("1", 0, false, "Um.\n")).is_empty());
        assert_eq!(m.heard("…"), Some(say(1, "Um.", true)), "era barulho");
        assert_eq!(
            m.partial(line("1", 1, true, "Dois.")),
            [say(1, "Dois.", false)]
        );
    }

    #[test]
    fn so_um_segundinho_uma_vez_por_pergunta() {
        let mut m = asked();
        let start = SystemTime::UNIX_EPOCH;
        assert_eq!(m.stall(start), None);
        assert_eq!(m.stall(start + STALL / 2), None);
        m.prompted();
        let Some(Order::Say {
            id: 1, more: false, ..
        }) = m.stall(start + STALL)
        else {
            panic!("não avisou");
        };
        assert_eq!(
            m.partial(line("1", 0, true, "Pronto.")),
            [say(2, "Pronto.", false)]
        );
        m.ended(1);
        assert_eq!(m.phase, Phase::Speaking, "o aviso acabou, a resposta não");
        let mut m = asked();
        m.stall(start);
        m.stall(start + STALL);
        m.ended(1);
        m.stall(start + STALL * 2);
        assert_eq!(m.stall(start + STALL * 9), None);
        assert_eq!(m.phase, Phase::Thinking);
    }
}
