//! O contrato `/ui` do editor de arquivos (decisão 94,
//! `docs/migracao/contrato-arquivos.md`): os tópicos `files/<bancada>` e
//! `file/<bancada>/<caminho>` e os comandos `files_*` e `file_*`.
//!
//! Os caminhos são sempre relativos à raiz da bancada, com `/`. Os tópicos
//! mandam o estado inteiro na assinatura e a cada mudança; o `files_layout`
//! responde só `{re, ok}` e o estado novo chega pelo tópico.

use std::collections::BTreeMap;
use std::sync::Arc;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use super::message::Reply;
use crate::commons::ids::{NodeId, WorkbenchId};
pub use crate::features::files::model::{
    EditorGroup, EditorLayout, EditorPane, FilesError, PreviewTabs,
};
use crate::features::files::model::{default_groups, default_preview_width, default_side_width};
pub use crate::features::syntax::model::TextEdit;

/// O grupo de editores no canal ao vivo, em `snake_case` como o resto dele. O
/// [`EditorLayout`] é o do disco, que segue com os nomes de sempre.
#[derive(Serialize, Deserialize, JsonSchema)]
#[serde(remote = "EditorLayout")]
#[schemars(rename = "EditorLayout")]
#[allow(dead_code)]
pub(crate) struct LayoutWire {
    #[serde(default)]
    side: bool,
    /// Em px lógicos.
    #[serde(default = "default_side_width", alias = "sideWidth")]
    side_width: f64,
    #[serde(default)]
    focused: usize,
    #[serde(default)]
    history: bool,
    #[serde(default = "default_groups")]
    groups: Vec<EditorGroup>,
    /// Quem abriu cada aba: da aba para o id do nó.
    #[serde(
        default,
        alias = "openedBy",
        skip_serializing_if = "BTreeMap::is_empty"
    )]
    opened_by: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "EditorPane::is_editor")]
    pane: EditorPane,
    /// A largura da janela de prévia, em px lógicos.
    #[serde(default = "default_preview_width", alias = "previewWidth")]
    preview_width: f64,
    #[serde(default, skip_serializing_if = "PreviewTabs::is_empty")]
    preview: PreviewTabs,
}

/// O mesmo, para a bancada que ainda não tem.
pub(crate) mod layout_opt {
    use serde::{Deserialize, Deserializer, Serialize, Serializer};

    use super::{EditorLayout, LayoutWire};

    #[derive(Serialize)]
    struct Out<'a>(#[serde(with = "LayoutWire")] &'a EditorLayout);

    #[derive(Deserialize)]
    struct In(#[serde(with = "LayoutWire")] EditorLayout);

    pub fn serialize<S: Serializer>(
        layout: &Option<EditorLayout>,
        s: S,
    ) -> Result<S::Ok, S::Error> {
        layout.as_ref().map(Out).serialize(s)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Option<EditorLayout>, D::Error> {
        Ok(Option::<In>::deserialize(d)?.map(|l| l.0))
    }
}

/// O estado do tópico `files/<bancada>`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct FilesState {
    pub root: String,
    /// `null` fora do git.
    pub branch: Option<String>,
    pub status: BTreeMap<String, GitStatus>,
    /// As mudanças pendentes por agente, o da edição mais recente primeiro.
    pub changes: Vec<NodeChanges>,
    pub read_only: Vec<NodeReads>,
    /// Os agentes que editaram ou leram cada arquivo, o mais recente primeiro.
    pub touched: BTreeMap<String, Vec<NodeId>>,
    #[serde(with = "LayoutWire")]
    #[schemars(with = "LayoutWire")]
    pub layout: EditorLayout,
    /// Os nós de agente da bancada, na ordem do canvas, vivos ou não: os
    /// destinos que a revisão da prévia oferece.
    #[serde(default)]
    pub agents: Vec<NodeId>,
    /// O perfil web persistente que a prévia usa: o mesmo do nó web com esse
    /// perfil, então os dois dividem o login (decisão 99).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub web_profile: Option<WebProfile>,
}

/// Um perfil de `web-profiles.json`: o nome e o UUID do armazenamento.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WebProfile {
    pub name: String,
    pub id: String,
}

/// O `git status --porcelain` numa letra.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema)]
pub enum GitStatus {
    /// Modificado.
    M,
    /// Novo, inclusive o não versionado.
    A,
    /// Apagado.
    D,
    /// Renomeado: a chave é o caminho novo.
    R,
    /// Em conflito.
    C,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeChanges {
    pub node: NodeId,
    pub files: Vec<FileChange>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileChange {
    pub path: String,
    pub added: usize,
    pub removed: usize,
    /// A última edição, ISO-8601 UTC com milissegundos.
    pub at: String,
}

/// Um agente que só leu: os arquivos, o mais recente primeiro, até 20.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeReads {
    pub node: NodeId,
    pub files: Vec<String>,
}

/// O estado do tópico `file/<bancada>/<caminho>`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileState {
    pub path: String,
    pub exists: bool,
    pub binary: bool,
    pub too_large: bool,
    /// O texto cru do disco; ausente se apagado, binário ou grande demais.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
    /// `"<mtime em ms>-<tamanho>"`; ausente se apagado.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub version: Option<String>,
    pub language: String,
    pub lines: Vec<LineOwner>,
    pub last: Option<LastTouch>,
    pub locked_by: Option<NodeId>,
    pub history: Vec<FileHistory>,
    /// As cores do `text` (decisão 96); `null` sem gramática, binário, grande
    /// demais ou com mais de 1 MiB de texto: a UI pinta como antes.
    #[serde(default)]
    pub syntax: Option<Syntax>,
}

