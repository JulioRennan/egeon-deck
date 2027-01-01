//! O que o Duo guarda em disco. Hora é em milissegundos desde 1970.

use serde::{Deserialize, Deserializer, Serialize};

use super::error::DuoError;
use crate::protocol::duo::DuoTone;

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
    /// Ids dos workspaces que você deu inteiros: o projeto que entrar neles
    /// depois também é dele (D38). `None` é a ficha de antes de isto existir.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workspaces: Option<Vec<String>>,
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
    /// Quantas bancadas trabalham ao mesmo tempo; 0 é sem limite (D14).
    #[serde(default = "default_limit")]
    pub limit: u32,
    /// O modelo das rotinas; sem isto, o dele.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub routine_model: Option<String>,
    /// O modelo do maestro das bancadas que ele abrir; sem isto, o dele.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub maestro_model: Option<String>,
    /// Como ele fala com você; os recados às bancadas não mudam (D47).
    #[serde(default)]
    pub tone: DuoTone,
}

impl Profile {
    /// Com que modelo ele roda agora: as rotinas podem ter um só delas.
    pub fn for_lane(mut self, routine: bool) -> Self {
        if let Some(model) = self.routine_model.clone().filter(|_| routine) {
            self.model = Some(model);
        }
        self
    }
}

pub fn default_limit() -> u32 {
    3
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum StepState {
    /// A bancada está aberta e com o Duo, sem pedido nenhum (D34).
    Standby,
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
    /// A bancada mexe nos itens: é onde um deles pode estar em andamento.
    pub fn is_making(self) -> bool {
        matches!(self, Self::Working | Self::Fixing)
    }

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
    /// Você aceitou como está, sem prova (D40).
    Waived,
    /// Saiu da lista, mas continua à vista com o motivo (D21).
    Removed,
}

impl ItemState {
    /// Conta como pronto: foi conferido, ou você aceitou como está (D19).
    pub fn is_done(self) -> bool {
        matches!(self, Self::Verified | Self::Waived)
    }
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

    /// Você aceitou como está. O que já tinha prova continua com ela.
    pub fn waive(&mut self) {
        if !matches!(self.state, ItemState::Verified | ItemState::Removed) {
            self.state = ItemState::Waived;
            self.proof = None;
            self.note = None;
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
    /// Mudou ou apagou código que o projeto já tinha.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub alters: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Review {
    pub by: String,
    pub commit: String,
    pub approved: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
}

/// O que você pode conferir com os próprios olhos antes do seu sim (D42).
/// Marcar é só para você se achar: não muda a conta da lista.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Check {
    pub text: String,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub seen: bool,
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
    /// As fotos que vão coladas antes do texto.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub photos: Vec<String>,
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
    /// O que abrir para ver o resultado: o endereço de uma página deste
    /// computador ou um arquivo da bancada (D41). Vale até outra entrega trazer
    /// outro.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub show: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub checks: Vec<Check>,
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
    /// Outra tarefa entrou na base depois desta entrega: o que está sendo
    /// conferido já não é o que vai entrar (D32).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub behind: bool,
    /// Está só trazendo o que entrou na base e sendo conferida de novo.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub catching_up: bool,
    /// Você aceitou o resultado como está: a próxima entrega só põe em commit o
    /// que já existe, e não volta para a revisão (D40).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub waived: bool,
    /// Quantas vezes você mandou tentar de novo.
    #[serde(default, skip_serializing_if = "is_zero")]
    pub tries: u32,
}

fn is_zero(count: &u32) -> bool {
    *count == 0
}

/// Um repositório da tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Place {
    /// A pasta do projeto.
    pub root: String,
    /// A worktree da tarefa.
    pub path: String,
    /// A principal: a branch da tarefa sai dela, e volta para ela (D39).
    pub base: String,
    /// A que vale é a do servidor, `origin/<base>`.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub remote: bool,
    /// Só na bancada que trabalha na própria pasta do projeto: como a pasta
    /// estava quando o pedido começou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub since: Option<Since>,
}

impl Place {
    /// A principal como o git a chama.
    pub fn tip(&self) -> String {
        if self.remote {
            format!("origin/{}", self.base)
        } else {
            self.base.clone()
        }
    }

    pub fn in_place(&self) -> bool {
        self.path == self.root
    }
}

/// O estado de uma pasta sem commit próprio para comparar.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Since {
    /// Um commit solto com o que já estava alterado, ou o último da branch.
    pub commit: String,
    /// Quantos arquivos novos o git ainda não conhecia.
    pub loose: usize,
}

