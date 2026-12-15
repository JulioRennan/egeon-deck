//! O texto vira trechos: `[linha, coluna, tamanho, tipo, …]`, linha 1-based,
//! coluna e tamanho em unidades UTF-16 (o índice de `String` do Dart).
//!
//! A pintura é de uma faixa de linhas sobre a árvore guardada: o arquivo todo
//! na primeira vez e, depois de uma edição, só as linhas que ela mudou. Os dois
//! caminhos passam pelo mesmo código, para a faixa sair igual ao arquivo todo.

use std::cmp::Reverse;
use std::ops::Range;
use std::sync::Arc;

use tree_sitter::{InputEdit, Node, Parser, Point, QueryCursor, StreamingIterator, Tree};

use super::grammars::{Compiled, Grammar, Injections};
use super::model::TextEdit;

/// Acima disso a UI pinta como antes: a análise passaria do tempo de uma
/// tecla.
pub const MAX_TEXT: usize = 1024 * 1024;

/// Sem cor.
const NONE: u8 = u8::MAX;

/// Linguagem dentro de linguagem dentro de linguagem (o html no markdown, o js
/// no html) para por aqui.
const MAX_DEPTH: usize = 4;

/// Os trechos do texto de `path`, o arquivo todo. `None` sem gramática ou com
/// texto grande demais.
pub fn spans(path: &str, text: &str) -> Option<Arc<[u32]>> {
    let compiled = compiled_for(path, text)?;
    let tree = parse(compiled, text, None)?;
    let lines = Lines::new(text);
    Some(paint_rows(compiled, &tree, text, &lines, 0, lines.last()).into())
}

fn compiled_for(path: &str, text: &str) -> Option<&'static Compiled> {
    if text.len() > MAX_TEXT {
        return None;
    }
    Grammar::of_path(path)?.compiled()
}

fn parse(compiled: &Compiled, text: &str, old: Option<&Tree>) -> Option<Tree> {
    let mut parser = Parser::new();
    parser.set_language(&compiled.language).ok()?;
    parser.parse(text, old)
}

/// As cores de uma resposta do `file_syntax`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Colors {
    /// `None`: sem gramática ou texto grande demais.
    pub spans: Option<Arc<[u32]>>,
    /// As linhas (1-based, `to` incluso) que os `spans` cobrem; `None` é o
    /// arquivo todo.
    pub lines: Option<(u32, u32)>,
}

/// A edição não cabe no texto que o core tem: a UI manda o texto inteiro.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct OutOfText;

/// A cópia do texto de uma aba e a árvore dele, para a próxima edição só
/// refazer o que mudou.
pub struct Doc {
    path: String,
    text: String,
    tree: Option<Tree>,
    pub rev: u64,
}

impl Doc {
    pub fn open(path: &str, text: String, rev: u64) -> (Doc, Colors) {
        let mut doc = Doc {
            path: path.to_owned(),
            text,
            tree: None,
            rev,
        };
        let spans = doc.whole();
        (doc, Colors { spans, lines: None })
    }

    /// O arquivo todo de novo.
    fn whole(&mut self) -> Option<Arc<[u32]>> {
        let compiled = compiled_for(&self.path, &self.text)?;
        self.tree = parse(compiled, &self.text, None);
        let tree = self.tree.as_ref()?;
        let lines = Lines::new(&self.text);
        Some(paint_rows(compiled, tree, &self.text, &lines, 0, lines.last()).into())
    }

