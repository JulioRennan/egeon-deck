//! Markdown mínimo para a bolha.
//!
//! O agente escreve Markdown, e a TUI renderiza; a bolha mostrava os
//! asteriscos. Isto cobre o que aparece em resposta de agente — negrito, código
//! inline, título, lista, bloco de código, link e tabela — e nada mais: imagem
//! fica como texto. Não é um parser de Markdown; é o suficiente para a bolha
//! ler como o terminal (ADR-039). A tabela entrou depois (decisão 90): o agente
//! resume em tabela com frequência, e as barras cruas quebravam a bolha.
//!
//! O Swift devolvia `NSAttributedString` (fonte, cor, tamanho do título). Aqui
//! a saída é o dado — [`Block`] e [`Span`], serializáveis — e a UI Flutter
//! decide o desenho. O que dá para provar sem desenhar fica aqui: o texto que a
//! bolha mostra ([`plain_text`]), onde estão os links ([`rendered_links`]) e a
//! URL solta que vira link ([`linkify`]). Todos os offsets são em unidades
//! UTF-16, que é a moeda do `String` do Dart e do `NSRange` de onde vieram.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Span {
    Text {
        text: String,
    },
    Bold {
        text: String,
    },
    Code {
        text: String,
    },
    /// `[rótulo](url)`: o rótulo aparece, a URL vai no clique.
    Link {
        label: String,
        url: String,
    },
}

impl Span {
    fn text(text: &str) -> Span {
        Span::Text {
            text: text.to_owned(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Block {
    Paragraph {
        spans: Vec<Span>,
    },
    Heading {
        level: u8,
        spans: Vec<Span>,
    },
    Bullet {
        spans: Vec<Span>,
    },
    /// "1. item" — o número já é o marcador; não ganha "•".
    Numbered {
        spans: Vec<Span>,
    },
    /// O rótulo do fence (```python) é a linguagem; sem rótulo, sem cor.
    Code {
        language: Option<String>,
        text: String,
    },
    /// Tabela do GFM: o cabeçalho e as linhas, cada célula em trechos. Toda
    /// linha tem as colunas do cabeçalho: a curta é completada, a longa cortada.
    Table {
        header: Vec<Vec<Span>>,
        rows: Vec<Vec<Vec<Span>>>,
    },
}

/// Um trecho do texto exibido, em unidades UTF-16.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Utf16Range {
    pub location: usize,
    pub length: usize,
}

/// Um link: onde ele está no texto exibido e para onde leva.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LinkRange {
    pub range: Utf16Range,
    pub url: String,
}

/// `.whitespaces` do Foundation: espaços Unicode e tab, sem quebra de linha.
fn is_blank(c: char) -> bool {
    matches!(
        c,
        '\t' | ' ' | '\u{a0}' | '\u{1680}' | '\u{2000}'
            ..='\u{200a}' | '\u{202f}' | '\u{205f}' | '\u{3000}'
    )
}

fn trim_blank(text: &str) -> &str {
    text.trim_matches(is_blank)
}

pub fn blocks(text: &str) -> Vec<Block> {
    let mut out: Vec<Block> = Vec::new();
    let mut paragraph: Vec<&str> = Vec::new();
    let mut fence: Option<Vec<&str>> = None;
    let mut fence_language: Option<String> = None;

    fn flush(out: &mut Vec<Block>, paragraph: &mut Vec<&str>) {
        if paragraph.is_empty() {
            return;
        }
        out.push(Block::Paragraph {
            spans: spans(&paragraph.join("\n")),
        });
        paragraph.clear();
    }

    let lines: Vec<&str> = text.split('\n').collect();
    let mut index = 0;
    while index < lines.len() {
        let line = lines[index];
        index += 1;
        if fence.is_none()
            && let Some(header) = table_row(line)
            && lines.get(index).is_some_and(|next| is_separator(next))
        {
            flush(&mut out, &mut paragraph);
            index += 1;
            let width = header.len();
            let mut rows = Vec::new();
            while let Some(row) = lines.get(index).and_then(|l| table_row(l)) {
                rows.push(fit(row, width));
                index += 1;
            }
            out.push(Block::Table {
                header: header.iter().map(|c| spans(c)).collect(),
                rows: rows
                    .iter()
                    .map(|r| r.iter().map(|c| spans(c)).collect())
                    .collect(),
            });
            continue;
        }
        if let Some(open) = fence.as_mut() {
            if trim_blank(line).starts_with("```") {
                out.push(Block::Code {
                    language: fence_language.clone(),
                    text: open.join("\n"),
                });
                fence = None;
            } else {
                open.push(line);
            }
            continue;
        }
        let trimmed = trim_blank(line);
        if let Some(label) = trimmed.strip_prefix("```") {
            flush(&mut out, &mut paragraph);
            fence = Some(Vec::new());
            let label = trim_blank(label);
            fence_language = (!label.is_empty()).then(|| label.to_owned());
        } else if trimmed.is_empty() {
            flush(&mut out, &mut paragraph);
        } else if let Some(block) = heading(trimmed) {
            flush(&mut out, &mut paragraph);
            out.push(block);
        } else if let Some(block) = bullet(trimmed) {
            flush(&mut out, &mut paragraph);
            out.push(block);
        } else {
            paragraph.push(line);
        }
    }
    if let Some(open) = fence {
        out.push(Block::Code {
            language: fence_language,
            text: open.join("\n"),
        });
    }
    flush(&mut out, &mut paragraph);
    out
}

/// As células de uma linha de tabela (`| a | b |`), sem as bordas. Linha sem
/// `|` não é tabela; `\|` é a barra escrita, não divisa.
fn table_row(line: &str) -> Option<Vec<String>> {
    let trimmed = trim_blank(line);
    if !trimmed.contains('|') {
        return None;
    }
    let inner = trimmed.strip_prefix('|').unwrap_or(trimmed);
    let inner = inner.strip_suffix('|').unwrap_or(inner);
    let mut cells = Vec::new();
    let mut cell = String::new();
    let mut chars = inner.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '\\' if chars.peek() == Some(&'|') => {
                cell.push('|');
                chars.next();
            }
            '|' => cells.push(std::mem::take(&mut cell)),
            _ => cell.push(c),
        }
    }
    cells.push(cell);
    Some(cells.iter().map(|c| trim_blank(c).to_owned()).collect())
}

