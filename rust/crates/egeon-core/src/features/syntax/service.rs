//! O texto vira trechos: `[linha, coluna, tamanho, tipo, …]`, linha 1-based,
//! coluna e tamanho em unidades UTF-16 (o índice de `String` do Dart).

use std::sync::Arc;

use tree_sitter_highlight::{HighlightEvent, Highlighter};

use super::grammars::{Grammar, names};
use super::model::kind_of;

/// Acima disso a UI pinta como antes: a análise passaria do tempo de uma
/// tecla.
pub const MAX_TEXT: usize = 1024 * 1024;

/// Os trechos do texto de `path`. `None` sem gramática ou com texto grande
/// demais.
pub fn spans(path: &str, text: &str) -> Option<Arc<[u32]>> {
    if text.len() > MAX_TEXT {
        return None;
    }
    let grammar = Grammar::of_path(path)?;
    highlight(grammar, text).map(Arc::from)
}

pub(super) fn highlight(grammar: Grammar, text: &str) -> Option<Vec<u32>> {
    let config = grammar.config()?;
    let kinds: Vec<u8> = names().iter().filter_map(|name| kind_of(name)).collect();
    let mut highlighter = Highlighter::new();
    let events = highlighter
        .highlight(config, text.as_bytes(), None, None, |name| {
            Grammar::by_name(name).and_then(Grammar::config)
        })
        .ok()?;
    let mut out = Spans::new(text);
    // A pilha das capturas abertas: a de cima é a mais interna, que vence.
    let mut open: Vec<u8> = Vec::new();
    for event in events {
        match event.ok()? {
            HighlightEvent::HighlightStart(h) => open.push(kinds.get(h.0).copied()?),
            HighlightEvent::HighlightEnd => {
                open.pop();
            }
            HighlightEvent::Source { start, end } => {
                if let Some(&kind) = open.last() {
                    out.paint(start, end, kind)?;
                }
            }
        }
    }
    Some(out.flat)
}

/// Anda pelo texto uma vez, na ordem dos eventos, contando linha e coluna.
struct Spans<'a> {
    text: &'a str,
    at: usize,
    line: u32,
    column: u32,
    flat: Vec<u32>,
}

impl<'a> Spans<'a> {
    fn new(text: &'a str) -> Self {
        Self {
            text,
            at: 0,
            line: 1,
            column: 0,
            flat: Vec::new(),
        }
    }

    /// Pinta `start..end` (bytes), um trecho por linha. `None` se o tree-sitter
    /// apontar para o meio de um caractere.
    fn paint(&mut self, start: usize, end: usize, kind: u8) -> Option<()> {
        self.walk(start, None)?;
        self.walk(end, Some(kind))
    }

    fn walk(&mut self, to: usize, kind: Option<u8>) -> Option<()> {
        let slice = self.text.get(self.at..to)?;
        let mut from = self.column;
        for ch in slice.chars() {
            match ch {
                '\n' => {
                    self.emit(from, kind);
                    self.line += 1;
                    self.column = 0;
                    from = 0;
                }
                // O `\r` do CRLF não é pintado: a UI o tira da linha.
                '\r' => {
                    self.emit(from, kind);
                    self.column += 1;
                    from = self.column;
                }
                _ => self.column += u32::try_from(ch.len_utf16()).unwrap_or(1),
            }
        }
        self.emit(from, kind);
        self.at = to;
        Some(())
    }

    fn emit(&mut self, from: u32, kind: Option<u8>) {
        let Some(kind) = kind else { return };
        let len = self.column.saturating_sub(from);
        if len == 0 {
            return;
        }
        let kind = u32::from(kind);
        // Vizinho colado do mesmo tipo vira um trecho só.
        if let [.., line, column, size, last] = self.flat.as_mut_slice()
            && *line == self.line
            && *last == kind
            && *column + *size == from
        {
            *size += len;
            return;
        }
        self.flat.extend([self.line, from, len, kind]);
    }
}
