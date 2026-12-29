//! As skills do Egeon (decisão 93): o nome, os vínculos que moram na bancada e
//! no nó, e o frontmatter do `SKILL.md`.

use std::collections::BTreeMap;
use std::fmt;

use serde::{Deserialize, Serialize};

/// O arquivo que o CLI procura dentro da pasta da skill.
pub const SKILL_FILE: &str = "SKILL.md";

/// As skills que o app escreve na config do usuário (ADR-054): já são do CLI,
/// e listá-las como importadas seria oferecer o que o Egeon mesmo instala.
pub const OWN_PUBLISHED: &[&str] = &["egeon", "egeon-maestro"];

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum SkillsError {
    #[error(
        "nome de skill inválido: {0:?} (minúsculas, dígitos e '-', começando por letra ou dígito, até 64)"
    )]
    Name(String),
    #[error("já existe uma skill '{0}'")]
    Exists(String),
    #[error("skill desconhecida '{0}'")]
    Unknown(String),
    #[error(
        "a skill '{0}' não se desliga aqui: na bancada só a global, a importada e a do repositório; no agente, também a da bancada"
    )]
    NotGlobal(String),
    #[error("caminho de arquivo inválido na skill: {0:?}")]
    FilePath(String),
    #[error("terminal shell não recebe skill")]
    Shell,
    #[error("o nó '{0}' não é um agente: só agente recebe skill")]
    NotAgent(String),
    #[error("nó desconhecido '{0}'")]
    UnknownNode(String),
    #[error("bancada desconhecida '{0}'")]
    UnknownWorkbench(String),
    #[error("não consegui gravar a skill: {0}")]
    Disk(String),
}

impl From<std::io::Error> for SkillsError {
    fn from(error: std::io::Error) -> Self {
        Self::Disk(error.to_string())
    }
}

/// O nome é a pasta e o comando `/nome` do CLI: a mesma regra dele.
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct SkillName(String);

impl SkillName {
    pub fn new(raw: impl Into<String>) -> Result<Self, SkillsError> {
        let raw = raw.into();
        let mut chars = raw.chars();
        let first_ok = chars
            .next()
            .is_some_and(|c| c.is_ascii_lowercase() || c.is_ascii_digit());
        let rest_ok = chars.all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-');
        if first_ok && rest_ok && raw.len() <= 64 {
            Ok(Self(raw))
        } else {
            Err(SkillsError::Name(raw))
        }
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Display for SkillName {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

/// Os vínculos de uma bancada ou de um nó: as skills somadas ali e as globais
/// desligadas ali. Ficam como texto: uma skill apagada à mão na biblioteca
/// não pode derrubar a leitura da bancada; o cálculo do que vale a ignora.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct SkillLinks {
    #[serde(default)]
    pub linked: Vec<String>,
    #[serde(default)]
    pub off: Vec<String>,
}

impl SkillLinks {
    pub fn is_empty(&self) -> bool {
        self.linked.is_empty() && self.off.is_empty()
    }

    /// Põe ou tira `name` de uma das listas. Devolve se mudou.
    pub fn set(list: &mut Vec<String>, name: &str, present: bool) -> bool {
        let has = list.iter().any(|n| n == name);
        match (present, has) {
            (true, false) => {
                list.push(name.to_owned());
                true
            }
            (false, true) => {
                list.retain(|n| n != name);
                true
            }
            _ => false,
        }
    }

    /// Troca `from` por `to` nas duas listas, sem repetir. Devolve se mudou.
    pub fn rename(&mut self, from: &str, to: &str) -> bool {
        let mut changed = false;
        for list in [&mut self.linked, &mut self.off] {
            if list.iter().any(|n| n == from) {
                list.retain(|n| n != from);
                if !list.iter().any(|n| n == to) {
                    list.push(to.to_owned());
                }
                changed = true;
            }
        }
        changed
    }

    /// Tira `name` das duas listas. Devolve se mudou.
    pub fn remove(&mut self, name: &str) -> bool {
        let a = Self::set(&mut self.linked, name, false);
        let b = Self::set(&mut self.off, name, false);
        a || b
    }
}

/// O item e a cor com que a skill aparece (decisão 120). O core só guarda: os
/// desenhos e as cores são da UI, que dá um automático a quem não tem.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct SkillLook {
    pub item: String,
    pub color: String,
}

/// O `library.json`: quais skills da biblioteca valem para todos, e o item e
/// a cor de quem tem.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct LibraryIndex {
    #[serde(default)]
    pub global: Vec<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub looks: BTreeMap<String, SkillLook>,
}

