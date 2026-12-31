//! O que o editor de arquivos guarda e as regras pequenas: o layout do grupo
//! de editores (campo `editor` do arquivo da bancada), a versão de um arquivo,
//! a linguagem pela extensão e os erros, na voz de quem usa.

use std::collections::BTreeMap;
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
    #[error("a pasta da bancada não está num repositório git")]
    NoRepo,
    #[error("não achei a branch de que esta saiu")]
    NoBase,
    #[error("essa mudança não existe mais")]
    GoneChange,
    #[error("expressão inválida: {0}")]
    Pattern(String),
}

/// O grupo de editores, o mesmo ao lado do canvas, ao lado do chat e em tela
/// inteira. O core só guarda e devolve, sem as abas que não se leem (`Tab`).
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
    /// Quem abriu cada aba, pela aba: o nó do terminal do ⌥⌘-clique ou do
    /// `egeon preview`, para a pastilha do card (decisões 98 e 100). Só das
    /// abas que existem, no editor ou na janela de prévia.
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub opened_by: BTreeMap<String, String>,
    /// A janela de prévia do agente à vista (`preview`) ou fechada. É dela,
    /// à parte do painel Arquivos (`side`): trocar de painel não a fecha
    /// (decisão 101, revista em 2026-12-20).
    #[serde(default, skip_serializing_if = "EditorPane::is_editor")]
    pub pane: EditorPane,
    /// A largura da janela de prévia, em px lógicos.
    #[serde(default = "default_preview_width")]
    pub preview_width: f64,
    /// As abas da janela de prévia, separadas dos grupos do editor.
    #[serde(default, skip_serializing_if = "PreviewTabs::is_empty")]
    pub preview: PreviewTabs,
}

/// A janela de prévia que o agente abriu: à vista (`Preview`) ou fechada
/// (`Editor`, o nome antigo, de quando ela tomava o lugar do editor).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, schemars::JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum EditorPane {
    #[default]
    Editor,
    Preview,
}

impl EditorPane {
    pub(crate) fn is_editor(&self) -> bool {
        *self == EditorPane::Editor
    }
}

/// Valor desconhecido vira o editor: um `pane` estranho no arquivo não pode
/// levar o layout inteiro junto.
impl<'de> Deserialize<'de> for EditorPane {
    fn deserialize<D: Deserializer<'de>>(de: D) -> Result<Self, D::Error> {
        let raw = serde_json::Value::deserialize(de)?;
        Ok(match raw.as_str() {
            Some("preview") => EditorPane::Preview,
            _ => EditorPane::Editor,
        })
    }
}

/// As abas da janela de prévia: as mesmas formas das abas do editor
/// (`preview:<rel>`, URL ou caminho de texto).
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct PreviewTabs {
    #[serde(default)]
    pub tabs: Vec<String>,
    #[serde(default)]
    pub active: Option<String>,
}

impl PreviewTabs {
    pub(crate) fn is_empty(&self) -> bool {
        self.tabs.is_empty()
    }

    /// Sem as abas que não se leem nem as repetidas, com a ativa entre elas.
    fn normalized(&mut self) {
        let mut seen = std::collections::HashSet::new();
        self.tabs
            .retain(|t| Tab::of(t).is_some() && seen.insert(t.clone()));
        if self.active.as_ref().is_none_or(|a| !self.tabs.contains(a)) {
            self.active = self.tabs.first().cloned();
        }
    }
}

pub(crate) fn default_side_width() -> f64 {
    760.0
}

pub(crate) fn default_preview_width() -> f64 {
    560.0
}

