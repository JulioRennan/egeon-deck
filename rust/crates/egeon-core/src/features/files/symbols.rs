//! Os símbolos de um arquivo para o `#` do ⌘P: funções, classes, tipos e
//! constantes, por expressão regular por linguagem. Não é um parser: pega o
//! que está no começo da linha, que é onde se declara em quase todo código.

use std::sync::LazyLock;

use regex::Regex;

use crate::protocol::files::{Symbol, SymbolKind};

struct Rule {
    pattern: Regex,
    kind: SymbolKind,
    /// Indentado vira método (a função dentro da classe ou do `impl`).
    indented_is_method: bool,
}

fn rule(pattern: &str, kind: SymbolKind, indented_is_method: bool) -> Option<Rule> {
    // Os padrões são fixos e testados: um que não compila só some da lista.
    Regex::new(pattern).ok().map(|pattern| Rule {
        pattern,
        kind,
        indented_is_method,
    })
}

/// Palavras que abrem bloco e casariam com o padrão de método.
const KEYWORDS: &[&str] = &[
    "if", "for", "while", "switch", "catch", "return", "else", "do", "try", "new", "when", "match",
    "with", "await", "throw", "case", "super", "this",
];

fn rules(language: &str) -> &'static [Rule] {
    use SymbolKind::*;
    static RUST: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^(\s*)(?:pub(?:\([^)]*\))?\s+)?(?:const\s+)?(?:async\s+)?(?:unsafe\s+)?(?:extern\s+\S+\s+)?fn\s+(\w+)",
                Function,
                true,
            ),
            rule(
                r"^(\s*)(?:pub(?:\([^)]*\))?\s+)?(?:struct|enum|trait|type|union)\s+(\w+)",
                Type,
                false,
            ),
            rule(
                r"^(\s*)(?:pub(?:\([^)]*\))?\s+)?(?:const|static)\s+(?:mut\s+)?([A-Z_][A-Z0-9_]*)\s*:",
                Const,
                false,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static TS: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^()(?:export\s+)?(?:default\s+)?(?:declare\s+)?(?:async\s+)?function\s*\*?\s*(\w+)",
                Function,
                false,
            ),
            rule(
                r"^(\s*)(?:export\s+)?(?:default\s+)?(?:declare\s+)?(?:abstract\s+)?class\s+(\w+)",
                Class,
                false,
            ),
            rule(
                r"^()(?:export\s+)?(?:declare\s+)?(?:interface|type|enum)\s+(\w+)",
                Type,
                false,
            ),
            rule(
                r"^()(?:export\s+)?(?:const|let|var)\s+(\w+)\s*(?::[^=]+)?=\s*(?:async\s*)?(?:\([^)]*\)|\w+)\s*(?::[^=]+)?=>",
                Function,
                false,
            ),
            rule(r"^()(?:export\s+)?const\s+(\w+)", Const, false),
            rule(
                r"^(\s{1,4})(?:(?:public|private|protected|static|async|readonly|override|get|set)\s+)*\*?(\w+)\s*(?:<[^>]*>)?\([^)]*\)\s*(?::\s*[^{=;]+)?\{",
                Method,
                false,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static DART: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^()(?:abstract\s+|sealed\s+|base\s+|final\s+|interface\s+)*(?:class|mixin)\s+(\w+)",
                Class,
                false,
            ),
            rule(r"^()(?:enum|extension|typedef)\s+(\w+)", Type, false),
            rule(
                r"^()(?:const|final)\s+(?:[\w<>?,\s]+\s+)?(\w+)\s*=",
                Const,
                false,
            ),
            rule(
                r"^(\s{0,2})(?:static\s+|external\s+|@\w+\s+)*(?:[\w<>?,\[\]]+\s+)?(?:get\s+)?(\w+)\s*(?:<[^>]*>)?\([^;]*$",
                Function,
                true,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static PYTHON: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(r"^(\s*)(?:async\s+)?def\s+(\w+)", Function, true),
            rule(r"^(\s*)class\s+(\w+)", Class, false),
            rule(r"^()([A-Z][A-Z0-9_]*)\s*(?::[^=]+)?=", Const, false),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static GO: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(r"^(\s*)func\s+\([^)]*\)\s*(\w+)", Method, false),
            rule(r"^()func\s+(\w+)", Function, false),
            rule(r"^()type\s+(\w+)", Type, false),
            rule(r"^()(?:const|var)\s+(\w+)", Const, false),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static SWIFT: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^(\s*)(?:(?:public|private|fileprivate|internal|open|static|class|final|override|mutating|@\w+)\s+)*func\s+(\w+)",
                Function,
                true,
            ),
            rule(
                r"^(\s*)(?:(?:public|private|fileprivate|internal|open|final)\s+)*(?:class|struct|actor)\s+(\w+)",
                Class,
                false,
            ),
            rule(
                r"^(\s*)(?:(?:public|private|fileprivate|internal|open)\s+)*(?:enum|protocol|typealias|extension)\s+(\w+)",
                Type,
                false,
            ),
            rule(
                r"^()(?:(?:public|private|fileprivate|internal)\s+)*let\s+(\w+)",
                Const,
                false,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static KOTLIN: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^(\s*)(?:(?:public|private|internal|protected|override|suspend|inline|open|abstract|operator)\s+)*fun\s+(?:<[^>]*>\s*)?(?:\w+\.)?(\w+)",
                Function,
                true,
            ),
            rule(
                r"^(\s*)(?:(?:public|private|internal|data|sealed|abstract|open|enum|inner|value)\s+)*(?:class|object|interface)\s+(\w+)",
                Class,
                false,
            ),
            rule(r"^()(?:typealias)\s+(\w+)", Type, false),
            rule(r"^(\s*)(?:private\s+)?const\s+val\s+(\w+)", Const, false),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static JAVA: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^(\s*)(?:(?:public|private|protected|static|final|abstract|sealed)\s+)*(?:class|record)\s+(\w+)",
                Class,
                false,
            ),
            rule(
                r"^(\s*)(?:(?:public|private|protected|static)\s+)*(?:interface|enum|@interface)\s+(\w+)",
                Type,
                false,
            ),
            rule(
                r"^(\s*)(?:(?:public|private|protected|static|final)\s+)*static\s+final\s+[\w<>\[\]]+\s+([A-Z_][A-Z0-9_]*)\s*=",
                Const,
                false,
            ),
            rule(
                r"^(\s{1,4})(?:(?:public|private|protected|static|final|abstract|synchronized|native|default)\s+)*(?:<[^>]*>\s+)?[\w<>\[\],.?]+\s+(\w+)\s*\([^;]*$",
                Method,
                false,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static C: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"^()(?:typedef\s+)?(?:struct|union|enum)\s+(\w+)",
                Type,
                false,
            ),
            rule(r"^()(?:class)\s+(\w+)", Class, false),
            rule(r"^()#define\s+(\w+)", Const, false),
            rule(
                r"^()(?:static\s+|inline\s+|extern\s+|const\s+|unsigned\s+|virtual\s+)*[A-Za-z_][\w:<>,*&\s]*?[\s*&]+([A-Za-z_][\w:~]*)\s*\([^;]*$",
                Function,
                false,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static SHELL: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(r"^(\s*)function\s+([\w-]+)", Function, false),
            rule(r"^(\s*)([\w-]+)\s*\(\)\s*\{?", Function, false),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    static SQL: LazyLock<Vec<Rule>> = LazyLock::new(|| {
        [
            rule(
                r"(?i)^()create\s+(?:or\s+replace\s+)?(?:table|view|type)\s+(?:if\s+not\s+exists\s+)?([\w.]+)",
                Type,
                false,
            ),
            rule(
                r"(?i)^()create\s+(?:or\s+replace\s+)?(?:function|procedure)\s+([\w.]+)",
                Function,
                false,
            ),
        ]
        .into_iter()
        .flatten()
        .collect()
    });
    match language {
        "rust" => &RUST,
        "typescript" | "javascript" => &TS,
        "dart" => &DART,
        "python" => &PYTHON,
        "go" => &GO,
        "swift" => &SWIFT,
        "kotlin" => &KOTLIN,
        "java" => &JAVA,
        "c" | "cpp" => &C,
        "shell" => &SHELL,
        "sql" => &SQL,
        _ => &[],
    }
}

