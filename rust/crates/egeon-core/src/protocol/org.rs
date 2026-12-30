//! O contrato `/ui` de organização (decisão 24): a árvore de workspaces,
//! projetos e bancadas, os nós de cada bancada e os comandos que mexem
//! neles.
//!
//! Os tópicos mandam o estado inteiro do item na assinatura e a cada mudança,
//! sem delta: são listas pequenas. Comando que muda algo responde só
//! `{re, ok}` (e o id criado); o estado novo chega pelo tópico. A bancada é
//! sempre identificada pelo id, que é estável; o nome, renomeável, só entra
//! no endereço de dispatch.

use std::collections::BTreeMap;

use schemars::JsonSchema;
use serde::{Deserialize, Deserializer, Serialize};

use crate::commons::ids::{NodeId, ProjectId, WorkbenchId, WorkspaceId};
use crate::features::files::model::EditorLayout;
pub use crate::features::workbench::panels::{Panel, PanelsView};

/// Campo que pode vir ausente (não mexe), `null` (volta ao padrão) ou com
/// valor.
pub type Patch<T> = Option<Option<T>>;

fn patch<'de, D, T>(deserializer: D) -> Result<Patch<T>, D::Error>
where
    D: Deserializer<'de>,
    T: Deserialize<'de>,
{
    Option::<T>::deserialize(deserializer).map(Some)
}

// ---- Estado: tópico `workspaces` ----

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct WorkspacesState {
    pub workspaces: Vec<WorkspaceView>,
    /// Bancadas sem projeto conhecido; a barra as mostra em "Geral".
    pub orphans: Vec<WorkbenchId>,
    pub workbenches: Vec<WorkbenchView>,
    /// A lista "Ativas" da barra lateral.
    pub active: Vec<ActiveEntry>,
    /// O número do ícone do app (decisão 92); zero, sem número.
    #[serde(default)]
    pub badge: u32,
    /// As bancadas lado a lado na janela dividida, da esquerda para a
    /// direita (decisão 102); a em foco é a da frente. Vazia, uma bancada só.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub split: Vec<WorkbenchId>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct WorkspaceView {
    pub id: WorkspaceId,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub icon: Option<String>,
    pub collapsed: bool,
    /// A gaveta de projetos guardados está aberta.
    pub stored_open: bool,
    pub projects: Vec<ProjectView>,
    /// A soma das bancadas dos projetos, para a linha do grupo.
    #[serde(default)]
    pub activity: ActivityCounts,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ProjectView {
    pub id: ProjectId,
    pub name: String,
    pub path: String,
    /// A pasta do projeto existe em disco.
    pub exists: bool,
    pub collapsed: bool,
    /// Na gaveta.
    pub stored: bool,
    /// Presente só no multi-projeto: os projetos que ele junta.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub members: Option<Vec<ProjectId>>,
    /// As bancadas do projeto, na ordem da árvore.
    pub workbenches: Vec<WorkbenchId>,
    /// A soma das bancadas do projeto, para a linha do grupo.
    #[serde(default)]
    pub activity: ActivityCounts,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum ViewMode {
    #[default]
    Canvas,
    Chat,
    /// O editor de arquivos em tela inteira (decisão 94).
    Files,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct WorkbenchView {
    pub id: WorkbenchId,
    pub name: String,
    pub path: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub project: Option<ProjectId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub template: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    pub view: ViewMode,
    /// Posição na faixa de abas; ausente é bancada fechada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tab_order: Option<u32>,
    /// A aba da frente.
    pub tab_active: bool,
    /// A pasta da bancada existe em disco.
    pub exists: bool,
    /// Os terminais dela estão de pé (já foi aberta nesta sessão).
    pub live: bool,
    /// Sendo removida: o `worktree remove` ainda corre.
    pub removing: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
    pub activity: ActivityCounts,
    /// Quantos nós de agente: o "limpar" confirma com o número.
    pub agents: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub clock: Option<WorkbenchClock>,
    /// A cortina "sem acesso" (decisão 39): o macOS não deixa ler a pasta.
    /// Ausente, dá para ler.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub access: Option<AccessLock>,
    /// A cortina "um instante" (`BusyOverlay`): o passo demorado em curso —
    /// limpar ou remover. Ausente, nada em curso.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub busy: Option<String>,
    /// A faixa laranja do shell (`showBanner`): hoje, a cópia do que o git não
    /// versiona numa worktree nova.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub banner: Option<String>,
    /// O nome é automático: a IA do Egeon o dá no primeiro prompt e o revê
    /// conforme o trabalho anda.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub auto_name: bool,
    /// O layout do editor de arquivos, o mesmo do `files/<bancada>`: a casca
    /// sabe da barra lateral e das abas antes de assinar os arquivos. Ausente
    /// é o padrão.
    #[serde(
        default,
        with = "crate::protocol::files::layout_opt",
        skip_serializing_if = "Option::is_none"
    )]
    #[schemars(with = "Option<crate::protocol::files::LayoutWire>")]
    pub editor: Option<EditorLayout>,
    /// Os painéis da bancada (decisão 102), já resolvidos: a ordem inteira e
    /// os abertos nela, nunca vazio.
    pub panels: PanelsView,
}

/// Por que a bancada está travada: a pasta protegida do macOS, quando é uma
/// delas, e o aviso pronto (`FolderAccess.message`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct AccessLock {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub folder: Option<String>,
    pub message: String,
}