pub(crate) fn default_groups() -> Vec<EditorGroup> {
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
            opened_by: BTreeMap::new(),
            pane: EditorPane::Editor,
            preview_width: default_preview_width(),
            preview: PreviewTabs::default(),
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
        if !self.preview_width.is_finite() || self.preview_width <= 0.0 {
            self.preview_width = default_preview_width();
        }
        for group in &mut self.groups {
            let mut seen = std::collections::HashSet::new();
            group
                .tabs
                .retain(|t| Tab::of(t).is_some() && seen.insert(t.clone()));
            if group
                .active
                .as_ref()
                .is_none_or(|a| !group.tabs.contains(a))
            {
                group.active = group.tabs.first().cloned();
            }
        }
        self.preview.normalized();
        // A janela de prévia sem abas não tem o que mostrar.
        if self.preview.tabs.is_empty() {
            self.pane = EditorPane::Editor;
        }
        let groups = &self.groups;
        let preview = &self.preview.tabs;
        self.opened_by.retain(|tab, node| {
            !node.is_empty()
                && (preview.contains(tab) || groups.iter().any(|g| g.tabs.contains(tab)))
        });
        self
    }

    /// A aba `tab` que o nó `node` abriu com o `egeon preview` (decisão 101):
    /// na janela de prévia, ativa e à vista. O painel Arquivos e os grupos do
    /// editor ficam como estavam.
    pub fn open_preview(mut self, tab: &str, node: &str) -> Self {
        if !self.preview.tabs.iter().any(|t| t == tab) {
            self.preview.tabs.push(tab.to_owned());
        }
        self.preview.active = Some(tab.to_owned());
        self.pane = EditorPane::Preview;
        self.opened_by.insert(tab.to_owned(), node.to_owned());
        self.normalized()
    }

    /// Sem a aba `tab` na janela de prévia: a ativa que sai dá lugar à vizinha,
    /// e a última fecha a janela. O editor fica como estava.
    pub fn close_preview(mut self, tab: &str) -> Self {
        let tabs = &mut self.preview.tabs;
        let Some(at) = tabs.iter().position(|t| t == tab) else {
            return self;
        };
        tabs.remove(at);
        if self.preview.active.as_deref() == Some(tab) {
            self.preview.active = tabs.get(at).or(tabs.last()).cloned();
        }
        self.normalized()
    }

    /// A aba `tab` aberta no editor pelo nó `node` (o ⌥⌘-clique), ativa e com o painel ao lado aberto. Já aberta num grupo, é ativada
    /// lá, e o foco vai para ele; senão entra no grupo em foco.
    pub fn open_tab(mut self, tab: &str, node: &str) -> Self {
        let open = self
            .groups
            .iter()
            .position(|g| g.tabs.iter().any(|t| t == tab));
        if let Some(at) = open {
            self.focused = at;
        }
        let focused = self.focused.min(self.groups.len().saturating_sub(1));
        if let Some(group) = self.groups.get_mut(focused) {
            if open.is_none() {
                group.tabs.push(tab.to_owned());
            }
            group.active = Some(tab.to_owned());
        }
        self.side = true;
        self.opened_by.insert(tab.to_owned(), node.to_owned());
        self.normalized()
    }

    /// Os arquivos das abas de todos os grupos, sem repetir: os "abertos
    /// recentemente" do ⌘P vazio. A prévia de markdown conta pelo arquivo; a
    /// prévia web não tem arquivo.
    pub fn open_tabs(&self) -> Vec<String> {
        let mut out: Vec<String> = Vec::new();
        for group in &self.groups {
            for tab in group.active.iter().chain(&group.tabs) {
                let Some(path) = Tab::of(tab).and_then(Tab::file) else {
                    continue;
                };
                if !out.iter().any(|o| o == path) {
                    out.push(path.to_owned());
                }
            }
        }
        out
    }
}

/// O link que o ⌥⌘-clique abre na prévia web: http(s) no próprio computador,
/// em qualquer porta (decisão 98).
pub fn local_url(link: &str) -> bool {
    let lower = link.to_ascii_lowercase();
    let Some(rest) = lower
        .strip_prefix("http://")
        .or_else(|| lower.strip_prefix("https://"))
    else {
        return false;
    };
    let authority = rest.split(['/', '?', '#']).next().unwrap_or("");
    let host = authority.rsplit_once('@').map_or(authority, |(_, h)| h);
    let host = host.split(':').next().unwrap_or("");
    matches!(host, "localhost" | "127.0.0.1" | "0.0.0.0")
}

/// O que uma aba do grupo de editores é, pelo começo dela (decisão 98).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Tab<'a> {
    /// O arquivo, no editor.
    File(&'a str),
    /// A prévia do markdown, no mesmo tópico `file/…` do arquivo.
    Preview(&'a str),
    /// A prévia web: toda da UI.
    Web(&'a str),
}

/// URL maior que isso não é de servidor de desenvolvimento.
const MAX_URL: usize = 2048;

impl<'a> Tab<'a> {
    /// `None` para a aba que não se lê: caminho que sai da raiz da bancada,
    /// URL que não é http(s).
    pub fn of(tab: &'a str) -> Option<Self> {
        if let Some(path) = tab.strip_prefix("preview:") {
            return inside(path).then_some(Self::Preview(path));
        }
        let scheme = tab.get(..8).unwrap_or(tab).to_ascii_lowercase();
        if scheme.starts_with("http://") || scheme.starts_with("https://") {
            let rest = tab.split_once("://").map_or("", |(_, rest)| rest);
            let clean = !tab.chars().any(|c| c.is_whitespace() || c.is_control());
            return (!rest.is_empty() && tab.len() <= MAX_URL && clean).then_some(Self::Web(tab));
        }
        // Outro esquema (`ftp://`, `file://`) é URL que a prévia não abre, não
        // um caminho.
        (inside(tab) && !tab.contains("://")).then_some(Self::File(tab))
    }

    /// O arquivo da aba, o do tópico `file/…`.
    pub fn file(self) -> Option<&'a str> {
        match self {
            Self::File(path) | Self::Preview(path) => Some(path),
            Self::Web(_) => None,
        }
    }
}

/// O caminho relativo que fica dentro da raiz, só pelo texto: a aba guardada
/// não lê o disco. A leitura do arquivo confere de novo, com links.
fn inside(path: &str) -> bool {
    let drive = matches!(path.as_bytes(), [letter, b':', ..] if letter.is_ascii_alphabetic());
    let absolute = drive || path.starts_with(['/', '\\']);
    !path.is_empty()
        && !absolute
        && !path.contains('\0')
        && path.split(['/', '\\']).all(|part| part != "..")
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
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
    Ok(serde_json::from_value::<EditorLayout>(value)
        .ok()
        .map(EditorLayout::normalized))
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