/// `|---|:--:|`: a linha que diz que a de cima é cabeçalho.
fn is_separator(line: &str) -> bool {
    table_row(line).is_some_and(|cells| {
        cells.iter().all(|c| {
            let dashes = c.trim_start_matches(':').trim_end_matches(':');
            !dashes.is_empty() && dashes.chars().all(|d| d == '-')
        })
    })
}

fn fit(mut row: Vec<String>, width: usize) -> Vec<String> {
    row.resize(width, String::new());
    row
}

fn heading(line: &str) -> Option<Block> {
    let level = line.chars().take_while(|c| *c == '#').count();
    if level == 0 || level > 6 {
        return None;
    }
    let rest = &line[level..];
    let body = rest.strip_prefix(' ')?;
    Some(Block::Heading {
        level: level as u8,
        spans: spans(body),
    })
}

fn bullet(line: &str) -> Option<Block> {
    for marker in ["- ", "* ", "• "] {
        if let Some(rest) = line.strip_prefix(marker) {
            return Some(Block::Bullet { spans: spans(rest) });
        }
    }
    // "1. item" — o número fica: a ordem é parte do que foi dito.
    let digits: usize = line
        .chars()
        .take_while(|c| c.is_numeric())
        .map(char::len_utf8)
        .sum();
    if digits > 0 && line[digits..].starts_with(". ") {
        return Some(Block::Numbered { spans: spans(line) });
    }
    None
}

/// Esquema de URL válido: letra, depois letras, dígitos, `+`, `-` ou `.`, e `:`.
/// É o que o `URL(string:)` do Swift exige para devolver um esquema.
fn has_scheme(url: &str) -> bool {
    let Some((scheme, _)) = url.split_once(':') else {
        return false;
    };
    let mut chars = scheme.chars();
    chars.next().is_some_and(|c| c.is_ascii_alphabetic())
        && chars.all(|c| c.is_ascii_alphanumeric() || matches!(c, '+' | '-' | '.'))
}

/// O `URL(string:)` recusa o que o RFC 3986 não deixa passar cru.
fn is_url_text(url: &str) -> bool {
    let bytes = url.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        let b = bytes[i];
        if b <= 0x20
            || matches!(
                b,
                b'"' | b'<' | b'>' | b'\\' | b'^' | b'`' | b'{' | b'|' | b'}'
            )
        {
            return false;
        }
        if b == b'%' {
            let ok = bytes.get(i + 1).is_some_and(u8::is_ascii_hexdigit)
                && bytes.get(i + 2).is_some_and(u8::is_ascii_hexdigit);
            if !ok {
                return false;
            }
        }
        i += 1;
    }
    true
}