/// As cores de um texto.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Syntax {
    /// De quatro em quatro: `[linha, coluna, tamanho, tipo, …]`. Linha
    /// 1-based; coluna (0-based) e tamanho em unidades UTF-16; tipo pelo
    /// índice da lista fixa do contrato. Um trecho nunca cruza linha.
    pub spans: Arc<[u32]>,
}

/// Quem escreveu um trecho: linhas 1-based, `to` incluso.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LineOwner {
    pub from: usize,
    pub to: usize,
    pub node: NodeId,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum TouchKind {
    Edit,
    Read,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LastTouch {
    pub node: NodeId,
    pub kind: TouchKind,
    pub at: String,
}

/// Um item do histórico do arquivo, o mais recente primeiro.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "kind", rename_all = "lowercase")]
pub enum FileHistory {
    Edit {
        node: NodeId,
        at: String,
        /// O trecho achado pela regra das `lines`; ausente se não achou.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        from: Option<usize>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        to: Option<usize>,
        added: usize,
        removed: usize,
        /// A chave da mensagem no chat, para "Ver turno na conversa".
        #[serde(default, skip_serializing_if = "Option::is_none")]
        message: Option<String>,
    },
    Read {
        node: NodeId,
        at: String,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        message: Option<String>,
    },
    Commit {
        sha: String,
        author: String,
        /// O e-mail do autor é o do `git config user.email`.
        mine: bool,
        at: String,
        subject: String,
    },
}

// ---- Comandos ----

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesList {
    pub workbench: WorkbenchId,
    /// `""` é a raiz.
    #[serde(default)]
    pub dir: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesFind {
    pub workbench: WorkbenchId,
    #[serde(default)]
    pub query: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub limit: Option<usize>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesSearch {
    pub workbench: WorkbenchId,
    pub query: String,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub regex: bool,
    #[serde(
        default,
        alias = "caseSensitive",
        skip_serializing_if = "std::ops::Not::not"
    )]
    pub case_sensitive: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub limit: Option<usize>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileWrite {
    pub workbench: WorkbenchId,
    pub path: String,
    pub text: String,
    /// A versão que a tela tem.
    pub version: String,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub force: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileRef {
    pub workbench: WorkbenchId,
    pub path: String,
}

/// As cores do texto da aba que ainda não foi gravado: o texto inteiro na
/// primeira vez (e depois de `resync`), e depois só as edições sobre a `base`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileSyntax {
    pub workbench: WorkbenchId,
    pub path: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
    /// A `rev` que o core já tem, quando vêm `edits`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub base: Option<u64>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub edits: Vec<TextEdit>,
    /// Da UI, cresce a cada mudança da aba; volta igual na resposta.
    pub rev: u64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct FilesLayout {
    pub workbench: WorkbenchId,
    #[serde(with = "LayoutWire")]
    #[schemars(with = "LayoutWire")]
    pub layout: EditorLayout,
}

/// Uma aba da janela de prévia, como o layout a guarda.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PreviewTabRef {
    pub workbench: WorkbenchId,
    pub tab: String,
}

/// Um trecho citado no composer (`quotes` do `chat_send`): as linhas de um
/// arquivo (`path`, `from`, `to`), um trecho solto da prévia web (`snippet`,
/// `language`), ou os dois. `label` é o rótulo do chip na bolha; `comment` vai
/// ao agente logo depois do trecho (decisão 98).
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Quote {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub path: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub from: Option<usize>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub to: Option<usize>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub comment: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub snippet: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub language: Option<String>,
}

// ---- Respostas ----

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DirEntry {
    pub name: String,
    pub dir: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesListReply {
    pub entries: Vec<DirEntry>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FoundFile {
    pub path: String,
    /// Os índices, em caracteres, do `path` que casaram.
    pub hits: Vec<usize>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesFindReply {
    pub items: Vec<FoundFile>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SearchMatch {
    pub path: String,
    /// 1-based.
    pub line: usize,
    /// 1-based, em caracteres.
    pub column: usize,
    /// A linha, cortada em 240 caracteres.
    pub text: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesSearchReply {
    pub matches: Vec<SearchMatch>,
    pub truncated: bool,
}

/// O que comparar no `files_changes` (decisão 124).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "kind", rename_all = "lowercase")]
pub enum ChangesRange {
    /// A pasta como está contra o último commit, com os arquivos novos.
    Pending,
    /// O que a branch tem a mais que a base dela, já commitado.
    Branch,
    Commit {
        sha: String,
    },
    /// Do começo do turno `from` ao fim do `to`; um turno só é ele nos dois.
    Turns {
        from: String,
        to: String,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesChanges {
    pub workbench: WorkbenchId,
    pub range: ChangesRange,
}

/// `files_commits` e `files_turns`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesOf {
    pub workbench: WorkbenchId,
}

/// Um trecho do diff.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DiffHunk {
    /// A primeira linha de cada lado, 1-based (0 no arquivo que não existia).
    pub old: usize,
    pub new: usize,
    /// O contexto que o git acha (`fn main()`), ou vazio.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub about: String,
    /// Cada linha com o sinal na frente: ` `, `+` ou `-`.
    pub lines: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChangedPath {
    pub path: String,
    /// O nome de antes, no renomeado.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub from: Option<String>,
    pub status: GitStatus,
    pub added: usize,
    pub removed: usize,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub binary: bool,
    /// O diff não coube inteiro.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub truncated: bool,
    pub hunks: Vec<DiffHunk>,
}

impl ChangedPath {
    pub fn new(path: String, status: GitStatus) -> Self {
        Self {
            path,
            from: None,
            status,
            added: 0,
            removed: 0,
            binary: false,
            truncated: false,
            hunks: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesChangesReply {
    pub files: Vec<ChangedPath>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CommitEntry {
    pub sha: String,
    pub author: String,
    /// O e-mail é o do `git config` daqui.
    pub mine: bool,
    pub at: String,
    pub subject: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesCommitsReply {
    /// `false` fora do git.
    pub repo: bool,
    pub branch: Option<String>,
    /// De onde a branch saiu; `null` quando ela é a própria base.
    pub base: Option<String>,
    /// Os commits que a base não tem.
    pub ahead: Vec<CommitEntry>,
    /// Os últimos de antes.
    pub before: Vec<CommitEntry>,
}

/// Um turno na progressão da bancada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TurnEntry {
    pub id: String,
    pub node: String,
    pub started_at: String,
    /// `null` com o turno em curso.
    pub ended_at: Option<String>,
    /// Quantos arquivos mudaram; `null` com o turno em curso.
    pub files: Option<usize>,
    pub added: usize,
    pub removed: usize,
    /// O que foi pedido, se o histórico do chat ainda tem.
    pub prompt: Option<String>,
    /// Os agentes que trabalhavam ao mesmo tempo na pasta: as mudanças deles
    /// entram no mesmo diff.
    pub together: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilesTurnsReply {
    pub repo: bool,
    pub turns: Vec<TurnEntry>,
}

/// A resposta do `file_serve`: `http://127.0.0.1:<porta>/<caminho>`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileServeReply {
    pub url: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileWriteReply {
    pub version: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum SymbolKind {
    Function,
    Class,
    Type,
    Const,
    Method,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Symbol {
    pub name: String,
    pub kind: SymbolKind,
    /// 1-based.
    pub line: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileSymbolsReply {
    pub symbols: Vec<Symbol>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileSyntaxReply {
    pub rev: u64,
    /// Como o `spans` do `syntax` do tópico; `null` sem gramática.
    pub spans: Option<Arc<[u32]>>,
    /// As linhas (do texto novo, `to` incluso) que os `spans` trocam; sem
    /// elas, os `spans` são o arquivo todo.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub from: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub to: Option<u32>,
}

/// O core não tem a `base` da aba (reiniciou, outra conexão, rev perdida): a
/// UI manda o texto inteiro.
pub fn resync_reply(re: u64) -> Reply {
    let mut reply = Reply::err(re, "o core não tem esta versão da aba");
    reply
        .data
        .insert("resync".to_owned(), serde_json::Value::Bool(true));
    reply
}

/// O erro de um comando do editor. O de conflito leva `conflict: true`: é por
/// ele, e não pelo texto, que a UI oferece "Recarregar" e "Sobrescrever".
pub fn error_reply(re: u64, error: &FilesError) -> Reply {
    let mut reply = Reply::err(re, error.to_string());
    if *error == FilesError::Conflict {
        reply
            .data
            .insert("conflict".to_owned(), serde_json::Value::Bool(true));
    }
    reply
}

/// O caminho no tópico `file/<bancada>/<caminho>` é um segmento de URL: a
/// codificação é a do `Uri.encodeComponent` do Dart, para o tópico que a UI
/// assina voltar igual nos eventos.
pub fn encode_segment(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    for byte in raw.bytes() {
        let keep = byte.is_ascii_alphanumeric()
            || matches!(
                byte,
                b'-' | b'_' | b'.' | b'!' | b'~' | b'*' | b'\'' | b'(' | b')'
            );
        if keep {
            out.push(byte as char);
        } else {
            out.push_str(&format!("%{byte:02X}"));
        }
    }
    out
}

/// `None` com `%` partido ou bytes que não são UTF-8.
pub fn decode_segment(raw: &str) -> Option<String> {
    let bytes = raw.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' {
            let hex = raw.get(i + 1..i + 3)?;
            if !hex.bytes().all(|b| b.is_ascii_hexdigit()) {
                return None;
            }
            out.push(u8::from_str_radix(hex, 16).ok()?);
            i += 3;
        } else {
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8(out).ok()
}
