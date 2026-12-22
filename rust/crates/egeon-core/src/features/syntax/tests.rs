use super::grammars::{ALL, Grammar};
use super::model::{KINDS, TextEdit, kind_of};
use super::service::{Doc, MAX_TEXT, OutOfText, spans};

/// Os trechos como `(linha, coluna, tamanho, tipo)`.
fn quads(path: &str, text: &str) -> Vec<(u32, u32, u32, &'static str)> {
    let flat = spans(path, text).expect("gramática");
    flat.chunks(4)
        .map(|c| (c[0], c[1], c[2], KINDS[c[3] as usize]))
        .collect()
}

/// O tipo do trecho que cobre a coluna (UTF-16) da linha.
fn kind_at(
    spans: &[(u32, u32, u32, &'static str)],
    line: u32,
    column: u32,
) -> Option<&'static str> {
    spans
        .iter()
        .find(|(l, c, n, _)| *l == line && *c <= column && column < c + n)
        .map(|(.., k)| *k)
}

/// A coluna UTF-16 de `needle` na linha `line` (1-based) de `text`.
fn col(text: &str, line: u32, needle: &str) -> u32 {
    let row = text.lines().nth(line as usize - 1).expect("linha");
    let byte = row.find(needle).expect("trecho na linha");
    row[..byte].encode_utf16().count() as u32
}

#[test]
fn captura_cai_pelo_prefixo() {
    let kind = |name| kind_of(name).map(|k| KINDS[k as usize]);
    assert_eq!(kind("keyword"), Some("keyword"));
    assert_eq!(kind("keyword.return"), Some("keyword"));
    assert_eq!(kind("keyword.operator"), Some("keyword"));
    assert_eq!(kind("conditional"), Some("keyword"));
    assert_eq!(kind("string.special.key"), Some("string"));
    assert_eq!(kind("string.escape"), Some("escape"));
    assert_eq!(kind("number.float"), Some("number"));
    assert_eq!(kind("constant.builtin"), Some("constant"));
    assert_eq!(kind("function.method.call"), Some("function"));
    assert_eq!(kind("function.builtin"), Some("builtin"));
    assert_eq!(kind("function.macro"), Some("macro"));
    assert_eq!(kind("type.builtin"), Some("type"));
    assert_eq!(kind("variable"), Some("variable"));
    assert_eq!(kind("variable.parameter"), Some("parameter"));
    assert_eq!(kind("variable.member"), Some("property"));
    assert_eq!(kind("variable.builtin"), Some("builtin"));
    assert_eq!(kind("module"), Some("namespace"));
    assert_eq!(kind("attribute"), Some("macro"));
    assert_eq!(kind("punctuation.bracket"), Some("punctuation"));
    assert_eq!(kind("markup.heading.1"), Some("tag"));
    assert_eq!(kind("tag.attribute"), Some("attribute"));
    assert_eq!(kind("tag.error"), Some("tag"));
    assert_eq!(kind("label"), Some("label"));
    assert_eq!(kind("spell"), None);
    assert_eq!(kind("embedded"), None);
    assert_eq!(kind("injection.content"), None);
    assert_eq!(kind("_name"), None);
}

#[test]
fn toda_gramatica_compila_a_consulta() {
    for grammar in ALL {
        assert!(grammar.compiled().is_some(), "{grammar:?}");
    }
}

#[test]
fn linguagem_pelo_caminho() {
    assert_eq!(Grammar::of_path("src/a.ts"), Some(Grammar::TypeScript));
    assert_eq!(Grammar::of_path("src/A.TSX"), Some(Grammar::Tsx));
    assert_eq!(Grammar::of_path("a.jsx"), Some(Grammar::JavaScript));
    assert_eq!(Grammar::of_path(".zshrc"), Some(Grammar::Bash));
    assert_eq!(Grammar::of_path("Cargo.lock"), Some(Grammar::Toml));
    assert_eq!(Grammar::of_path("conf.fish"), None);
    assert_eq!(Grammar::of_path("notas.txt"), None);
    assert_eq!(Grammar::of_path("schema.sql"), None);
    assert!(spans("notas.txt", "texto").is_none());
}

#[test]
fn comentario_de_varias_linhas_quebra_por_linha() {
    let text = "/* um\n  dois\n*/ fn a() {}\n";
    let got = quads("a.rs", text);
    assert_eq!(got[0], (1, 0, 5, "comment"));
    assert_eq!(got[1], (2, 0, 6, "comment"));
    assert_eq!(got[2], (3, 0, 2, "comment"));
    assert_eq!(kind_at(&got, 3, 3), Some("keyword"));
}

#[test]
fn colunas_em_utf16_com_acento_e_emoji() {
    let text = "let s = \"ação 😀\"; let n = 42;\n";
    let got = quads("a.rs", text);
    // `"ação 😀"`: 1 + 4 + 1 + 2 (o emoji é um par substituto) + 1.
    assert_eq!(kind_at(&got, 1, 8), Some("string"));
    let string = got.iter().find(|q| q.3 == "string").expect("string");
    assert_eq!((string.1, string.2), (8, 9));
    let n = col(text, 1, "42");
    assert_eq!(n, 27);
    assert!(got.contains(&(1, n, 2, "number")));
}

#[test]
fn crlf_nao_pinta_o_retorno() {
    let text = "// a\r\nfn b() {}\r\n";
    let got = quads("a.rs", text);
    assert_eq!(got[0], (1, 0, 4, "comment"));
    assert_eq!(kind_at(&got, 2, 0), Some("keyword"));
}

#[test]
fn captura_aninhada_a_interna_vence() {
    let text = "let s = \"a\\nb\";\n";
    let got = quads("a.rs", text);
    let start = col(text, 1, "\"a");
    assert_eq!(
        got.iter()
            .filter(|q| q.1 >= start && q.1 < start + 6)
            .copied()
            .collect::<Vec<_>>(),
        vec![
            (1, start, 2, "string"),
            (1, start + 2, 2, "escape"),
            (1, start + 4, 2, "string"),
        ]
    );
}

#[test]
fn trechos_ordenados_sem_sobreposicao() {
    let got = quads("a.rs", RUST);
    for pair in got.windows(2) {
        let (a, b) = (pair[0], pair[1]);
        assert!(
            a.0 < b.0 || (a.0 == b.0 && a.1 + a.2 <= b.1),
            "{a:?} antes de {b:?}"
        );
    }
}

const RUST: &str = r#"//! Módulo de exemplo.
use std::collections::HashMap;

/// Um carrinho.
#[derive(Debug, Clone)]
pub struct Cart<'a> {
    items: HashMap<&'a str, u32>,
}