/// O relógio da bancada (`WorkbenchClock`), em segundos: a UI só formata.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorkbenchClock {
    pub running: u64,
    pub waiting: u64,
    pub failed: u64,
    /// Os que estão correndo agora.
    pub ticking: Vec<ClockState>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum ClockState {
    Running,
    Waiting,
    Failed,
}

/// Quantos nós da bancada estão em cada estado, para o resumo na aba e na
/// barra.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
pub struct ActivityCounts {
    pub working: u32,
    pub starting: u32,
    pub attention: u32,
    pub done: u32,
    pub background: u32,
}

impl std::ops::Add for ActivityCounts {
    type Output = Self;

    fn add(self, other: Self) -> Self {
        Self {
            working: self.working + other.working,
            starting: self.starting + other.starting,
            attention: self.attention + other.attention,
            done: self.done + other.done,
            background: self.background + other.background,
        }
    }
}

impl std::iter::Sum for ActivityCounts {
    fn sum<I: Iterator<Item = Self>>(iter: I) -> Self {
        iter.fold(Self::default(), |a, b| a + b)
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ActiveEntry {
    pub workbench: WorkbenchId,
    pub state: ActiveState,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum ActiveState {
    Recent,
    Stale,
}

// ---- Estado: tópico `workbench/<id>/nodes` ----

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct NodesState {
    pub workbench: WorkbenchId,
    pub nodes: Vec<NodeView>,
    /// As ligações já colapsadas por par, como o `EdgeLink` do Swift: uma
    /// linha na tela, com as duas pontas.
    pub links: Vec<LinkView>,
}

/// Os tipos de nó do `NodeKind` do Swift.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum NodeKind {
    Shell,
    Agent,
    Web,
    Queue,
}

/// Posição e tamanho de um card no documento do canvas.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct Rect {
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct NodeView {
    pub id: NodeId,
    #[serde(rename = "type")]
    pub kind: NodeKind,
    /// `bancada/nó`: o endereço de dispatch, que a dica do título mostra.
    #[serde(default)]
    pub address: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    /// O nome do CLI do agente (`displayName` do perfil), para a dica do
    /// título. Ausente em shell, web, fila e em agente sem perfil conhecido.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cli_name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    /// Onde o processo abre, já resolvido e com `~`: o subtítulo do card.
    pub dir: String,
    /// O subtítulo de um card que não é pasta: a fila diz quantas tarefas
    /// esperam (`QueueNode.swift:143`). Ausente nos demais nós.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub subtitle: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cmd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ultracode: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
    /// O papel do nó (o `prompt` do Swift).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub role: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub component: Option<String>,
    pub maestro: bool,
    /// O sprite escolhido para o agente (decisão 111). Ausente, a UI tira um do
    /// id do nó.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avatar: Option<String>,
    /// A cor de identidade, pelo nome do DS. Ausente, a UI tira uma do id.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    /// Ausente, a UI mostra o começo do papel.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    /// O nome que a tela mostra no lugar do id, dado pela IA do Egeon.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// A IA do Egeon dá e revê o nome deste agente.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub auto_name: bool,
    /// Ausente até o primeiro arranjo: quem posiciona é o canvas, que grava
    /// com `move_node`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub frame: Option<Rect>,
    /// O id que a UI assina em `screen/<id>` para ver a tela do terminal.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub screen: Option<NodeId>,
    /// O processo do nó está de pé.
    pub alive: bool,
    /// O que o terminal está fazendo, do dispatch. Ausente em nó sem
    /// terminal (web, fila) ou que ainda não foi registrado.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub activity: Option<NodeActivity>,
    /// O `cwd` resolve para uma pasta que existe. Falso, o terminal abre na
    /// raiz da bancada, como no Swift — e a tela diz, em vez de calar.
    pub exists: bool,
    /// O cartão tem a porta "+" na borda (terminal e fila). Independe de haver
    /// com quem ligar agora: quem já está ligado a todos continua com a porta.
    #[serde(default)]
    pub port: bool,
    /// Com quem este nó pode ligar agora (a regra do arrasto da porta): os
    /// terminais ainda sem ligação com ele, em qualquer sentido. Vazio em quem
    /// não tem porta (web) e em quem já ligou com todos.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub linkable: Vec<NodeId>,
    /// Como o app fala com o agente: ausente é o terminal de sempre (há
    /// `screen`); `acp` é o agente por protocolo, sem tela — o card mostra o
    /// chat dele.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub transport: Option<String>,
    /// O estado da conexão do nó `acp`. Ausente nos outros.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub acp: Option<AcpView>,
}

/// A conexão de um nó que fala ACP.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct AcpView {
    /// `starting` (subindo ou abrindo a conversa), `ready`, `login` (o agente
    /// pede login: `methods` diz como) ou `exited`.
    pub state: String,
    /// O porquê, em `login` e `exited`: a mensagem do agente ou o fim do log.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
    /// Em `login`: os jeitos de entrar, para o `node_login`.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub methods: Vec<AcpLoginMethod>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct AcpLoginMethod {
    pub id: String,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
}

/// A atividade de um terminal (`Activity` do Swift), já com a regra de
/// atenção decidida no core: a UI acende a borda e não repete a regra.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeActivity {
    /// `starting`, `ready`, `working`, `waiting`, `asking`, `background`,
    /// `awaiting`, `retrying`, `failed` ou `dead`.
    pub state: String,
    /// Interrompe: borda e som (`Activity.needsAttention`).
    pub needs_attention: bool,
    /// Em `awaiting`: os vizinhos que ainda não responderam.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub waiting_on: Vec<String>,
    /// Em `failed`: o erro da API.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// Em `retrying`: a tentativa em curso.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub attempt: Option<u32>,
    /// O texto do cabeçalho do card, pronto (`Activity.label` do Swift, sem
    /// o glifo): "trabalhando", "precisa de você", "tentando de novo às
    /// 14:05 (2ª vez)". Ausente em `ready`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label: Option<String>,
    /// O glifo que vai antes do texto, que a UI anima: `spinner`,
    /// `hourglass`, `dot`, `retry` ou `cross`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub glyph: Option<String>,
    /// A cor do texto: `green` (terminou), `orange` (depende de você) ou
    /// `red` (falhou, encerrado). Ausente mantém o acento do tipo de nó.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tone: Option<String>,
    /// Mensagens na fila do terminal; o cabeçalho mostra "N na fila".
    #[serde(default)]
    pub pending: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LinkView {
    pub a: NodeId,
    pub b: NodeId,
    /// `a` pode acionar `b`: ponta do lado de `b`.
    pub a_to_b: bool,
    /// `b` pode acionar `a`: ponta do lado de `a`.
    pub b_to_a: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_sends: Option<u32>,
}

// ---- Comandos ----

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorkbenchRef {
    pub workbench: WorkbenchId,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MoveTab {
    pub workbench: WorkbenchId,
    pub to: u32,
}

/// O `kind` do `/move` do Swift.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum MoveKind {
    Workspace,
    Project,
    Workbench,
    Store,
    Unstore,
    Drawer,
}

/// Em `store`/`unstore`, `to` é a posição dentro da gaveta (ou fora dela),
/// num comando só (decisão 24). Em `drawer`, `to` não conta.
///
/// O `/move` do Swift sem tirar nem pôr: `item` é o `id` de lá — de
/// workspace, projeto ou bancada conforme o `kind` — e `parent` é o destino
/// (workspace do projeto, projeto da bancada). Aqui não pode se chamar `id`:
/// esse é o do comando.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Move {
    pub kind: MoveKind,
    pub item: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub parent: Option<String>,
    #[serde(default)]
    pub to: i32,
}

