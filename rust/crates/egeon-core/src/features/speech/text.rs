//! Do markdown da resposta ao que se fala. Código, tabela, caminho e link
//! ficam só na tela: lidos, viram ruído.

use std::sync::LazyLock;

use regex::{Captures, Regex};

use super::numbers::spell;
use crate::features::chat::model::{ChatPart, ChatTurn};
use crate::features::dispatch::marker::{Marker, stripping_markers};

/// O tamanho de um pedaço mandado à síntese: o modelo se perde em texto longo,
/// e o primeiro som sai antes com um primeiro pedaço curto.
const PIECE: usize = 220;
/// Dito uma vez, no lugar do primeiro bloco que ficou de fora.
const ON_SCREEN: &str = "Os detalhes estão na tela.";

// Literais fixos: os testes daqui cairiam se um não compilasse.
static LINK: LazyLock<Option<Regex>> =
    LazyLock::new(|| Regex::new(r"!?\[([^\]]*)\]\([^)]*\)").ok());
static URL: LazyLock<Option<Regex>> = LazyLock::new(|| Regex::new(r"<?https?://[^\s>)]+>?").ok());
static CODE: LazyLock<Option<Regex>> = LazyLock::new(|| Regex::new(r"`+([^`]+)`+").ok());
/// Caminho solto no texto: ao menos uma barra e uma extensão, ou começo de
/// caminho. "e/ou" não é caminho.
static PATH: LazyLock<Option<Regex>> = LazyLock::new(|| {
    Regex::new(r"(?:~|\.{1,2})?/?(?:[\w.@-]+/)+[\w@-]+\.\w+(?::\d+)?|(?:~|\.{1,2})/[\w./@-]+").ok()
});

/// O que o turno diz em voz alta: a última fala dele. `None` quando não há o
/// que falar, ou quando ele só parou para esperar trabalho em segundo plano.
pub fn said(turn: &ChatTurn) -> Option<String> {
    if turn.end == Some(Marker::Wait) {
        return None;
    }
    let last = turn.parts.iter().rev().find_map(|part| match part {
        ChatPart::Text(text) => {
            let text = stripping_markers(text);
            (!text.is_empty()).then_some(text)
        }
        ChatPart::Step(_) | ChatPart::Answer(_) => None,
    });
    last.or_else(|| Some(stripping_markers(&turn.reply_text)).filter(|t| !t.is_empty()))
}

/// Os pedaços a falar, na ordem.
pub fn pieces(markdown: &str) -> Vec<String> {
    Reader::default().read(markdown)
}

/// Quem lê uma mensagem que chega às linhas: lembra se está dentro de um bloco
/// de código e se já disse que há algo na tela.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Reader {
    fence: bool,
    hidden: bool,
}

impl Reader {
    /// `lines` são linhas inteiras, na ordem.
    pub fn read(&mut self, lines: &str) -> Vec<String> {
        let mut sentences = Vec::new();
        for line in stripping_markers(lines).lines() {
            let line = line.trim();
            let mark = line.starts_with("```") || line.starts_with("~~~");
            if mark {
                self.fence = !self.fence;
            } else if self.fence {
                continue;
            }
            if mark || line.starts_with('|') {
                if !std::mem::replace(&mut self.hidden, true) {
                    sentences.push(ON_SCREEN.to_owned());
                }
                continue;
            }
            let line = line_text(line);
            if line.chars().any(char::is_alphanumeric) {
                split(&closed(&line), &mut sentences);
            }
        }
        join(sentences)
    }
}

fn replace(regex: &LazyLock<Option<Regex>>, text: &str, with: impl Fn(&str) -> String) -> String {
    let Some(regex) = regex.as_ref() else {
        return text.to_owned();
    };
    regex
        .replace_all(text, |c: &Captures| {
            with(c.get(1).or_else(|| c.get(0)).map_or("", |m| m.as_str()))
        })
        .into_owned()
}

/// O nome do arquivo sem a pasta e a extensão, legível.
fn file_name(path: &str) -> String {
    let name = path
        .trim_end_matches('/')
        .rsplit('/')
        .next()
        .unwrap_or(path);
    let stem = name.split_once('.').map_or(name, |(stem, _)| stem);
    readable(if stem.is_empty() { name } else { stem })
}

fn readable(word: &str) -> String {
    word.replace(['_', '-', '.', ':', '/'], " ")
        .trim()
        .to_owned()
}