/// Os símbolos de `text`, na ordem do arquivo. Cada linha dá no máximo um,
/// menos no html, em que cada `id` conta.
pub fn symbols(language: &str, text: &str) -> Vec<Symbol> {
    match language {
        "markdown" => return headings(text),
        "css" => return selectors(text),
        "html" => return ids(text),
        _ => {}
    }
    let rules = rules(language);
    let mut out = Vec::new();
    for (index, line) in text.split('\n').enumerate() {
        let line = line.strip_suffix('\r').unwrap_or(line);
        let trimmed = line.trim_start();
        let comment = trimmed.starts_with("//")
            || trimmed.starts_with("/*")
            || trimmed.starts_with('*')
            || (trimmed.starts_with('#') && !matches!(language, "c" | "cpp"));
        let first = trimmed
            .split(|c: char| !c.is_alphanumeric() && c != '_')
            .next()
            .unwrap_or("");
        if comment || KEYWORDS.contains(&first) {
            continue;
        }
        for rule in rules {
            let Some(caps) = rule.pattern.captures(line) else {
                continue;
            };
            let Some(name) = caps.get(2).map(|m| m.as_str()) else {
                continue;
            };
            if KEYWORDS.contains(&name) {
                continue;
            }
            let indented = caps.get(1).is_some_and(|m| !m.as_str().is_empty());
            let kind = if rule.indented_is_method && indented {
                SymbolKind::Method
            } else {
                rule.kind
            };
            out.push(Symbol {
                name: name.to_owned(),
                kind,
                line: index + 1,
            });
            break;
        }
    }
    out
}

