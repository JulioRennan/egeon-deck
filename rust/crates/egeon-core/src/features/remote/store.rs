//! `remote.json` guarda o que não é segredo; as chaves ficam no cofre; o que
//! cada aparelho mandou fazer vai para `remote-log.jsonl`.

use std::io::Write;
use std::path::Path;

use serde::Serialize;

use super::model::{Keys, Settings};
use crate::features::json_file::{PersistError, read_bytes, write_pretty};
use crate::ports::vault::{Vault, VaultError};

pub const FILE: &str = "remote.json";
pub const LOG: &str = "remote-log.jsonl";

/// Passou disto, o log vira `.1` e recomeça: são dois arquivos no máximo.
const LOG_LIMIT: u64 = 5 << 20;

pub fn load(path: &Path) -> Settings {
    read_bytes(path)
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

pub fn save(path: &Path, settings: &Settings) -> Result<(), PersistError> {
    write_pretty(path, settings)
}

/// As chaves deste computador, criadas no primeiro uso.
pub fn keys(vault: &dyn Vault, name: &str) -> Result<Keys, VaultError> {
    if let Some(bytes) = vault.read(name)? {
        // Chave ilegível não é trocada em silêncio: os aparelhos pareados
        // conhecem a antiga, e trocá-la é desparear todos.
        return Keys::from_bytes(&bytes)
            .ok_or_else(|| VaultError("a chave guardada não abre".to_owned()));
    }
    let keys = Keys::generate().ok_or_else(|| VaultError("sem fonte de acaso".to_owned()))?;
    vault.write(name, &keys.to_bytes())?;
    Ok(keys)
}

/// Quem mandou o quê, sem o conteúdo: prompt e tecla podem ser segredo.
#[derive(Debug, Serialize)]
pub struct LogLine {
    pub at: u64,
    pub device: String,
    pub name: String,
    pub cmd: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub target: Option<String>,
}

pub fn log(path: &Path, line: &LogLine) -> std::io::Result<()> {
    if std::fs::metadata(path).is_ok_and(|m| m.len() > LOG_LIMIT) {
        std::fs::rename(path, path.with_extension("jsonl.1"))?;
    }
    let mut bytes = serde_json::to_vec(line)?;
    bytes.push(b'\n');
    std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(path)?
        .write_all(&bytes)
}