    /// Aplica as edições, em ordem, e pinta as linhas editadas e as que a
    /// árvore diz que mudaram (um `/*` aberto recolore até o fim).
    pub fn apply(&mut self, edits: &[TextEdit], rev: u64) -> Result<Colors, OutOfText> {
        let mut old = self.tree.take();
        // As linhas tocadas, 0-based, nas posições do texto já editado.
        let mut touched: Option<(usize, usize)> = None;
        for edit in edits {
            let (start, start_point) = self.offset(edit.from).ok_or(OutOfText)?;
            let (old_end, old_end_point) = self.offset(edit.to).ok_or(OutOfText)?;
            if old_end < start {
                return Err(OutOfText);
            }
            self.text.replace_range(start..old_end, &edit.text);
            let new_end_point = advance(start_point, &edit.text);
            if let Some(tree) = old.as_mut() {
                tree.edit(&InputEdit {
                    start_byte: start,
                    old_end_byte: old_end,
                    new_end_byte: start + edit.text.len(),
                    start_position: start_point,
                    old_end_position: old_end_point,
                    new_end_position: new_end_point,
                });
            }
            let (s, old_e, new_e) = (start_point.row, old_end_point.row, new_end_point.row);
            // Linha abaixo do trecho trocado anda o que a edição somou ou tirou.
            let shift = |row: usize| {
                if row > old_e {
                    (row + new_e).saturating_sub(old_e)
                } else {
                    row
                }
            };
            touched = Some(match touched {
                None => (s, new_e),
                Some((from, to)) => (shift(from).min(s), shift(to).max(new_e)),
            });
        }
        self.rev = rev;
        let Some(compiled) = compiled_for(&self.path, &self.text) else {
            self.tree = None;
            return Ok(Colors {
                spans: None,
                lines: None,
            });
        };
        let (Some(old), Some((from, to))) = (old, touched) else {
            return Ok(Colors {
                spans: self.whole(),
                lines: None,
            });
        };
        let Some(tree) = parse(compiled, &self.text, Some(&old)) else {
            return Ok(Colors {
                spans: None,
                lines: None,
            });
        };
        let lines = Lines::new(&self.text);
        let (mut from, mut to) = (from, to);
        for changed in old.changed_ranges(&tree) {
            from = from.min(changed.start_point.row);
            to = to.max(changed.end_point.row);
        }
        to = to.min(lines.last());
        from = from.min(to);
        // A edição dentro de um bloco injetado recolore o bloco inteiro: a
        // árvore de fora não vê o que mudou dentro dele.
        let window = lines.start(from)..lines.end(to);
        for (_, _, node) in injected(compiled, &tree, &self.text, window) {
            from = from.min(node.start_position().row);
            to = to.max(node.end_position().row).min(lines.last());
        }
        let spans = paint_rows(compiled, &tree, &self.text, &lines, from, to);
        self.tree = Some(tree);
        Ok(Colors {
            spans: Some(spans.into()),
            lines: Some((row_number(from), row_number(to))),
        })
    }

    /// O byte e o ponto do tree-sitter (coluna em bytes) de `[linha, coluna
    /// UTF-16]`. `None` fora do texto ou no meio de um caractere.
    fn offset(&self, [line, column]: [u32; 2]) -> Option<(usize, Point)> {
        let row = usize::try_from(line.checked_sub(1)?).ok()?;
        let start = if row == 0 {
            0
        } else {
            memchr::memchr_iter(b'\n', self.text.as_bytes()).nth(row - 1)? + 1
        };
        let rest = self.text.get(start..)?;
        let line_text = rest.split('\n').next().unwrap_or(rest);
        let mut units = 0u32;
        let mut at = None;
        for (i, ch) in line_text.char_indices() {
            if units == column {
                at = Some(i);
                break;
            }
            units += u32::try_from(ch.len_utf16()).unwrap_or(1);
        }
        let at = match at {
            Some(at) => at,
            None if units == column => line_text.len(),
            None => return None,
        };
        Some((start + at, Point::new(row, at)))
    }
}

fn row_number(row: usize) -> u32 {
    u32::try_from(row + 1).unwrap_or(u32::MAX)
}