/// `[rótulo](url)` começando em `start` (o `[`). Só URL com esquema — `[1](2)`
/// em texto comum não é link. Devolve o rótulo, a URL e onde o link termina.
fn link(text: &str, start: usize) -> Option<(&str, &str, usize)> {
    let after_bracket = start + 1;
    let close = after_bracket + text[after_bracket..].find(']')?;
    if close == after_bracket {
        return None;
    }
    let open = close + 1;
    if !text[open..].starts_with('(') {
        return None;
    }
    let end = open + text[open..].find(')')?;
    let url = trim_blank(&text[open + 1..end]);
    if !has_scheme(url) || !is_url_text(url) {
        return None;
    }
    Some((&text[after_bracket..close], url, end + 1))
}

/// `**negrito**` e `` `código` `` dentro de uma linha. Código ganha do negrito:
/// `**` dentro de crase é literal.
pub fn spans(text: &str) -> Vec<Span> {
    let mut out: Vec<Span> = Vec::new();
    let mut plain = String::new();
    let mut index = 0;

    fn flush(out: &mut Vec<Span>, plain: &mut String) {
        if !plain.is_empty() {
            out.extend(linked(plain));
            plain.clear();
        }
    }

    while index < text.len() {
        let Some(c) = text[index..].chars().next() else {
            break;
        };
        let rest = &text[index + c.len_utf8()..];
        if c == '`'
            && let Some(close) = rest.find('`')
        {
            flush(&mut out, &mut plain);
            let code = &rest[..close];
            // O agente escreve a URL entre crases com frequência: ela inteira
            // ainda é link, para não ter de copiar e colar.
            out.push(whole_link(code).unwrap_or_else(|| Span::Code {
                text: code.to_owned(),
            }));
            index += 1 + close + 1;
        } else if c == '['
            && let Some((label, url, end)) = link(text, index)
        {
            flush(&mut out, &mut plain);
            out.push(Span::Link {
                label: spans(label).iter().map(span_text).collect(),
                url: url.to_owned(),
            });
            index = end;
        } else if text[index..].starts_with("**")
            && let Some(close) = text[index + 2..].find("**")
            && close > 0
        {
            flush(&mut out, &mut plain);
            out.extend(bold_spans(&text[index + 2..index + 2 + close]));
            index += 2 + close + 2;
        } else {
            plain.push(c);
            index += c.len_utf8();
        }
    }
    flush(&mut out, &mut plain);
    out
}

/// O miolo do negrito é lido como o resto do texto: guardá-lo cru mostrava os
/// colchetes de `**[rótulo](url)**` e tirava o clique (decisão 90).
fn bold_spans(text: &str) -> Vec<Span> {
    spans(text)
        .into_iter()
        .map(|span| match span {
            Span::Text { text } => Span::Bold { text },
            span => span,
        })
        .collect()
}

/// O trecho inteiro é uma URL: vira link mesmo entre crases.
fn whole_link(text: &str) -> Option<Span> {
    match linked(text).as_slice() {
        [Span::Link { label, url }] if label == text => Some(Span::Link {
            label: label.clone(),
            url: url.clone(),
        }),
        _ => None,
    }
}

/// O texto com a URL solta virada link (decisão 90): o agente quase nunca
/// escreve `[rótulo](url)`, e a bolha mostrava a URL sem clique.
fn linked(text: &str) -> Vec<Span> {
    let found = linkify(text, &[]);
    if found.is_empty() {
        return vec![Span::text(text)];
    }
    // Do offset UTF-16 que o `linkify` devolve ao índice de byte do texto.
    let mut byte_at = std::collections::BTreeMap::new();
    let mut units = 0;
    for (byte, c) in text.char_indices() {
        byte_at.insert(units, byte);
        units += c.len_utf16();
    }
    byte_at.insert(units, text.len());
    let mut out = Vec::new();
    let mut at = 0;
    for link in found {
        let (Some(&start), Some(&end)) = (
            byte_at.get(&link.range.location),
            byte_at.get(&(link.range.location + link.range.length)),
        ) else {
            continue;
        };
        if start > at {
            out.push(Span::text(&text[at..start]));
        }
        out.push(Span::Link {
            label: text[start..end].to_owned(),
            url: link.url,
        });
        at = end;
    }
    if at < text.len() {
        out.push(Span::text(&text[at..]));
    }
    out
}

