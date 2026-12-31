//! O Duo na tela: o menu, a conversa e as tarefas dele. O tópico é `duos`.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

pub use crate::features::duo::errand::ErrandState;
use crate::features::duo::model::default_limit;
use crate::features::duo::routine::{OnFind, Run, Source, When};
pub use crate::features::duo::talk::Speaker;
use crate::protocol::org::{LinkView, TemplateCard};

/// O estado inteiro, a cada mudança.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct DuosState {
    /// os Duos, na ordem do menu
    pub duos: Vec<DuoView>,
    /// as bancadas que algum deles alcança, com quem está nelas
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub benches: Vec<DuoBench>,
}

/// Uma bancada na tela do Duo: o desenho dela e quem faz o quê agora.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct DuoBench {
    /// id da bancada
    pub workbench: String,
    /// os agentes e os terminais, no lugar que têm no canvas
    pub cards: Vec<TemplateCard>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub links: Vec<LinkView>,
    /// ids dos agentes que trabalham agora
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub working: Vec<String>,
    /// ids dos que esperam você
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub asking: Vec<String>,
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
    /// o que você disse na conversa e ele segue sempre
    pub memory: Vec<DuoFact>,
    /// o que ele olha sozinho, na hora marcada
    pub routines: Vec<DuoRoutine>,
    /// os recados a bancadas fora de tarefa que a conversa cita
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub errands: Vec<DuoErrand>,
    /// o resultado aberto ao lado da conversa
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub showing: Option<DuoShowing>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoShowState {
    /// O site não estava no ar, e está subindo.
    Rising,
    Open,
    Failed,
}

/// O resultado de uma tarefa ao lado da conversa. O que abrir está em `result`
/// da tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoShowing {
    /// id da tarefa
    pub task: String,
    pub state: DuoShowState,
    /// por que não abriu
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub why: Option<String>,
}

/// Um recado que ele mandou a uma bancada, e o que voltou.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoErrand {
    pub id: u32,
    /// quando, em ms
    pub at: u64,
    /// id da bancada
    pub workbench: String,
    /// o nome da bancada quando ele mandou: ela pode não existir mais
    pub bench: String,
    /// o agente
    pub node: String,
    pub text: String,
    pub state: ErrandState,
    /// a resposta, ou por que ela não vem
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub back: Option<String>,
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
    /// ids dos workspaces dados inteiros: o projeto que entrar neles depois
    /// também é dele; sem isto, os que têm todos os projetos marcados
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workspaces: Option<Vec<String>>,
    /// a pasta da conta do Claude; sem isto, a conta padrão
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    /// sem isto, o padrão do CLI
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    /// sem isto, o padrão do CLI
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
    /// quantas bancadas trabalham ao mesmo tempo; 0 é sem limite
    #[serde(default = "default_limit")]
    pub limit: u32,
    /// o modelo das rotinas; sem isto, o mesmo da conversa
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub routine_model: Option<String>,
    /// o modelo do maestro das bancadas que ele abrir; sem isto, o mesmo da
    /// conversa
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub maestro_model: Option<String>,
    /// como ele fala com você
    #[serde(default)]
    pub tone: DuoTone,
}

/// O jeito de falar com você.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoTone {
    #[default]
    Direct,
    Warm,
    Formal,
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
    /// A bancada está com ele, sem pedido.
    Standby,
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
    /// Você deu o sim, e ela está indo para a principal do servidor.
    Landing,
    Merged,
    /// Concluída sem ir para a principal: o que ela fez fica guardado.
    Done,
    Dropped,
}

/// Por que a tarefa ainda não começou.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoWaitReason {
    /// Você mandou parar tudo.
    Held,
    /// Precisa do que `tasks` vão pôr na principal.
    After,
    /// Todas as vagas estão ocupadas.
    Full,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoWait {
    pub why: DuoWaitReason,
    /// ids das tarefas que ela espera
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub tasks: Vec<String>,
}