fn lines(text: &str) -> impl Iterator<Item = (usize, &str)> {
    text.split('\n')
        .enumerate()
        .map(|(i, l)| (i + 1, l.strip_suffix('\r').unwrap_or(l)))
}

/// Os títulos do markdown, sem os de dentro de bloco de código. Sem um tipo
/// próprio no contrato: `#` e `##` vão como `class`, os de baixo como
/// `function`, para o ⌘P mostrar a hierarquia com os ícones que tem.
fn headings(text: &str) -> Vec<Symbol> {
    let mut out = Vec::new();
    let mut fence: Option<&str> = None;
    for (line, raw) in lines(text) {
        let trimmed = raw.trim_start();
        if let Some(mark) = ["```", "~~~"].into_iter().find(|m| trimmed.starts_with(m)) {
            fence = match fence {
                Some(open) if open == mark => None,
                Some(open) => Some(open),
                None => Some(mark),
            };
            continue;
        }
        // Título é `#` no começo da linha (até 3 espaços), seguido de espaço.
        if fence.is_some() || raw.len() - trimmed.len() > 3 {
            continue;
        }
        let level = trimmed.chars().take_while(|c| *c == '#').count();
        let rest = &trimmed[level..];
        if !(1..=6).contains(&level) || !(rest.is_empty() || rest.starts_with([' ', '\t'])) {
            continue;
        }
        let name = rest.trim().trim_end_matches('#').trim_end();
        if name.is_empty() {
            continue;
        }
        out.push(Symbol {
            name: name.to_owned(),
            kind: if level <= 2 {
                SymbolKind::Class
            } else {
                SymbolKind::Function
            },
            line,
        });
    }
    out
}

/// Os seletores de topo do css (os que começam na coluna 0 e abrem bloco),
/// como `class`. As regras `@` (`@media`, `@keyframes`) ficam de fora.
fn selectors(text: &str) -> Vec<Symbol> {
    let mut out = Vec::new();
    let mut comment = false;
    for (line, raw) in lines(text) {
        if comment {
            comment = !raw.contains("*/");
            continue;
        }
        if raw.trim_start().starts_with("/*") {
            comment = !raw.contains("*/");
            continue;
        }
        let starts = raw
            .chars()
            .next()
            .is_some_and(|c| !c.is_whitespace() && !"@}/{".contains(c));
        let Some((head, _)) = raw.split_once('{').filter(|_| starts) else {
            continue;
        };
        let name = head.trim();
        if !name.is_empty() {
            out.push(Symbol {
                name: name.to_owned(),
                kind: SymbolKind::Class,
                line,
            });
        }
    }
    out
}

/// Os `id` do html, como `const`: são o que um link `#` acha na página.
fn ids(text: &str) -> Vec<Symbol> {
    static ID: LazyLock<Option<Regex>> =
        LazyLock::new(|| Regex::new(r#"(?i)<[a-z][^>]*?\sid\s*=\s*["']([^"']+)["']"#).ok());
    let Some(id) = ID.as_ref() else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for (line, raw) in lines(text) {
        for caps in id.captures_iter(raw) {
            if let Some(name) = caps.get(1) {
                out.push(Symbol {
                    name: name.as_str().to_owned(),
                    kind: SymbolKind::Const,
                    line,
                });
            }
        }
    }
    out
}