/// Onde o item cairia: a resposta do `plan_move`, que não aplica nada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Lands {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub parent: Option<String>,
    pub to: i32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CreateWorkspace {
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub icon: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SetWorkspace {
    pub workspace: WorkspaceId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// O caminho do arquivo escolhido; o core copia para a pasta do
    /// workspace. `null` tira o ícone.
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub icon: Patch<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub collapsed: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stored_open: Option<bool>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorkspaceRef {
    pub workspace: WorkspaceId,
}

/// O nome padrão que o formulário mostra para um multi-projeto com estas
/// pastas (`pasta1 + pasta2`, como o Swift): a resposta é `{name}`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MultiName {
    /// Ausente no formulário de um workspace que ainda não existe: o nome
    /// padrão só depende das pastas.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workspace: Option<WorkspaceId>,
    pub folders: Vec<String>,
}

/// As pastas do formulário de workspace: a resposta é `{folders}`, com um
/// [`WorkspaceFolder`] por pasta, na ordem.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorkspaceFolders {
    /// Ausente enquanto o workspace não existe.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workspace: Option<WorkspaceId>,
    pub folders: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorkspaceFolder {
    /// Como veio no pedido.
    pub folder: String,
    /// O nome do projeto; numa pasta que ainda não é um, o que ele teria.
    pub name: String,
    /// A branch de agora, ou o commit quando não há branch. Ausente: sem git.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub branch: Option<String>,
    /// A pasta está no disco.
    pub exists: bool,
    pub benches: u32,
}

/// Um multi-projeto do formulário. Sem `id`, nasce.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MultiDraft {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub id: Option<ProjectId>,
    /// Vazio ou ausente: o core dá o nome padrão (`pasta1 + pasta2`) a um
    /// multi-projeto novo e mantém o nome de um que já existe.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub name: String,
    pub folders: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SaveWorkspace {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workspace: Option<WorkspaceId>,
    pub name: String,
    /// O caminho do arquivo escolhido; o core copia para a pasta do
    /// workspace. `null` tira o ícone; ausente não mexe.
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub icon: Patch<String>,
    pub folders: Vec<String>,
    #[serde(default)]
    pub multis: Vec<MultiDraft>,
}

/// `dry_run` só confere: a recusa é a mesma do Swift ("\"X\" ainda tem N
/// bancada(s)…"), sem remover nada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoveWorkspace {
    pub workspace: WorkspaceId,
    #[serde(default)]
    pub dry_run: bool,
}