/// Por que ninguém trabalha numa tarefa que devia andar.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoPause {
    /// Os agentes pararam.
    Stopped,
    /// A bancada espera o Duo decidir ou responder.
    Deciding,
    /// Um pedido ou uma pergunta está aberta na tela de um agente.
    Asking,
    /// O serviço do modelo falhou.
    Failed,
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
    /// na fila: o que a segura
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub waits: Option<DuoWait>,
    /// ninguém trabalha nela agora, e nenhum item está em andamento
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub pause: Option<DuoPause>,
    /// já estava pronta, e agora traz o que entrou na base para ser conferida
    /// de novo
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub updating: bool,
    /// itens conferidos, ou que você aceitou como estão
    pub done: usize,
    /// itens da lista
    pub total: usize,
    pub items: Vec<DuoItem>,
    /// id da bancada; some quando ela foi apagada
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub branch: Option<String>,
    /// para onde vai o merge
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub base: Option<String>,
    /// o pull request que a leva para lá, ou por onde ela entrou
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub link: Option<String>,
    /// trabalha direto na pasta do projeto: o seu sim manda fazer o commit, e
    /// não há merge
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub in_place: bool,
    /// plano, pesquisa, design ou protótipo: não vai para a principal, e não
    /// pede o seu sim
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub apart: bool,
    /// a bancada continua com ele depois deste pedido
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub stays: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub delivery: Option<DuoDelivery>,
    /// o que abrir para ver o que ela fez; na concluída fora da principal,
    /// continua aqui
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub result: Option<DuoResult>,
    /// pronta: o que você pode conferir antes do seu sim, se quiser
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub checks: Vec<DuoCheck>,
    /// entrou, e a bancada dela não foi apagada: o que só existe nela
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub kept: Option<String>,
    /// a pergunta que espera você
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub question: Option<String>,
    /// por que parou, ou por que o merge não saiu
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub notice: Option<String>,
    /// quando foi pedida, em ms
    pub created_at: u64,
    /// quando terminou, em ms
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub closed_at: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoResult {
    /// a aba, como o editor a chama: o endereço de uma página deste computador,
    /// ou um arquivo da bancada (`preview:` na frente quando abre desenhado)
    pub tab: String,
    /// é uma página
    pub web: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoCheck {
    pub text: String,
    /// você marcou
    pub seen: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DuoItemState {
    Pending,
    Doing,
    /// O maestro diz que fez; falta conferir.
    Claimed,
    Verified,
    /// Você aceitou como está, sem prova.
    Waived,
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
    /// vazio quando a fala é só o cartão ou só fotos
    pub text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub card: Option<DuoCard>,
    /// as fotos que foram junto, em caminho absoluto
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub images: Vec<String>,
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
    /// id do recado
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub errand: Option<u32>,
    /// ids das bancadas
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub benches: Vec<String>,
    /// o nome da bancada quando ele falou dela
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// o número na memória; se não está em `memory`, já saiu dela
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub fact: Option<u32>,
    /// as palavras guardadas na memória
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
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
    /// A bancada da tarefa que entrou ficou, e o porquê está em `kept` dela.
    Kept,
    /// O que uma rotina achou, ou a rotina que nasceu na conversa.
    Routine,
    /// Um recado a uma bancada, e o que voltou.
    Errand,
    /// As bancadas de que ele fala.
    Benches,
    /// Remover uma bancada: o botão é seu.
    Remove,
    /// O que ele guardou na memória, ou tirou dela.
    Memory,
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
    /// pode vir vazio, se houver foto
    pub text: String,
    /// fotos, em caminho absoluto: PNG, JPG, GIF, WebP ou HEIC, até 10; o Duo
    /// guarda uma cópia
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub images: Vec<String>,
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
    /// Levar para a principal: por um merge aqui, ou pela bancada quando a
    /// principal fica num servidor.
    Merge,
    /// O merge já foi feito por fora.
    Merged,
    /// Apagar a bancada que ficou, com o que só existe nela.
    Clear,
    /// Tirar do histórico a que já terminou.
    Hide,
    /// Pôr de volta no histórico.
    Unhide,
}

/// `duo_task`: o que você decide numa tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoTaskMove {
    /// id do Duo
    pub duo: String,
    /// id da tarefa
    pub task: String,
    /// take_over, hand_back, hand_back_done, retry, drop, merge, merged, clear,
    /// hide ou unhide
    pub action: DuoMove,
}

/// `duo_show`: abrir o resultado de uma tarefa ao lado da conversa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoShow {
    /// id do Duo
    pub duo: String,
    /// id da tarefa; sem isto, fecha o que está aberto
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub task: Option<String>,
}

/// `duo_check`: marcar um dos pontos a conferir.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoCheckMark {
    /// id do Duo
    pub duo: String,
    /// id da tarefa
    pub task: String,
    /// a posição em `checks`, a partir de 0
    pub check: usize,
    /// marcado ou não
    pub seen: bool,
}

/// `duo_history`: o que aconteceu numa tarefa.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoHistoryOf {
    /// id do Duo
    pub duo: String,
    /// id da tarefa
    pub task: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoHappened {
    /// quando, em ms
    pub at: u64,
    pub text: String,
}

/// O que `duo_history` devolve.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoHistory {
    /// do mais antigo para o mais novo
    pub entries: Vec<DuoHappened>,
}

/// `duo_adopt`: deixar uma bancada que já existe com ele. Nada nela para.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoAdopt {
    /// id do Duo
    pub duo: String,
    /// id da bancada, de um projeto dele
    pub workbench: String,
}

/// `duo_forget`: tirar algo da memória, ou pôr de volta.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DuoForget {
    /// id do Duo
    pub duo: String,
    /// o número na memória
    pub fact: u32,
    /// põe de volta o que saiu
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub back: bool,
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