pub(super) fn line_text(line: &str) -> String {
    let line = line.trim_start_matches(['#', '>']).trim_start();
    let line = ["- ", "* ", "+ ", "- [ ] ", "- [x] "]
        .iter()
        .rev()
        .find_map(|bullet| line.strip_prefix(bullet))
        .unwrap_or(line);
    let text = replace(&LINK, line, str::to_owned);
    let text = replace(&URL, &text, |_| "o link na tela".to_owned());
    let text = replace(&CODE, &text, |code| {
        let code = code.trim();
        if code.contains(char::is_whitespace) || code.chars().count() > 40 {
            "o trecho na tela".to_owned()
        } else if code.contains('/') {
            file_name(code)
        } else {
            readable(code)
        }
    });
    let text = replace(&PATH, &text, file_name);
    let text = text.replace("**", "").replace("__", "");
    let text = text
        .replace('→', ", ")
        .replace(" × ", " por ")
        .replace('×', " vezes")
        .replace('%', " por cento")
        .replace('~', "cerca de ")
        .replace(" & ", " e ")
        .replace('/', " ");
    let text = spell(&text);
    let kept: String = text
        .chars()
        .filter(|c| c.is_alphanumeric() || c.is_whitespace() || ".,;:!?…-()'’\"“”".contains(*c))
        .map(|c| if "()\"“”".contains(c) { ' ' } else { c })
        .collect();
    let mut out = String::new();
    for word in kept.split_whitespace() {
        if !out.is_empty() && !word.starts_with([',', '.', ';', ':', '!', '?']) {
            out.push(' ');
        }
        out.push_str(word);
    }
    out
}

/// Título e item de lista não têm ponto, e sem ele a voz emenda um no outro.
fn closed(line: &str) -> String {
    let line = line.trim_end_matches([':', ';', ',', '-', ' ']);
    if line.ends_with(['.', '!', '?', '…']) {
        line.to_owned()
    } else {
        format!("{line}.")
    }
}

/// Em frases; a que passar de [`PIECE`] quebra na vírgula ou no espaço.
fn split(text: &str, out: &mut Vec<String>) {
    let mut current = String::new();
    for word in text.split(' ') {
        let full = current.chars().count() + word.chars().count() >= PIECE;
        if full && !current.is_empty() {
            out.push(std::mem::take(&mut current));
        }
        if !current.is_empty() {
            current.push(' ');
        }
        current.push_str(word);
        let ends = word.ends_with(['.', '!', '?', '…']);
        let pause = word.ends_with([',', ';', ':']) && current.chars().count() > PIECE * 2 / 3;
        if ends || pause {
            out.push(std::mem::take(&mut current));
        }
    }
    if !current.is_empty() {
        out.push(current);
    }
}

/// Frase curta sozinha sai com entonação ruim: junta até encher o pedaço. A
/// primeira vai como está, para o som começar logo.
fn join(sentences: Vec<String>) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for sentence in sentences {
        let fits = |last: &String| last.chars().count() + sentence.chars().count() < PIECE;
        match out.last_mut().filter(|l| fits(l)) {
            Some(last) => {
                last.push(' ');
                last.push_str(&sentence);
            }
            None => out.push(sentence),
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use std::time::SystemTime;

    use super::*;
    use crate::features::chat::model::ChatStep;

    fn all(markdown: &str) -> String {
        pieces(markdown).join(" ")
    }

    #[test]
    fn codigo_e_tabela_ficam_na_tela() {
        let markdown =
            "Pronto.\n\n```rust\nfn main() {}\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nFim.";
        assert_eq!(all(markdown), "Pronto. Os detalhes estão na tela. Fim.");
    }

    #[test]
    fn markdown_link_e_caminho_viram_fala() {
        assert_eq!(
            all("## Feito\n- **Voz** por agente\n- Veja [a página](https://x.y/z)"),
            "Feito. Voz por agente. Veja a página."
        );
        assert_eq!(
            all("Mudei `docs/05-voz.md` e `main_loop`."),
            "Mudei zero cinco voz e main loop."
        );
        assert_eq!(
            all("Está em rust/src/lib.rs:20 e/ou aqui"),
            "Está em lib e ou aqui."
        );
        assert_eq!(all("Rode `cargo test --all`"), "Rode o trecho na tela.");
        assert_eq!(
            all("Abra https://a.b/c?d=1 agora"),
            "Abra o link na tela agora."
        );
    }

    #[test]
    fn marcador_e_simbolo_nao_se_falam() {
        assert_eq!(all("Subiu 20% ✅\n\n[[ED:ok]]"), "Subiu vinte por cento.");
        assert!(pieces("[[ED:ok]]").is_empty());
        assert!(pieces("---\n✅").is_empty());
    }

    #[test]
    fn pedaco_nao_passa_do_teto() {
        let long = "palavra ".repeat(200);
        let pieces = pieces(&long);
        assert!(pieces.len() > 5);
        assert!(
            pieces.iter().all(|p| p.chars().count() <= PIECE),
            "{pieces:?}"
        );
    }

    #[test]
    fn fala_so_a_ultima_prosa_do_turno() {
        let mut turn = ChatTurn::new("t", "oi", SystemTime::UNIX_EPOCH, None);
        assert_eq!(said(&turn), None);
        turn.parts = vec![
            ChatPart::Text("Vou olhar.".into()),
            ChatPart::Step(ChatStep::new("$", "ls")),
            ChatPart::Text("Achei.\n[[ED:ok]]".into()),
        ];
        assert_eq!(said(&turn).as_deref(), Some("Achei."));
        turn.end = Some(Marker::Wait);
        assert_eq!(said(&turn), None, "parou para esperar: ainda não respondeu");
    }
}
