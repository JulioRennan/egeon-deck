//! O Duo na tela: o menu, a conversa e as tarefas dele. O tópico é `duos`.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::features::duo::routine::{OnFind, Run, Source, When};
pub use crate::features::duo::talk::Speaker;

/// O estado inteiro, a cada mudança.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuosState {
    /// os Duos; por enquanto, no máximo um
    pub duos: Vec<DuoView>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoView {
    #[serde(flatten)]
    pub profile: DuoProfile,
    /// o que ele está fazendo agora
    pub mood: DuoMood,
    /// o id da tarefa de que `mood` fala
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub about: Option<String>,
    /// você mandou parar tudo: nada novo começa até você mandar
    pub held: bool,
    /// escreve uma resposta para você neste momento
    pub thinking: bool,
    /// tarefas que esperam você
    pub waiting: usize,
    /// tarefas que esperam a vez
    pub queued: usize,
    /// da mais antiga para a mais nova
    pub tasks: Vec<DuoTask>,
    /// as últimas falas, da mais antiga para a mais nova
    pub lines: Vec<DuoLine>,
    /// o que ficou combinado
    pub memory: Vec<DuoFact>,
    /// o que ele olha sozinho, na hora marcada
    pub routines: Vec<DuoRoutine>,
}

/// A ficha: quem ele é, do que cuida e que agente usa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoProfile {
    /// vazio ao criar: o core escolhe
    #[serde(default)]
    pub id: String,
    pub name: String,
    /// o rosto, um id da lista da tela
    pub face: String,
    /// ids dos projetos de que ele cuida
    pub projects: Vec<String>,
    /// a pasta da conta do Claude; sem isto, a conta padrão
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    /// sem isto, o padrão do CLI
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    /// sem isto, o padrão do CLI
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
}

/// O que o Duo está fazendo. A tela escolhe a animação por aqui.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoMood {
    Idle,
    /// A lista de pronto está sendo montada.
    Listing,
    /// Abre a bancada ou chama o maestro.
    Calling,
    Following,
    Checking,
    /// Devolveu a entrega para corrigir.
    SendingBack,
    WaitingYou,
    /// Pronta, falta o seu sim.
    Delivered,
    Stuck,
}