impl<'a> Cart<'a> {
    pub fn add(&mut self, name: &'a str, qty: u32) -> bool {
        let total = self.items.entry(name).or_insert(0);
        *total += qty;
        println!("adicionado: {name} ✓\n");
        true
    }
}

const LIMIT: usize = 10;
"#;

#[test]
fn arquivo_rust_real() {
    let got = quads("src/cart.rs", RUST);
    let at = |line, needle| kind_at(&got, line, col(RUST, line, needle));
    assert_eq!(at(1, "//!"), Some("comment"));
    assert_eq!(at(2, "use"), Some("keyword"));
    assert_eq!(at(4, "///"), Some("comment"));
    assert_eq!(at(5, "derive"), Some("macro"));
    assert_eq!(at(6, "pub"), Some("keyword"));
    assert_eq!(at(6, "Cart"), Some("type"));
    assert_eq!(kind_at(&got, 6, col(RUST, 6, "'a") + 1), Some("label"));
    assert_eq!(at(7, "items"), Some("property"));
    assert_eq!(at(7, "u32"), Some("type"));
    assert_eq!(at(11, "add"), Some("function"));
    assert_eq!(at(11, "self"), Some("builtin"));
    assert_eq!(at(11, "name"), Some("parameter"));
    assert_eq!(at(12, "entry"), Some("function"));
    assert_eq!(at(12, "0"), Some("number"));
    assert_eq!(at(14, "println!"), Some("macro"));
    assert_eq!(at(14, "\"adicionado"), Some("string"));
    assert_eq!(at(14, "\\n"), Some("escape"));
    assert_eq!(at(15, "true"), Some("constant"));
    assert_eq!(at(19, "LIMIT"), Some("constant"));
}

const TS: &str = r#"import { Money } from '../lib/money';

// O carrinho.
export interface Item {
  name: string;
  price: Money;
}

export class Cart {
  private items: Item[] = [];

