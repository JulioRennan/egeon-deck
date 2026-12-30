//! O dicionário de pronúncia: a palavra que a voz erra, escrita como ela soa. Só
//! vale na fala. O motor não aceita fonema em português; reescrever é o jeito.

use std::path::Path;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use thiserror::Error;

use super::text::line_text;
use crate::features::json_file::{self, PersistError};

pub const FILE: &str = "voice-words.json";
const LONGEST: usize = 80;

/// O que já vem corrigido. Só entrou o que a transcrição entendeu melhor
/// reescrito; "deploy", "push" ou "framework" a voz já diz bem.
const FACTORY: [(&str, &str); 8] = [
    ("backend", "béquend"),
    ("cache", "quéche"),
    ("Claude", "clôud"),
    ("commit", "cômit"),
    ("Egeon", "Egêon"),
    ("feature", "fítcher"),
    ("JSON", "jêizon"),
    ("worktree", "uârk tri"),
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceWord {
    /// a palavra, como se escreve
    pub word: String,
    /// a palavra, como se fala
    pub spoken: String,
}

#[derive(Debug, Error, PartialEq, Eq)]
pub enum LexiconError {
    #[error("Escreva a palavra e como ela se fala")]
    Empty,
    #[error("\"{0}…\" é longo demais para o dicionário")]
    TooLong(String),
    #[error("\"{0}\" já está no dicionário")]
    Repeated(String),
    #[error("\"{0}\" não está no dicionário")]
    Unknown(String),
    #[error("A voz não lê símbolos: corrigir \"{0}\" mudaria outras palavras")]
    Symbol(String),
}

/// O arquivo.
#[derive(Serialize, Deserialize)]
struct Saved {
    #[serde(default = "allowed")]
    agents: bool,
    words: Vec<VoiceWord>,
}

fn allowed() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Lexicon {
    /// Os agentes também podem corrigir (`egeon pronounce`). Já vem ligado; só
    /// você muda.
    pub agents: bool,
    words: Vec<VoiceWord>,
    /// O que procurar no texto já pronto para a fala, em minúsculas, da mais
    /// longa à mais curta: "pull request" ganha de "pull".
    keys: Vec<(String, String)>,
}

impl Default for Lexicon {
    fn default() -> Self {
        let words = FACTORY
            .iter()
            .map(|(word, spoken)| VoiceWord {
                word: (*word).to_owned(),
                spoken: (*spoken).to_owned(),
            })
            .collect();
        Self::new(words).unwrap_or(Self {
            agents: true,
            words: Vec::new(),
            keys: Vec::new(),
        })
    }
}

fn tidy(text: &str) -> String {
    text.split_whitespace().collect::<Vec<_>>().join(" ")
}

impl Lexicon {
    pub fn new(words: Vec<VoiceWord>) -> Result<Self, LexiconError> {
        let mut kept: Vec<VoiceWord> = Vec::new();
        let mut keys: Vec<(String, String)> = Vec::new();
        for VoiceWord { word, spoken } in words {
            let (word, spoken) = (tidy(&word), tidy(&spoken));
            if word.is_empty() || !spoken.chars().any(char::is_alphanumeric) {
                return Err(LexiconError::Empty);
            }
            if let Some(long) = [&word, &spoken]
                .into_iter()
                .find(|t| t.chars().count() > LONGEST)
            {
                return Err(LexiconError::TooLong(long.chars().take(20).collect()));
            }
            // O texto passa pela mesma limpeza antes de chegar aqui.
            let key = line_text(&word).to_lowercase();
            let letters = key.chars().filter(|c| c.is_alphanumeric()).count();
            if letters == 0 || (letters == 1 && word.chars().count() > 1) {
                return Err(LexiconError::Symbol(word));
            }
            if keys.iter().any(|(k, _)| *k == key) {
                return Err(LexiconError::Repeated(word));
            }
            keys.push((key, spoken.clone()));
            kept.push(VoiceWord { word, spoken });
        }
        kept.sort_by_key(|w| w.word.to_lowercase());
        keys.sort_by_key(|(key, _)| std::cmp::Reverse(key.len()));
        Ok(Self {
            agents: true,
            words: kept,
            keys,
        })
    }

    /// Este dicionário com outras palavras.
    pub fn with(&self, words: Vec<VoiceWord>) -> Result<Self, LexiconError> {
        Ok(Self {
            agents: self.agents,
            ..Self::new(words)?
        })
    }

    /// Com `word` falada assim, no lugar do que valia para ela; sem `spoken`,
    /// ela sai do dicionário.
    pub fn fixed(&self, word: &str, spoken: Option<&str>) -> Result<Self, LexiconError> {
        let key = |text: &str| line_text(&tidy(text)).to_lowercase();
        let wanted = key(word);
        let mut words = self.words.clone();
        words.retain(|w| key(&w.word) != wanted);
        match spoken {
            Some(spoken) => words.push(VoiceWord {
                word: word.to_owned(),
                spoken: spoken.to_owned(),
            }),
            None if words.len() == self.words.len() => {
                return Err(LexiconError::Unknown(word.to_owned()));
            }
            None => {}
        }
        self.with(words)
    }

    /// Sem arquivo, ou com um que não se lê, vale o de fábrica.
    pub fn load(path: &Path) -> Self {
        json_file::read_bytes(path)
            .and_then(|bytes| json_file::parse::<Saved>(&bytes).ok())
            .and_then(|saved| {
                let lexicon = Self::new(saved.words).ok()?;
                Some(Self {
                    agents: saved.agents,
                    ..lexicon
                })
            })
            .unwrap_or_default()
    }

    pub fn save(&self, path: &Path) -> Result<(), PersistError> {
        json_file::write_pretty(
            path,
            &Saved {
                agents: self.agents,
                words: self.words.clone(),
            },
        )
    }

    pub fn words(&self) -> &[VoiceWord] {
        &self.words
    }

    /// `text` com as palavras do dicionário escritas como soam.
    pub fn apply(&self, text: &str) -> String {
        let mut out = String::with_capacity(text.len());
        let mut inside = false;
        let mut skip = 0;
        for (at, c) in text.char_indices() {
            if at < skip {
                continue;
            }
            let rest = &text[at..];
            let found = (!inside)
                .then(|| {
                    self.keys
                        .iter()
                        .find_map(|(key, spoken)| Some((starts(rest, key)?, spoken)))
                })
                .flatten();
            if let Some((len, spoken)) = found {
                out.push_str(spoken);
                skip = at + len;
                inside = true;
            } else {
                out.push(c);
                inside = c.is_alphanumeric();
            }
        }
        out
    }
}

/// Quanto de `text` é a palavra `key` inteira, sem ligar para maiúsculas.
fn starts(text: &str, key: &str) -> Option<usize> {
    let mut chars = text.char_indices();
    let mut key = key.chars().peekable();
    let mut end = 0;
    while key.peek().is_some() {
        let (at, c) = chars.next()?;
        for lower in c.to_lowercase() {
            if key.next() != Some(lower) {
                return None;
            }
        }
        end = at + c.len_utf8();
    }
    let next = text[end..].chars().next();
    next.is_none_or(|c| !c.is_alphanumeric()).then_some(end)
}

#[cfg(test)]
mod tests {
    use super::super::text::pieces;
    use super::*;

    fn lexicon(words: &[(&str, &str)]) -> Result<Lexicon, LexiconError> {
        Lexicon::new(
            words
                .iter()
                .map(|(word, spoken)| VoiceWord {
                    word: (*word).into(),
                    spoken: (*spoken).into(),
                })
                .collect(),
        )
    }

    #[test]
    fn troca_so_a_palavra_inteira_e_a_mais_longa() {
        let l = lexicon(&[
            ("pull", "pul"),
            ("pull  request", "pul riquést"),
            ("ação", "assão"),
        ])
        .unwrap();
        assert_eq!(
            l.apply("Pull request, PULL; pullover e reação. Ação!"),
            "pul riquést, pul; pullover e reação. assão!"
        );
        assert_eq!(l.apply(""), "");
    }

    #[test]
    fn casa_com_o_texto_ja_limpo_para_a_fala() {
        let l = lexicon(&[
            ("CI/CD", "cê i cê dê"),
            ("Node.js", "nôude"),
            ("GPT-4", "gepetê"),
        ]);
        let said = pieces("Rode o CI/CD com **Node.js** e GPT-4.").join(" ");
        assert_eq!(
            l.unwrap().apply(&said),
            "Rode o cê i cê dê com nôude e gepetê."
        );
    }

    #[test]
    fn recusa_o_que_nao_daria_certo() {
        let kind = |words: &[(&str, &str)]| lexicon(words).unwrap_err();
        assert_eq!(kind(&[("a b", " ")]), LexiconError::Empty);
        assert_eq!(
            kind(&[("C#", "cê charp")]),
            LexiconError::Symbol("C#".into())
        );
        assert_eq!(
            kind(&[("Bug", "bâg"), ("bug", "bug")]),
            LexiconError::Repeated("bug".into())
        );
        assert!(matches!(
            kind(&[("x", &"y".repeat(81))]),
            LexiconError::TooLong(_)
        ));
    }

    #[test]
    fn corrige_uma_palavra_sem_repetir_e_tira() {
        let mut l = lexicon(&[("cache", "késh"), ("bug", "bâg")]).unwrap();
        l.agents = false;
        let l = l.fixed("Cache", Some("quéche")).unwrap();
        assert_eq!(l.apply("cache e bug"), "quéche e bâg");
        let l = l.fixed("cache", None).unwrap();
        assert_eq!(l.apply("cache"), "cache");
        assert!(!l.agents, "a permissão não muda com as palavras");
        assert_eq!(
            l.fixed("cache", None).unwrap_err(),
            LexiconError::Unknown("cache".into())
        );
        assert_eq!(l.fixed("x", Some("")).unwrap_err(), LexiconError::Empty);
    }

    #[test]
    fn guarda_e_volta_ao_de_fabrica_sem_arquivo() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join(FILE);
        assert_eq!(Lexicon::load(&file).words().len(), FACTORY.len());
        assert!(Lexicon::load(&file).agents);
        let mut empty = lexicon(&[]).unwrap();
        empty.agents = false;
        empty.save(&file).unwrap();
        assert!(!Lexicon::load(&file).agents, "desligado por você");
        assert!(
            Lexicon::load(&file).words().is_empty(),
            "esvaziado por você"
        );
        std::fs::write(&file, "lixo").unwrap();
        assert_eq!(Lexicon::load(&file), Lexicon::default());
    }
}