/// O "Novo projeto…" (`/project/new`): cria a pasta `name` dentro de
/// `parent` e a põe no workspace.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CreateProject {
    pub workspace: WorkspaceId,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub parent: Option<String>,
    /// `git init` na pasta nova; o Swift o faz a menos que peçam `git=0`.
    #[serde(default = "yes")]
    pub git: bool,
}

fn yes() -> bool {
    true
}

/// Uma pasta que já existe vira projeto do workspace.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct AddProject {
    pub workspace: WorkspaceId,
    pub path: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SetProject {
    pub project: ProjectId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub collapsed: Option<bool>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoveProject {
    pub project: ProjectId,
    #[serde(default)]
    pub dry_run: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MultiProject {
    pub workspace: WorkspaceId,
    pub name: String,
    pub members: Vec<ProjectId>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CreateWorkbench {
    pub path: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub project: Option<ProjectId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub template: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
}

/// Renomear passa pelo nome livre, como no Swift: o pedido é a sugestão.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SetWorkbench {
    pub workbench: WorkbenchId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub view: Option<ViewMode>,
    /// Liga ou desliga o nome automático; ligar já pede um nome.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub auto_name: Option<bool>,
}

/// Os painéis da bancada de uma vez (decisão 102): a tela calcula ligar,
/// trocar e arrastar, o core confere e guarda. `open` vazio é recusado.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct SetPanels {
    pub workbench: WorkbenchId,
    pub order: Vec<Panel>,
    pub open: Vec<Panel>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub chat_width: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub files_width: Option<f64>,
}

/// Mais uma divisão na janela (decisão 102). Sem `workbench`, a próxima
/// bancada aberta que não está à vista.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SplitOpen {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<WorkbenchId>,
}

