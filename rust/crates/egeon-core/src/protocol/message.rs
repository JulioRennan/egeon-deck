//! As mensagens do canal `/ui` (decisão 16): depois do `101`, uma mensagem
//! JSON por linha nos dois sentidos.
//!
//! - comando, do cliente: `{"id":7,"cmd":"subscribe","topic":"screen/t1"}`
//! - resposta, do core: `{"re":7,"ok":true,…}` ou `{"re":7,"ok":false,"error":"…"}`
//! - evento, do core: `{"topic":"screen/t1",…}`
//!
//! O cliente casa a resposta com o comando pelo `re`, nunca pela ordem: a
//! ordem das respostas não é parte do contrato.
//!
//! Quando o core fecha a conexão (o cliente não leu a fila a tempo, ou o core
//! está saindo), o cliente reconecta e assina de novo; cada assinatura manda o
//! estado inteiro do tópico.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use super::ProtocolError;
use super::app::{
    AppEffect, AppState, OpenUrl, ReaperEnabled, SetAssistant, UpdateAnswer, UpdateAuto,
};
use super::chat::{
    ChatComplete, ChatNewQueue, ChatRef, ChatReveal, ChatSend, ChatSendNow, ChatStep,
    PermissionAnswer, VoiceNotice, VoiceTarget,
};
use super::dictation::{DictationKey, DictationState};
use super::duo::{
    DuoAdopt, DuoAnswer, DuoCheckMark, DuoForget, DuoForm, DuoHistoryOf, DuoRef, DuoRoutineMove,
    DuoRoutineSave, DuoSay, DuoShow, DuoTaskMove, DuosState,
};
use super::files::{
    FileRef, FileState, FileSyntax, FileWrite, FilesChanges, FilesFind, FilesLayout, FilesList,
    FilesOf, FilesSearch, FilesState, PreviewTabRef, decode_segment, encode_segment,
};
use super::library::{ComponentForm, LibraryRef, LibraryState, SaveComponent};
use super::limits::{DismissLimitAlert, LimitAlerts, LimitsState};
use super::node::{
    ClipboardReply, Drop, EffortMove, LinkHover, NodeDetail, NodeEffect, NodeLogin, NodeTarget,
    PointerAt, ProcessesKill, ProcessesReap, QueueAdd, QueueAttach, QueueDetach, QueueItemRef,
    QueueItemText, QueueMove, QueueSend, QueueSet, RetryNode, ScreenRef, ScrollTo, UiDuo, UiFocus,
    UiReply, UsageState, WebNavigate, WebNavigated, WebSetProfile,
};
use super::org::{
    AddProject, ApplyNode, CreateNode, CreateProject, CreateWorkbench, CreateWorkspace, FormName,
    Link, Move, MoveNode, MoveTab, MultiName, MultiProject, NewBench, NewBenchBranchRequest,
    NewBenchSource, NodeFolder, NodeForm, NodeFormScreen, NodeRef, NodesState, RemoveProject,
    RemoveWorkbench, RemoveWorkspace, SaveTemplate, SaveWorkspace, SetEdge, SetNode, SetPanels,
    SetProject, SetWorkbench, SetWorkbenchRules, SetWorkspace, SplitOpen, SplitPlace, Unlink,
    WorkbenchRef, WorkspaceFolders, WorkspaceRef, WorkspacesState, Worktree, WorktreePlanRequest,
    WorktreeSource,
};
use super::remote::{
    RemoteConfirm, RemoteDeviceRef, RemotePair, RemoteRename, RemoteSet, RemoteState, RemoteTest,
};
use super::screen::{Effect, Frame, KeyPress, Size};
use super::skills::{SkillLink, SkillLookSet, SkillRef, SkillSave, SkillToggle, SkillsState};
use super::template::{
    AddTemplate, TemplateEdit, TemplateOpen, TemplateRef, TemplateSave, TemplateState,
};
use super::voice_mode::{VoiceChoice, VoiceMode, VoiceMute};
use super::voice_words::{TryVoiceWord, VoiceWords, VoiceWordsAgents, VoiceWordsState};

pub use crate::commons::ids::NodeId;
use crate::commons::ids::WorkbenchId;