/// Quem faz e quem confere, pelo id do nó. Na bancada que era sua, são os dela.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Cast {
    pub maestro: String,
    pub reviewer: String,
}

/// Onde a tarefa trabalha, depois de aberta a bancada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Site {
    /// O id da bancada: "tentar de novo" volta para ela.
    pub workbench: String,
    pub branch: String,
    /// A principal, para mostrar; a de cada repositório está em `places`.
    pub base: String,
    pub places: Vec<Place>,
    #[serde(default, skip_serializing_if = "Cast::is_ours")]
    pub cast: Cast,
}

impl Site {
    /// Trabalha direto na pasta do projeto: não há merge, e o seu sim manda
    /// fazer o commit (D36).
    pub fn in_place(&self) -> bool {
        self.places.iter().all(Place::in_place)
    }
}

/// De onde veio a bancada, e se ela fica com o Duo depois do merge.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Bond {
    /// Nasceu com a tarefa e termina com ela.
    #[default]
    Task,
    /// Ele a abriu em espera.
    Standing,
    /// Era sua, e você a deixou com ele (D35).
    Adopted,
}

impl Bond {
    pub fn stays(self) -> bool {
        self != Bond::Task
    }

    fn is_task(&self) -> bool {
        !self.stays()
    }
}

/// Você deu o sim, e a principal fica num servidor: a bancada leva a tarefa
/// para lá do jeito que o projeto faz (D39).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Landing {
    /// O recado que mandou a bancada levar.
    pub errand: u32,
    /// O pull request que ela deixou aberto, à espera de alguém.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub link: Option<String>,
}

impl Landing {
    /// A bancada ainda está nisso.
    pub fn is_going(&self) -> bool {
        self.link.is_none()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Outcome {
    Merged,
    /// Concluída sem ir para a principal: o que ela fez fica guardado (D50).
    Done,
    Abandoned,
}

/// Quem disse que a tarefa não vai para a principal (D50).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Apart {
    /// O Duo, ao abrir: plano, pesquisa, design ou protótipo. Se a entrega
    /// mexer no que o projeto já tinha, ela volta a pedir o seu sim.
    Duo,
    /// Você. Vale o que quer que ela tenha mudado.
    You,
}

/// A bancada que nasceu com a tarefa sai quando ela entra na principal (D43).
/// Sem isto, a tarefa terminou de outro jeito, ou antes de a regra existir, e a
/// bancada é sua.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", tag = "kind")]
pub enum Clearing {
    /// Falta apagar.
    Due,
    Gone,
    /// Ficou, porque há nela algo que não está na principal.
    Kept {
        why: String,
    },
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
    /// As fotos do pedido: a bancada e quem confere as recebem.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub photos: Vec<String>,
    /// O id do projeto.
    #[serde(default)]
    pub project: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub site: Option<Site>,
    #[serde(default, skip_serializing_if = "Bond::is_task")]
    pub bond: Bond,
    /// Não vai para a principal.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub apart: Option<Apart>,
    /// Por que o último merge não saiu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub merge_error: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub landing: Option<Landing>,
    pub created_at: u64,
    /// As tarefas que têm de entrar na principal antes de esta começar.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub after: Vec<DuoId>,
    pub steps: Vec<Step>,
    /// O plano já foi refeito uma vez para contornar uma etapa impedida.
    #[serde(default)]
    pub replanned: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub outcome: Option<Outcome>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub closed_at: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub clearing: Option<Clearing>,
    /// O pull request por onde ela entrou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub link: Option<String>,
    /// Você a tirou do histórico. O arquivo fica.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub hidden: bool,
}