/// A bancada `workbench` na divisão `slot`, contando da esquerda: o tile
/// solto numa divisão. Se ela já está noutra divisão, as duas trocam.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SplitPlace {
    pub workbench: WorkbenchId,
    pub slot: u32,
}

/// As regras da bancada; `null` apaga.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SetWorkbenchRules {
    pub workbench: WorkbenchId,
    pub rules: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoveWorkbench {
    pub workbench: WorkbenchId,
    /// Apaga também as worktrees do disco. O padrão é não apagar.
    #[serde(default)]
    pub worktrees: bool,
}

/// Worktree da bancada inteira, ou de terminais escolhidos com a branch de
/// cada um em `nodes` (vazio é a branch da bancada). `destination` é o
/// rádio do formulário do Swift: abrir uma bancada nova na worktree ou
/// mudar esta para ela. A resposta traz `{workbench}`: o id da bancada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Worktree {
    pub workbench: WorkbenchId,
    /// Leva só este terminal para a worktree (o
    /// `NodeWorktreePlanner` do Swift). O nó é reapontado, não clonado.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    pub branch: String,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub nodes: BTreeMap<NodeId, String>,
    /// Multi-projeto: a branch de cada repositório, pelo nome do link, quando
    /// difere da da bancada (o "POR REPOSITÓRIO" do `MultiWorktreeForm`).
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub repos: BTreeMap<String, String>,
    #[serde(default)]
    pub destination: WorktreeDestination,
}

/// De onde o formulário de worktree parte: a bancada que se duplica.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorktreeSource {
    pub workbench: WorkbenchId,
    /// O formulário de um terminal só, sobre o repositório da pasta em que ele
    /// abre.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum WorktreeDestination {
    #[default]
    NewWorkbench,
    MoveCurrent,
}

/// O resumo do formulário de worktree (decisão 37): o repositório, a
/// branch sugerida e o que acontece com cada terminal. Resposta de
/// `worktree_info`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorktreeInfo {
    pub summary: String,
    pub suggested_branch: String,
    pub nodes: Vec<WorktreeNode>,
    /// O nome do repositório, para o título "Worktree de <repo>".
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub repo: String,
    /// Presente quando a origem é um multi-projeto: o formulário é o de uma
    /// branch por repositório, e os outros campos vêm vazios.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub multi: Option<MultiWorktreeInfo>,
}

/// O `MultiWorktreeForm`: o nome do multi-projeto e um link por repositório.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MultiWorktreeInfo {
    pub project: String,
    pub repos: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorktreeNode {
    pub node: NodeId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub branch: Option<String>,
    pub state: WorktreeNodeState,
    /// O nome do repositório em que o terminal abre; ausente, não é git.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub repo: Option<String>,
    /// Onde o terminal abre hoje, com `~`: a linha mostra, e é a informação
    /// que faltava quando as pastas embaralharam (`NodeWorktreeRow`).
    #[serde(default)]
    pub path: String,
    /// A pasta existe; fora do git e ausente, a linha avisa em laranja.
    #[serde(default = "yes")]
    pub exists: bool,
    /// A pasta está dentro da da bancada: na mesma branch, vai junto com ela.
    #[serde(default)]
    pub inside: bool,
}

/// O terminal ganha worktree própria, vai junto com a da bancada, ou não
/// está num repositório.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum WorktreeNodeState {
    OwnWorktree,
    FollowsWorkbench,
    NoRepo,
}

/// O veredito do nome da branch (ADR-018), sem criar nada: resposta de
/// `worktree_plan`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorktreePlan {
    pub verdict: BranchVerdict,
    pub folder: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub message: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum BranchVerdict {
    Create,
    OpenExisting,
    FollowRemote,
    AlreadyOpen,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WorktreePlanRequest {
    #[serde(flatten)]
    pub source: WorktreeSource,
    pub branch: String,
}

/// O projeto da janela "Nova bancada" (decisão 112).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchSource {
    pub project: ProjectId,
}