  add(item: Item, qty = 1): number {
    for (let i = 0; i < qty; i++) {
      this.items.push(item);
    }
    console.log(`total ${this.items.length}`);
    return this.items.length;
  }
}
"#;

#[test]
fn arquivo_typescript_real() {
    let got = quads("src/checkout/cart.ts", TS);
    let at = |line, needle| kind_at(&got, line, col(TS, line, needle));
    assert_eq!(at(1, "import"), Some("keyword"));
    assert_eq!(at(1, "'../lib"), Some("string"));
    assert_eq!(at(3, "//"), Some("comment"));
    assert_eq!(at(4, "interface"), Some("keyword"));
    assert_eq!(at(4, "Item"), Some("type"));
    assert_eq!(at(5, "name"), Some("property"));
    assert_eq!(at(5, "string"), Some("type"));
    assert_eq!(at(9, "class"), Some("keyword"));
    assert_eq!(at(12, "add"), Some("function"));
    assert_eq!(at(12, "item"), Some("parameter"));
    assert_eq!(at(12, "1"), Some("number"));
    assert_eq!(at(13, "for"), Some("keyword"));
    assert_eq!(at(14, "this"), Some("builtin"));
    assert_eq!(at(14, "push"), Some("function"));
    assert_eq!(at(16, "console"), Some("builtin"));
    assert_eq!(at(16, "`total"), Some("string"));
    assert_eq!(at(17, "return"), Some("keyword"));
}

#[test]
fn markdown_pinta_titulo_e_bloco_de_codigo_injetado() {
    let text = "# Título\n\nTexto com `código`.\n\n```rust\nfn main() {}\n```\n";
    let got = quads("README.md", text);
    assert_eq!(kind_at(&got, 1, 2), Some("tag"));
    assert_eq!(kind_at(&got, 3, col(text, 3, "código")), Some("string"));
    assert_eq!(kind_at(&got, 6, 0), Some("keyword"));
    // O resto do bloco não herda a cor de texto literal do markdown.
    assert_eq!(kind_at(&got, 6, 3), None);
}

#[test]
fn html_injeta_script_e_estilo() {
    let text =
        "<p class=\"a\">x</p>\n<script>let n = 1;</script>\n<style>p { color: red; }</style>\n";
    let got = quads("index.html", text);
    assert_eq!(kind_at(&got, 1, 1), Some("tag"));
    assert_eq!(kind_at(&got, 1, col(text, 1, "class")), Some("attribute"));
    assert_eq!(kind_at(&got, 2, col(text, 2, "let")), Some("keyword"));
    assert_eq!(kind_at(&got, 3, col(text, 3, "color")), Some("property"));
}

#[test]
fn toda_linguagem_pinta_um_exemplo() {
    let samples = [
        ("a.sh", "# c\necho \"oi\"\n"),
        ("a.c", "// c\nint main() { return 0; }\n"),
        ("a.cpp", "// c\nclass A { public: int x; };\n"),
        ("a.css", "/* c */\na { color: red; }\n"),
        ("a.dart", "// c\nvoid main() { print('oi'); }\n"),
        ("a.go", "// c\npackage main\nfunc main() {}\n"),
        ("a.java", "// c\nclass A { void f() {} }\n"),
        ("a.js", "// c\nconst a = 1;\n"),
        ("a.json", "{\"a\": 1}\n"),
        ("a.kt", "// c\nfun main() { val a = 1 }\n"),
        ("a.py", "# c\ndef f(): return 1\n"),
        ("a.swift", "// c\nfunc f() -> Int { return 1 }\n"),
        ("a.toml", "# c\na = 1\n"),
        ("a.tsx", "// c\nconst a = <div className=\"x\" />;\n"),
        ("a.yaml", "# c\na: 1\n"),
    ];
    for (path, text) in samples {
        let got = quads(path, text);
        assert!(got.iter().any(|q| q.3 != "comment"), "{path}: {got:?}");
    }
}

#[test]
fn texto_grande_demais_fica_sem_cores() {
    let text = "a".repeat(MAX_TEXT + 1);
    assert!(spans("a.rs", &text).is_none());
}

