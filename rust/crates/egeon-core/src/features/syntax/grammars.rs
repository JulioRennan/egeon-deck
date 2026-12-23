//! As gramáticas e as consultas de cada linguagem. A consulta compila uma
//! vez, na primeira vez que a linguagem aparece.

use std::sync::OnceLock;

use tree_sitter::{Language, Query};

use super::model::kind_of;
use crate::features::files::model::language_of;

/// Os parâmetros de função do JavaScript: o crate traz o arquivo
/// (`highlights-params.scm`) mas não o exporta. O TypeScript tem os dele.
const JS_PARAMS: &str = r"
(formal_parameters
  [
    (identifier) @variable.parameter
    (array_pattern
      (identifier) @variable.parameter)
    (object_pattern
      [
        (pair_pattern value: (identifier) @variable.parameter)
        (shorthand_property_identifier_pattern) @variable.parameter
      ])
  ]
)
";

/// Correção da consulta oficial do Rust: número sai como `constant.builtin`.
const RUST_NUMBERS: &str = "[(integer_literal) (float_literal)] @number\n";

/// Constante em CAIXA_ALTA é `constant` em toda linguagem. Vai no fim da
/// consulta, para vencer a regra de maiúscula inicial → tipo (TS) e o
/// `@variable` genérico (Go, Dart, Swift); no Rust, a da consulta oficial tem
/// um `'` a mais e nunca casa.
fn caps(node: &str) -> String {
    format!("(({node}) @constant\n (#match? @constant \"^_*[A-Z][A-Z\\\\d_]+$\"))\n")
}

const KOTLIN: &str = include_str!("queries/kotlin.scm");

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Grammar {
    Bash,
    C,
    Cpp,
    Css,
    Dart,
    Go,
    Html,
    Java,
    JavaScript,
    Json,
    Kotlin,
    Markdown,
    MarkdownInline,
    Python,
    Rust,
    Swift,
    Toml,
    Tsx,
    TypeScript,
    Yaml,
}

pub(super) const ALL: [Grammar; 20] = [
    Grammar::Bash,
    Grammar::C,
    Grammar::Cpp,
    Grammar::Css,
    Grammar::Dart,
    Grammar::Go,
    Grammar::Html,
    Grammar::Java,
    Grammar::JavaScript,
    Grammar::Json,
    Grammar::Kotlin,
    Grammar::Markdown,
    Grammar::MarkdownInline,
    Grammar::Python,
    Grammar::Rust,
    Grammar::Swift,
    Grammar::Toml,
    Grammar::Tsx,
    Grammar::TypeScript,
    Grammar::Yaml,
];

/// A consulta de uma gramática: as cores e as injeções. As variáveis locais
/// (`locals.scm`) ficam de fora: pintar uma faixa só não vê onde a variável
/// nasceu, e o arquivo todo e a faixa têm de sair com as mesmas cores.
struct Queries {
    language: Language,
    highlights: String,
    injections: String,
}

/// Uma gramática pronta para pintar.
pub struct Compiled {
    pub language: Language,
    pub highlights: Query,
    /// O tipo de cada captura da consulta, pelo índice dela.
    pub kinds: Vec<Option<u8>>,
    pub injections: Option<Injections>,
}

/// A consulta das linguagens que vão dentro de outra (o bloco de código do
/// markdown, o `<script>` do html).
pub struct Injections {
    pub query: Query,
    pub content: Option<u32>,
    /// A captura cujo texto é o nome da linguagem (```` ```rust ````).
    pub language: Option<u32>,
}

impl Injections {
    fn new(query: Query) -> Self {
        let content = query.capture_index_for_name("injection.content");
        let language = query.capture_index_for_name("injection.language");
        Self {
            query,
            content,
            language,
        }
    }

    /// O nome da linguagem fixado no padrão (`#set! injection.language`) e se o
    /// conteúdo leva os filhos junto.
    pub fn settings(&self, pattern: usize) -> (Option<&str>, bool) {
        let props = self.query.property_settings(pattern);
        let name = props
            .iter()
            .find(|p| &*p.key == "injection.language")
            .and_then(|p| p.value.as_deref());
        let children = props
            .iter()
            .any(|p| &*p.key == "injection.include-children");
        (name, children)
    }
}