/// O que o passo da worktree mostra ao abrir: resposta de `new_bench_info`. Sem
/// `repos`, o projeto não é git e a bancada só abre na pasta dele.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchInfo {
    /// A pasta do projeto; num multi-projeto, a que contém os repositórios.
    pub folder: String,
    /// Quantas bancadas já trabalham na pasta do projeto, sem worktree.
    pub here: u32,
    /// Uma branch que nenhum repositório do projeto tem.
    pub suggested_branch: String,
    /// De onde a branch pode sair: as que todos os repositórios têm.
    pub bases: Vec<String>,
    /// A branch em que todos estão; ausente, cada um está numa.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub base: Option<String>,
    pub repos: Vec<NewBenchRepo>,
    /// Pastas de um multi-projeto que não são repositório: não ganham worktree.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub skipped: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchRepo {
    pub name: String,
    /// A branch em que a pasta do projeto está.
    pub branch: String,
    /// Arquivos alterados sem commit, que não vão para a worktree.
    pub modified: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchBranchRequest {
    pub project: ProjectId,
    pub branch: String,
}

/// Se a branch escrita serve: resposta de `new_bench_branch`. Livre em todos os
/// repositórios, só `invalid` vem, falso. `exists` e `reopens` não impedem de
/// criar; `in_use` e `clash`, sim.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchBranch {
    /// O git não aceita este nome.
    #[serde(default)]
    pub invalid: bool,
    /// Os repositórios que já têm a branch, livre: a worktree abre nela.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub exists: Vec<String>,
    /// Os que já têm uma worktree dela sem bancada nenhuma: a bancada abre nela.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub reopens: Vec<NewBenchReopen>,
    /// Os que a têm em uso, por uma bancada ou na pasta do projeto: o git não a
    /// abre em duas.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub in_use: Vec<String>,
    /// A branch que só difere em maiúsculas: no disco do Mac o git as confunde.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub clash: Option<String>,
    /// Um nome parecido que está livre em todos.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub available: Option<String>,
}

/// A worktree que ficou no disco, em `new_bench_branch`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchReopen {
    pub repo: String,
    pub path: String,
}

/// Cria a bancada numa worktree de cada repositório do projeto. Resposta:
/// `{workbench}`; se um repositório recusou, `failure` com um
/// [`NewBenchFailure`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBench {
    pub project: ProjectId,
    pub branch: String,
    /// Ausente: cada repositório parte da branch em que está.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub base: Option<String>,
    /// Ausente ou em branco: a bancada leva o nome da branch até o primeiro
    /// prompt dar um a ela.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub template: Option<String>,
}

/// O repositório que recusou a worktree e o que foi feito das outras.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NewBenchFailure {
    pub repo: String,
    /// O motivo, no texto do git.
    pub output: String,
    /// Os repositórios cuja worktree já existia e foi desfeita.
    pub undone: Vec<String>,
    /// O que não deu para desfazer, uma linha por pasta que ficou no disco.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub left: Vec<String>,
}

/// "Atualizar o template de origem": regrava, com o canvas da bancada, o
/// template de que ela nasceu. Com `dry_run`, nada é gravado e a resposta é um
/// [`TemplatePlan`]; sem, `{template}`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SaveTemplate {
    pub workbench: WorkbenchId,
    #[serde(default)]
    pub dry_run: bool,
}

/// O que salvar o template vai gravar, para o diálogo: a linha de resumo, o
/// número de nós (zero é "Canvas vazio"), o nome resolvido e se já existe.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplatePlan {
    pub summary: String,
    pub nodes: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub template: Option<String>,
    pub exists: bool,
}

/// Um template de bancada (`templates.json`), para o formulário de bancada
/// nova: resposta de `templates`, em `{templates:[…]}`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateView {
    pub name: String,
    pub nodes: u32,
    /// Quantos dos nós são agentes, e quantos são terminais comuns.
    #[serde(default)]
    pub agents: u32,
    #[serde(default)]
    pub shells: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub base_path: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub view: Option<ViewMode>,
    /// Os nós no lugar deles, para a miniatura e a prévia do arrasto.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub cards: Vec<TemplateCard>,
    /// As ligações entre os nós (decisão 117).
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub links: Vec<LinkView>,
}