/// O ponto depois de inserir `text` em `start`.
fn advance(start: Point, text: &str) -> Point {
    match text.rfind('\n') {
        None => Point::new(start.row, start.column + text.len()),
        Some(last) => Point::new(
            start.row + memchr::memchr_iter(b'\n', text.as_bytes()).count(),
            text.len() - last - 1,
        ),
    }
}

/// Onde começa cada linha.
struct Lines {
    starts: Vec<usize>,
    len: usize,
}

impl Lines {
    fn new(text: &str) -> Self {
        let mut starts = vec![0];
        starts.extend(memchr::memchr_iter(b'\n', text.as_bytes()).map(|i| i + 1));
        Self {
            starts,
            len: text.len(),
        }
    }

    fn last(&self) -> usize {
        self.starts.len() - 1
    }

    fn start(&self, row: usize) -> usize {
        self.starts.get(row).copied().unwrap_or(self.len)
    }

    /// Depois do `\n` da linha.
    fn end(&self, row: usize) -> usize {
        self.starts.get(row + 1).copied().unwrap_or(self.len)
    }
}

/// Pinta as linhas `from..=to` (0-based) e as devolve como trechos.
fn paint_rows(
    compiled: &Compiled,
    tree: &Tree,
    text: &str,
    lines: &Lines,
    from: usize,
    to: usize,
) -> Vec<u32> {
    let window = lines.start(from)..lines.end(to);
    let mut kinds = vec![NONE; window.len()];
    paint(compiled, tree, text, &window, &[], &mut kinds, 0);
    flatten(text, window.start, from, &kinds)
}

/// Pinta em `kinds` (um por byte da janela) as capturas que caem na janela:
/// a de fora primeiro e a de dentro por cima, e no mesmo nó o padrão mais
/// abaixo por cima, como o `tree-sitter-highlight`. `clip`, quando não vazio,
/// são as faixas da linguagem injetada.
fn paint(
    compiled: &Compiled,
    tree: &Tree,
    text: &str,
    window: &Range<usize>,
    clip: &[Range<usize>],
    kinds: &mut [u8],
    depth: usize,
) {
    let mut found: Vec<(usize, usize, u8)> = Vec::new();
    let mut cursor = QueryCursor::new();
    cursor.set_byte_range(window.clone());
    let mut captures = cursor.captures(&compiled.highlights, tree.root_node(), text.as_bytes());
    while let Some((m, i)) = captures.next() {
        let Some(capture) = m.captures().get(*i) else {
            continue;
        };
        if let Some(Some(kind)) = compiled.kinds.get(capture.index as usize) {
            found.push((capture.node.start_byte(), capture.node.end_byte(), *kind));
        }
    }
    found.sort_by_key(|&(start, end, _)| (start, Reverse(end)));
    for (start, end, kind) in found {
        if clip.is_empty() {
            fill(kinds, window, start..end, kind);
        } else {
            for range in clip {
                fill(
                    kinds,
                    window,
                    start.max(range.start)..end.min(range.end),
                    kind,
                );
            }
        }
    }
    if depth >= MAX_DEPTH {
        return;
    }
    for (name, ranges, _) in injected(compiled, tree, text, window.clone()) {
        let Some(inner) = Grammar::by_name(name.trim()).and_then(Grammar::compiled) else {
            continue;
        };
        let mut parser = Parser::new();
        if parser.set_language(&inner.language).is_err()
            || parser.set_included_ranges(&ranges).is_err()
        {
            continue;
        }
        let Some(inner_tree) = parser.parse(text, None) else {
            continue;
        };
        let inner_clip: Vec<Range<usize>> = ranges
            .iter()
            .map(|r| r.start_byte.max(window.start)..r.end_byte.min(window.end))
            .filter(|r| r.start < r.end)
            .collect();
        if !inner_clip.is_empty() {
            paint(
                inner,
                &inner_tree,
                text,
                window,
                &inner_clip,
                kinds,
                depth + 1,
            );
        }
    }
}