impl Grammar {
    /// A gramática do arquivo, pela mesma linguagem do campo `language`.
    /// `.tsx` tem gramática própria; fish e sass não são o que o nome diz. SQL
    /// fica sem: a gramática sozinha somava ~13 MB ao app.
    pub fn of_path(path: &str) -> Option<Self> {
        let name = path.rsplit('/').next().unwrap_or(path).to_ascii_lowercase();
        let ext = name.rsplit_once('.').map_or("", |(_, ext)| ext);
        Some(match language_of(path) {
            "dart" => Self::Dart,
            "rust" => Self::Rust,
            "typescript" if ext == "tsx" => Self::Tsx,
            "typescript" => Self::TypeScript,
            "javascript" => Self::JavaScript,
            "json" => Self::Json,
            "yaml" => Self::Yaml,
            "toml" => Self::Toml,
            "markdown" => Self::Markdown,
            "python" => Self::Python,
            "go" => Self::Go,
            "swift" => Self::Swift,
            "kotlin" => Self::Kotlin,
            "java" => Self::Java,
            "c" => Self::C,
            "cpp" => Self::Cpp,
            "shell" if ext == "fish" => return None,
            "shell" => Self::Bash,
            "html" => Self::Html,
            "css" if ext == "sass" => return None,
            "css" => Self::Css,
            _ => return None,
        })
    }

    /// A gramática pelo nome que a injeção pede: a linguagem do bloco de
    /// código do markdown, o `<script>` do html.
    pub fn by_name(name: &str) -> Option<Self> {
        Some(match name.to_ascii_lowercase().as_str() {
            "bash" | "sh" | "shell" | "zsh" => Self::Bash,
            "c" | "h" => Self::C,
            "cpp" | "c++" | "cc" | "cxx" | "hpp" => Self::Cpp,
            "css" | "scss" => Self::Css,
            "dart" => Self::Dart,
            "go" | "golang" => Self::Go,
            "html" | "htm" | "xhtml" => Self::Html,
            "java" => Self::Java,
            "javascript" | "js" | "jsx" | "mjs" | "cjs" => Self::JavaScript,
            "json" | "jsonc" | "json5" => Self::Json,
            "kotlin" | "kt" | "kts" => Self::Kotlin,
            "markdown" | "md" => Self::Markdown,
            "markdown_inline" => Self::MarkdownInline,
            "python" | "py" => Self::Python,
            "rust" | "rs" => Self::Rust,
            "swift" => Self::Swift,
            "toml" => Self::Toml,
            "tsx" => Self::Tsx,
            "typescript" | "ts" | "mts" | "cts" => Self::TypeScript,
            "yaml" | "yml" => Self::Yaml,
            _ => return None,
        })
    }

