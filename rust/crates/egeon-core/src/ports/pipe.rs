//! Interface do processo com canos: lançar um programa com stdin, stdout e
//! stderr ligados ao app, sem terminal no meio, e encerrar a árvore dele.
//!
//! É o transporte dos agentes que falam por protocolo (o `agy acp`, JSON-RPC
//! uma mensagem por linha): por um pty, o eco, o `\r\n` e o limite de linha do
//! modo canônico quebrariam as mensagens.
//!
//! Implementada por `egeon-driver`. Como o pty, nada aqui espera: a saída chega
//! por um canal limitado ([`PipeChild::events`]), e `write`, `close_input` e
//! `signal` voltam na hora, sem bloquear o ator.

use std::path::PathBuf;

use thiserror::Error;
use tokio::sync::mpsc;

use super::procs::ProcessSignal;

/// O que lançar. O ambiente é o completo do filho, como no pty: o driver não
/// herda nada do processo atual por conta própria.
#[derive(Debug, Clone)]
pub struct PipeSpec {
    pub program: PathBuf,
    pub args: Vec<String>,
    pub env: Vec<(String, String)>,
    pub cwd: Option<PathBuf>,
}

/// Como o filho terminou.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PipeExit {
    /// Saiu sozinho, com este código.
    Code(i32),
    /// Foi morto por este sinal.
    Signal(i32),
}

/// O que sai do canal de eventos de um filho.
#[derive(Debug, PartialEq, Eq)]
pub enum PipeEvent {
    /// Bytes do stdout, na ordem em que saíram. Linha não respeita pedaço:
    /// juntar é de quem lê.
    Stdout(Vec<u8>),
    /// Bytes do stderr, na ordem em que saíram (o log do agente).
    Stderr(Vec<u8>),
    /// O filho acabou. Sempre o último evento, depois de todo o stdout e o
    /// stderr dele; o canal fecha em seguida.
    Exited(PipeExit),
}

#[derive(Debug, Error)]
pub enum PipeError {
    #[error("não foi possível lançar {program}: {reason}")]
    Spawn { program: String, reason: String },
    #[error("o processo já terminou")]
    Gone,
    #[error("fila de escrita cheia: o processo não está lendo")]
    WriteQueueFull,
    #[error("falha de sistema: {0}")]
    Io(String),
}

/// Um processo vivo com canos.
///
/// Largar o valor fecha o stdin do filho, o que encerra quem lê até o fim da
/// entrada (o `agy acp` sai), mas não é uma morte garantida: para matar, use
/// [`PipeProcess::signal`] antes.
pub trait PipeProcess: Send + Sync {
    /// Pid do filho, que é também o líder do grupo dele (no unix).
    fn pid(&self) -> u32;

    /// Enfileira bytes para o stdin do filho e volta; a escrita de fato
    /// acontece fora do chamador. Quem lê devagar enche a fila e recebe
    /// [`PipeError::WriteQueueFull`], em vez de travar o runtime.
    fn write(&self, data: &[u8]) -> Result<(), PipeError>;

    /// Fecha o stdin depois do que já estiver na fila: o fim da entrada.
    fn close_input(&self);

    /// Manda o sinal à árvore do filho: no unix ao grupo dele, que leva junto
    /// o que ele lançou (o comando que o agente rodou). [`PipeError::Gone`] se
    /// o filho já foi colhido.
    fn signal(&self, signal: ProcessSignal) -> Result<(), PipeError>;
}

/// Um filho lançado: o controle e o canal de eventos.
pub struct PipeChild {
    pub process: Box<dyn PipeProcess>,
    pub events: mpsc::Receiver<PipeEvent>,
}

/// Lança processos com canos.
pub trait PipeDriver: Send + Sync {
    /// Lança o processo. Pode ser chamado de qualquer thread.
    fn spawn(&self, spec: PipeSpec) -> Result<PipeChild, PipeError>;
}