/// Tópico que o cliente assina: `terminals` (a lista), `screen/<id>` (a tela
/// de um nó), `workspaces` (a árvore da barra lateral e as abas) e
/// `workbench/<id>/nodes` (os nós e as ligações de uma bancada).
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema)]
#[serde(try_from = "String", into = "String")]
pub enum Topic {
    Terminals,
    Screen(NodeId),
    Workspaces,
    Nodes(WorkbenchId),
    /// `chat/<wb id>`: o chat de uma bancada (decisão 29).
    Chat(WorkbenchId),
    /// `chat/<wb id>/<node id>`: a conversa de um nó só, para o card do agente
    /// sem terminal — os turnos dele, de quem quer que tenha pedido, sem
    /// recolher a troca entre agentes (pergunta 95).
    NodeChat(WorkbenchId, NodeId),
    /// `node/<wb id>/<node id>`: o nó por dentro (decisão 31).
    Node(WorkbenchId, NodeId),
    /// `workbench/<wb id>/usage`: o consumo da bancada (decisão 37).
    Usage(WorkbenchId),
    /// `app`: a atualização, a limpeza de órfãos e os efeitos do app (decisão 34).
    App,
    /// `limits`: o uso das contas do Claude (decisão 132).
    Limits,
    /// `remote`: o acesso pelo celular (decisão 138).
    Remote,
    /// `library`: os componentes e os templates salvos (decisão 116).
    Library,
    /// `template/<id>`: um template aberto no modo canvas (decisão 117).
    Template(WorkbenchId),
    /// `skills/<wb id>`: a biblioteca de skills e o que vale em cada agente da
    /// bancada (decisão 93).
    Skills(WorkbenchId),
    /// `files/<wb id>`: o git, a atividade dos agentes e o layout do editor de
    /// arquivos da bancada (decisão 94).
    Files(WorkbenchId),
    /// `file/<wb id>/<caminho>`: um arquivo aberto numa aba, com o caminho
    /// relativo à raiz da bancada codificado como segmento de URL.
    File(WorkbenchId, String),
    /// `voice_mode`: a conversa falada, uma só para o app (docs/05-voz.md).
    VoiceMode,
    /// `dictation`: a fala que vira texto num campo, uma por vez.
    Dictation,
    /// `voice_words`: o dicionário de pronúncia da voz.
    VoiceWords,
    /// `duos`: os Duos, com as tarefas e a conversa (docs/duo/maquina.md).
    Duos,
}

impl Topic {
    pub fn parse(raw: &str) -> Result<Self, ProtocolError> {
        match raw {
            "terminals" => return Ok(Self::Terminals),
            "workspaces" => return Ok(Self::Workspaces),
            "app" => return Ok(Self::App),
            "library" => return Ok(Self::Library),
            "voice_mode" => return Ok(Self::VoiceMode),
            "dictation" => return Ok(Self::Dictation),
            "voice_words" => return Ok(Self::VoiceWords),
            "duos" => return Ok(Self::Duos),
            "limits" => return Ok(Self::Limits),
            "remote" => return Ok(Self::Remote),
            _ => {}
        }
        if let Some(id) = raw.strip_prefix("screen/") {
            return Ok(Self::Screen(NodeId::new(id)?));
        }
        if let Some(rest) = raw.strip_prefix("chat/") {
            return Ok(match rest.split_once('/') {
                Some((bench, node)) => Self::NodeChat(WorkbenchId::new(bench)?, NodeId::new(node)?),
                None => Self::Chat(WorkbenchId::new(rest)?),
            });
        }
        if let Some(id) = raw.strip_prefix("template/") {
            return Ok(Self::Template(WorkbenchId::new(id)?));
        }
        if let Some(id) = raw.strip_prefix("skills/") {
            return Ok(Self::Skills(WorkbenchId::new(id)?));
        }
        if let Some(id) = raw.strip_prefix("files/") {
            return Ok(Self::Files(WorkbenchId::new(id)?));
        }
        if let Some((bench, path)) = raw.strip_prefix("file/").and_then(|r| r.split_once('/')) {
            return match decode_segment(path).filter(|p| !p.is_empty()) {
                Some(path) => Ok(Self::File(WorkbenchId::new(bench)?, path)),
                None => Err(ProtocolError::UnknownTopic(raw.to_owned())),
            };
        }
        if let Some((bench, node)) = raw.strip_prefix("node/").and_then(|r| r.split_once('/')) {
            return Ok(Self::Node(WorkbenchId::new(bench)?, NodeId::new(node)?));
        }
        let bench = raw.strip_prefix("workbench/");
        if let Some(id) = bench.and_then(|rest| rest.strip_suffix("/usage")) {
            return Ok(Self::Usage(WorkbenchId::new(id)?));
        }
        match bench.and_then(|rest| rest.strip_suffix("/nodes")) {
            Some(id) => Ok(Self::Nodes(WorkbenchId::new(id)?)),
            None => Err(ProtocolError::UnknownTopic(raw.to_owned())),
        }
    }
}