/// Um nó do template, com o que a miniatura desenha.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateCard {
    pub id: String,
    #[serde(rename = "type")]
    pub kind: NodeKind,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avatar: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    /// O que o agente faz, o CLI e o modelo dele com nome de gente: a ficha do
    /// template os mostra antes de a bancada existir.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub maestro: bool,
    pub frame: Rect,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct CreateNode {
    pub workbench: WorkbenchId,
    #[serde(rename = "type")]
    pub kind: NodeKind,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub frame: Option<Rect>,
    /// Sem `frame`: a área do canvas à vista, no espaço do canvas. O nó nasce
    /// no primeiro lugar livre perto do canto dela (`spawnRect` do Swift);
    /// sem as duas, na coluna do layout padrão.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub visible: Option<Rect>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub component: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    /// `command`, e não `cmd`: este é o nome do próprio comando no fio.
    #[serde(default, rename = "command", skip_serializing_if = "Option::is_none")]
    pub cmd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
    /// O formulário de terminal confirmado: o componente em edição, os campos
    /// de cima e o que estava na tela do CLI. Ganha de `component`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub form: Option<Box<NodeFormSubmit>>,
}

// ---- O formulário de terminal (`NodeTemplateDialog`) ----

/// Um componente no fio: os campos do `components.json` (ADR-057).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateDraft {
    pub name: String,
    pub kind: NodeKind,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub maestro: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avatar: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prompt: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
    #[serde(default, alias = "byAgent", skip_serializing_if = "Option::is_none")]
    pub by_agent: Option<BTreeMap<String, CliOverrides>>,
    /// O comando do shell. O de agente é do CLI, em `by_agent`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cmd: Option<String>,
}

/// O que um CLI muda no componente.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CliOverrides {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cmd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prompt: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
}

/// O que estava na tela para um CLI: o core guarda no componente com a regra
/// do ADR-057.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ShownFields {
    pub cli: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prompt: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
}

/// Os campos de cima do formulário. `cwd` vazio é a raiz da bancada.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FormFields {
    pub name: String,
    pub kind: NodeKind,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<String>,
    #[serde(default)]
    pub cwd: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cmd: Option<String>,
    #[serde(default)]
    pub maestro: bool,
    /// O retrato escolhido; ausente, fica o do componente.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avatar: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
}

/// O formulário confirmado, para `create_node` e `apply_node`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeFormSubmit {
    pub template: TemplateDraft,
    pub fields: FormFields,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shown: Option<ShownFields>,
    /// "Salvar como componente reutilizável".
    #[serde(default)]
    pub save_component: bool,
}

/// Abre o formulário: sem `node`, de terminal novo; com, do nó existente.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeForm {
    pub workbench: WorkbenchId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
}

/// O que a tela mostra para `cli`, depois de guardar o que estava nela
/// (`shown`). `config` é a escolhida agora no + do campo.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeFormScreen {
    /// Ausente, é o formulário de um componente, fora de bancada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<WorkbenchId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    pub template: TemplateDraft,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub shown: Option<ShownFields>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cli: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
}

/// O + da pasta: o caminho escolhido, como o nó o grava.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeFolder {
    pub workbench: WorkbenchId,
    pub path: String,
}

/// O nome e o endereço que o terminal vai ter com o que está no formulário
/// agora. A resposta é `{name, node, component}`: `node` já sem repetir o de
/// outro nó da bancada, `component` o nome com que ele seria salvo.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FormName {
    /// Ausente, é o formulário de um componente: `node` é o id que um terminal
    /// dele ganharia numa bancada vazia.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<WorkbenchId>,
    /// O componente em edição, que pode ficar com o nome que já tem.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub component: Option<String>,
    /// O nó em edição; ausente, é terminal novo.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    pub fields: FormFields,
}

/// Aplica o formulário a um nó existente: renomeia, e reinicia quando o
/// processo muda. Responde `{node}` com o id final.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ApplyNode {
    pub workbench: WorkbenchId,
    pub node: NodeId,
    pub form: NodeFormSubmit,
}

/// Um CLI dos radios do formulário.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CliChoice {
    pub key: String,
    pub name: String,
    /// O que ele roda (`agy acp`).
    #[serde(default)]
    pub command: String,
}

/// Uma opção da lista de pasta: o valor gravado e o texto (`root` é a raiz).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FolderOption {
    pub value: String,
    pub shown: String,
}

