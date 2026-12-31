//! O acesso remoto (decisão 138): o celular alcança este Egeon por um relay
//! que só repassa bytes cifrados.
//!
//! - [`model`]: os aparelhos, as chaves e o código de pareamento.
//! - [`store`]: o que vai para o disco e o que vai para o cofre.
//! - [`noise`]: a cifra de ponta a ponta.
//! - [`host`]: o plantão no relay e uma tarefa por celular conectado.
//! - [`web`]: a página do computador na prévia do celular.
//! - [`ledger`]: o comando reenviado não roda de novo.

pub mod host;
pub mod ledger;
pub mod model;
pub mod noise;
pub mod store;
#[cfg(test)]
mod tests;
pub mod web;