impl TryFrom<String> for Topic {
    type Error = ProtocolError;
    fn try_from(raw: String) -> Result<Self, Self::Error> {
        Self::parse(&raw)
    }
}

impl From<Topic> for String {
    fn from(topic: Topic) -> Self {
        match topic {
            Topic::Terminals => "terminals".to_owned(),
            Topic::Screen(id) => format!("screen/{id}"),
            Topic::Workspaces => "workspaces".to_owned(),
            Topic::Nodes(id) => format!("workbench/{id}/nodes"),
            Topic::Chat(id) => format!("chat/{id}"),
            Topic::NodeChat(bench, node) => format!("chat/{bench}/{node}"),
            Topic::Node(bench, node) => format!("node/{bench}/{node}"),
            Topic::Usage(id) => format!("workbench/{id}/usage"),
            Topic::App => "app".to_owned(),
            Topic::Library => "library".to_owned(),
            Topic::Limits => "limits".to_owned(),
            Topic::Remote => "remote".to_owned(),
            Topic::Template(id) => format!("template/{id}"),
            Topic::Skills(id) => format!("skills/{id}"),
            Topic::Files(id) => format!("files/{id}"),
            Topic::File(id, path) => format!("file/{id}/{}", encode_segment(&path)),
            Topic::VoiceMode => "voice_mode".to_owned(),
            Topic::Dictation => "dictation".to_owned(),
            Topic::VoiceWords => "voice_words".to_owned(),
            Topic::Duos => "duos".to_owned(),
        }
    }
}

/// Comando do cliente. O `id` é dele, e volta como `re` na resposta.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct Command {
    pub id: u64,
    #[serde(flatten)]
    pub kind: CommandKind,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "cmd", rename_all = "snake_case")]