    /// A gramática compilada. `None` quando a consulta não compila com ela
    /// (versão de ABI fora da faixa): a linguagem fica sem cores.
    pub fn compiled(self) -> Option<&'static Compiled> {
        static COMPILED: [OnceLock<Option<Compiled>>; ALL.len()] =
            [const { OnceLock::new() }; ALL.len()];
        COMPILED
            .get(self as usize)?
            .get_or_init(|| self.build())
            .as_ref()
    }

    fn build(self) -> Option<Compiled> {
        let q = self.queries();
        let compile = |source: &str| match Query::new(&q.language, source) {
            Ok(query) => Some(query),
            Err(error) => {
                crate::log!("syntax: a consulta de {self:?} não compilou: {error}");
                None
            }
        };
        let highlights = compile(&q.highlights)?;
        let kinds = highlights
            .capture_names()
            .iter()
            .map(|name| kind_of(name))
            .collect();
        let injections = if q.injections.is_empty() {
            None
        } else {
            Some(Injections::new(compile(&q.injections)?))
        };
        Some(Compiled {
            language: q.language,
            highlights,
            kinds,
            injections,
        })
    }

    fn queries(self) -> Queries {
        use tree_sitter_javascript as js;
        use tree_sitter_typescript as ts;
        let q = |language: Language, highlights: &str| Queries {
            language,
            highlights: highlights.to_owned(),
            injections: String::new(),
        };
        // As consultas que herdam de outra vêm depois dela: no mesmo nó, o
        // padrão mais abaixo vence.
        match self {
            Self::Bash => q(tree_sitter_bash::LANGUAGE.into(), tree_sitter_bash::HIGHLIGHT_QUERY),
            Self::C => q(tree_sitter_c::LANGUAGE.into(), tree_sitter_c::HIGHLIGHT_QUERY),
            Self::Cpp => q(
                tree_sitter_cpp::LANGUAGE.into(),
                &[tree_sitter_c::HIGHLIGHT_QUERY, tree_sitter_cpp::HIGHLIGHT_QUERY].concat(),
            ),
            Self::Css => q(
                tree_sitter_css::LANGUAGE.into(),
                &tag_attributes(tree_sitter_css::HIGHLIGHTS_QUERY),
            ),
            Self::Dart => q(
                    tree_sitter_dart::LANGUAGE.into(),
                    &[tree_sitter_dart::HIGHLIGHTS_QUERY, &caps("identifier")].concat(),
            ),
            Self::Go => q(
                tree_sitter_go::LANGUAGE.into(),
                &[tree_sitter_go::HIGHLIGHTS_QUERY, &caps("identifier")].concat(),
            ),
            Self::Html => Queries {
                injections: tree_sitter_html::INJECTIONS_QUERY.to_owned(),
                ..q(
                    tree_sitter_html::LANGUAGE.into(),
                    &tag_attributes(tree_sitter_html::HIGHLIGHTS_QUERY),
                )
            },
            Self::Java => q(tree_sitter_java::LANGUAGE.into(), tree_sitter_java::HIGHLIGHTS_QUERY),
            Self::JavaScript => Queries {
                injections: js::INJECTIONS_QUERY.to_owned(),
                ..q(
                    js::LANGUAGE.into(),
                    &[js::HIGHLIGHT_QUERY, &tag_attributes(js::JSX_HIGHLIGHT_QUERY), JS_PARAMS]
                        .concat(),
                )
            },
            Self::Json => q(tree_sitter_json::LANGUAGE.into(), tree_sitter_json::HIGHLIGHTS_QUERY),
            Self::Kotlin => q(tree_sitter_kotlin_ng::LANGUAGE.into(), KOTLIN),
            // O `inline` do bloco tem filhos (os delimitadores): sem
            // `include-children`, a gramática inline não os vê e não acha nada.
            Self::Markdown => Queries {
                highlights: markdown_block(),
                injections: tree_sitter_md::INJECTION_QUERY_BLOCK.replace(
                    "(#set! injection.language \"markdown_inline\"))",
                    "(#set! injection.language \"markdown_inline\")\n (#set! injection.include-children))",
                ),
                ..q(tree_sitter_md::LANGUAGE.into(), tree_sitter_md::HIGHLIGHT_QUERY_BLOCK)
            },
            Self::MarkdownInline => Queries {
                injections: tree_sitter_md::INJECTION_QUERY_INLINE.to_owned(),
                ..q(
                    tree_sitter_md::INLINE_LANGUAGE.into(),
                    tree_sitter_md::HIGHLIGHT_QUERY_INLINE,
                )
            },
            Self::Python => q(tree_sitter_python::LANGUAGE.into(), tree_sitter_python::HIGHLIGHTS_QUERY),
            Self::Rust => Queries {
                injections: tree_sitter_rust::INJECTIONS_QUERY.to_owned(),
                ..q(
                    tree_sitter_rust::LANGUAGE.into(),
                    &[
                        tree_sitter_rust::HIGHLIGHTS_QUERY,
                        RUST_NUMBERS,
                        &caps("identifier"),
                    ]
                    .concat(),
                )
            },
            Self::Swift => q(
                    tree_sitter_swift::LANGUAGE.into(),
                    &[tree_sitter_swift::HIGHLIGHTS_QUERY, &caps("simple_identifier")].concat(),
            ),
            Self::Toml => q(tree_sitter_toml_ng::LANGUAGE.into(), tree_sitter_toml_ng::HIGHLIGHTS_QUERY),
            Self::Tsx => q(
                    ts::LANGUAGE_TSX.into(),
                    &[
                        js::HIGHLIGHT_QUERY,
                        &tag_attributes(js::JSX_HIGHLIGHT_QUERY),
                        ts::HIGHLIGHTS_QUERY,
                        &caps("identifier"),
                    ]
                    .concat(),
            ),
            Self::TypeScript => q(
                    ts::LANGUAGE_TYPESCRIPT.into(),
                    &[js::HIGHLIGHT_QUERY, ts::HIGHLIGHTS_QUERY, &caps("identifier")].concat(),
            ),
            Self::Yaml => q(tree_sitter_yaml::LANGUAGE.into(), tree_sitter_yaml::HIGHLIGHTS_QUERY),
        }
    }
}

/// O bloco de código cercado fica sem a cor de texto literal: o
/// `(code_fence_content) @none` que a tirava do conteúdo, para a linguagem
/// injetada pintar, não desfaz a cor de fora no `tree-sitter-highlight`.
fn markdown_block() -> String {
    tree_sitter_md::HIGHLIGHT_QUERY_BLOCK
        .replace("  (fenced_code_block)\n", "")
        .replace("(code_fence_content) @none\n", "")
}

/// O `@attribute` do html, do jsx e do css é o atributo da tag; no resto (Rust, Dart,
/// Java) é a anotação, que o contrato pinta como macro.
fn tag_attributes(query: &str) -> String {
    query.replace("@attribute", "@tag.attribute")
}
