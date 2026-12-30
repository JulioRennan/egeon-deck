//! A mensagem que o agente ainda está escrevendo: chega em lotes de linhas
//! inteiras, e cada lote se fala na hora, sem esperar o fim do turno.
//!
//! [`Delta`] é a interface com os CLIs: a conversa não sabe de quem ele vem.
//! Cada jeito de contar o texto tem um adaptador que o produz: o gancho do
//! Claude Code (`egeon hook say`, aberto a qualquer CLI que chame um comando
//! com as linhas novas) e o ACP, por [`Writing`], para todo agente que o fale.
//! CLI sem nenhum dos dois é falado no fim do turno.

use std::collections::BTreeMap;

use serde::Deserialize;

use super::text::Reader;
use crate::features::dispatch::marker::stripping_markers;

/// Um lote de texto pronto para se falar: linhas ou frases inteiras.
#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
pub struct Delta {
    pub message: String,
    /// A posição do lote na mensagem: cada um vem de um processo, e dois podem
    /// se cruzar no caminho.
    pub index: u32,
    pub last: bool,
    pub text: String,
}

/// O adaptador de quem manda a mensagem em pedaços quaisquer, no meio da
/// palavra: junta até haver linha ou frase inteira.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Writing {
    message: String,
    sent: usize,
    index: u32,
    closed: bool,
}

impl Writing {
    /// `text` é a mensagem inteira até aqui. `None`: nada novo a falar.
    pub fn follow(&mut self, message: &str, text: &str, last: bool) -> Option<Delta> {
        if self.message != message {
            *self = Self {
                message: message.to_owned(),
                ..Self::default()
            };
        }
        if self.closed {
            return None;
        }
        let new = text.get(self.sent..)?;
        let ready = if last { new.len() } else { whole(new) };
        if ready == 0 && !last {
            return None;
        }
        let delta = Delta {
            message: self.message.clone(),
            index: self.index,
            last,
            text: new[..ready].to_owned(),
        };
        self.sent += ready;
        self.index += 1;
        self.closed = last;
        Some(delta)
    }
}

/// Até onde `text` tem só linhas e frases inteiras.
fn whole(text: &str) -> usize {
    let line = text.rfind('\n').map_or(0, |at| at + 1);
    let open = &text[line..];
    // Tabela só se reconhece pelo começo da linha: partida, o resto se falaria.
    if open.trim_start().starts_with('|') {
        return line;
    }
    let mut end = line;
    for (at, c) in open.char_indices() {
        if c.is_whitespace() && sentence(&open[..at]) {
            end = line + at + c.len_utf8();
        }
    }
    end
}

/// `text` acaba numa frase, e não em "1.", "Dr." ou no meio de um código,
/// link ou parêntese.
fn sentence(text: &str) -> bool {
    let word = text.rsplit(char::is_whitespace).next().unwrap_or(text);
    let ends = word.ends_with(['!', '?', '…'])
        || word
            .strip_suffix('.')
            .is_some_and(|w| w.chars().filter(|c| c.is_alphabetic()).count() > 2);
    let count = |c: char| text.matches(c).count();
    ends && count('`').is_multiple_of(2) && count('[') == count(']') && count('(') == count(')')
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Live {
    pub message: String,
    /// A fala que diz esta mensagem.
    pub utterance: Option<u64>,
    /// Nada mais vem.
    pub closed: bool,
    /// Você a cortou: o resto fica só na tela.
    pub muted: bool,
    /// Você já perguntou outra coisa.
    pub outdated: bool,
    raw: String,
    next: u32,
    early: BTreeMap<u32, Delta>,
    reader: Reader,
}

impl Live {
    pub fn new(message: &str) -> Self {
        Self {
            message: message.to_owned(),
            ..Self::default()
        }
    }

    /// O que já se pode falar com este lote.
    pub fn read(&mut self, delta: Delta) -> Vec<String> {
        let mut pieces = Vec::new();
        self.early.insert(delta.index, delta);
        while let Some(delta) = self.early.remove(&self.next) {
            self.next += 1;
            self.closed |= delta.last;
            self.raw.push_str(&delta.text);
            pieces.extend(self.reader.read(&delta.text));
        }
        pieces
    }

    /// O texto até aqui.
    pub fn text(&self) -> String {
        stripping_markers(&self.raw)
    }

    /// `text`, a resposta inteira do turno, é esta mensagem (ou ela mais o
    /// fim que ainda não chegou).
    pub fn covers(&self, text: &str) -> bool {
        let ours = self.text();
        let mut ours = visible(&ours).peekable();
        let mut whole = visible(text);
        ours.peek().is_some() && ours.all(|c| whole.next() == Some(c))
    }

    /// O turno acabou antes de o fim da mensagem chegar: o que faltou dela.
    pub fn finish(&mut self, text: &str) -> Vec<String> {
        self.closed = true;
        let known = visible(&self.text()).count();
        let rest = text
            .char_indices()
            .filter(|(_, c)| !c.is_whitespace())
            .nth(known)
            .map_or("", |(at, _)| &text[at..]);
        self.reader.read(rest)
    }
}

fn visible(text: &str) -> impl Iterator<Item = char> + '_ {
    text.chars().filter(|c| !c.is_whitespace())
}