pub enum CommandKind {
    /// Assinar: a resposta vem antes, e logo depois um evento com o estado
    /// atual inteiro do tópico.
    Subscribe {
        topic: Topic,
    },
    Unsubscribe {
        topic: Topic,
    },
    /// Abre um terminal novo. Sem `command`, o shell interativo do usuário.
    CreateTerminal(CreateTerminal),
    /// Bytes crus para o pty, como vieram (texto injetado, IME).
    Input {
        node: NodeId,
        text: String,
    },
    /// Colagem (decisão 20): o core embrulha em `ESC[200~…ESC[201~` quando o
    /// programa ligou o bracketed paste, e manda cru quando não. A UI não sabe
    /// o modo da tela; quem sabe é o terminal.
    Paste {
        node: NodeId,
        text: String,
    },
    /// Uma tecla, que o terminal codifica conforme o modo da tela.
    Key {
        node: NodeId,
        #[serde(flatten)]
        press: KeyPress,
    },
    Resize {
        node: NodeId,
        cols: u16,
        rows: u16,
    },
    ListTerminals,
    CloseTerminal {
        node: NodeId,
    },
    // Organização (decisão 24): os payloads estão em `protocol::org`.
    /// Põe na faixa de abas, sobe os terminais e traz para a frente.
    OpenWorkbench(WorkbenchRef),
    ActivateWorkbench(WorkbenchRef),
    /// Tira da faixa sem encerrar a bancada.
    CloseWorkbench(WorkbenchRef),
    MoveTab(MoveTab),
    Move(Move),
    /// Onde o `move` cairia, sem aplicar: o realce durante o arrasto.
    PlanMove(Move),
    CreateWorkspace(CreateWorkspace),
    SetWorkspace(SetWorkspace),
    RemoveWorkspace(RemoveWorkspace),
    /// O formulário do workspace inteiro de uma vez, como o Swift aplica:
    /// nome, ícone, pastas e multi-projetos. Sem `workspace`, cria.
    SaveWorkspace(SaveWorkspace),
    /// A pasta-mãe que o "Novo projeto…" sugere: `{parent}`.
    SuggestParent(WorkspaceRef),
    CreateProject(CreateProject),
    AddProject(AddProject),
    SetProject(SetProject),
    RemoveProject(RemoveProject),
    MultiProject(MultiProject),
    MultiName(MultiName),
    /// O nome, a branch e as bancadas de cada pasta do formulário de workspace.
    WorkspaceFolders(WorkspaceFolders),
    /// Os templates de bancada: `{templates:[TemplateView]}`.
    Templates,
    /// O formulário de worktree de uma bancada: `WorktreeInfo`.
    WorktreeInfo(WorktreeSource),
    /// O veredito do nome da branch, sem criar: `WorktreePlan`.
    WorktreePlan(WorktreePlanRequest),
    /// A janela "Nova bancada", no passo da worktree: `NewBenchInfo`.
    NewBenchInfo(NewBenchSource),
    /// Se a branch escrita nela serve: `NewBenchBranch`.
    NewBenchBranch(NewBenchBranchRequest),
    /// Cria a bancada dela numa worktree nova: `{workbench}`.
    NewBench(NewBench),
    /// Salva o canvas como template de bancada: `{template}`, ou
    /// `TemplatePlan` com `dry_run`.
    SaveTemplate(SaveTemplate),
    /// "Abrir Ajustes" da cortina: o painel de privacidade do sistema.
    AccessOpenSettings(WorkbenchRef),
    /// "Pedir de novo": zera a recusa e confere; responde
    /// `{access: ok|missing|denied, message?}`.
    AccessAskAgain(WorkbenchRef),
    CreateWorkbench(CreateWorkbench),
    SetWorkbench(SetWorkbench),
    SetWorkbenchRules(SetWorkbenchRules),
    /// Os painéis da bancada (decisão 102).
    SetPanels(SetPanels),
    /// Divide a janela com mais uma bancada (decisão 102).
    SplitOpen(SplitOpen),
    /// Fecha a divisão da bancada; a bancada continua na faixa.
    SplitClose(WorkbenchRef),
    SplitPlace(SplitPlace),
    /// O que a remoção vai levar, para o diálogo: `{live, worktrees}`.
    PlanRemoveWorkbench(WorkbenchRef),
    /// O texto da 2ª confirmação, com a caixa de apagar marcada: `{losses}`.
    /// A bancada fica com a cortina "Conferindo o que se perde…" enquanto isso.
    RemovalLosses(WorkbenchRef),
    RemoveWorkbench(RemoveWorkbench),
    ClearWorkbench(WorkbenchRef),
    /// "Zerar cronômetro" do relógio da bancada: o tempo volta a zero e o
    /// estado novo sai no tópico `workspaces`.
    ResetClock(WorkbenchRef),
    Worktree(Worktree),
    CreateNode(CreateNode),
    SetNode(SetNode),
    /// Abre o formulário de terminal: `NodeFormView`.
    NodeForm(NodeForm),
    /// A tela do formulário para um CLI: `NodeScreenView`.
    NodeFormScreen(Box<NodeFormScreen>),
    /// O + da pasta do formulário: `{cwd, shown}`.
    NodeFolder(NodeFolder),
    /// O nome e o endereço do terminal enquanto se digita.
    FormName(FormName),
    /// Aplica o formulário a um nó: `{node}` com o id final.
    ApplyNode(Box<ApplyNode>),
    /// Os componentes salvos: `{components:[ComponentView]}`.
    Components,
    // A biblioteca (decisão 116): os payloads estão em `protocol::library`.
    /// O formulário de um componente, sem bancada: `NodeFormView`.
    ComponentForm(ComponentForm),
    /// Cria ou edita um componente: `{name}` com o nome que ficou.
    SaveComponent(Box<SaveComponent>),
    /// Uma cópia, com o nome livre mais perto: `{name}`.
    DuplicateComponent(LibraryRef),
    RemoveComponent(LibraryRef),
    DuplicateTemplate(LibraryRef),
    RemoveTemplate(LibraryRef),
    // O modo canvas do template (decisão 117): `protocol::template`.
    /// Abre um template para montar: `{draft}`, o id do tópico `template/<id>`.
    TemplateOpen(TemplateOpen),
    TemplateEdit(TemplateEdit),
    /// Grava em `templates.json`: um `TemplateSaved`.
    TemplateSave(TemplateSave),
    /// Joga fora o que não foi salvo.
    TemplateClose(TemplateRef),
    /// Soma os nós de um template a uma bancada: `{nodes}`.
    AddTemplate(AddTemplate),
    MoveNode(MoveNode),
    RemoveNode(NodeRef),
    Link(Link),
    Unlink(Unlink),
    SetEdge(SetEdge),
    // Chat (decisão 29): os payloads estão em `protocol::chat`.
    /// O retrato inteiro: `{rev, blocks}`.
    ChatSnapshot(ChatRef),
    ChatStep(ChatStep),
    /// Mais 60 mensagens para trás.
    ChatMore(ChatRef),
    /// Alarga a janela até a mensagem dada (decisão 94).
    ChatReveal(ChatReveal),
    /// Arquiva a conversa (`chat.jsonl` → `chat-archive/`); não é o limpar
    /// dos agentes.
    ChatClear(ChatRef),
    /// Um clique no chat: o "terminou" dos agentes da bancada fica por visto,
    /// como ao abrir a bancada (decisão 70).
    ChatSeen(ChatRef),
    ChatSend(ChatSend),
    /// A mensagem que espera o agente vai já, no turno em curso (decisão 122).
    ChatSendNow(ChatSendNow),
    ChatComplete(ChatComplete),
    // O nó por dentro (decisão 31): os payloads estão em `protocol::node`.
    EffortMove(EffortMove),
    EffortToggleAuto(NodeTarget),
    /// Aplica o nível mexido; a UI manda 1 s depois da última mexida.
    EffortSettle(NodeTarget),
    /// O modo voz (docs/05-voz.md): começar a conversa falada com um agente.
    /// Havendo outra, ela termina.
    VoiceModeStart(NodeTarget),
    /// O mesmo, com o Duo.
    VoiceModeDuo(DuoRef),
    VoiceModeStop,
    /// Corta a fala do agente: a vez volta a ser sua.
    VoiceModeInterrupt,
    VoiceModeMute(VoiceMute),
    VoiceModeVoice(VoiceChoice),
    /// Ditar: o texto sai no tópico `dictation`. Havendo outro, ele acaba.
    DictationStart(DictationKey),
    /// Parou de falar: transcreve o que falta.
    DictationFinish(DictationKey),
    DictationCancel(DictationKey),
    /// O dicionário de pronúncia inteiro; vale da próxima fala.
    SetVoiceWords(VoiceWords),
    /// Deixa, ou não, os agentes mudarem o dicionário.
    VoiceWordsAgents(VoiceWordsAgents),
    /// Diz uma palavra em voz alta, para conferir a pronúncia.
    TryVoiceWord(TryVoiceWord),
    /// Cria o Duo. A resposta só vem depois que ele responde a um pedido de
    /// teste; sem isso, ele não nasce.
    DuoCreate(DuoForm),
    DuoSet(DuoForm),
    /// Falar com ele. A resposta dele chega pelo tópico `duos`.
    DuoSay(DuoSay),
    /// Responder a pergunta que espera numa tarefa, direto na bancada dela.
    DuoAnswer(DuoAnswer),
    DuoTask(DuoTaskMove),
    /// Deixar uma bancada que já existe com ele: nada nela para nem recomeça.
    DuoAdopt(DuoAdopt),
    /// Abrir o resultado de uma tarefa ao lado da conversa, ou fechá-lo.
    DuoShow(DuoShow),
    /// Marcar um dos pontos a conferir. Não muda a conta da tarefa.
    DuoCheck(DuoCheckMark),
    /// O que aconteceu numa tarefa, do pedido ao fim.
    DuoHistory(DuoHistoryOf),
    DuoForget(DuoForget),
    /// Criar uma rotina, ou mudar a que já existe.
    DuoRoutineSave(DuoRoutineSave),
    /// Rodar uma vez, sem guardar nada nem avisar ninguém.
    DuoRoutineTry(DuoRoutineSave),
    DuoRoutine(DuoRoutineMove),
    DuoRemove(DuoRef),
    /// O `/node/clear` do Swift: conversa nova no agente.
    NodeClear(NodeTarget),
    /// O ↻ do card: o processo do terminal morre e sobe de novo, e o agente
    /// retoma a MESMA conversa. Só reabre se a bancada está de pé.
    NodeRestart(NodeTarget),
    /// "Tentar agora" / "Cancelar tentativa": `{ok}`, ou erro sem tentativa
    /// agendada nesse nó.
    Retry(RetryNode),
    /// Interrompe o turno do nó que fala ACP (`session/cancel`), sem matar o
    /// processo: `{ok}`; erro em nó sem ACP ou sem turno.
    NodeCancel(NodeTarget),
    /// Entra no agente ACP que pediu login, por um dos `methods` da vista:
    /// `{ok}` quando o pedido saiu; o estado volta pelo tópico `workbench/<id>/nodes`.
    NodeLogin(NodeLogin),
    /// O ⌘-clique no subtítulo do card: a pasta em que o terminal abriu, no
    /// Finder. Só shell e agente têm pasta.
    OpenNodeFolder(NodeTarget),
    /// A pasta do terminal no VS Code (decisão 89): `{ok}`. Só shell e agente
    /// têm pasta.
    OpenNodeInEditor(NodeTarget),
    /// A pasta raiz da bancada no VS Code (decisão 89): `{ok}`.
    OpenWorkbenchInEditor(WorkbenchRef),
    QueueAdd(QueueAdd),
    QueueUpdate(QueueItemText),
    QueueRemove(QueueItemRef),
    QueueMove(QueueMove),
    QueueToggleDone(QueueItemRef),
    QueueReopen(QueueItemRef),
    QueueSend(QueueSend),
    QueueReply(QueueItemText),
    QueueSet(QueueSet),
    QueueClearDone(NodeTarget),
    QueueAttach(QueueAttach),
    QueueDetach(QueueDetach),
    /// Abre o print da tarefa no app do sistema; o mesmo endereço do
    /// `queue_detach`.
    QueueOpenImage(QueueDetach),
    WebNavigate(WebNavigate),
    WebNavigated(WebNavigated),
    WebSetProfile(WebSetProfile),
    UiFocus(UiFocus),
    /// A conversa do Duo que está na frente.
    UiDuo(UiDuo),
    UiReply(UiReply),
    /// A janela "Processos": `{processes, summary, orphans, enabled}`.
    Processes,
    ProcessesReap(ProcessesReap),
    ProcessesKill(ProcessesKill),
    // A tela do terminal (decisão 26) e o ⌘-clique e o arrasto de arquivo.
    Scroll(ScrollTo),
    Pointer(PointerAt),
    SelectAll(ScreenRef),
    /// O texto selecionado: `{text}`.
    Copy(ScreenRef),
    ClipboardReply(ClipboardReply),
    LinkHover(LinkHover),
    Drop(Drop),
    PermissionAnswer(PermissionAnswer),
    ChatNewQueue(ChatNewQueue),
    // O app (decisão 34): o menu de atualização e a limpeza de órfãos.
    UpdateMenu,
    UpdateAnswer(UpdateAnswer),
    UpdateAuto(UpdateAuto),
    ReaperEnabled(ReaperEnabled),
    /// Fecha o aviso da semana de uma conta do Claude.
    DismissLimitAlert(DismissLimitAlert),
    /// Liga ou desliga o aviso da semana, em todas as contas.
    LimitAlerts(LimitAlerts),
    // O acesso remoto (decisão 138).
    RemoteSet(RemoteSet),
    /// Chega até o relay sem mudar nada.
    RemoteTest(RemoteTest),
    RemotePair(RemotePair),
    /// Aceita ou recusa o aparelho que usou o código.
    RemoteConfirm(RemoteConfirm),
    RemoteRename(RemoteRename),
    RemoteRevoke(RemoteDeviceRef),
    RemoteDisconnect(RemoteDeviceRef),
    /// A IA do Egeon: a escolha e as opções (`AssistantView`).
    AssistantSettings,
    SetAssistant(SetAssistant),
    /// "Copiar alvos de dispatch" (⇧⌘T): `{text}`, um endereço por linha,
    /// para a UI pôr na área de transferência.
    CopyTargets,
    /// O link da resposta do chat, no navegador do sistema.
    OpenUrl(OpenUrl),
    /// O botão de voz do chat apertado: o terminal passa a receber o Espaço
    /// em repetição, como o Espaço segurado. O andamento sai no tópico
    /// `chat/<wb id>` como `{"voice":{node,state,text?,message?}}`.
    VoiceHold(VoiceTarget),
    /// O botão solto: o CLI transcreve e o core manda o Enter quando o texto
    /// aparece no prompt.
    VoiceRelease(VoiceTarget),
    // Skills (decisão 93): os payloads estão em `protocol::skills`.
    /// `SkillDetail`: a skill da biblioteca, com os arquivos.
    SkillRead(SkillRef),
    SkillSave(SkillSave),
    SkillLook(SkillLookSet),
    SkillDelete(SkillRef),
    SkillLink(SkillLink),
    SkillUnlink(SkillLink),
    SkillToggle(SkillToggle),
    // O editor de arquivos (decisão 94): os payloads estão em `protocol::files`.
    /// `{entries:[{name, dir}]}`: pastas primeiro, sem o que o `.gitignore` ignora.
    FilesList(FilesList),
    /// `{items:[{path, hits}]}`: a busca difusa do ⌘P.
    FilesFind(FilesFind),
    /// `{matches:[{path, line, column, text}], truncated}`: a busca do ⌘⇧F.
    FilesSearch(FilesSearch),
    /// `{version}`: a versão nova, ou erro de conflito.
    FileWrite(FileWrite),
    /// `{symbols:[{name, kind, line}]}`: o `#` do ⌘P.
    FileSymbols(FileRef),
    /// `{rev, spans, from?, to?}`: as cores do texto da aba (decisão 96), ou
    /// `resync` quando o core não tem a `base`.
    FileSyntax(FileSyntax),
    /// Solta a cópia da aba que fechou.
    FileSyntaxClose(FileRef),
    FilesLayout(FilesLayout),
    /// Fecha uma aba da janela de prévia, sem mexer no resto do layout: o
    /// celular não manda o layout inteiro, que é da janela (decisão 152).
    PreviewClose(PreviewTabRef),
    PreviewWeb(PreviewTabRef),
    PreviewWebClose,
    /// `{files:[{path, status, added, removed, hunks}]}`: o diff do que não foi
    /// commitado, da branch, de um commit ou de turnos (decisão 124).
    FilesChanges(FilesChanges),
    /// `{repo, branch, base, ahead, before}`: os commits.
    FilesCommits(FilesOf),
    /// `{repo, turns}`: a progressão da bancada, do turno mais novo ao mais velho.
    FilesTurns(FilesOf),
    /// `{url}`: o arquivo servido por HTTP em 127.0.0.1, com o recarregar
    /// (decisão 99). Sobe o servidor da bancada se ainda não houver.
    FileServe(FileRef),
}

