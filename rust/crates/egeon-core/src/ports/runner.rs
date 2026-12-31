//! Interface para rodar um programa até o fim, fora de pty, e ler a resposta.
//!
//! Implementada por `egeon-driver`. O que varia por plataforma é como se
//! encerra a árvore do processo quando o prazo estoura (grupo de processos no
//! unix); o que rodar, com que ambiente e o que fazer com a saída é do core.
//!
//! Bloqueia até o processo sair ou o prazo estourar: o core chama de fora do
//! ator.

use std::io;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use thiserror::Error;

/// Um processo de uma resposta só.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OneShot {
    /// O programa e os argumentos; o programa sem caminho é procurado no
    /// `PATH` de `env`.
    pub line: Vec<String>,
    pub cwd: PathBuf,
    /// O ambiente inteiro do filho: nada do processo do app passa por fora.
    pub env: Vec<(String, String)>,
    /// O que ele lê da entrada padrão; sem isto, ela vem fechada.
    pub input: Option<String>,
    pub timeout: Duration,
}

#[derive(Debug, Error)]
pub enum RunError {
    #[error("linha de comando vazia")]
    Empty,
    #[error("não subiu: {0}")]
    Spawn(io::Error),
    #[error("passou de {}s e foi encerrado", .0.as_secs())]
    Timeout(Duration),
    #[error("encerrado a pedido")]
    Stopped,
    #[error("saiu com {code:?}: {stderr}")]
    Failed {
        code: Option<i32>,
        stderr: String,
        /// Há CLI que diz o motivo aqui, e não no stderr.
        stdout: String,
    },
}

pub trait CommandRunner: Send + Sync {
    /// Roda até o fim e devolve o stdout. Estourado o prazo, o processo e os
    /// filhos dele são encerrados.
    fn run(&self, command: &OneShot) -> Result<String, RunError>;

    /// O mesmo, e encerra tudo assim que `stop` virar verdadeiro: ninguém quer
    /// mais a resposta.
    fn run_until(&self, command: &OneShot, stop: &AtomicBool) -> Result<String, RunError> {
        if stop.load(Ordering::Relaxed) {
            return Err(RunError::Stopped);
        }
        self.run(command)
    }
}