/// O tempo aparece com `--nocapture`; o teto só pega o que ficou absurdo.
#[test]
#[allow(clippy::print_stderr)]
fn dez_mil_linhas() {
    let text = RUST.repeat(10_000 / RUST.lines().count() + 1);
    let lines = text.lines().count() as u32;
    let started = std::time::Instant::now();
    let got = quads("big.rs", &text);
    let took = started.elapsed();
    eprintln!("syntax: {lines} linhas em {took:?}");
    assert_eq!(got.last().map(|q| q.0), Some(lines));
    assert!(took < std::time::Duration::from_secs(5), "{took:?}");
}

#[test]
fn constante_em_caixa_alta() {
    let samples = [
        ("a.ts", "export const MAX_ITEMS = 10;\nlet n = MAX_ITEMS;\n"),
        (
            "a.tsx",
            "export const MAX_ITEMS = 10;\nlet n = MAX_ITEMS;\n",
        ),
        ("a.js", "export const MAX_ITEMS = 10;\nlet n = MAX_ITEMS;\n"),
        ("a.py", "MAX_ITEMS = 10\nn = MAX_ITEMS\n"),
        (
            "a.go",
            "package a\nconst MAX_ITEMS = 10\nvar n = MAX_ITEMS\n",
        ),
        (
            "a.java",
            "class A { static final int MAX_ITEMS = 10; int n = MAX_ITEMS; }\n",
        ),
        ("a.kt", "const val MAX_ITEMS = 10\nval n = MAX_ITEMS\n"),
        ("a.dart", "const MAX_ITEMS = 10;\nvar n = MAX_ITEMS;\n"),
        ("a.rs", "const MAX_ITEMS: u32 = 10;\nlet n = MAX_ITEMS;\n"),
        ("a.c", "#define MAX_ITEMS 10\nint n = MAX_ITEMS;\n"),
        ("a.cpp", "#define MAX_ITEMS 10\nint n = MAX_ITEMS;\n"),
        ("a.swift", "let MAX_ITEMS = 10\nlet n = MAX_ITEMS\n"),
    ];
    let mut wrong = Vec::new();
    for (path, text) in samples {
        let got = quads(path, text);
        for (i, line) in text.lines().enumerate() {
            let line_no = i as u32 + 1;
            if let Some(byte) = line.find("MAX_ITEMS") {
                let kind = kind_at(&got, line_no, byte as u32);
                if kind != Some("constant") {
                    wrong.push(format!("{path}:{line_no} {kind:?}"));
                }
            }
        }
    }
    assert!(wrong.is_empty(), "{wrong:?}");
}

fn edit(from: [u32; 2], to: [u32; 2], text: &str) -> TextEdit {
    TextEdit {
        from,
        to,
        text: text.to_owned(),
    }
}

/// A edição aplicada a uma cópia, sem o código do core.
fn apply_plain(text: &mut String, e: &TextEdit) {
    let byte = |text: &str, [line, col]: [u32; 2]| -> usize {
        let start: usize = text
            .split_inclusive('\n')
            .take(line as usize - 1)
            .map(str::len)
            .sum();
        let row = &text[start..];
        let mut units = 0;
        for (i, ch) in row.char_indices() {
            if units == col {
                return start + i;
            }
            units += ch.len_utf16() as u32;
        }
        start + row.len()
    };
    let (a, b) = (byte(text, e.from), byte(text, e.to));
    text.replace_range(a..b, &e.text);
}

/// O que a UI faz com a resposta: troca as linhas `from..=to` pelos trechos
/// novos e anda as de baixo pelo que a edição somou ou tirou.
fn merge(old: &[u32], new: &[u32], (from, to): (u32, u32), delta: i64) -> Vec<u32> {
    let quads = |flat: &[u32]| flat.chunks(4).map(<[u32]>::to_vec).collect::<Vec<_>>();
    let mut out: Vec<Vec<u32>> = quads(old).into_iter().filter(|q| q[0] < from).collect();
    out.extend(quads(new));
    for q in quads(old) {
        let line = q[0] as i64 + delta;
        if line > to as i64 {
            out.push(vec![line as u32, q[1], q[2], q[3]]);
        }
    }
    out.concat()
}