#[cfg(test)]
mod tests {
    use super::super::text::pieces;
    use super::*;

    fn delta(index: u32, last: bool, text: &str) -> Delta {
        Delta {
            message: "m".into(),
            index,
            last,
            text: text.into(),
        }
    }

    #[test]
    fn lote_adiantado_espera_o_anterior() {
        let mut live = Live::new("m");
        assert!(live.read(delta(1, true, "Dois.\n[[ED:ok]]")).is_empty());
        assert!(!live.closed);
        assert_eq!(live.read(delta(0, false, "Um.\n")), ["Um.", "Dois."]);
        assert!(live.closed);
        assert!(live.covers("Um.\nDois."));
        assert!(!live.covers("Outra coisa."));
    }

    #[test]
    fn bloco_de_codigo_partido_entre_lotes_nao_se_fala() {
        let mut live = Live::new("m");
        assert_eq!(
            live.read(delta(0, false, "Assim:\n```rust\n")),
            ["Assim. Os detalhes estão na tela."]
        );
        assert!(live.read(delta(1, false, "fn main() {}\n")).is_empty());
        assert_eq!(live.read(delta(2, true, "```\nFim.")), ["Fim."]);
    }

    /// Tudo o que se falaria de `text` chegando em pedaços de `size` letras.
    fn typed(text: &str, size: usize) -> Vec<String> {
        let (mut writing, mut live) = (Writing::default(), Live::new("m"));
        let chars: Vec<char> = text.chars().collect();
        let mut said = Vec::new();
        for end in (size..chars.len()).step_by(size) {
            let so_far: String = chars[..end].iter().collect();
            if let Some(delta) = writing.follow("m", &so_far, false) {
                said.extend(live.read(delta));
            }
        }
        said.extend(live.read(writing.follow("m", text, true).unwrap()));
        assert_eq!(writing.follow("m", text, true), None, "fecha uma vez só");
        assert!(live.closed && live.covers(&stripping_markers(text)));
        said
    }

    #[test]
    fn pedaco_solto_vira_frase_inteira() {
        for size in 1..12 {
            assert_eq!(
                typed(
                    "Vou olhar. Está no lib.rs, versão 3.5 do Dr. Zé!\nFim\n[[ED:ok]]",
                    size
                )
                .join(" "),
                pieces("Vou olhar. Está no lib.rs, versão 3.5 do Dr. Zé!\nFim").join(" "),
                "de {size} em {size}"
            );
        }
        let mut writing = Writing::default();
        assert_eq!(writing.follow("m", "Vou olhar.", false), None);
        let first = writing.follow("m", "Vou olhar. Es", false).unwrap();
        assert_eq!((first.index, first.text.as_str()), (0, "Vou olhar. "));
        let other = writing.follow("n", "Achei. E", false).unwrap();
        assert_eq!((other.index, other.text.as_str()), (0, "Achei. "));
    }

    #[test]
    fn codigo_tabela_e_link_nao_se_partem() {
        let text = "Assim:\n```rust\n// Um teste. Dois testes.\nlet a = 1;\n```\n\
                    | Um caso. | Outro caso. |\n|---|---|\n\
                    Rode `cargo test. Ou nada` e veja [a página. Toda](https://x.y).";
        for size in 1..12 {
            assert_eq!(
                typed(text, size).join(" "),
                pieces(text).join(" "),
                "de {size} em {size}"
            );
        }
    }

    #[test]
    fn o_fim_que_nao_chegou_sai_da_resposta_inteira() {
        let mut live = Live::new("m");
        assert!(!live.covers("Um."), "nada chegou ainda");
        live.read(delta(0, false, "Um é assim.\n"));
        assert!(live.covers("Um é assim.\n\nDois também."));
        assert_eq!(live.finish("Um é assim.\n\nDois também."), ["Dois também."]);
    }
}