/// Um componente salvo, para o menu do Terminal e a lista "De um componente".
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ComponentView {
    pub name: String,
    /// O id de um terminal dele, quando a bancada não tem outro igual.
    pub node: NodeId,
    pub kind: NodeKind,
    pub subtitle: String,
    /// O modelo dele com nome de gente (`Sonnet 4.6`), quando o catálogo do CLI
    /// o conhece; senão, o que está gravado. Ausente, o padrão do CLI.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    /// Os projetos com um terminal tirado dele, pelo nome, em ordem; sem
    /// projeto, a bancada responde pelo nome dela.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub projects: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prompt: Option<String>,
    /// O componente inteiro, para "De um componente" preencher o formulário.
    pub template: TemplateDraft,
}

/// Um item do popup de modelo. Sem `id`, o padrão do CLI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ModelOption {
    pub label: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub id: Option<String>,
}

/// Um item do popup de configuração. Sem `value`, o padrão do CLI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ConfigOption {
    pub title: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub value: Option<String>,
}

/// Os valores na tela para o CLI escolhido. Nulo é o padrão do CLI.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ScreenFields {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub prompt: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
}

/// Resposta de `node_form_screen`: o componente com o que estava na tela já
/// guardado, e o que a tela mostra para o CLI. Campo que o CLI não tem vem
/// sem lista: `models` vazio é sem modelo, `config_env` ausente é sem
/// configuração.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeScreenView {
    pub template: TemplateDraft,
    pub fields: ScreenFields,
    pub models: Vec<ModelOption>,
    pub efforts: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config_env: Option<String>,
    pub config_items: Vec<ConfigOption>,
}

/// Resposta de `node_form`: o formulário aberto, com a tela do CLI escolhido.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeFormView {
    pub template: TemplateDraft,
    /// O CLI marcado ao abrir; ausente quando não há perfil nenhum.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cli: Option<String>,
    pub clis: Vec<CliChoice>,
    pub folders: Vec<FolderOption>,
    pub components: Vec<ComponentView>,
    /// O componente salvo de onde veio o nó em edição.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub origin: Option<String>,
    pub screen: NodeScreenView,
}

/// Os campos do formulário do nó. Ausente não mexe; `null` volta ao padrão
/// (o modelo do CLI, sem papel). O que reinicia o terminal segue o Swift.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SetNode {
    pub workbench: WorkbenchId,
    pub node: NodeId,
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub model: Patch<String>,
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub effort: Patch<String>,
    /// O modo da conversa de um agente ACP (`AgentDetail.modes`); `null`
    /// deixa o agente no modo em que está.
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub mode: Patch<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ultracode: Option<bool>,
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub role: Patch<String>,
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub rules: Patch<String>,
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub cwd: Patch<String>,
    /// `command` no fio, pelo mesmo motivo do [`CreateNode`].
    #[serde(
        default,
        rename = "command",
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub cmd: Patch<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub maestro: Option<bool>,
    /// Liga ou desliga o nome automático do agente; desligar volta ao id.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub auto_name: Option<bool>,
}

/// Mandado ao soltar o arrasto ou o redimensionamento, não a cada quadro.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MoveNode {
    pub workbench: WorkbenchId,
    pub node: NodeId,
    pub frame: Rect,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeRef {
    pub workbench: WorkbenchId,
    pub node: NodeId,
}

/// Cria a aresta `from → to` como o arrasto da porta "+" cria; `both` liga
/// os dois sentidos.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Link {
    pub workbench: WorkbenchId,
    pub from: NodeId,
    pub to: NodeId,
    #[serde(default)]
    pub both: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub max_sends: Option<u32>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct Unlink {
    pub workbench: WorkbenchId,
    pub from: NodeId,
    pub to: NodeId,
    #[serde(default)]
    pub both: bool,
}

/// A direção do par, como o `direction` do `/edge`: `cycle` é o botão da
/// linha e `none` desliga os dois sentidos.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub enum Direction {
    #[serde(rename = "->")]
    Forward,
    #[serde(rename = "<-")]
    Backward,
    #[serde(rename = "<->")]
    Both,
    #[serde(rename = "cycle")]
    Cycle,
    #[serde(rename = "none")]
    None,
}

/// Muda o par `from`/`to`: a direção, o limite (`null` tira), ou os dois.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SetEdge {
    pub workbench: WorkbenchId,
    pub from: NodeId,
    pub to: NodeId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub direction: Option<Direction>,
    #[serde(
        default,
        deserialize_with = "patch",
        skip_serializing_if = "Option::is_none"
    )]
    pub max_sends: Patch<u32>,
}