fn check_incremental(path: &str, start: &str, edits: &[TextEdit]) {
    let mut text = start.to_owned();
    let (mut doc, colors) = Doc::open(path, text.clone(), 1);
    let mut shown = colors.spans.expect("gramática").to_vec();
    assert_eq!(shown, spans(path, &text).unwrap().to_vec());
    for (i, e) in edits.iter().enumerate() {
        let before = text.lines().count() as i64 + i64::from(text.ends_with('\n'));
        apply_plain(&mut text, e);
        let after = text.lines().count() as i64 + i64::from(text.ends_with('\n'));
        let colors = doc
            .apply(std::slice::from_ref(e), 2 + i as u64)
            .unwrap_or_else(|_| panic!("{path}, edição {i} {e:?} fora do texto"));
        let whole = spans(path, &text).unwrap().to_vec();
        let lines = colors.lines.expect("faixa");
        shown = merge(&shown, &colors.spans.unwrap(), lines, after - before);
        assert_eq!(shown, whole, "{path}, edição {i} {e:?}, linhas {lines:?}");
    }
}

#[test]
fn incremental_sai_igual_ao_arquivo_todo() {
    check_incremental(
        "src/cart.rs",
        RUST,
        &[
            edit([12, 12], [12, 12], "x"),
            edit([3, 0], [3, 0], "/*"),
            edit([3, 0], [3, 2], ""),
            edit([9, 0], [9, 0], "\nfn novo() {}\n"),
            edit([13, 4], [14, 8], "x"),
            edit([15, 18], [15, 18], "\""),
            edit([15, 18], [15, 19], ""),
            edit([1, 0], [1, 0], "😀 "),
        ],
    );
    check_incremental(
        "src/checkout/cart.ts",
        TS,
        &[
            edit([16, 22], [16, 22], "a"),
            edit([12, 2], [12, 2], "async "),
            edit([3, 0], [3, 0], "/**\n"),
            edit([3, 0], [4, 0], ""),
            edit([5, 2], [6, 0], ""),
        ],
    );
    check_incremental(
        "README.md",
        "# Título\n\nTexto com `código`.\n\n```rust\nfn main() {}\nlet a = 1;\n```\n\nFim *aqui*.\n",
        &[
            edit([6, 0], [6, 2], "pub fn"),
            edit([3, 0], [3, 0], "`x` "),
            edit([5, 3], [5, 7], "ts"),
            edit([10, 4], [10, 4], "**"),
        ],
    );
    check_incremental(
        "index.html",
        "<p class=\"a\">x</p>\n<script>\nlet n = 1;\n</script>\n<style>p { color: red; }</style>\n",
        &[
            edit([3, 4], [3, 5], "total"),
            edit([3, 0], [3, 0], "/* "),
            edit([5, 10], [5, 15], "margin"),
        ],
    );
}

#[test]
fn edicao_fora_do_texto_pede_o_texto_inteiro() {
    let (mut doc, _) = Doc::open("a.rs", "fn a() {}\n".to_owned(), 1);
    assert_eq!(doc.apply(&[edit([9, 0], [9, 0], "x")], 2), Err(OutOfText));
    let (mut doc, _) = Doc::open("a.rs", "let s = \"😀\";\n".to_owned(), 1);
    // A coluna 10 cai no meio do par substituto do emoji.
    assert_eq!(doc.apply(&[edit([1, 10], [1, 10], "x")], 2), Err(OutOfText));
}

#[test]
fn sem_gramatica_a_copia_segue_sem_cores() {
    let (mut doc, colors) = Doc::open("notas.txt", "oi\n".to_owned(), 1);
    assert_eq!(colors.spans, None);
    let colors = doc.apply(&[edit([1, 2], [1, 2], "!")], 2).unwrap();
    assert_eq!((colors.spans, colors.lines), (None, None));
    assert_eq!(doc.rev, 2);
}

/// O tempo aparece com `--nocapture`.
#[test]
#[allow(clippy::print_stderr)]
fn tecla_em_dez_mil_linhas() {
    let text: String = (0..10_000)
        .map(|i| format!("export function f{i}(a: number): string {{ return `v${{a}}`; }}\n"))
        .collect();
    let (mut doc, _) = Doc::open("big.ts", text, 1);
    let started = std::time::Instant::now();
    let colors = doc.apply(&[edit([5001, 22], [5001, 22], "b")], 2).unwrap();
    let took = started.elapsed();
    eprintln!(
        "syntax: tecla em 10 mil linhas em {took:?}, linhas {:?}",
        colors.lines
    );
    assert_eq!(colors.lines, Some((5001, 5001)));
    assert!(took < std::time::Duration::from_secs(1), "{took:?}");
}
