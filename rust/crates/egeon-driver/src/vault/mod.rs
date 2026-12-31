//! O cofre do sistema, pelo `keyring`: Keychain no macOS, Secret Service no
//! Linux, Credential Manager no Windows. Implementa `ports::vault::Vault`.

use egeon_core::ports::vault::{Vault, VaultError};
use keyring::{Entry, Error};

const SERVICE: &str = "Egeon Deck";

#[derive(Debug, Default, Clone, Copy)]
pub struct SystemVault;

fn failed(error: &Error) -> VaultError {
    VaultError(error.to_string())
}

impl Vault for SystemVault {
    fn read(&self, name: &str) -> Result<Option<Vec<u8>>, VaultError> {
        match Entry::new(SERVICE, name).and_then(|entry| entry.get_secret()) {
            Ok(secret) => Ok(Some(secret)),
            Err(Error::NoEntry) => Ok(None),
            Err(error) => Err(failed(&error)),
        }
    }

    fn write(&self, name: &str, secret: &[u8]) -> Result<(), VaultError> {
        Entry::new(SERVICE, name)
            .and_then(|entry| entry.set_secret(secret))
            .map_err(|e| failed(&e))
    }
}

/// Só no build de desenvolvimento: o Keychain abre um diálogo a cada binário
/// recompilado, e a conferência sem janela não pode abrir nada na tela.
#[cfg(debug_assertions)]
#[derive(Debug, Clone)]
pub struct FolderVault(pub std::path::PathBuf);

#[cfg(debug_assertions)]
impl FolderVault {
    fn path(&self, name: &str) -> std::path::PathBuf {
        let safe = |c: char| if c.is_ascii_alphanumeric() { c } else { '_' };
        self.0.join(name.chars().map(safe).collect::<String>())
    }
}

#[cfg(debug_assertions)]
impl Vault for FolderVault {
    fn read(&self, name: &str) -> Result<Option<Vec<u8>>, VaultError> {
        Ok(std::fs::read(self.path(name)).ok())
    }

    fn write(&self, name: &str, secret: &[u8]) -> Result<(), VaultError> {
        std::fs::create_dir_all(&self.0)
            .and_then(|()| std::fs::write(self.path(name), secret))
            .map_err(|e| VaultError(e.to_string()))
    }
}
