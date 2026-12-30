//! Interface de áudio da conversa falada: ouvir o que você diz, já em texto, e
//! dizer um texto em voz alta.
//!
//! Implementada por `egeon-driver`. Microfone, transcrição, síntese e caixa de
//! som vêm juntos, numa sessão só, porque dependem um do outro: a fala se cala
//! no instante em que você começa a falar, e o microfone precisa saber o que
//! está tocando para não ouvir o próprio agente.
//!
//! De quem é a vez, com que agente e o que da resposta se lê são do core
//! (`features::speech`); aqui não se sabe de conversa.

use std::time::Duration;

use thiserror::Error;
use tokio::sync::mpsc;

/// O que se pede à sessão.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum VoiceOrder {
    /// Abre ou fecha o microfone, na conversa. Fechar descarta a fala pela
    /// metade.
    Listen(bool),
    /// Abre o microfone só para transcrever: a síntese não precisa carregar.
    Dictate,
    /// Fecha o microfone e transcreve o que faltava; no fim vem `Finished`.
    Finish,
    /// Diz os trechos, em ordem, com a voz `voice`.
    Say {
        id: u64,
        voice: String,
        pieces: Vec<String>,
        /// Vem mais, noutro `Say` com o mesmo `id`: a fala fica aberta, sem
        /// emenda no som, até um que diga que acabou (ou o `Hush`).
        more: bool,
    },
    /// Diz uma palavra só, bem dita: solta, a síntese a estraga, e quem cuida
    /// disso é a sessão. O resto é como no `Say`.
    Word {
        id: u64,
        voice: String,
        word: String,
    },
    /// Cala o que estiver tocando e esquece o que falta.
    Hush,
}

/// O que a sessão conta.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum VoiceEvent {
    /// O microfone abriu e já ouve. Vem a cada abertura; os modelos podem ainda
    /// estar carregando, e o que se disser espera por eles.
    Ready,
    /// Você começou a falar; se algo tocava, já se calou.
    Hearing,
    /// Você terminou, e foi isto que disse. Vazio: era barulho.
    Heard {
        text: String,
        /// Há quanto tempo você tinha parado de falar.
        late: Duration,
    },
    /// Tudo o que se ouviu antes do `Finish` já saiu em `Heard`.
    Finished,
    /// O primeiro som da fala `id` saiu.
    Playing(u64),
    /// A fala `id` acabou de tocar.
    Said(u64),
    /// A fala `id` não saiu; a sessão continua.
    SayFailed { id: u64, reason: String },
    /// O microfone só entrega silêncio absoluto: sem permissão, ou mudo no
    /// aparelho.
    Silent(bool),
    /// Não dá para ouvir, e sem isso não há conversa.
    Failed(String),
    /// A sessão acabou sem que se pedisse. É o último evento; o texto é para o
    /// log.
    Closed(String),
}

#[derive(Debug, Error, PartialEq, Eq)]
pub enum VoiceError {
    #[error("a voz não está instalada")]
    NotInstalled,
    #[error("{0}")]
    Failed(String),
}

/// Uma sessão aberta. Largar o valor a encerra e devolve a memória dos modelos.
pub trait VoiceSession: Send + Sync {
    /// Enfileira o pedido e volta na hora, sem bloquear o ator.
    fn order(&self, order: VoiceOrder) -> Result<(), VoiceError>;
}

pub struct VoiceLink {
    pub session: Box<dyn VoiceSession>,
    pub events: mpsc::Receiver<VoiceEvent>,
}

pub trait VoiceDriver: Send + Sync {
    /// Dá para conversar neste computador. Chamado com frequência: tem de ser
    /// barato.
    fn installed(&self) -> bool;

    /// Abre uma sessão, com o microfone ainda fechado. `env` é o ambiente
    /// completo de quem o driver precisar lançar. Tem de ser chamado dentro do
    /// runtime.
    fn open(&self, env: Vec<(String, String)>) -> Result<VoiceLink, VoiceError>;
}
