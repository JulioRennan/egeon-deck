//! O cofre de segredos do sistema: Keychain no macOS, Secret Service no Linux,
//! Credential Manager no Windows. É onde moram as chaves do acesso remoto
//! (decisão 138), que nunca vão para arquivo.
//!
//! Bloqueia, e pode parar esperando a pessoa responder a um diálogo do sistema:
//! o core chama de fora do ator.

#[derive(Debug, Clone, thiserror::Error)]
#[error("o cofre do sistema não respondeu: {0}")]
pub struct VaultError(pub String);

pub trait Vault: Send + Sync {
    /// `None` quando não há segredo com este nome.
    fn read(&self, name: &str) -> Result<Option<Vec<u8>>, VaultError>;

    fn write(&self, name: &str, secret: &[u8]) -> Result<(), VaultError>;
}
