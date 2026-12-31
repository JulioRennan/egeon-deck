//! Mensagens do socket: comandos, respostas, eventos empurrados e rotas.
//!
//! Não depende do transporte: UI, `egeon` e `curl` falam o mesmo protocolo.

pub mod app;
pub mod catalog;
pub mod chat;
pub mod dictation;
pub mod duo;
pub mod files;
pub mod handler;
pub mod http;
pub mod library;
pub mod limits;
pub mod message;
pub mod node;
pub mod old_names;
pub mod org;
pub mod remote;
pub mod replies;
pub mod route_replies;
pub mod routes;
pub mod screen;
pub mod skills;
pub mod template;
pub mod voice_mode;
pub mod voice_words;

#[cfg(test)]
mod app_fixtures;
#[cfg(test)]
pub(crate) mod files_fixtures;
#[cfg(test)]
mod library_fixtures;
#[cfg(test)]
mod limits_fixtures;
#[cfg(test)]
mod node_fixtures;
#[cfg(test)]
mod org_fixtures;
#[cfg(test)]
mod remote_fixtures;
#[cfg(test)]
mod skills_fixtures;
#[cfg(test)]
mod template_fixtures;
#[cfg(test)]
mod tests;

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum ProtocolError {
    #[error("cabeçalho maior que 1 MiB")]
    HeadTooLarge,
    #[error("conexão fechada antes do fim do cabeçalho")]
    Truncated,
    #[error("cabeçalho não é UTF-8")]
    HeadNotUtf8,
    #[error("corpo de {0} bytes passa do teto de 64 MiB")]
    BodyTooLarge(usize),
    #[error("json inválido: {0}")]
    InvalidJson(String),
    #[error("comando sem id numérico")]
    MissingId,
    #[error("comando {id} inválido: {reason}")]
    BadCommand { id: u64, reason: String },
    #[error(transparent)]
    Id(#[from] crate::commons::ids::IdError),
    #[error(
        "tópico desconhecido: {0:?} (use terminals, screen/<id>, workspaces, workbench/<id>/nodes, chat/<id>, node/<wb>/<nó>, skills/<wb>, files/<wb>, file/<wb>/<caminho>, library, template/<id> ou app)"
    )]
    UnknownTopic(String),
    #[error("mensagem sem serializar: {0}")]
    Encode(String),
}