impl CommandKind {
    /// O nome no fio (`cmd`), para mensagens de erro.
    pub fn name(&self) -> String {
        serde_json::to_value(self)
            .ok()
            .and_then(|v| v.get("cmd").and_then(Value::as_str).map(str::to_owned))
            .unwrap_or_default()
    }
}

/// Pedido de terminal novo, o mesmo no `/ui` e no corpo de `POST /terminal`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CreateTerminal {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none", alias = "cmd")]
    pub command: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cols: Option<u16>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub rows: Option<u16>,
}

/// Um nó de terminal como aparece na lista e na resposta de criação.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TerminalInfo {
    pub id: NodeId,
    pub cwd: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub command: Option<String>,
    pub pid: u32,
    pub cols: u16,
    pub rows: u16,
    pub alive: bool,
    /// Presente só depois que o processo saiu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub exit_code: Option<i32>,
}

impl TerminalInfo {
    pub fn size(&self) -> Size {
        Size {
            cols: self.cols,
            rows: self.rows,
        }
    }
}

/// Resposta a um comando. Os campos de `data` vão no mesmo nível de `re` e
/// `ok`, como nas respostas HTTP de hoje.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct Reply {
    pub re: u64,
    pub ok: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    #[serde(flatten)]
    pub data: Map<String, Value>,
}