fn span_text(span: &Span) -> &str {
    match span {
        Span::Text { text } | Span::Bold { text } | Span::Code { text } => text,
        Span::Link { label, .. } => label,
    }
}

fn utf16_len(text: &str) -> usize {
    text.encode_utf16().count()
}

/// O texto que a bolha mostra: blocos separados por linha em branco, `•` na
/// frente da lista, rótulo no lugar do link, o código como veio. É o `.string`
/// do texto atribuído que o Swift montava.
pub fn plain_text(blocks: &[Block]) -> String {
    layout(blocks).0
}

/// Onde cada link `[rótulo](url)` ficou no [`plain_text`].
pub fn rendered_links(blocks: &[Block]) -> Vec<LinkRange> {
    layout(blocks).1
}

fn layout(blocks: &[Block]) -> (String, Vec<LinkRange>) {
    let mut out = String::new();
    let mut offset = 0;
    let mut links = Vec::new();

    let push = |out: &mut String, offset: &mut usize, text: &str| {
        out.push_str(text);
        *offset += utf16_len(text);
    };

    for (i, block) in blocks.iter().enumerate() {
        if i > 0 {
            push(&mut out, &mut offset, "\n\n");
        }
        let spans = match block {
            Block::Paragraph { spans } | Block::Numbered { spans } => spans,
            Block::Heading { spans, .. } => spans,
            Block::Bullet { spans } => {
                push(&mut out, &mut offset, "•  ");
                spans
            }
            Block::Code { text, .. } => {
                push(&mut out, &mut offset, text);
                continue;
            }
            Block::Table { header, rows } => {
                for (r, row) in std::iter::once(header).chain(rows).enumerate() {
                    if r > 0 {
                        push(&mut out, &mut offset, "\n");
                    }
                    for (c, cell) in row.iter().enumerate() {
                        if c > 0 {
                            push(&mut out, &mut offset, "\t");
                        }
                        for span in cell {
                            let text = span_text(span);
                            if let Span::Link { url, .. } = span {
                                links.push(LinkRange {
                                    range: Utf16Range {
                                        location: offset,
                                        length: utf16_len(text),
                                    },
                                    url: url.clone(),
                                });
                            }
                            push(&mut out, &mut offset, text);
                        }
                    }
                }
                continue;
            }
        };
        for span in spans {
            let text = span_text(span);
            if let Span::Link { url, .. } = span {
                links.push(LinkRange {
                    range: Utf16Range {
                        location: offset,
                        length: utf16_len(text),
                    },
                    url: url.clone(),
                });
            }
            push(&mut out, &mut offset, text);
        }
    }
    (out, links)
}

/// Os blocos de uma resposta, de uma vez: o que a bolha mostra e onde estão os
/// links `[rótulo](url)`.
pub fn render(text: &str) -> (String, Vec<LinkRange>) {
    layout(&blocks(text))
}

const LOCAL_HOSTS: [&str; 3] = ["localhost", "127.0.0.1", "0.0.0.0"];

