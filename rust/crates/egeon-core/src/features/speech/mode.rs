//! De quem é a vez na conversa. Não sabe de processo nem de protocolo: recebe o
//! que aconteceu e devolve o que mandar.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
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
    },
    /// Cala o que estiver tocando.
    Hush,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Mode {
    pub workbench: String,
    pub node: String,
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
}

impl Mode {
    pub fn new(workbench: &str, node: &str) -> Self {
        Self {
            workbench: workbench.to_owned(),
            node: node.to_owned(),
            phase: Phase::Loading,
            muted: false,
            heard: None,
            reply: None,
            notice: None,
            waiting: false,
            held: None,
            saying: 0,
        }
    }

    pub fn is_with(&self, workbench: &str, node: &str) -> bool {
        self.workbench == workbench && self.node == node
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
            return self.held.take().and_then(|pieces| self.say(pieces));
        }
        // A resposta que esperava é da pergunta anterior: fica só no chat.
        self.held = None;
        self.heard = Some(text.to_owned());
        self.reply = None;
        self.notice = None;
        self.waiting = true;
        self.phase = Phase::Thinking;
        Some(Order::Send(text.to_owned()))
    }

    /// O agente respondeu.
    pub fn replied(&mut self, text: &str, pieces: Vec<String>) -> Option<Order> {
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
        })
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
        self.rest();
        Some(Order::Hush)
    }

    /// Ele recebeu uma mensagem, daqui ou digitada.
    pub fn prompted(&mut self) -> Option<Order> {
        self.waiting = true;
        let hush = self.interrupt();
        if self.phase == Phase::Listening {
            self.phase = Phase::Thinking;
        }
        hush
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
                pieces: vec!["Olá.".into()]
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
}
