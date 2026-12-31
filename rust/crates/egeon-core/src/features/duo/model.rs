//! O que o Duo guarda em disco. Hora é em milissegundos desde 1970.

use serde::{Deserialize, Deserializer, Serialize};

use super::error::DuoError;

/// Id que vira nome de pasta ou de arquivo: só minúsculas, números e hífen.
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize)]
#[serde(transparent)]
pub struct DuoId(String);

impl DuoId {
    pub fn new(raw: &str) -> Result<Self, DuoError> {
        let valid = !raw.is_empty()
            && raw.len() <= 64
            && !raw.starts_with('-')
            && raw
                .chars()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-');
        if valid {
            Ok(DuoId(raw.to_owned()))
        } else {
            Err(DuoError::BadId(raw.to_owned()))
        }
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl<'de> Deserialize<'de> for DuoId {
    fn deserialize<D: Deserializer<'de>>(de: D) -> Result<Self, D::Error> {
        let raw = String::deserialize(de)?;
        DuoId::new(&raw).map_err(serde::de::Error::custom)
    }
}

/// Quem é o Duo. O modelo nunca altera a ficha.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Profile {
    pub id: DuoId,
    pub name: String,
    #[serde(default)]
    pub face: String,
    /// Ids dos projetos de que ele cuida.
    #[serde(default)]
    pub projects: Vec<String>,
    /// A conta: a pasta de configuração do Claude Code.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
    /// A voz com que ele fala; sem isto, a de fábrica.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub voice: Option<String>,
    /// Você mandou parar tudo: nenhuma bancada nova até você mandar seguir.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub held: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum StepState {
    Queued,
    /// O maestro lê o código e completa a lista; ninguém altera nada.
    Listing,
    Working,
    Checking,
    Fixing,
    Accepted,
    Blocked,
    WithYou,
    Abandoned,
}

impl StepState {
    /// A bancada está com o Duo e alguém deve avançar.
    pub fn is_active(self) -> bool {
        matches!(
            self,
            Self::Listing | Self::Working | Self::Checking | Self::Fixing
        )
    }

    pub fn is_over(self) -> bool {
        matches!(self, Self::Accepted | Self::Abandoned)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Author {
    Duo,
    Maestro,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum ItemState {
    Pending,
    Doing,
    /// O maestro disse que fez; não conta até ser conferido (D19).
    Claimed,
    Verified,
    /// Saiu da lista, mas continua à vista com o motivo (D21).
    Removed,
}

/// A prova vale para um commit: se a entrega mudar, tem de ser conferida de novo.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Proof {
    pub what: String,
    pub commit: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Item {
    pub id: String,
    pub text: String,
    pub by: Author,
    pub state: ItemState,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub proof: Option<Proof>,
    /// Por que entrou depois, saiu ou voltou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
    /// Como conferir, segundo quem fez. É a palavra dele, não a prova.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub claim: Option<String>,
}

impl Item {
    pub fn new(id: &str, text: &str, by: Author) -> Self {
        Item {
            id: id.to_owned(),
            text: text.to_owned(),
            by,
            state: ItemState::Pending,
            proof: None,
            note: None,
            claim: None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Delivery {
    pub commit: String,
    /// Os nós que escreveram: nenhum deles revisa (D22).
    #[serde(default)]
    pub authors: Vec<String>,
    /// Entrega só de texto dispensa a leitura do código.
    pub touches_code: bool,
    /// Quantos arquivos mudaram desde a base.
    #[serde(default)]
    pub files: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub summary: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Review {
    pub by: String,
    pub commit: String,
    pub approved: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
}

/// Quem lê o recado, na bancada que o Duo abre.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Role {
    Maestro,
    Reviewer,
}

/// Um recado que a bancada ainda não começou a ler. Fica no disco até lá: a
/// fila de entrega do app vive só em memória (D5).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Letter {
    pub to: Role,
    pub text: String,
    /// Já está na fila do terminal. Não vai ao disco: reaberto o app, a fila
    /// não existe mais e o recado tem de sair de novo.
    #[serde(skip)]
    pub sent: bool,
}

/// Por que o Duo tem de decidir algo nesta etapa. Fica no disco para a decisão
/// não se perder com o app fechado.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", tag = "kind")]
pub enum Wake {
    /// O maestro completou a lista.
    Listed,
    /// A revisora julgou a entrega.
    Reviewed,
    /// O maestro parou sem entregar.
    Stopped { said: String },
    /// O maestro abriu uma pergunta na tela; `ask` é o pedido na mesa.
    Asked {
        ask: String,
        question: String,
        options: Vec<String>,
    },
}

/// Uma etapa: o trabalho de uma bancada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Step {
    pub id: String,
    pub title: String,
    /// Etapas que precisam estar aceitas antes desta.
    #[serde(default)]
    pub after: Vec<String>,
    pub state: StepState,
    /// O id da bancada, depois de criada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<String>,
    #[serde(default)]
    pub items: Vec<Item>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub delivery: Option<Delivery>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub review: Option<Review>,
    /// Devoluções da revisão.
    #[serde(default)]
    pub rounds: u32,
    /// Vezes seguidas que o prazo venceu sem avanço.
    #[serde(default)]
    pub stalls: u32,
    /// Último avanço: o prazo conta daqui, e não do começo da etapa (D7).
    pub progress_at: u64,
    /// Para onde volta quando você devolver.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub return_to: Option<StepState>,
    /// Foi o "para tudo" que a passou para você: "pode seguir" a devolve. A que
    /// você assumiu no botão continua sua.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub paused: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub blocked_by: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub letters: Vec<Letter>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub wake: Option<Wake>,
    /// A pergunta que só você responde. Enquanto ela espera, a etapa não segura
    /// a fila nem conta prazo (D1).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub question: Option<String>,
    /// Vezes seguidas que alguém parou sem avançar.
    #[serde(default)]
    pub nudges: u32,
}

/// Um repositório da tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Place {
    /// A pasta do projeto: é nela que o merge entra.
    pub root: String,
    /// A worktree da tarefa.
    pub path: String,
    /// A branch em que `root` estava, de onde a da tarefa saiu.
    pub base: String,
}

/// Onde a tarefa trabalha, depois de aberta a bancada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Site {
    /// O id da bancada: "tentar de novo" volta para ela.
    pub workbench: String,
    pub branch: String,
    /// A base, para mostrar; a de cada repositório está em `places`.
    pub base: String,
    pub places: Vec<Place>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Outcome {
    Merged,
    Abandoned,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Task {
    pub id: DuoId,
    pub title: String,
    /// O que você pediu, nas suas palavras.
    pub request: String,
    /// O recado do Duo para a bancada.
    #[serde(default)]
    pub brief: String,
    /// O id do projeto.
    #[serde(default)]
    pub project: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub site: Option<Site>,
    /// Por que o último merge não saiu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub merge_error: Option<String>,
    pub created_at: u64,
    pub steps: Vec<Step>,
    /// O plano já foi refeito uma vez para contornar uma etapa impedida.
    #[serde(default)]
    pub replanned: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub outcome: Option<Outcome>,
}