fn fill(kinds: &mut [u8], window: &Range<usize>, range: Range<usize>, kind: u8) {
    let start = range.start.max(window.start) - window.start;
    let end = range.end.min(window.end).saturating_sub(window.start);
    if let Some(slice) = kinds.get_mut(start..end.max(start)) {
        slice.fill(kind);
    }
}

/// As linguagens injetadas que caem na janela: o nome, as faixas do texto
/// (sem os filhos, salvo `include-children`) e o nó.
fn injected<'t>(
    compiled: &Compiled,
    tree: &'t Tree,
    text: &str,
    window: Range<usize>,
) -> Vec<(String, Vec<tree_sitter::Range>, Node<'t>)> {
    let Some(injections) = &compiled.injections else {
        return Vec::new();
    };
    let Injections {
        query,
        content,
        language,
    } = injections;
    let mut out = Vec::new();
    let mut cursor = QueryCursor::new();
    cursor.set_byte_range(window);
    let mut matches = cursor.matches(query, tree.root_node(), text.as_bytes());
    while let Some(m) = matches.next() {
        let (fixed, children) = injections.settings(m.pattern_index);
        let mut name = fixed.map(str::to_owned);
        let mut nodes = Vec::new();
        for capture in m.captures() {
            if Some(capture.index) == *language {
                name = text.get(capture.node.byte_range()).map(str::to_owned);
            } else if Some(capture.index) == *content {
                nodes.push(capture.node);
            }
        }
        let Some(name) = name else { continue };
        for node in nodes {
            let ranges = content_ranges(node, children);
            if !ranges.is_empty() {
                out.push((name.clone(), ranges, node));
            }
        }
    }
    out
}

/// O nó sem os filhos, que são da linguagem de fora.
fn content_ranges(node: Node<'_>, children: bool) -> Vec<tree_sitter::Range> {
    if children {
        return vec![node.range()];
    }
    let mut out = Vec::new();
    let (mut byte, mut point) = (node.start_byte(), node.start_position());
    let mut walk = node.walk();
    for child in node.children(&mut walk) {
        if child.start_byte() > byte {
            out.push(tree_sitter::Range {
                start_byte: byte,
                end_byte: child.start_byte(),
                start_point: point,
                end_point: child.start_position(),
            });
        }
        byte = child.end_byte();
        point = child.end_position();
    }
    if node.end_byte() > byte {
        out.push(tree_sitter::Range {
            start_byte: byte,
            end_byte: node.end_byte(),
            start_point: point,
            end_point: node.end_position(),
        });
    }
    out
}

/// Os tipos por byte viram trechos, um por linha, vizinhos iguais juntos.
fn flatten(text: &str, start: usize, first_row: usize, kinds: &[u8]) -> Vec<u32> {
    let mut out = Vec::new();
    let Some(slice) = text.get(start..start + kinds.len()) else {
        return out;
    };
    let mut line = row_number(first_row);
    let mut column = 0u32;
    let mut run: Option<(u32, u8)> = None;
    let close = |run: &mut Option<(u32, u8)>, line: u32, column: u32, out: &mut Vec<u32>| {
        if let Some((from, kind)) = run.take()
            && column > from
        {
            out.extend([line, from, column - from, u32::from(kind)]);
        }
    };
    for (i, ch) in slice.char_indices() {
        // O `\r` do CRLF não é pintado: a UI o tira da linha.
        if ch == '\n' || ch == '\r' {
            close(&mut run, line, column, &mut out);
            if ch == '\n' {
                line += 1;
                column = 0;
            } else {
                column += 1;
            }
            continue;
        }
        let kind = kinds.get(i).copied().unwrap_or(NONE);
        if run.is_none_or(|(_, k)| k != kind) {
            close(&mut run, line, column, &mut out);
            if kind != NONE {
                run = Some((column, kind));
            }
        }
        column += u32::try_from(ch.len_utf16()).unwrap_or(1);
    }
    close(&mut run, line, column, &mut out);
    out
}
