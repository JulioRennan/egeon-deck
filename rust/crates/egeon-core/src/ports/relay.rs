//! O caminho entre este Egeon e os celulares pareados (decisão 138), quando os
//! dois não se alcançam direto.
//!
//! O core diz quem pode chegar e troca bytes com quem chegou; endereço, provas e
//! formato na rede são de quem implementa (`egeon-relay-client`). Os bytes já
//! vêm cifrados: a implementação não tem como lê-los, e o core não confia nela
//! para saber quem está do outro lado.

use thiserror::Error;

pub use super::local_conn::BoxFuture;

/// O relay escolhido e a identidade deste computador nele.
#[derive(Clone)]
pub struct RelayAccount {
    pub address: String,
    /// A chave de acesso de um relay fechado.
    pub access: Option<String>,
    /// A chave privada Ed25519. A pública é o nome da sala.
    pub identity: [u8; 32],
}

/// Quem o relay pode deixar chegar.
#[derive(Clone, Default, PartialEq, Eq)]
pub struct Guests {
    /// As chaves públicas Ed25519 dos aparelhos, em base64url.
    pub devices: Vec<String>,
    /// O segredo do QR na tela. Não pode sair daqui para o relay: só uma prova
    /// derivada dele.
    pub pairing: Option<[u8; 32]>,
}

/// Um celular esperando ser atendido.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Visit {
    pub id: String,
    pub device: String,
    /// Veio pelo código do QR, e não pela lista.
    pub pairing: bool,
}

/// O texto aparece para o usuário.
#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum RelayError {
    #[error("{0}")]
    Failed(String),
    /// O relay é fechado, e a chave de acesso falta ou não serve: insistir não
    /// muda nada, só trocar a chave.
    #[error("{0}")]
    Locked(String),
}

pub trait Relay: Send + Sync {
    /// Há um relay do Egeon neste endereço, e ele aceita a chave de acesso?
    fn test<'a>(&'a self, account: &'a RelayAccount) -> BoxFuture<'a, Result<(), RelayError>>;

    /// Fica de plantão. Um só por identidade: o novo toma o lugar do antigo.
    fn attend<'a>(
        &'a self,
        account: &'a RelayAccount,
        guests: Guests,
    ) -> BoxFuture<'a, Result<Box<dyn RelayDuty>, RelayError>>;

    /// Atende uma visita do plantão.
    fn answer<'a>(
        &'a self,
        account: &'a RelayAccount,
        visit: &'a str,
    ) -> BoxFuture<'a, Result<RelayLine, RelayError>>;
}

/// O plantão. Largá-lo desliga este computador do relay.
pub trait RelayDuty: Send {
    /// A próxima visita, ou por que o plantão acabou. Seguro de cancelar.
    fn visit(&mut self) -> BoxFuture<'_, Result<Visit, RelayError>>;

    /// Troca a lista inteira; quem saiu dela é derrubado.
    fn admit(&mut self, guests: Guests) -> BoxFuture<'_, Result<(), RelayError>>;
}

/// A conversa com um celular: mensagens inteiras, na ordem, de até 65.535
/// bytes. Quem implementa percebe a conexão morta e a encerra.
pub struct RelayLine {
    pub sender: Box<dyn LineSender>,
    pub receiver: Box<dyn LineReceiver>,
}

pub trait LineSender: Send {
    fn send(&mut self, message: Vec<u8>) -> BoxFuture<'_, Result<(), RelayError>>;

    /// Fecha depois de entregar o que já foi mandado.
    fn close(&mut self) -> BoxFuture<'_, ()>;
}

pub trait LineReceiver: Send {
    /// `None` quando a conversa acabou. Seguro de cancelar.
    fn next(&mut self) -> BoxFuture<'_, Option<Vec<u8>>>;
}
