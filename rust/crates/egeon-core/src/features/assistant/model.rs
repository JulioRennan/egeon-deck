//! `assistant.json`: a escolha do usuário. Sem o arquivo, vale a automática.

use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::features::json_file::parse;

pub const FILE: &str = "assistant.json";

/// Que CLI responde, com que pasta de config (a conta) e com que modelo.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AssistantChoice {
    /// A chave do `agents.json`.
    pub agent: String,
    /// Ausente, a config padrão do CLI.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    /// Ausente, o modelo padrão da conta.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
}

impl AssistantChoice {
    /// Arquivo ausente ou ilegível é escolha nenhuma.
    pub fn load(path: &Path) -> Option<Self> {
        parse(&std::fs::read(path).ok()?).ok()
    }

    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        let bytes = serde_json::to_vec_pretty(self).map_err(std::io::Error::other)?;
        std::fs::write(path, bytes)
    }
}
