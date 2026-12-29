//! Os tipos de trecho do contrato e de que captura do `highlights.scm` cada um
//! vem.

use serde::{Deserialize, Serialize};

/// Os tipos, na ordem do contrato: o índice é o que vai no fio.
pub const KINDS: [&str; 19] = [
    "comment",
    "keyword",
    "string",
    "escape",
    "number",
    "constant",
    "function",
    "type",
    "variable",
    "parameter",
    "property",
    "builtin",
    "namespace",
    "macro",
    "operator",
    "punctuation",
    "tag",
    "attribute",
    "label",
];

/// As capturas conhecidas. Os nomes antigos do nvim-treesitter (`conditional`,
/// `text.title`…) ficam porque gramáticas publicadas ainda os usam.
const CAPTURES: &[(&str, u8)] = &[
    ("comment", 0),
    ("keyword", 1),
    ("conditional", 1),
    ("repeat", 1),
    ("include", 1),
    ("storageclass", 1),
    ("exception", 1),
    ("string", 2),
    ("character", 2),
    ("text.literal", 2),
    ("text.uri", 2),
    ("markup.raw", 2),
    ("markup.link.url", 2),
    ("string.escape", 3),
    ("string.regexp", 3),
    ("escape", 3),
    ("number", 4),
    ("float", 4),
    ("constant", 5),
    ("boolean", 5),
    ("function", 6),
    ("method", 6),
    ("constructor", 6),
    ("type", 7),
    ("class", 7),
    ("interface", 7),
    ("variable", 8),
    ("variable.parameter", 9),
    ("parameter", 9),
    ("property", 10),
    ("field", 10),
    ("variable.member", 10),
    ("variable.builtin", 11),
    ("function.builtin", 11),
    ("module", 12),
    ("namespace", 12),
    ("function.macro", 13),
    ("attribute", 13),
    ("operator", 14),
    ("punctuation", 15),
    ("delimiter", 15),
    ("tag", 16),
    ("markup.heading", 16),
    ("text.title", 16),
    ("tag.attribute", 17),
    ("label", 18),
    ("lifetime", 18),
    ("text.reference", 18),
    ("markup.link", 18),
];

/// O tipo de uma captura: o nome inteiro ou o maior prefixo conhecido
/// (`keyword.return` → `keyword`). `None` não vira trecho.
pub fn kind_of(capture: &str) -> Option<u8> {
    let mut name = capture;
    loop {
        if let Some((_, kind)) = CAPTURES.iter().find(|(known, _)| *known == name) {
            return Some(*kind);
        }
        name = name.rsplit_once('.')?.0;
    }
}

/// Uma edição da aba no `file_syntax`: troca `from..to` por `text`. Posições
/// em `[linha 1-based, coluna UTF-16 0-based]`, sobre o texto que a edição
/// anterior deixou.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct TextEdit {
    pub from: [u32; 2],
    pub to: [u32; 2],
    pub text: String,
}