/// Um arquivo da skill, relativo à pasta dela.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct SkillFile {
    pub path: String,
    pub text: String,
}

/// O que o frontmatter diz e o texto depois dele.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Frontmatter {
    pub name: Option<String>,
    pub description: Option<String>,
    pub body: String,
}

/// O `SKILL.md` como o core grava: só `name` e `description` no frontmatter.
/// A descrição vai entre aspas duplas (JSON é YAML válido): dois-pontos ou
/// `#` no texto quebrariam o valor solto.
pub fn render_skill(name: &SkillName, description: &str, body: &str) -> String {
    let quoted = serde_json::to_string(description).unwrap_or_else(|_| "\"\"".to_owned());
    let body = body.trim_start_matches('\n');
    format!("---\nname: {name}\ndescription: {quoted}\n---\n\n{body}")
}

/// Lê o frontmatter de um `SKILL.md`, o nosso ou o de qualquer skill do
/// usuário. Sem um YAML inteiro: basta `name` e `description`, em linha,
/// entre aspas ou em bloco (`>` e `|`).
pub fn parse_skill(text: &str) -> Frontmatter {
    let text = text.strip_prefix('\u{feff}').unwrap_or(text);
    let plain = || Frontmatter {
        body: text.to_owned(),
        ..Frontmatter::default()
    };
    let mut offset = 0;
    let mut head: Vec<&str> = Vec::new();
    let mut closed = None;
    for (index, line) in text.split_inclusive('\n').enumerate() {
        offset += line.len();
        let bare = line.trim_end();
        if index == 0 {
            if bare != "---" {
                return plain();
            }
        } else if bare == "---" {
            closed = Some(offset);
            break;
        } else {
            head.push(line.trim_end_matches(['\n', '\r']));
        }
    }
    let Some(end) = closed else {
        return plain();
    };
    Frontmatter {
        name: field(&head, "name"),
        description: field(&head, "description"),
        body: text[end..].trim_start_matches(['\n', '\r']).to_owned(),
    }
}

fn field(head: &[&str], key: &str) -> Option<String> {
    let prefix = format!("{key}:");
    let at = head.iter().position(|l| l.starts_with(&prefix))?;
    let value = head[at][prefix.len()..].trim();
    if let Some(style) = value.chars().next().filter(|c| *c == '>' || *c == '|') {
        let block: Vec<&str> = head[at + 1..]
            .iter()
            .take_while(|l| l.is_empty() || l.starts_with(' ') || l.starts_with('\t'))
            .map(|l| l.trim())
            .collect();
        let joined = if style == '>' {
            block.join(" ")
        } else {
            block.join("\n")
        };
        return Some(joined.trim().to_owned());
    }
    if value.starts_with('"') {
        return Some(
            serde_json::from_str::<String>(value)
                .unwrap_or_else(|_| value.trim_matches('"').to_owned()),
        );
    }
    if let Some(inner) = value.strip_prefix('\'').and_then(|v| v.strip_suffix('\'')) {
        return Some(inner.replace("''", "'"));
    }
    Some(value.to_owned())
}

/// Caminho de arquivo da skill que pode ser gravado: relativo, sem `..`, sem
/// componente vazio. Barra é o separador do fio em qualquer sistema.
pub fn valid_file_path(path: &str) -> bool {
    !path.is_empty()
        && !path.starts_with('/')
        && !path.contains('\\')
        && !path.contains(':')
        && path
            .split('/')
            .all(|part| !part.is_empty() && part != "." && part != "..")
}