impl Reply {
    pub fn ok(re: u64) -> Self {
        Self {
            re,
            ok: true,
            error: None,
            data: Map::new(),
        }
    }

    /// Resposta com dados. Um valor que não é objeto JSON vai inteiro em
    /// `value`, para nunca se perder no achatamento.
    ///
    /// `re`, `ok` e `error` que venham nos dados não vão duplicados para o fio:
    /// o `re` é sempre o do comando, e um `ok`/`error` do corpo (os corpos do
    /// Swift quase sempre trazem `ok`) vira o da resposta.
    pub fn with<T: Serialize>(re: u64, data: &T) -> Self {
        let mut data = match serde_json::to_value(data) {
            Ok(Value::Object(map)) => map,
            Ok(other) => Map::from_iter([("value".to_owned(), other)]),
            Err(err) => return Self::err(re, format!("resposta sem serializar: {err}")),
        };
        data.remove("re");
        let ok = data.remove("ok").and_then(|v| v.as_bool()).unwrap_or(true);
        let error = data.remove("error").map(|v| match v {
            Value::String(text) => text,
            other => other.to_string(),
        });
        let error = match (ok, error) {
            (false, None) => Some("falhou".to_owned()),
            (_, error) => error,
        };
        Self {
            re,
            ok,
            error,
            data,
        }
    }