/// Em que pé está a tarefa.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoTaskState {
    /// Espera a vez.
    Queued,
    /// A bancada está abrindo.
    Opening,
    Listing,
    Working,
    Checking,
    Fixing,
    /// Uma pergunta espera você.
    Asking,
    /// Você assumiu a bancada.
    WithYou,
    Blocked,
    /// Tudo conferido, falta o merge.
    Ready,
    Merged,
    Dropped,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoTask {
    pub id: String,
    pub title: String,
    /// o que você pediu, nas suas palavras
    pub request: String,
    /// id do projeto
    pub project: String,
    pub state: DuoTaskState,
    /// itens conferidos
    pub done: usize,
    /// itens da lista
    pub total: usize,
    pub items: Vec<DuoItem>,
    /// id da bancada
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub branch: Option<String>,
    /// para onde vai o merge
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub base: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub delivery: Option<DuoDelivery>,
    /// a pergunta que espera você
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub question: Option<String>,
    /// por que parou, ou por que o merge não saiu
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub notice: Option<String>,
    /// quando foi pedida, em ms
    pub created_at: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoItemState {
    Pending,
    Doing,
    /// O maestro diz que fez; falta conferir.
    Claimed,
    Verified,
    Removed,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoItem {
    pub id: String,
    pub text: String,
    pub state: DuoItemState,
    /// veio do maestro, que leu o código
    pub technical: bool,
    /// o que provou, ou por que saiu ou voltou
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoDelivery {
    pub commit: String,
    /// arquivos alterados
    pub files: u32,
    /// o que o maestro disse
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub summary: Option<String>,
    /// a revisão aprovou
    pub approved: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub review: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoLine {
    /// quando, em ms
    pub at: u64,
    pub by: Speaker,
    /// vazio quando a fala é só o cartão
    pub text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub card: Option<DuoCard>,
}

/// O que a fala mostra junto. O conteúdo sai da tarefa, que está sempre em dia.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoCard {
    pub kind: DuoCardKind,
    /// id da tarefa; sem isto, todas as abertas
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub task: Option<String>,
    /// id da rotina
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub routine: Option<String>,
    /// a rotina sugere uma tarefa e espera o seu sim
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub suggests: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoCardKind {
    Status,
    Task,
    Bench,
    Delivery,
    Question,
    Stuck,
    /// O que uma rotina achou, ou a rotina que nasceu na conversa.
    Routine,
}

/// O que você preenche numa rotina.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoRoutineForm {
    /// vazio: sai do pedido
    #[serde(default)]
    pub name: String,
    /// o que ela faz, nas suas palavras
    pub request: String,
    /// `daily`, `weekdays` e `mondays` com `at` ("08:00"), ou `every` com `minutes`
    pub when: When,
    /// o que ela pode ler: `workbenches` e `issues_and_prs`
    pub looks_at: Vec<Source>,
    /// se achar algo: `tell`, `suggest` ou `open_task`
    pub on_find: OnFind,
    /// sem novidade, avisa mesmo assim
    #[serde(default)]
    pub always_tell: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoRoutine {
    pub id: String,
    #[serde(flatten)]
    pub form: DuoRoutineForm,
    /// a próxima vez, em ms
    pub next_at: u64,
    /// parada por você, ou por três falhas seguidas
    pub paused: bool,
    /// roda neste momento
    pub running: bool,
    /// o que a última rodada disse
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last: Option<String>,
    /// as últimas rodadas, da mais antiga para a mais nova
    pub history: Vec<Run>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoFact {
    pub number: u32,
    pub text: String,
    /// quando, em ms
    pub at: u64,
}

/// `duo_create` e `duo_set`: a ficha inteira. Numa chave só dela, porque o
/// `id` solto da linha é o do pedido.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoForm {
    /// a ficha do Duo
    pub profile: DuoProfile,
}

/// `duo_say`: falar com ele.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoSay {
    /// id do Duo
    pub duo: String,
    pub text: String,
}

/// `duo_answer`: responder a pergunta de uma tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoAnswer {
    /// id do Duo
    pub duo: String,
    /// id da tarefa
    pub task: String,
    pub text: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoMove {
    /// Assumir a bancada.
    TakeOver,
    /// Devolver para ele continuar.
    HandBack,
    /// Devolver pronta, para ele conferir.
    HandBackDone,
    /// Tentar de novo a tarefa impedida.
    Retry,
    /// Encerrar sem merge.
    Drop,
    /// Fazer o merge na branch de onde a tarefa saiu.
    Merge,
    /// O merge já foi feito por fora.
    Merged,
}

/// `duo_task`: o que você decide numa tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoTaskMove {
    /// id do Duo
    pub duo: String,
    /// id da tarefa
    pub task: String,
    /// take_over, hand_back, hand_back_done, retry, drop, merge ou merged
    pub action: DuoMove,
}

/// `duo_forget`: tirar um combinado da memória.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoForget {
    /// id do Duo
    pub duo: String,
    /// o número do combinado
    pub fact: u32,
}

/// `duo_routine_save`: criar ou mudar uma rotina. `duo_routine_try` a roda uma
/// vez, sem guardar nada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoRoutineSave {
    /// id do Duo
    pub duo: String,
    /// id da rotina; sem isto, nasce uma nova
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub routine: Option<String>,
    /// o que ela faz
    pub form: DuoRoutineForm,
}

/// O que `duo_routine_try` achou.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoRoutineTried {
    /// achou algo que atende ao pedido
    pub found: bool,
    /// o que ela diria na conversa
    pub text: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoRoutineAction {
    Pause,
    Resume,
    /// Rodar agora, sem mexer na hora marcada.
    Run,
    Remove,
}

/// `duo_routine`: parar, religar, rodar agora ou tirar uma rotina.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoRoutineMove {
    /// id do Duo
    pub duo: String,
    /// id da rotina
    pub routine: String,
    /// pause, resume, run ou remove
    pub action: DuoRoutineAction,
}

/// `duo_remove`: dispensar o Duo.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoRef {
    /// id do Duo
    pub duo: String,
}
