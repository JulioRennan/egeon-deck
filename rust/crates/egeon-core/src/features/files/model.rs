//! O que o editor de arquivos guarda e as regras pequenas: o layout do grupo
//! de editores (campo `editor` do arquivo da bancada), a versão de um arquivo,
//! a linguagem pela extensão e os erros, na voz de quem usa.

use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Deserializer, Serialize};

/// Acima disto o arquivo não abre: o texto iria inteiro em cada evento.
pub const MAX_BYTES: u64 = 2 * 1024 * 1024;
/// Byte nulo até aqui é binário, como o `git` decide.
pub const BINARY_PROBE: usize = 8 * 1024;

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum FilesError {
    #[error("o arquivo mudou no disco desde que você abriu")]
    Conflict,
    #[error("o arquivo está fora da pasta da bancada")]
    Outside,
    #[error("o arquivo não existe mais")]
    Missing,
    #[error("o arquivo é grande demais para abrir aqui (mais de 2 MiB)")]
    TooLarge,
    #[error("o arquivo é binário")]
    Binary,
    #[error("não consegui ler {0}: {1}")]
    Read(String, String),
    #[error("não consegui gravar {0}: {1}")]
    Write(String, String),
    #[error("expressão inválida: {0}")]
    Pattern(String),
}

/// O grupo de editores, o mesmo ao lado do canvas, ao lado do chat e em tela
/// inteira. O core só guarda e devolve.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EditorLayout {
    #[serde(default)]
    pub side: bool,
    /// Em px lógicos.
    #[serde(default = "default_side_width")]
    pub side_width: f64,
    #[serde(default)]
    pub focused: usize,
    #[serde(default)]
    pub history: bool,
    #[serde(default = "default_groups")]
    pub groups: Vec<EditorGroup>,
}

fn default_side_width() -> f64 {
    760.0
}

fn default_groups() -> Vec<EditorGroup> {
    vec![EditorGroup::default()]
}

impl Default for EditorLayout {
    fn default() -> Self {
        Self {
            side: false,
            side_width: default_side_width(),
            focused: 0,
            history: false,
            groups: default_groups(),
        }
    }
}

impl EditorLayout {
    /// O que a UI manda, com as bordas aparadas: 1 ou 2 grupos, o foco num
    /// deles, a largura positiva e a aba ativa entre as abas.
    pub fn normalized(mut self) -> Self {
        self.groups.truncate(2);
        if self.groups.is_empty() {
            self.groups = default_groups();
        }
        self.focused = self.focused.min(self.groups.len() - 1);
        if !self.side_width.is_finite() || self.side_width <= 0.0 {
            self.side_width = default_side_width();
        }
        for group in &mut self.groups {
            let mut seen = std::collections::HashSet::new();
            group
                .tabs
                .retain(|t| !t.is_empty() && seen.insert(t.clone()));
            if group
                .active
                .as_ref()
                .is_none_or(|a| !group.tabs.contains(a))
            {
                group.active = group.tabs.first().cloned();
            }
        }
        self
    }

    /// As abas de todos os grupos, sem repetir: os arquivos "abertos
    /// recentemente" do ⌘P vazio.
    pub fn open_tabs(&self) -> Vec<String> {
        let mut out: Vec<String> = Vec::new();
        for group in &self.groups {
            for tab in group.active.iter().chain(&group.tabs) {
                if !out.contains(tab) {
                    out.push(tab.clone());
                }
            }
        }
        out
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct EditorGroup {
    #[serde(default)]
    pub tabs: Vec<String>,
    #[serde(default)]
    pub active: Option<String>,
}

/// O campo `editor` da bancada: valor que não se lê vira ausente em vez de
/// derrubar a carga do arquivo inteiro.
pub fn lenient_layout<'de, D: Deserializer<'de>>(de: D) -> Result<Option<EditorLayout>, D::Error> {
    let value = serde_json::Value::deserialize(de)?;
    Ok(serde_json::from_value(value).ok())
}

/// `"<mtime em ms>-<tamanho>"`.
pub fn version_of(modified: SystemTime, size: u64) -> String {
    let millis = modified
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_millis());
    format!("{millis}-{size}")
}

/// A linguagem pela extensão (ou pelo nome, nos que não têm), que é também o
/// nome que a barra de status mostra.
pub fn language_of(path: &str) -> &'static str {
    let name = path.rsplit('/').next().unwrap_or(path);
    let lower = name.to_ascii_lowercase();
    match lower.as_str() {
        ".bashrc" | ".zshrc" | ".profile" | ".bash_profile" | ".zprofile" => return "shell",
        "cargo.lock" => return "toml",
        _ => {}
    }
    let ext = Path::new(&lower)
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("");
    match ext {
        "dart" => "dart",
        "rs" => "rust",
        "ts" | "tsx" | "mts" | "cts" => "typescript",
        "js" | "jsx" | "mjs" | "cjs" => "javascript",
        "json" | "jsonc" | "jsonl" | "arb" => "json",
        "yaml" | "yml" => "yaml",
        "toml" => "toml",
        "md" | "markdown" | "mdx" => "markdown",
        "py" | "pyi" => "python",
        "go" => "go",
        "swift" => "swift",
        "kt" | "kts" => "kotlin",
        "java" => "java",
        "c" | "h" => "c",
        "cpp" | "cc" | "cxx" | "hpp" | "hh" | "hxx" | "mm" => "cpp",
        "sh" | "bash" | "zsh" | "fish" => "shell",
        "html" | "htm" | "xhtml" => "html",
        "css" | "scss" | "sass" | "less" => "css",
        "sql" => "sql",
        _ => "plaintext",
    }
}