    pub fn err(re: u64, error: impl Into<String>) -> Self {
        Self {
            re,
            ok: false,
            error: Some(error.into()),
            data: Map::new(),
        }
    }
}

/// Evento empurrado pelo core para quem assinou o tópico.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct Event {
    pub topic: Topic,
    #[serde(flatten)]
    pub body: EventBody,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
#[serde(untagged)]
pub enum EventBody {
    /// `{"voice":{…}}` no tópico do chat. Primeiro da lista: com `untagged`,
    /// um corpo de campos opcionais mais acima o leria como seu.
    Voice {
        voice: VoiceNotice,
    },
    /// O tópico `skills/<wb id>`. Antes dos corpos de campos opcionais, pelo
    /// mesmo motivo da voz.
    Skills(SkillsState),
    /// O tópico `duos`, pelo mesmo motivo.
    Duos(DuosState),
    /// O tópico `limits`, pelo mesmo motivo.
    Limits(LimitsState),
    /// O tópico `remote`, pelo mesmo motivo.
    Remote(RemoteState),
    /// O tópico `library`, pelo mesmo motivo.
    Library(LibraryState),
    /// O tópico `template/<id>`. Antes dos nós da bancada: tem os mesmos
    /// campos e mais o `template`.
    Template(TemplateState),
    /// O tópico `files/<wb id>`, pelo mesmo motivo.
    Files(FilesState),
    /// O tópico `file/<wb id>/<caminho>`; em caixa porque leva o texto.
    File(Box<FileState>),
    /// `{"dictation":{…}}`: o ditado.
    Dictation {
        dictation: DictationState,
    },
    /// `{"voice_words":{…}}`: o dicionário de pronúncia.
    VoiceWords {
        voice_words: VoiceWordsState,
    },
    /// `{"voice_mode":{…}|null}`: a conversa falada.
    VoiceMode {
        #[serde(deserialize_with = "super::voice_mode::present")]
        voice_mode: Option<VoiceMode>,
    },
    Screen(Frame),
    Terminals {
        terminals: Vec<TerminalInfo>,
    },
    Workspaces(WorkspacesState),
    Nodes(NodesState),
    /// Em caixa: o agente tem muitos campos, e sem ela todo evento de tela
    /// carregaria o tamanho dele.
    Node(Box<NodeDetail>),
    /// Em caixa pelo mesmo motivo do nó: o painel é grande.
    Usage(Box<UsageState>),
    /// `{"effect":"open_item"|"draft",…}` no tópico do nó.
    NodeEffect(NodeEffect),
    /// O estado do tópico `app`.
    App(AppState),
    /// `{"effect":"update_prompt"|"update_message"|"terminate"|"show_processes",…}`
    /// no tópico `app`.
    AppEffect(AppEffect),
    /// `{"effect":"bell"|"clipboard"|"clipboard_request",…}` no tópico da
    /// tela.
    ScreenEffect(Effect),
}

/// O que chega numa linha do lado do core: só comando.
pub fn parse_command(line: &str) -> Result<Command, ProtocolError> {
    let value: Value =
        serde_json::from_str(line).map_err(|e| ProtocolError::InvalidJson(e.to_string()))?;
    // O `id` primeiro: com ele, até um comando desconhecido ganha resposta de
    // erro endereçada a quem perguntou.
    let id = value.get("id").and_then(Value::as_u64);
    serde_json::from_value(value).map_err(|e| match id {
        Some(id) => ProtocolError::BadCommand {
            id,
            reason: e.to_string(),
        },
        None => ProtocolError::MissingId,
    })
}

/// Serializa uma mensagem como uma linha do canal, já com o `\n`.
pub fn to_line<T: Serialize>(msg: &T) -> Result<Vec<u8>, ProtocolError> {
    let mut out = serde_json::to_vec(msg).map_err(|e| ProtocolError::Encode(e.to_string()))?;
    out.push(b'\n');
    Ok(out)
}