/// URL solta no texto vira link — a do agente quase nunca vem em
/// `[rótulo](url)`. Não mexe no que já é link: `existing` são os trechos que já
/// levam um. Só `http` e `https` (um `www.` solto vira `http://www.…`, como o
/// detector de links do sistema fazia). O servidor local com porta também
/// (`localhost:3000`): é como o agente avisa onde o dev subiu, quase sempre sem
/// o esquema.
pub fn linkify(text: &str, existing: &[Utf16Range]) -> Vec<LinkRange> {
    let chars: Vec<char> = text.chars().collect();
    // Início de cada caractere em UTF-16, para devolver os offsets na moeda da UI.
    let mut unit_at = Vec::with_capacity(chars.len() + 1);
    let mut units = 0;
    for c in &chars {
        unit_at.push(units);
        units += c.len_utf16();
    }
    unit_at.push(units);

    let lower: Vec<char> = chars.iter().flat_map(|c| c.to_lowercase()).collect();
    // `to_lowercase` pode mudar a quantidade de caracteres (raro); então o
    // alinhamento por índice só vale se o texto não mudou de tamanho.
    let aligned = lower.len() == chars.len();

    let starts_with = |at: usize, prefix: &str| {
        aligned
            && prefix
                .chars()
                .enumerate()
                .all(|(k, p)| lower.get(at + k) == Some(&p))
    };

    let mut out = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        let boundary = i == 0 || !chars[i - 1].is_alphanumeric();
        let scheme = if !boundary {
            None
        } else if starts_with(i, "https://") || starts_with(i, "http://") {
            Some(false)
        } else if (starts_with(i, "www.") && chars.get(i + 4).is_some_and(|c| c.is_alphanumeric()))
            || LOCAL_HOSTS.iter().any(|host| {
                starts_with(i, host)
                    && chars.get(i + host.len()) == Some(&':')
                    && chars
                        .get(i + host.len() + 1)
                        .is_some_and(char::is_ascii_digit)
            })
        {
            Some(true)
        } else {
            None
        };
        let Some(bare) = scheme else {
            i += 1;
            continue;
        };
        let mut end = i;
        while end < chars.len()
            && !chars[end].is_whitespace()
            && !matches!(chars[end], '<' | '>' | '"')
        {
            end += 1;
        }
        // Pontuação de fim de frase não é da URL; fecha-parêntese só se abriu.
        while end > i {
            let last = chars[end - 1];
            let opens = |open: char| chars[i..end].iter().filter(|c| **c == open).count();
            let closes = |close: char| chars[i..end].iter().filter(|c| **c == close).count();
            let drop = matches!(last, '.' | ',' | ';' | ':' | '!' | '?' | '\'')
                || (last == ')' && closes(')') > opens('('))
                || (last == ']' && closes(']') > opens('['))
                || (last == '}' && closes('}') > opens('{'));
            if !drop {
                break;
            }
            end -= 1;
        }
        let matched: String = chars[i..end].iter().collect();
        let range = Utf16Range {
            location: unit_at[i],
            length: unit_at[end] - unit_at[i],
        };
        // A URL de verdade precisa ter algo depois do esquema.
        let useful = if bare {
            end - i > 4
        } else {
            matched.find("//").is_some_and(|at| matched.len() > at + 2)
        };
        let linked = existing
            .iter()
            .any(|e| e.location <= range.location && range.location < e.location + e.length);
        if useful && !linked {
            out.push(LinkRange {
                range,
                url: if bare {
                    format!("http://{matched}")
                } else {
                    matched
                },
            });
        }
        i = end.max(i + 1);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn text(t: &str) -> Span {
        Span::text(t)
    }

    fn code(t: &str) -> Span {
        Span::Code { text: t.to_owned() }
    }

    fn bold(t: &str) -> Span {
        Span::Bold { text: t.to_owned() }
    }

    fn link_span(label: &str, url: &str) -> Span {
        Span::Link {
            label: label.to_owned(),
            url: url.to_owned(),
        }
    }

    /// Cada link como (trecho exibido, url), lendo o texto pelos offsets UTF-16.
    fn shown(text: &str, links: &[LinkRange]) -> Vec<(String, String)> {
        let units: Vec<u16> = text.encode_utf16().collect();
        links
            .iter()
            .map(|l| {
                let slice = &units[l.range.location..l.range.location + l.range.length];
                (String::from_utf16_lossy(slice), l.url.clone())
            })
            .collect()
    }

    #[test]
    fn link_mostra_o_rotulo_e_leva_a_url() {
        assert_eq!(
            spans("veja [o PR](https://github.com/a/b/pull/1) agora"),
            [
                text("veja "),
                link_span("o PR", "https://github.com/a/b/pull/1"),
                text(" agora")
            ]
        );
        let (shown_text, links) = render("veja [o PR](https://x.dev/p)");
        assert_eq!(shown_text, "veja o PR");
        assert_eq!(
            shown(&shown_text, &links),
            [("o PR".to_owned(), "https://x.dev/p".to_owned())]
        );
    }

    #[test]
    fn colchetes_sem_esquema_ficam_texto() {
        assert_eq!(spans("[1](2) e [a] (b)"), [text("[1](2) e [a] (b)")]);
    }

    #[test]
    fn url_solta_vira_link() {
        let plain = "abre http://localhost:3000/x e https://x.dev.";
        let found = linkify(plain, &[]);
        assert_eq!(
            shown(plain, &found)
                .into_iter()
                .map(|(label, _)| label)
                .collect::<Vec<_>>(),
            ["http://localhost:3000/x", "https://x.dev"]
        );
    }

    #[test]
    fn servidor_local_sem_esquema_e_url_em_negrito_viram_link() {
        assert_eq!(
            spans("subiu em localhost:3000/app e `127.0.0.1:8080`."),
            [
                text("subiu em "),
                link_span("localhost:3000/app", "http://localhost:3000/app"),
                text(" e "),
                link_span("127.0.0.1:8080", "http://127.0.0.1:8080"),
                text(".")
            ]
        );
        assert_eq!(
            spans("**http://localhost:5173**"),
            [link_span("http://localhost:5173", "http://localhost:5173")]
        );
        // Sem porta, ou no meio de outra palavra, é só texto.
        assert_eq!(
            spans("o localhost: e mylocalhost:1"),
            [text("o localhost: e mylocalhost:1")]
        );
    }

    /// O agente destaca o link com negrito, em volta dele ou no rótulo: segue
    /// link, sem os sinais na tela (decisão 90).
    #[test]
    fn link_e_codigo_no_negrito_continuam_o_que_sao() {
        let url = "https://x.dev/p";
        assert_eq!(
            spans("**[o PR](https://x.dev/p)**"),
            [link_span("o PR", url)]
        );
        assert_eq!(
            spans("**Veja [o PR](https://x.dev/p) antes**, hoje"),
            [
                bold("Veja "),
                link_span("o PR", url),
                bold(" antes"),
                text(", hoje")
            ]
        );
        assert_eq!(
            spans("**Abra https://x.dev/p e rode `npm test`**"),
            [
                bold("Abra "),
                link_span(url, url),
                bold(" e rode "),
                code("npm test")
            ]
        );
        assert_eq!(
            spans("[**o PR** de `main`](https://x.dev/p)"),
            [link_span("o PR de main", url)]
        );
    }

    #[test]
    fn linkify_respeita_o_link_que_ja_existe() {
        let (shown_text, links) = render("[docs](https://x.dev/a)");
        assert_eq!(links.len(), 1);
        assert_eq!(links[0].url, "https://x.dev/a");
        // O rótulo é a própria URL: continua sendo o link que já era.
        let again = "[https://x.dev/a](https://x.dev/a)";
        let (shown_again, own) = render(again);
        let own_ranges: Vec<Utf16Range> = own.iter().map(|l| l.range).collect();
        assert!(linkify(&shown_again, &own_ranges).is_empty());
        assert_eq!(shown_text, "docs");
    }

    #[test]
    fn linkify_pontuacao_www_e_offsets_em_utf16() {
        let plain = "ação: (https://a.dev/x) e www.exemplo.com, fim";
        let found = linkify(plain, &[]);
        assert_eq!(
            shown(plain, &found),
            [
                ("https://a.dev/x".to_owned(), "https://a.dev/x".to_owned()),
                (
                    "www.exemplo.com".to_owned(),
                    "http://www.exemplo.com".to_owned()
                ),
            ]
        );
        // Sem nada depois do esquema não é URL; no meio de palavra também não.
        assert!(linkify("http:// e xhttps://a.dev", &[]).is_empty());
        // Emoji ocupa duas unidades UTF-16: o offset acompanha.
        let emoji = "😀 https://a.dev";
        assert_eq!(
            linkify(emoji, &[])[0].range,
            Utf16Range {
                location: 3,
                length: 13
            }
        );
    }

    #[test]
    fn blocos_titulo_lista_codigo_e_negrito() {
        let source = "## Título\nVou **listar** os `arquivos`.\n\n- um\n- dois\n3. três\n```\nlet x = 1\n```";
        assert_eq!(
            blocks(source),
            [
                Block::Heading {
                    level: 2,
                    spans: vec![text("Título")]
                },
                Block::Paragraph {
                    spans: vec![
                        text("Vou "),
                        bold("listar"),
                        text(" os "),
                        code("arquivos"),
                        text(".")
                    ]
                },
                Block::Bullet {
                    spans: vec![text("um")]
                },
                Block::Bullet {
                    spans: vec![text("dois")]
                },
                Block::Numbered {
                    spans: vec![text("3. três")]
                },
                Block::Code {
                    language: None,
                    text: "let x = 1".to_owned()
                },
            ]
        );
        // `**` dentro de crase é literal; `**` sem par também.
        assert_eq!(
            spans("`a**b` e **solto"),
            [code("a**b"), text(" e **solto")]
        );
        assert_eq!(render("**x**").0, "x");
        assert_eq!(spans("****"), [text("****")], "negrito vazio não é negrito");
    }

    #[test]
    fn bloco_com_rotulo_guarda_a_linguagem() {
        assert_eq!(
            blocks("```python\nx = 1\n```"),
            [Block::Code {
                language: Some("python".to_owned()),
                text: "x = 1".to_owned()
            }]
        );
        // Bloco sem fechamento vale até o fim.
        assert_eq!(
            blocks("```\nsem fim"),
            [Block::Code {
                language: None,
                text: "sem fim".to_owned()
            }]
        );
    }

    #[test]
    fn texto_exibido_separa_blocos_e_poe_marcador_na_lista() {
        let (shown_text, _) = render("# Oi\n- a\n- b\n\n1. x");
        assert_eq!(shown_text, "Oi\n\n•  a\n\n•  b\n\n1. x");
    }

    #[test]
    fn titulo_exige_espaco_e_ate_seis_marcas() {
        assert_eq!(
            blocks("#sem espaço\n####### sete"),
            [Block::Paragraph {
                spans: vec![text("#sem espaço\n####### sete")]
            }]
        );
        assert_eq!(
            blocks("###### seis"),
            [Block::Heading {
                level: 6,
                spans: vec![text("seis")]
            }]
        );
    }

    #[test]
    fn serializa_com_tipo_para_a_ui() {
        let value = serde_json::to_value(spans("a **b**")).expect("json");
        assert_eq!(
            value,
            serde_json::json!([{"kind": "text", "text": "a "}, {"kind": "bold", "text": "b"}])
        );
    }

    /// A tabela que o agente escreve vira bloco de tabela: cabeçalho, linhas
    /// com as colunas dele e o markdown de dentro das células (decisão 90).
    #[test]
    fn tabela_vira_bloco_com_celulas() {
        let md = "Aplicado:\n| parte | Figma |\n|---|:--:|\n| **Título** | 16 |\n| Lista | `40` | sobra |\n| Entre\n\nfim";
        let got = blocks(md);
        assert_eq!(got.len(), 3);
        assert_eq!(
            got[0],
            Block::Paragraph {
                spans: vec![text("Aplicado:")]
            }
        );
        assert_eq!(
            got[1],
            Block::Table {
                header: vec![vec![text("parte")], vec![text("Figma")]],
                rows: vec![
                    vec![vec![bold("Título")], vec![text("16")]],
                    vec![vec![text("Lista")], vec![code("40")]],
                    vec![vec![text("Entre")], vec![]],
                ],
            }
        );
        assert_eq!(
            plain_text(&got[1..2]),
            "parte\tFigma\nTítulo\t16\nLista\t40\nEntre\t"
        );
    }

    /// Barra solta numa frase, ou linha de tabela sem a linha de `---`, não é
    /// tabela; `\|` é a barra escrita.
    #[test]
    fn barra_sem_separador_nao_e_tabela() {
        assert_eq!(
            blocks("a | b\nc"),
            vec![Block::Paragraph {
                spans: vec![text("a | b\nc")]
            }]
        );
        assert_eq!(
            blocks("| a\\|b |\n|-|"),
            vec![Block::Table {
                header: vec![vec![text("a|b")]],
                rows: vec![]
            }]
        );
        assert_eq!(
            blocks("título\n---"),
            vec![Block::Paragraph {
                spans: vec![text("título\n---")]
            }]
        );
    }

    /// URL solta e URL entre crases viram link; o resto do texto fica como
    /// estava (decisão 90).
    #[test]
    fn url_solta_e_entre_crases_vira_link() {
        assert_eq!(
            spans("abre https://egeon.dev/a. e `http://localhost:3000` ou `cargo test`"),
            vec![
                text("abre "),
                link_span("https://egeon.dev/a", "https://egeon.dev/a"),
                text(". e "),
                link_span("http://localhost:3000", "http://localhost:3000"),
                text(" ou "),
                code("cargo test"),
            ]
        );
        assert_eq!(
            spans("ação → www.egeon.dev"),
            vec![
                text("ação → "),
                link_span("www.egeon.dev", "http://www.egeon.dev")
            ]
        );
    }
}
