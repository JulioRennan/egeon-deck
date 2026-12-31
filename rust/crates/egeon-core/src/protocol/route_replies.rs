//! O corpo das respostas das rotas HTTP, em `snake_case`. Os nomes antigos em
//! camelCase ainda vão junto (`protocol::old_names`).

use crate::features::speech::lexicon::VoiceWord;
use std::collections::BTreeMap;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::message::TerminalInfo;
use super::org::NewBenchFailure;
use super::replies::reply;
use crate::features::agent::model_catalog::CatalogMode;

/// O que não deu: o motivo em `error`, e às vezes o que ajuda a corrigir.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct Failure {
    pub ok: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// Os erros de um plano do maestro, um por item.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub errors: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
    /// As cores que existem, quando a pedida não existe.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub palette: Option<Vec<String>>,
    /// O arquivo mudou desde que se leu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub conflict: Option<bool>,
    /// O core perdeu o fio das edições: mande o texto inteiro.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub resync: Option<bool>,
    /// O repositório que recusou a worktree.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub failure: Option<NewBenchFailure>,
    /// As pastas que falharam, uma por linha.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub failed: Option<Vec<String>>,
}
reply!(Done { ok: bool });
reply!(Targets {
    /// Os endereços.
    targets: Vec<String>,
    /// A mesma lista.
    all: Vec<String>,
});
reply!(Dispatched {
    ok: bool,
    /// O que foi feito com o envio.
    detail: String
});
reply!(Peeked {
    /// O endereço.
    target: String,
    /// As últimas linhas da tela.
    lines: Vec<String>,
});
reply!(Peers {
    /// Quem se pode acionar, com CLI e papel.
    peers: Vec<PeerRow>,
});
reply!(PeerRow {
    address: String,
    cli: String,
    /// O nome que o usuário vê na tela, quando não é o id.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    role: Option<String>,
});
/// Quem é o terminal que chamou; o que não se sabe não aparece.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct StatusReply {
    /// O endereço de quem chamou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub address: Option<String>,
    /// A bancada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<String>,
    /// O papel.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub role: Option<String>,
    /// O CLI.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cli: Option<String>,
    /// O modelo.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<String>,
    /// Só aparece se for o maestro.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub maestro: Option<bool>,
    /// Mensagens na fila.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub pending: Option<usize>,
    /// Quantos pode acionar.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub peers: Option<usize>,
    /// Só fora de um terminal do Egeon.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
}
reply!(Traced {
    ok: bool,
    /// Quem escreveu.
    address: String,
    /// O arquivo da trilha.
    file: String
});
reply!(TaskList {
    ok: bool,
    /// As tarefas; com conversa, vem também thread.
    tasks: Vec<TaskRow>,
});
reply!(TaskRow {
    id: String,
    text: String,
    /// `pending`, `sent` ou `done`.
    status: String,
    fila: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    awaiting: Option<bool>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    thread: Vec<TaskNote>,
});
reply!(TaskNote {
    from: String,
    kind: String,
    text: String
});
reply!(PreviewOpened {
    ok: bool,
    /// A aba que abriu.
    tab: String
});
reply!(Pronunciation {
    ok: bool,
    /// Os agentes podem corrigir.
    editable: bool,
    /// As palavras e como cada uma se fala.
    words: Vec<VoiceWord>
});
reply!(DuoSaid {
    ok: bool,
    /// A tarefa por escrito, ou o que fazer em seguida.
    text: String
});
reply!(OpenPermissions {
    /// Os pedidos, com ferramenta, resumo e perguntas.
    open: Vec<PermissionRow>,
});
reply!(PermissionRow {
    id: String,
    address: String,
    tool: String,
    summary: String,
    detail: String,
    always: bool,
    questions: Vec<QuestionRow>,
});
reply!(QuestionRow {
    question: String,
    options: Vec<String>,
    multi_select: bool,
});
reply!(PermissionOpened {
    ok: bool,
    /// Id do pedido aberto.
    id: String
});
reply!(PermissionPoll {
    /// `pending`, `answered` ou `gone`.
    state: String,
    /// A resposta no formato do CLI, quando answered.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    output: Option<Value>,
});
reply!(TeamPermissions {
    ok: bool,
    /// Os pedidos do time.
    open: Vec<TeamPermission>,
});
reply!(TeamPermission {
    id: String,
    from: String,
    tool: String,
    summary: String,
    always: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    detail: Option<String>,
});
reply!(TeamAnswered {
    ok: bool,
    /// O pedido.
    id: String,
    /// A resposta dada.
    answer: String,
    /// Quem pediu.
    from: String
});
reply!(MaestroSet {
    ok: bool,
    /// O endereço.
    target: String,
    /// Como ficou.
    maestro: bool
});
/// A bancada no vocabulário do plano do maestro.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MaestroBench {
    /// O nome.
    pub workbench: String,
    /// A pasta.
    pub path: String,
    /// Quem chamou.
    pub you: String,
    /// As regras da bancada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
    /// Os nós e o estado de cada um.
    pub nodes: Vec<MaestroNode>,
    /// As ligações.
    pub edges: Vec<MaestroEdge>,
    /// Lembrete para o agente.
    pub note: String,
}
reply!(MaestroEdge {
    from: String,
    to: String,
    max_sends: Option<i64>,
});
/// Um nó no mesmo vocabulário. `state`, `you` e `maestro` são só de leitura.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MaestroNode {
    pub id: String,
    pub kind: String,
    /// Só em agente, e nulo quando ele usa o padrão do CLI.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cli: Option<Option<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub model: Option<Option<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub effort: Option<Option<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub mode: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ultracode: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub role: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rules: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub avatar: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    /// O nome que o usuário vê na tela, quando não é o id.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cmd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub frame: Option<MaestroFrame>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub maestro: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub approves_permissions: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub you: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub state: Option<String>,
}
reply!(MaestroFrame {
    x: i64,
    y: i64,
    w: i64,
    h: i64
});
reply!(MaestroModels {
    /// Cada CLI, se está instalado, modelos e esforços.
    clis: Vec<MaestroCli>,
    /// Lembrete para o agente.
    note: String,
});
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MaestroCli {
    pub cli: String,
    /// O CLI de um nó novo sem `cli`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub default: Option<bool>,
    pub name: String,
    pub installed: bool,
    pub accepts_model: bool,
    pub accepts_effort: bool,
    pub accepts_mode: bool,
    pub ultracode: bool,
    /// Por que ainda não há modelos a listar.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub catalog: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub models: Option<Vec<MaestroModel>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub modes: Option<Vec<CatalogMode>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub efforts: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub configs: Option<Vec<String>>,
}
/// Do catálogo do CLI vêm todos os campos; do `agents.json`, só o `id`.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MaestroModel {
    pub id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub family: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub efforts: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub default_effort: Option<String>,
}
reply!(AvatarCatalog {
    /// Os personagens, por grupo.
    groups: Vec<AvatarGroup>,
    /// As cores.
    colors: Vec<String>,
    /// Lembrete para o agente.
    note: String,
});
reply!(AvatarGroup { group: String, avatars: Vec<AvatarRow> });
reply!(AvatarRow {
    id: String,
    name: String
});
reply!(PlanApplied {
    ok: bool,
    /// Foi só prévia: nada mudou.
    dry: bool,
    /// O que muda.
    summary: String,
    /// Nós criados.
    created: Vec<String>,
    /// Nós reiniciados.
    restarted: Vec<String>,
    /// Nós removidos.
    removed: Vec<String>,
    /// Trocaram só a aparência, sem reiniciar.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    restyled: Vec<String>,
    /// Avisos, se houver.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    warnings: Vec<String>,
    /// Como a bancada ficaria; só no ensaio.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    result: Option<MaestroBench>,
    /// Explicação.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    detail: Option<String>,
    /// Avisos sobre o que o plano pediu.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    notes: Vec<String>,
});
reply!(Tree {
    /// Workspaces, com projetos e bancadas.
    workspaces: Vec<TreeWorkspace>,
    /// Bancadas sem projeto.
    orphans: Vec<String>,
});
reply!(TreeWorkspace {
    id: String,
    name: String,
    icon: String,
    collapsed: bool,
    projects: Vec<TreeProject>,
});
reply!(TreeProject {
    id: String,
    name: String,
    path: String,
    collapsed: bool,
    /// Os nomes das bancadas.
    workbenches: Vec<String>,
});
reply!(TreeMoved {
    ok: bool,
    /// A árvore como ficou.
    tree: Tree
});
reply!(ProjectMade {
    ok: bool,
    /// A pasta.
    path: String,
    /// Se foi criada agora.
    created: bool,
    /// A árvore como ficou.
    tree: Tree
});
reply!(Activated {
    ok: bool,
    /// O nome pedido.
    workspace: String,
    /// As bancadas que existem.
    known: Vec<String>,
});
/// A bancada nova ou movida; de um nó só, `node`, `repo` e `reused`.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct WorktreeMade {
    pub ok: bool,
    /// Nome da bancada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<String>,
    /// A pasta.
    pub path: String,
    /// A branch.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub branch: Option<String>,
    /// Os nós que foram.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub nodes: Option<Vec<WorktreeNodeMade>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub repo: Option<String>,
    /// A worktree já existia e foi reaberta.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reused: Option<bool>,
    /// Multi-projeto: os repositórios que recusaram.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub failed: Option<Vec<String>>,
}
reply!(WorktreeNodeMade {
    id: String,
    repo: String
});
reply!(BenchRemoved {
    ok: bool,
    /// A bancada.
    workbench: String,
    /// As worktrees apagadas.
    removed: Vec<String>,
    /// Pastas ainda sendo apagadas.
    sweeping: Vec<String>,
    /// Worktrees que ficaram, porque outra bancada usa.
    kept: Vec<KeptWorktree>,
    /// As worktrees da bancada.
    worktrees: Vec<BenchWorktreeRow>,
    /// O que não deu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    error: Option<String>,
    /// As worktrees que não saíram, com o motivo.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    failed: Option<Vec<String>>,
});
reply!(KeptWorktree {
    path: String,
    used_by: String,
});
reply!(BenchWorktreeRow { path: String, repo: String, branch: String, owners: Vec<String> });
reply!(BenchCleared {
    ok: bool,
    /// A bancada.
    workbench: String,
    /// Os agentes limpos.
    cleared: Vec<String>,
    /// Agentes que não deu para limpar.
    skipped: Vec<String>,
    /// O arquivo onde a conversa foi guardada, ou null.
    archived: Option<String>,
    /// O arquivo onde a trilha foi guardada, ou null.
    trace: Option<String>,
    /// True se algum agente demorou demais.
    timeout: bool,
});
reply!(ChatArchived {
    ok: bool,
    /// A bancada.
    workbench: String,
    /// O arquivo onde a conversa foi guardada, ou null.
    archived: Option<String>,
    /// Quando não havia o que arquivar.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    detail: Option<String>,
});
reply!(TargetDone {
    ok: bool,
    /// O endereço.
    target: String
});
reply!(EdgeSet {
    ok: bool,
    /// Um lado.
    a: String,
    /// O outro.
    b: String,
    /// A direção que ficou.
    direction: String,
    /// Nulo: sem limite. Não vem quando a ligação saiu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    max_sends: Option<Option<i64>>,
    /// `claude→rev`, uma por sentido.
    edges: Vec<String>,
});
reply!(
    /// Só vem o que se pediu para trocar.
    ModelSet {
        ok: bool,
        /// O endereço.
        target: String,
        /// O que mudou (ou effort, ou ultracode).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        model: Option<String>,
        /// O esforço que ficou; só quando foi ele que mudou.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        effort: Option<String>,
        /// Se o ultracode ficou ligado; só quando foi ele que mudou.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        ultracode: Option<String>,
    }
);
reply!(ColorSet {
    ok: bool,
    /// A bancada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    workbench: Option<String>,
    /// A cor que ficou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    color: Option<String>,
});
reply!(TabsReply {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    ok: Option<bool>,
    /// O que não deu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    error: Option<String>,
    /// A bancada que mudou de lugar.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    moved: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    to: Option<i64>,
    /// A bancada que saiu da faixa.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    closed: Option<String>,
    /// As abas.
    open: Vec<String>,
    /// A da frente.
    active: String,
    /// Se a faixa aparece.
    visible: bool,
    /// Onde cada aba está.
    placement: Value,
    /// O recuo da faixa.
    inset: f64,
    /// Quantas são.
    count: usize,
});
reply!(QueueSnapshot {
    /// O id da tarefa criada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    added: Option<String>,
    /// Vazio quando o envio ou a resposta deu certo.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    error: Option<String>,
    /// Se envia sozinho.
    auto: bool,
    /// O agente que recebe.
    destination: String,
    /// Os agentes ligados.
    targets: Vec<String>,
    /// As tarefas.
    items: Vec<QueueRow>,
});
reply!(QueueRow {
    id: String,
    text: String,
    images: usize,
    status: String,
    sent_to: String,
});
reply!(Terminals {
    /// Os terminais.
    terminals: Vec<TerminalInfo>,
});
reply!(TerminalCreated {
    ok: bool,
    #[serde(flatten)]
    terminal: TerminalInfo,
});
reply!(AboutReply {
    ok: bool,
    /// A versão.
    version: String,
    /// O build.
    build: String
});
reply!(UsageReply {
    ok: bool,
    /// Custo em dólares e tokens, por agente e modelo.
    workbenches: Vec<UsageBench>,
});
reply!(UsageBench {
    workbench: String,
    id: String,
    /// Em dólares.
    cost: f64,
    files: usize,
    nodes: BTreeMap<String, UsageNode>,
});
reply!(UsageNode { cost: f64, models: BTreeMap<String, UsageTokens> });
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct UsageTokens {
    pub input: i64,
    pub output: i64,
    #[serde(rename = "cache_write_5m")]
    pub cache_write5m: i64,
    #[serde(rename = "cache_write_1h")]
    pub cache_write1h: i64,
    pub cache_read: i64,
}
reply!(ProcessesReply {
    ok: bool,
    /// Quantos são do app.
    owned: usize,
    /// Quantos ficaram órfãos.
    orphans: usize,
    /// Os processos.
    processes: Vec<ProcessEntry>,
});
reply!(ProcessEntry {
    pid: u32,
    ppid: u32,
    node: String,
    orphan: bool,
    /// Há quantos segundos está de pé.
    age: u64,
    command: String,
});
reply!(Killed {
    ok: bool,
    /// Os encerrados.
    killed: Vec<ProcessEntry>,
});
reply!(Reaped {
    ok: bool,
    /// Os encerrados.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    killed: Option<Vec<ProcessEntry>>,
    /// Quem sairia; só no ensaio.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    would_kill: Option<Vec<ProcessEntry>>,
});
reply!(AppsReply {
    /// Cada app, se foi o Egeon que abriu e quem usa.
    apps: BTreeMap<String, AppEntry>,
});
reply!(AppEntry { launched: bool, users: Vec<String> });
reply!(UpdateReply {
    /// Se atualiza sozinho.
    auto: bool,
    /// A versão instalada.
    installed: String,
    /// O texto do menu.
    menu: String,
    /// Se já baixou.
    staged: bool,
    /// `idle`, `checking`, `available`, `downloading` ou `ready`.
    state: String,
    /// A versão nova, quando há.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    version: Option<String>,
});
/// O chat como dados, para conferência sem tela.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ChatPicture {
    /// A bancada.
    pub workbench: String,
    /// Canvas ou chat.
    pub mode: String,
    /// Id do agente em foco.
    pub focus: String,
    /// Sempre `thread`: a conversa da bancada.
    pub viewing: String,
    /// Vazio; ficou da versão antiga do app.
    pub queue_panel: String,
    /// Zero; ficou da versão antiga do app.
    pub queue_panel_width: u32,
    /// Vazia; ficou da versão antiga do app.
    pub queues: Vec<Value>,
    /// Os agentes.
    pub participants: Vec<ChatPerson>,
    /// O texto no campo.
    pub composer: ChatComposer,
    /// A lista de sugestões aberta no campo de texto.
    pub popup: ChatPopup,
    /// Quantas mensagens ainda não chegaram ao agente.
    pub pending: usize,
    pub blocks: Vec<ChatBlockRow>,
    /// As mensagens da janela carregada.
    pub messages: Vec<ChatMessageRow>,
}
reply!(ChatPerson {
    id: String,
    address: String,
    agent: bool,
    activity: String,
    role: String
});
reply!(ChatComposer { text: String });
reply!(ChatPopup { mode: String });
reply!(ChatBlockRow {
    id: String,
    kind: String,
    expanded: bool
});
reply!(ChatMessageRow {
    /// `prompt`, `pending` ou `reply`.
    kind: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    id: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    to: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    from: Option<String>,
    text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    steps: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    chain: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    live: Option<String>,
    quote: ChatQuoteRow,
});
/// Vazio quando a mensagem não cita outra.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ChatQuoteRow {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub author: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
}
reply!(Geometry {
    /// O que a janela responder: a posição dos cards.
    #[serde(flatten)]
    cards: BTreeMap<String, Value>,
});
reply!(ScreenSet {
    ok: bool,
    /// O modo que ficou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    mode: Option<Value>,
    /// A aba que ficou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    tab: Option<Value>,
    /// Se está recolhida, quando se pede isso.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    collapsed: Option<Value>,
});
reply!(ShotTaken {
    /// O que foi pedido.
    target: String,
    /// Onde a foto foi gravada, ou o texto do erro.
    path: String
});

impl ChatArchived {
    pub fn new(workbench: String, archived: Option<&std::path::Path>) -> Self {
        Self {
            ok: true,
            workbench,
            archived: archived.map(|p| p.to_string_lossy().into_owned()),
            detail: archived
                .is_none()
                .then(|| "conversa já estava vazia".to_owned()),
        }
    }
}
