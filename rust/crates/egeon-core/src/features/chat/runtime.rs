//! O chat dentro do runtime (decisão 29): o que o ator faz com a thread, sem o
//! ator. Esta é a parte que não conhece `Actor`: fala com ele por [`ChatHost`] e
//! devolve [`Out`] — respostas, linhas do canal `/ui` e **jobs** de disco.
//!
//! # Disco nunca no ator
//!
//! Tudo que lê ou grava arquivo é um job de dados puros ([`ChatJob`]): o ator o
//! cria, o runtime o roda em `spawn_blocking` ([`ChatJob::run`]) e devolve o
//! [`ChatDone`] ao ator, que chama [`ChatRuntime::done`]. Entre os dois só há
//! estado em memória.
//!
//! - [`RefreshJob`]: o `chat.jsonl` (só se mudou) e a cauda ao vivo do transcript
//!   de cada agente que trabalha;
//! - [`RecordJob`]: no `Stop`, o último turno do transcript vai para o histórico;
//! - [`ArchiveJob`]: "limpar a conversa";
//! - [`UsageJob`]: o consumo, a cada ~8 s e no `Stop`;
//! - [`CompleteJob`]: a lista de `/` de um agente (varre pastas).
//!
//! # O vigia
//!
//! Sem port de arquivo alterado: o ator chama [`ChatRuntime::tick`] a cada 300 ms
//! e, enquanto algum agente do chat trabalha, o job compara tamanho e data do
//! transcript — o que o Swift também fazia (e limitava a 0,3 s por leitura).

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fs;
use std::path::PathBuf;
use std::time::{Duration, SystemTime};

use serde_json::Value;

use super::image_cache::ImageCache;
use super::model::{ChatRecord, ChatSendMark, ChatTurn, Quoted};
use super::notes::ChatNote;
use super::parsers::{mention, slash};
use super::routes::{ChatEffect, ChatRoutes};
use super::store::{self, ChatHistory};
use super::thread::{ChatParticipant, QueueInfo};
use super::time::Offset;
use super::view::{ChatUpdate, ThreadInput};
use crate::features::activity::model::Activity;
use crate::features::agent::claude::command_registry::CommandRegistry;
use crate::features::agent::claude::slash_catalog;
use crate::features::agent::claude::transcript::{self, Context, LIVE_TAIL_BYTES, LiveTurn};
use crate::features::agent::model::AgentProfile;
use crate::features::agent::slash::{SlashCommand, SlashSource};
use crate::features::dispatch::Hold;
use crate::features::node::model::NodeConfig;
use crate::features::queue::chat::ChatQueue;
use crate::features::usage::ledger::UsageLedger;
use crate::features::usage::store::{Source as UsageSource, UsageStore};
use crate::features::usage::{PriceTable, UsageEntry, routes::UsageRoutes};
use crate::protocol::handler::wire;
use crate::protocol::replies::{ChatState, Completion, Completions, PermissionCard};
use crate::protocol::route_replies::ChatArchived;

/// De quanto em quanto tempo a cauda ao vivo é relida, no máximo.
pub const LIVE_EVERY: Duration = Duration::from_millis(300);
/// Quanto o turno ao vivo fica na tela depois do `Stop`, esperando o histórico
/// trazer o gravado.
pub const LIVE_LINGER: Duration = Duration::from_secs(20);
/// De quanto em quanto tempo o consumo é relido.
pub const USAGE_EVERY: Duration = Duration::from_secs(8);
/// O `Stop` chega antes de o CLI gravar a última fala: enquanto o transcript não
/// mostra o turno fechado, o turno é relido a cada intervalo, até o teto.
pub const RECORD_RETRY_EVERY: Duration = Duration::from_millis(500);
pub const RECORD_ATTEMPTS: u8 = 10;

// ---------------------------------------------------------------------------
// O que o runtime pergunta ao ator
// ---------------------------------------------------------------------------

/// Uma bancada como o chat a vê.
#[derive(Debug, Clone)]
pub struct BenchInfo {
    pub id: String,
    pub name: String,
    /// `canvas` ou `chat`.
    pub mode: String,
    pub nodes: Vec<NodeConfig>,
    /// A pasta da bancada como foi dada e a real (sem link), quando são
    /// diferentes: a capa do trecho diz os arquivos dela que ele editou,
    /// relativos a ela (decisão 94), e o agente escreve qualquer das duas.
    pub roots: Vec<String>,
}

/// Onde mora a conversa de um agente: o transcript que o gancho `/conversation`
/// relatou e o instante do último `prompt` (turno mais velho que isso não é o
/// em curso).
#[derive(Debug, Clone, PartialEq)]
pub struct Source {
    pub path: PathBuf,
    pub not_before: Option<SystemTime>,
}

/// O carimbo de um turno gravado.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Identity {
    pub conversation: Option<String>,
    pub cli: Option<String>,
    pub model: Option<String>,
}

/// Do que a lista de `/` de um agente é feita.
#[derive(Debug, Clone)]
pub struct SlashInputs {
    pub profile: AgentProfile,
    pub node_config: Option<String>,
    pub cwd: PathBuf,
    pub transcript: Option<PathBuf>,
    pub binary: Option<CommandRegistry>,
    pub home: PathBuf,
    /// Os comandos que o agente ACP anunciou na conversa aberta
    /// (`available_commands_update`): valem no lugar da varredura do Claude.
    pub announced: Option<Vec<SlashCommand>>,
}

/// O que o ator entrega ao chat. Só leituras de memória — nada de disco.
pub trait ChatHost {
    fn benches(&self) -> Vec<BenchInfo>;
    fn activity(&self, address: &str) -> Option<Activity>;
    fn source(&self, workbench: &str, node: &str) -> Option<Source>;
    fn identity(&self, workbench: &str, node: &str) -> Identity;
    /// Os pedidos de permissão em aberto da bancada, para a bandeja.
    fn permissions(&self, workbench: &str) -> Vec<PermissionCard>;
    fn slash(&self, workbench: &str, node: &str) -> Option<SlashInputs>;
    /// A tabela de preços em vigor.
    fn prices(&self) -> PriceTable;
    /// O que você mandou a `address` e ainda não pôde ir, com o motivo.
    fn held(&self, _address: &str) -> Vec<(String, Hold)> {
        Vec::new()
    }
    /// As filas da bancada, para a seção FILAS da coluna. Sem filas por padrão.
    fn queues(&self, _workbench: &str) -> Vec<ChatQueue> {
        Vec::new()
    }
    /// O agente grava voz pelo botão do chat. Ninguém, por padrão.
    fn voice(&self, _address: &str) -> bool {
        false
    }
}

// ---------------------------------------------------------------------------
// O que o runtime devolve ao ator
// ---------------------------------------------------------------------------

/// A resposta de um comando ou rota, pelo `token` que o ator deu.
#[derive(Debug, Clone, PartialEq)]
pub enum Answer {
    Ok(Value),
    Err { status: u16, message: String },
}

impl Answer {
    fn err(status: u16, message: impl Into<String>) -> Answer {
        Answer::Err {
            status,
            message: message.into(),
        }
    }
}

/// Uma mensagem a entregar a um agente; depois de entregue o ator chama
/// [`ChatRuntime::sent`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Delivery {
    pub workbench: String,
    pub node: String,
    pub text: String,
    /// Pelo chat privado do agente (decisão 63).
    pub private: bool,
}

#[derive(Debug, Default)]
pub struct Out {
    /// `(token, resposta)`.
    pub replies: Vec<(u64, Answer)>,
    /// `(tópico, linha NDJSON)` para quem assina o tópico.
    pub publish: Vec<(String, String)>,
    pub deliveries: Vec<Delivery>,
    pub jobs: Vec<(u64, ChatJob)>,
    /// As bancadas cujo registro de consumo mudou: o ator publica o painel.
    pub usage: Vec<String>,
    /// As respostas que acabaram de fechar, para quem fala em voz alta.
    pub said: Vec<Said>,
}

/// A última fala de um turno que fechou.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Said {
    pub workbench: String,
    pub node: String,
    /// A identidade do turno: ele é relido e pode voltar aqui igual.
    pub turn: String,
    pub text: String,
}

impl Out {
    fn publish_update(&mut self, update: &ChatUpdate) {
        if let Ok(mut line) = serde_json::to_string(update) {
            line.push('\n');
            self.publish.push((update.topic.clone(), line));
        }
    }

    fn effects(&mut self, effects: Vec<ChatEffect>, rebuild: &mut BTreeSet<String>) {
        for effect in effects {
            match effect {
                ChatEffect::Ui(update) => self.publish_update(&update),
                ChatEffect::Rebuild { workbench } => {
                    rebuild.insert(workbench);
                }
                ChatEffect::Send {
                    workbench,
                    target,
                    text,
                    private,
                } => self.deliveries.push(Delivery {
                    workbench,
                    node: target,
                    text,
                    private,
                }),
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Jobs
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Stamp {
    pub size: u64,
    pub modified: SystemTime,
}

fn stamp_of(path: &std::path::Path) -> Option<Stamp> {
    let meta = fs::metadata(path).ok()?;
    Some(Stamp {
        size: meta.len(),
        modified: meta.modified().ok()?,
    })
}

#[derive(Debug, Clone)]
struct LiveRead {
    node: String,
    path: PathBuf,
    not_before: Option<SystemTime>,
    from: u64,
    cached: Option<Stamp>,
    /// O turno já lido e os arquivos das imagens dele: enquanto for o mesmo,
    /// o base64 não é decodificado de novo a cada mudança do transcript.
    known: Option<(String, Vec<String>)>,
}

#[derive(Debug)]
pub struct RefreshJob {
    images: ImageCache,
    workbench: String,
    history: PathBuf,
    /// O carimbo e até onde o histórico já foi lido; `None` lê do começo.
    history_known: Option<(Option<Stamp>, u64)>,
    lives: Vec<LiveRead>,
    prices: PriceTable,
    now: SystemTime,
}

#[derive(Debug)]
pub struct LiveDone {
    node: String,
    stamp: Option<Stamp>,
    /// `None` com `unchanged`: o arquivo é o mesmo, vale o que se tinha.
    live: Option<LiveTurn>,
    unchanged: bool,
}

/// O que a leitura trouxe do histórico: de `from` (0 é o arquivo inteiro) até
/// `next`.
#[derive(Debug)]
pub struct HistoryRead {
    stamp: Option<Stamp>,
    from: u64,
    next: u64,
    records: Vec<ChatRecord>,
}

#[derive(Debug)]
pub struct RefreshResult {
    workbench: String,
    history: Option<HistoryRead>,
    lives: Vec<LiveDone>,
}

impl RefreshJob {
    fn run(self) -> RefreshResult {
        let history = {
            let now = stamp_of(&self.history);
            match self.history_known {
                // Igual, ou ausente das duas vezes.
                Some((stamp, _)) if now == stamp => None,
                known => {
                    // Arquivo menor que o já lido não é o mesmo: relê inteiro.
                    let from = known
                        .map(|(_, offset)| offset)
                        .filter(|offset| now.as_ref().is_some_and(|n| n.size >= *offset))
                        .unwrap_or(0);
                    let (records, next) =
                        store::read_from(&self.history, from).unwrap_or((Vec::new(), 0));
                    let from = if next == 0 { 0 } else { from };
                    for file in records.iter().flat_map(|r| &r.turn.attachments) {
                        self.images.touch(std::path::Path::new(file), self.now);
                    }
                    Some(HistoryRead {
                        stamp: now,
                        from,
                        next,
                        records,
                    })
                }
            }
        };
        let ctx = Context {
            now: self.now,
            prices: &self.prices,
            images: Some(&self.images),
            known: None,
        };
        let lives = self
            .lives
            .into_iter()
            .map(|read| {
                let stamp = stamp_of(&read.path);
                if stamp.is_some() && stamp == read.cached {
                    return LiveDone {
                        node: read.node,
                        stamp,
                        live: None,
                        unchanged: true,
                    };
                }
                // A partir do prompt do turno já conhecido: só o turno em curso é
                // relido, não os 4 MB de cauda.
                let live = transcript::live_turn(
                    &read.path,
                    read.not_before,
                    read.from,
                    LIVE_TAIL_BYTES,
                    &Context {
                        known: read
                            .known
                            .as_ref()
                            .map(|(turn, files)| (turn.as_str(), files.as_slice())),
                        ..ctx
                    },
                );
                LiveDone {
                    node: read.node,
                    stamp,
                    live,
                    unchanged: false,
                }
            })
            .collect();
        RefreshResult {
            workbench: self.workbench,
            history,
            lives,
        }
    }
}

/// O que leva um turno ao histórico.
enum RecordWhy {
    /// O `Stop`, e quantas vezes já se releu à espera do fim gravado.
    Stop(u8),
    /// Uma mensagem sua partiu este turno no meio.
    Split(String),
}

/// No `Stop`: o último turno do transcript vira uma linha do histórico. A leitura
/// chega a MB, por isso é job.
#[derive(Debug)]
pub struct RecordJob {
    images: ImageCache,
    workbench: String,
    workbenches_dir: PathBuf,
    clock_offset: Offset,
    node: String,
    identity: Identity,
    transcript: PathBuf,
    not_before: Option<SystemTime>,
    prices: PriceTable,
    now: SystemTime,
    attempt: u8,
    /// Os envios recentes pelo chat a este agente: o canal do turno.
    sends: Vec<ChatSendMark>,
    /// O turno que uma mensagem sua partiu no meio: grava dele até o penúltimo,
    /// e o último, ainda aberto, fica para o `Stop`.
    split: Option<String>,
}

fn said_of(turn: &ChatTurn) -> Option<(String, String)> {
    Some((turn.id.clone(), crate::features::speech::text::said(turn)?))
}

impl RecordJob {
    /// Se gravou, e se o CLI já tinha fechado o turno.
    fn run(self) -> (bool, bool, Option<(String, String)>) {
        let ctx = Context {
            now: self.now,
            prices: &self.prices,
            images: Some(&self.images),
            known: None,
        };
        let mut history = ChatHistory::new(self.workbenches_dir, self.clock_offset);
        let since = history
            .load(&self.workbench, None)
            .into_iter()
            .rev()
            .find(|r| r.node == self.node)
            .map(|r| r.turn);
        // Só o Claude Code grava transcript hoje; outro CLI entra pelo leitor do
        // perfil dele, quando existir.
        let read = |since: Option<&str>| {
            transcript::turns_since(
                &self.transcript,
                self.not_before,
                since,
                transcript::LAST_TURN_TAIL_BYTES,
                &ctx,
            )
        };
        let Some((mut turns, mut ended)) = read(since.as_ref().map(|t| t.id.as_str())) else {
            return (false, false, None);
        };
        if let Some(split) = &self.split {
            // Sem nada gravado antes nesta conversa, a leitura traz só o último.
            if turns.len() < 2
                && let Some((again, _)) = read(Some(split))
            {
                turns = again;
            }
            turns.pop();
            ended = true;
        }
        let mut wrote = false;
        let said = turns.last().filter(|_| ended).and_then(said_of);
        for mut turn in turns {
            // O turno já gravado fica no canal em que nasceu: os envios
            // recentes não dizem mais de onde ele veio.
            (turn.private, turn.quoted) = match &since {
                Some(old) if old.id == turn.id => (old.private, old.quoted.clone()),
                _ => (turn.private_by(&self.sends), turn.quoted_by(&self.sends)),
            };
            let record = ChatRecord {
                node: self.node.clone(),
                conversation: self.identity.conversation.clone(),
                cli: self.identity.cli.clone(),
                model: self.identity.model.clone(),
                turn,
            };
            wrote |= history.append(&record, &self.workbench);
        }
        (wrote, ended, said)
    }
}

/// O turno de um agente que fala por protocolo, já pronto: não há transcript a
/// reler, só a linha a acrescentar ao histórico.
#[derive(Debug)]
pub struct AppendJob {
    workbench: String,
    workbenches_dir: PathBuf,
    clock_offset: Offset,
    record: ChatRecord,
}

impl AppendJob {
    fn run(self) -> bool {
        ChatHistory::new(self.workbenches_dir, self.clock_offset)
            .append(&self.record, &self.workbench)
    }
}

#[derive(Debug)]
pub struct ArchiveJob {
    workbench: String,
    name: String,
    workbenches_dir: PathBuf,
    clock_offset: Offset,
    now: SystemTime,
}

#[derive(Debug)]
pub struct UsageJob {
    store: UsageStore,
    sources: BTreeMap<String, Vec<UsageSource>>,
    /// O gasto que chegou pronto (fim de turno ACP), por bancada e nó.
    direct: BTreeMap<String, Vec<(String, UsageEntry)>>,
    prices: PriceTable,
}

#[derive(Debug)]
pub struct CompleteJob {
    inputs: SlashInputs,
    skills: Vec<SlashCommand>,
    query: String,
    search: String,
    range: (usize, usize),
}

#[derive(Debug)]
pub enum ChatJob {
    Refresh(RefreshJob),
    Record(RecordJob),
    Append(AppendJob),
    Archive(ArchiveJob),
    Usage(UsageJob),
    Complete(Box<CompleteJob>),
    /// Um job que sempre dá pânico, para provar que o runtime se recompõe.
    #[cfg(test)]
    Boom,
}

#[derive(Debug)]
pub enum ChatDone {
    Refresh(RefreshResult),
    Record {
        workbench: String,
        node: String,
        wrote: bool,
        /// O transcript já mostrava o turno fechado.
        ended: bool,
        attempt: u8,
        /// `(turno, última fala)`, do turno que fechou.
        said: Option<(String, String)>,
    },
    Archive {
        workbench: String,
        name: String,
        archived: Option<PathBuf>,
    },
    Usage {
        store: UsageStore,
        changed: BTreeMap<String, UsageLedger>,
    },
    Complete {
        items: Vec<SlashCommand>,
        range: (usize, usize),
    },
}

/// O que um job era, guardado antes de ele rodar: se o job morrer (pânico no
/// `spawn_blocking`), é com isto que o runtime se recompõe — ninguém fica
/// esperando, e a bancada não fica presa em "lendo".
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum JobKind {
    Refresh {
        workbench: String,
    },
    Record,
    Archive,
    Usage,
    Complete,
    #[cfg(test)]
    Boom,
}

impl ChatJob {
    pub fn kind(&self) -> JobKind {
        match self {
            ChatJob::Refresh(job) => JobKind::Refresh {
                workbench: job.workbench.clone(),
            },
            ChatJob::Record(_) | ChatJob::Append(_) => JobKind::Record,
            ChatJob::Archive(_) => JobKind::Archive,
            ChatJob::Usage(_) => JobKind::Usage,
            ChatJob::Complete(_) => JobKind::Complete,
            #[cfg(test)]
            ChatJob::Boom => JobKind::Boom,
        }
    }

    /// Bloqueante (disco): o runtime chama de `spawn_blocking`.
    pub fn run(self) -> ChatDone {
        match self {
            ChatJob::Refresh(job) => ChatDone::Refresh(job.run()),
            ChatJob::Record(job) => {
                let workbench = job.workbench.clone();
                let node = job.node.clone();
                let attempt = job.attempt;
                let (wrote, ended, said) = job.run();
                ChatDone::Record {
                    workbench,
                    node,
                    wrote,
                    ended,
                    attempt,
                    said,
                }
            }
            ChatJob::Append(job) => {
                let workbench = job.workbench.clone();
                let node = job.record.node.clone();
                let said = said_of(&job.record.turn);
                ChatDone::Record {
                    workbench,
                    node,
                    wrote: job.run(),
                    ended: true,
                    attempt: 0,
                    said,
                }
            }
            ChatJob::Archive(job) => {
                let mut history = ChatHistory::new(job.workbenches_dir, job.clock_offset);
                let archived = history.archive(&job.workbench, job.now);
                ChatDone::Archive {
                    workbench: job.workbench,
                    name: job.name,
                    archived,
                }
            }
            ChatJob::Usage(mut job) => {
                let mut changed = job.store.refresh(&job.sources, &job.prices);
                changed.extend(job.store.absorb(&job.direct, &job.prices));
                ChatDone::Usage {
                    store: job.store,
                    changed,
                }
            }
            #[cfg(test)]
            ChatJob::Boom => panic!("job de mentira"),
            ChatJob::Complete(job) => {
                let all = match job.inputs.announced {
                    Some(announced) => announced,
                    None => slash_catalog::commands_for_profile(
                        &job.inputs.profile,
                        job.inputs.node_config.as_deref(),
                        &job.inputs.cwd,
                        job.inputs.transcript.as_deref(),
                        job.inputs.binary.as_ref(),
                        &job.inputs.home,
                    )
                    .unwrap_or_default(),
                };
                let all = SlashCommand::with_skills(&job.skills, all);
                let found =
                    SlashCommand::searching(&SlashCommand::matching(&all, &job.query), &job.search);
                ChatDone::Complete {
                    items: found,
                    range: job.range,
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// O runtime
// ---------------------------------------------------------------------------

struct HistoryCache {
    stamp: Option<Stamp>,
    /// Até onde o arquivo foi lido: a próxima leitura pega só o que veio
    /// depois. O histórico só cresce no fim; arquivar troca o arquivo e
    /// esquece o cache.
    offset: u64,
    records: Vec<ChatRecord>,
    /// A posição de cada turno em `records`, pela chave.
    index: HashMap<String, usize>,
}

impl HistoryCache {
    fn new() -> HistoryCache {
        HistoryCache {
            stamp: None,
            offset: 0,
            records: Vec::new(),
            index: HashMap::new(),
        }
    }

    /// O turno regravado vale pela última versão, no lugar da primeira, como
    /// no [`store::read`].
    fn has(&self, node: &str, turn: &str) -> bool {
        self.records
            .iter()
            .rev()
            .any(|r| r.node == node && r.turn.id == turn)
    }

    fn merge(&mut self, records: Vec<ChatRecord>) {
        for record in records {
            let key = record.key();
            match self.index.get(&key) {
                Some(&at) => self.records[at] = record,
                None => {
                    self.index.insert(key, self.records.len());
                    self.records.push(record);
                }
            }
        }
    }
}

struct LiveEntry {
    stamp: Option<Stamp>,
    live: Option<LiveTurn>,
    read_at: SystemTime,
}

/// O que `chat_complete` pede (decisão 29): o texto da caixa e o cursor, em UTF-16.
/// O gatilho — `@` no meio do texto ou `/` no começo — e a consulta saem do texto,
/// pelos mesmos leitores do composer do Swift.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Complete {
    pub workbench: String,
    pub text: String,
    pub caret: usize,
    /// O agente cuja lista de `/` se quer; sem ele, o foco.
    pub to: Option<String>,
    /// A barra de busca da lista de `/`.
    pub search: Option<String>,
    /// As skills de cada agente da bancada para a lista de `/`, por id do nó:
    /// as que valem nele (`skill`) e as da biblioteca que ele não tem
    /// (`skill:library`). O ator lê do disco antes; o runtime não lê.
    pub skills: BTreeMap<String, Vec<SlashCommand>>,
}

fn complete_answer(items: Vec<Completion>, range: (usize, usize)) -> Value {
    wire(&Completions { items, range })
}

fn slash_item(command: &SlashCommand) -> Completion {
    // Com apelidos o nome vem com eles, como a lista do Swift.
    let label = if command.aliases.is_empty() {
        command.name.clone()
    } else {
        format!("{} ({})", command.name, command.aliases.join(", "))
    };
    Completion {
        label,
        insert: format!("/{} ", command.name),
        detail: command.detail.clone(),
        kind: source_name(&command.source).to_owned(),
    }
}

pub struct ChatRuntime {
    /// Quantas vezes uma thread foi remontada: o custo que os testes medem.
    #[cfg(test)]
    pub rebuilds: usize,
    routes: ChatRoutes,
    usage: Option<UsageStore>,
    usage_dirs: (PathBuf, PathBuf),
    usage_routes: UsageRoutes,
    usage_flying: bool,
    usage_at: Option<SystemTime>,
    /// O gasto relatado pelo agente, à espera da próxima leitura do consumo.
    usage_pending: BTreeMap<String, Vec<(String, UsageEntry)>>,
    workbenches_dir: PathBuf,
    clock_offset: Offset,
    histories: BTreeMap<String, HistoryCache>,
    lives: BTreeMap<(String, String), LiveEntry>,
    refreshed: BTreeMap<String, SystemTime>,
    images: ImageCache,
    flying: BTreeSet<String>,
    dirty: BTreeSet<String>,
    /// Turnos a reler por `(bancada, nó)`: quando, e a tentativa seguinte.
    rerecords: BTreeMap<(String, String), (SystemTime, u8)>,
    /// Os avisos soltos de cada bancada ([`ChatNote`]), na ordem.
    notes: BTreeMap<String, Vec<ChatNote>>,
    next_note: u64,
    /// As bancadas com o editor de arquivos aberto (decisão 94): o histórico
    /// e o turno ao vivo delas são lidos como os da bancada em modo chat,
    /// porque é deles que sai quem mexeu em quê.
    files_watch: BTreeSet<String>,
}

impl ChatRuntime {
    /// `workbenches_dir` é `<home>/workbenches`; `images_dir`, o cache das
    /// imagens ([`Paths::chat_images_dir`](crate::commons::paths::Paths)); `clock_offset`, o fuso do nome dos
    /// arquivos arquivados; `usage`, o registro de consumo já aberto.
    pub fn new(
        workbenches_dir: PathBuf,
        images_dir: PathBuf,
        clock_offset: Offset,
        usage: UsageStore,
    ) -> ChatRuntime {
        ChatRuntime {
            #[cfg(test)]
            rebuilds: 0,
            routes: ChatRoutes::new(ChatHistory::new(workbenches_dir.clone(), clock_offset)),
            usage_routes: UsageRoutes {
                ledgers: BTreeMap::new(),
                prices: PriceTable::from_built_in(),
                workbenches: Vec::new(),
            },
            usage_dirs: usage.dirs(),
            usage: Some(usage),
            usage_flying: false,
            usage_at: None,
            images: ImageCache::new(images_dir),
            usage_pending: BTreeMap::new(),
            workbenches_dir,
            clock_offset,
            histories: BTreeMap::new(),
            lives: BTreeMap::new(),
            refreshed: BTreeMap::new(),
            flying: BTreeSet::new(),
            dirty: BTreeSet::new(),
            rerecords: BTreeMap::new(),
            notes: BTreeMap::new(),
            next_note: 0,
            files_watch: BTreeSet::new(),
        }
    }

    pub fn routes(&self) -> &ChatRoutes {
        &self.routes
    }

    pub fn routes_mut(&mut self) -> &mut ChatRoutes {
        &mut self.routes
    }

    /// O agente a que a fila nova da bancada nasce ligada; `None` sem agente.
    pub fn new_queue_agent(&self, workbench: &str) -> Option<String> {
        self.routes.new_queue_agent(workbench)
    }

    pub fn usage_routes(&mut self) -> &mut UsageRoutes {
        &mut self.usage_routes
    }

    /// Alinha o que o chat guarda com o que o ator tem agora: as bancadas, a barra
    /// de participantes e a bandeja. Memória pura; devolve o que mudou.
    pub fn sync(&mut self, host: &dyn ChatHost, out: &mut Out) {
        let benches = host.benches();
        let known: BTreeSet<String> = benches.iter().map(|b| b.id.clone()).collect();
        for gone in self
            .routes
            .ids()
            .filter(|id| !known.contains(*id))
            .map(str::to_owned)
            .collect::<Vec<_>>()
        {
            self.routes.forget(&gone);
            self.histories.remove(&gone);
            self.lives.retain(|(wb, _), _| wb != &gone);
        }
        self.usage_routes.workbenches = benches
            .iter()
            .map(|b| (b.id.clone(), b.name.clone()))
            .collect();
        for bench in &benches {
            self.routes.register(&bench.id, &bench.name, &bench.mode);
            let mut participants =
                ChatParticipant::from_nodes(&bench.nodes, &bench.id, &bench.name, |address| {
                    host.activity(address)
                });
            for participant in &mut participants {
                participant.voice = host.voice(&participant.address);
            }
            let before = self.routes.participants(&bench.id).to_vec();
            if before != participants {
                self.dirty.insert(bench.id.clone());
            }
            let effects = self.routes.set_participants(&bench.id, participants);
            let permission = self
                .routes
                .set_permissions(&bench.id, host.permissions(&bench.id));
            let queues: Vec<QueueInfo> =
                host.queues(&bench.id).iter().map(QueueInfo::from).collect();
            let queues = self.routes.set_queues(&bench.id, queues);
            let mut rebuild = BTreeSet::new();
            out.effects(effects, &mut rebuild);
            out.effects(queues, &mut rebuild);
            out.effects(permission, &mut rebuild);
        }
    }

    /// A UI assinou `chat/<id>` (ou `chat/<id>/<nó>`, o card do nó): o `reset`
    /// com tudo, e uma leitura para trazer o histórico se ainda não está na
    /// memória. `None` é bancada desconhecida.
    pub fn subscribe(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: Option<&str>,
        now: SystemTime,
    ) -> Option<Out> {
        let mut out = Out::default();
        self.sync(host, &mut out);
        self.routes.view(workbench)?;
        if let Some(node) = node
            && !self.routes.open_node(workbench, node)
        {
            return None;
        }
        self.dirty.insert(workbench.to_owned());
        self.settle(host, now, &mut out);
        let update = self.routes.reset_update(workbench, node)?;
        // O assinante recebe só o reset, não os eventos de sync acima — que eram
        // para quem já assinava.
        out.publish.retain(|(topic, _)| *topic != update.topic);
        out.publish_update(&update);
        self.plan_refresh(host, workbench, now, &mut out);
        Some(out)
    }

    /// Ninguém mais assina `chat/<id>/<nó>`.
    pub fn close_node(&mut self, workbench: &str, node: &str) {
        self.routes.close_node(workbench, node);
    }

    /// `chat_snapshot`.
    pub fn snapshot(&self, workbench: &str, node: Option<&str>) -> Option<ChatState> {
        self.routes.snapshot_of(workbench, node)
    }

    /// `chat_step`.
    pub fn step(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: Option<&str>,
        block: &str,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        let effects = self.routes.step(workbench, node, block);
        self.apply_effects(host, effects, now, &mut out);
        out
    }

    /// `chat_more`: o usuário rolou até o topo.
    pub fn more(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: Option<&str>,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        let effects = self.routes.more(workbench, node);
        self.apply_effects(host, effects, now, &mut out);
        out
    }

    /// A bancada se remonta no próximo tique: algo que a montagem lê do host
    /// mudou fora do chat (a raiz real da pasta chegou).
    pub fn refresh(&mut self, workbench: &str) {
        self.dirty.insert(workbench.to_owned());
    }

    /// `chat_reveal`: a janela vai até a mensagem `key`. `None` quando a
    /// conversa não tem essa mensagem.
    pub fn reveal(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: Option<&str>,
        key: &str,
        now: SystemTime,
    ) -> Option<Out> {
        let mut out = Out::default();
        let effects = self.routes.reveal(workbench, node, key)?;
        self.apply_effects(host, effects, now, &mut out);
        Some(out)
    }

    /// Os efeitos que um handler de rota devolveu (`/chat`, `/compose`): remonta o
    /// que pediram, publica o que for do canal e devolve as entregas.
    pub fn effects(
        &mut self,
        host: &dyn ChatHost,
        effects: Vec<ChatEffect>,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        self.apply_effects(host, effects, now, &mut out);
        out
    }

    /// `chat_send`: devolve as entregas; o ator as faz e chama [`ChatRuntime::sent`].
    /// O texto do envio com a citação de `key`, se houver (decisão 72).
    pub fn quoted(&self, workbench: &str, key: Option<&str>, text: &str) -> String {
        self.routes.quoted(workbench, key, text.trim())
    }

    pub fn send(&mut self, workbench: &str, to: &[String], text: &str, private: bool) -> Out {
        let mut out = Out::default();
        let effects = self.routes.send(workbench, to, text, private);
        let mut rebuild = BTreeSet::new();
        out.effects(effects, &mut rebuild);
        out
    }

    /// O envio de `text` que vai sair leva estas citações de arquivo: o eco e o
    /// turno as pegam pelo texto (decisão 98).
    pub fn will_send(&mut self, workbench: &str, text: &str, quoted: Quoted) {
        self.routes.will_send(workbench, text, quoted);
    }

    /// O ator entregou: o eco entra na thread até o transcript confirmar.
    pub fn sent(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: &str,
        text: &str,
        private: bool,
        now: SystemTime,
    ) -> Out {
        let known: BTreeSet<String> = self.known_turns(workbench, node);
        self.routes.sent(workbench, text, node, now, known, private);
        self.dirty.insert(workbench.to_owned());
        let mut out = Out::default();
        self.settle(host, now, &mut out);
        out
    }

    /// Um aviso solto na conversa da bancada ([`super::notes::NoteKind`]); `id`
    /// e `at` o runtime põe.
    pub fn note(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        mut note: ChatNote,
        now: SystemTime,
    ) -> Out {
        self.next_note += 1;
        note.id = self.next_note;
        note.at = now;
        self.notes
            .entry(workbench.to_owned())
            .or_default()
            .push(note);
        self.dirty.insert(workbench.to_owned());
        let mut out = Out::default();
        self.settle(host, now, &mut out);
        out
    }

    /// As skills que o agente usou na conversa `conversation` (a de agora):
    /// pelos turnos já lidos e pelo turno ao vivo, na ordem do primeiro uso.
    pub fn skills_used(
        &self,
        workbench: &str,
        node: &str,
        conversation: Option<&str>,
    ) -> Vec<String> {
        let recorded = self
            .histories
            .get(workbench)
            .into_iter()
            .flat_map(|h| &h.records)
            .filter(|r| r.node == node && r.conversation.as_deref() == conversation)
            .map(|r| &r.turn);
        let live = self
            .lives
            .get(&(workbench.to_owned(), node.to_owned()))
            .and_then(|e| e.live.as_ref())
            .map(|l| &l.turn);
        let mut out: Vec<String> = Vec::new();
        for turn in recorded.chain(live) {
            for name in turn.steps.iter().filter_map(|s| s.skill.as_ref()) {
                if !out.contains(name) {
                    out.push(name.clone());
                }
            }
        }
        out
    }

    /// As bancadas com o editor de arquivos aberto. A que entra agora tem o
    /// histórico lido já.
    pub fn watch_files(
        &mut self,
        host: &dyn ChatHost,
        ids: BTreeSet<String>,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        let fresh: Vec<String> = ids.difference(&self.files_watch).cloned().collect();
        self.files_watch = ids;
        if !fresh.is_empty() {
            self.sync(host, &mut out);
        }
        for id in fresh {
            self.plan_refresh(host, &id, now, &mut out);
        }
        out
    }

    /// Os prompts que o histórico da bancada tem, de qualquer conversa, e os dos
    /// turnos ao vivo.
    pub fn prompts(&self, workbench: &str) -> Vec<crate::features::files::turns::Prompt> {
        let recorded = self
            .histories
            .get(workbench)
            .into_iter()
            .flat_map(|h| &h.records)
            .map(|r| (r.node.as_str(), &r.turn));
        let live = self
            .lives
            .iter()
            .filter(|((bench, _), _)| bench == workbench)
            .filter_map(|((_, node), e)| Some((node.as_str(), &e.live.as_ref()?.turn)));
        recorded
            .chain(live)
            .map(|(node, turn)| crate::features::files::turns::Prompt {
                node: node.to_owned(),
                at: turn.prompt_at,
                text: turn.prompt.clone(),
            })
            .collect()
    }

    /// Os turnos do agente na conversa `conversation` (a de agora): os
    /// gravados, do mais antigo ao mais novo, e o ao vivo que o histórico
    /// ainda não trouxe.
    pub fn agent_turns(
        &self,
        workbench: &str,
        node: &str,
        conversation: Option<&str>,
    ) -> (Vec<&ChatTurn>, Option<&ChatTurn>) {
        let recorded: Vec<&ChatTurn> = self
            .histories
            .get(workbench)
            .into_iter()
            .flat_map(|h| &h.records)
            .filter(|r| r.node == node && r.conversation.as_deref() == conversation)
            .map(|r| &r.turn)
            .collect();
        let live = self
            .lives
            .get(&(workbench.to_owned(), node.to_owned()))
            .and_then(|e| e.live.as_ref())
            .map(|l| &l.turn)
            .filter(|t| !recorded.iter().any(|r| r.id == t.id));
        (recorded, live)
    }

    /// O agente está no meio de um turno (trabalhando ou perguntando).
    pub fn working(&self, workbench: &str, node: &str) -> bool {
        self.routes
            .participants(workbench)
            .iter()
            .any(|p| p.id == node && matches!(p.activity, Activity::Working | Activity::Asking))
    }

    /// `chat_clear` e `/chat/clear`: arquivar a conversa corrente. A resposta sai
    /// quando o job termina (`token`).
    pub fn clear(&mut self, token: u64, by_name: bool, who: &str, now: SystemTime) -> Out {
        let mut out = Out::default();
        let bench = self
            .routes
            .bench_ids()
            .find(|(id, name)| if by_name { *name == who } else { *id == who })
            .map(|(id, name)| (id.to_owned(), name.to_owned()));
        let Some((id, name)) = bench else {
            let message = format!("bancada desconhecida '{who}'");
            out.replies.push((token, Answer::err(404, message)));
            return out;
        };
        out.jobs.push((
            token,
            ChatJob::Archive(ArchiveJob {
                workbench: id,
                name,
                workbenches_dir: self.workbenches_dir.clone(),
                clock_offset: self.clock_offset,
                now,
            }),
        ));
        out
    }

    /// Arquiva a conversa corrente da bancada, pelo caminho do `clearWorkbench`
    /// (que não passa pelo chat): devolve para onde foi, ou `None` se estava
    /// vazia. Faz disco — chame de onde bloquear for aceitável, ou use
    /// [`ChatRuntime::clear`], que vira job.
    pub fn archive_now(&self, workbench: &str, now: SystemTime) -> Option<PathBuf> {
        ChatHistory::new(self.workbenches_dir.clone(), self.clock_offset).archive(workbench, now)
    }

    /// O `clearedHistory()` do Swift: o eco local, o turno ao vivo e o que estava
    /// aberto vão embora, e a UI vê a thread esvaziar.
    pub fn cleared(&mut self, workbench: &str) -> Out {
        let mut out = Out::default();
        self.histories.remove(workbench);
        self.notes.remove(workbench);
        self.lives.retain(|(wb, _), _| wb != workbench);
        let effects = self.routes.cleared(workbench);
        let mut want = BTreeSet::new();
        out.effects(effects, &mut want);
        out
    }

    /// `chat_complete{workbench, text, caret}` → `{items:[{label, insert, detail?,
    /// kind}], range:[ini, fim]}`; `range` é o trecho do texto que a escolha
    /// substitui. `@` responde na hora; `/` varre pastas e vira job. Sem gatilho
    /// no cursor, a lista vem vazia.
    pub fn complete(&mut self, host: &dyn ChatHost, token: u64, request: &Complete) -> Out {
        let mut out = Out::default();
        let Some(participants) = self
            .routes
            .view(&request.workbench)
            .map(|_| self.routes.participants(&request.workbench).to_vec())
        else {
            let message = format!("bancada desconhecida '{}'", request.workbench);
            out.replies.push((token, Answer::err(404, message)));
            return out;
        };
        let alive: Vec<&ChatParticipant> = participants
            .iter()
            .filter(|p| p.is_agent && p.activity != Activity::Dead)
            .collect();
        let empty = Answer::Ok(complete_answer(Vec::new(), (request.caret, request.caret)));

        // O `/` vale só no começo da mensagem e até o primeiro espaço.
        if let Some(query) = slash::active_query(&request.text, request.caret) {
            let end = request
                .text
                .split(char::is_whitespace)
                .next()
                .map_or(0, |w| w.encode_utf16().count());
            let range = (0, end);
            let target = request
                .to
                .clone()
                .or_else(|| self.routes.focused(&request.workbench))
                .or_else(|| alive.first().map(|p| p.id.clone()));
            let skills = target
                .as_ref()
                .and_then(|node| request.skills.get(node))
                .cloned()
                .unwrap_or_default();
            let search = request.search.clone().unwrap_or_default().trim().to_owned();
            let inputs = target.and_then(|node| host.slash(&request.workbench, &node));
            match inputs {
                Some(inputs) => out.jobs.push((
                    token,
                    ChatJob::Complete(Box::new(CompleteJob {
                        inputs,
                        skills,
                        query,
                        search,
                        range,
                    })),
                )),
                // Terminal sem lista de `/` (outro CLI): só as skills, que o
                // core manda como "use a skill …".
                None => {
                    let found =
                        SlashCommand::searching(&SlashCommand::matching(&skills, &query), &search);
                    let list = found.iter().map(slash_item).collect();
                    out.replies
                        .push((token, Answer::Ok(complete_answer(list, range))));
                }
            }
            return out;
        }
        if let Some(active) = mention::active_mention(&request.text, request.caret) {
            let names: Vec<String> = alive.iter().map(|p| p.id.clone()).collect();
            let items: Vec<Completion> = mention::candidates(&names, &active.query)
                .into_iter()
                .map(|name| {
                    let address = alive
                        .iter()
                        .find(|p| p.id == name)
                        .map(|p| p.address.clone())
                        .unwrap_or_default();
                    Completion {
                        label: format!("@{name}"),
                        insert: format!("@{name} "),
                        detail: address,
                        kind: "agent".to_owned(),
                    }
                })
                .collect();
            let range = (
                active.range.location,
                active.range.location + active.range.length,
            );
            out.replies
                .push((token, Answer::Ok(complete_answer(items, range))));
            return out;
        }
        out.replies.push((token, empty));
        out
    }

    /// O `Stop` de um agente: grava o turno e relê o consumo.
    pub fn turn_ended(&mut self, host: &dyn ChatHost, address: &str, now: SystemTime) -> Out {
        let mut out = Out::default();
        let Some((workbench, node)) = address.split_once('/') else {
            return out;
        };
        let Some(bench) = host.benches().into_iter().find(|b| b.name == workbench) else {
            return out;
        };
        if !bench
            .nodes
            .iter()
            .any(|n| n.id == node && n.kind == crate::features::node::model::NodeKind::Agent)
        {
            return out;
        }
        // Um `Stop` novo recomeça a contagem de quem ainda relia o turno anterior.
        self.rerecords.remove(&(bench.id.clone(), node.to_owned()));
        self.plan_record(host, &bench.id, node, now, RecordWhy::Stop(0), &mut out);
        self.plan_usage(host, now, true, &mut out);
        out
    }

    /// O turno em curso de um agente que fala por protocolo, montado pelo ator
    /// a cada atualização: entra no lugar da cauda do transcript que os outros
    /// têm. `workbench` é o id da bancada.
    pub fn live_turn(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: &str,
        turn: ChatTurn,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        self.lives.insert(
            (workbench.to_owned(), node.to_owned()),
            LiveEntry {
                stamp: None,
                live: Some(LiveTurn {
                    turn,
                    last: None,
                    prompt_offset: 0,
                }),
                read_at: now,
            },
        );
        self.dirty.insert(workbench.to_owned());
        self.settle(host, now, &mut out);
        out
    }

    /// O turno fechado de um agente que fala por protocolo vai para o
    /// histórico (em job: é disco) e o consumo é relido.
    pub fn record_turn(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: &str,
        mut turn: ChatTurn,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        let sends = self
            .routes
            .view(workbench)
            .map(|v| v.sends_to(node))
            .unwrap_or_default();
        turn.private = turn.private_by(&sends);
        turn.quoted = turn.quoted_by(&sends);
        let identity = host.identity(workbench, node);
        out.jobs.push((
            0,
            ChatJob::Append(AppendJob {
                workbench: workbench.to_owned(),
                workbenches_dir: self.workbenches_dir.clone(),
                clock_offset: self.clock_offset,
                record: ChatRecord {
                    node: node.to_owned(),
                    conversation: identity.conversation,
                    cli: identity.cli,
                    model: identity.model,
                    turn,
                },
            }),
        ));
        self.plan_usage(host, now, true, &mut out);
        out
    }

    fn plan_record(
        &self,
        host: &dyn ChatHost,
        workbench: &str,
        node: &str,
        now: SystemTime,
        why: RecordWhy,
        out: &mut Out,
    ) {
        let Some(source) = host.source(workbench, node) else {
            return;
        };
        let (attempt, split) = match why {
            RecordWhy::Stop(attempt) => (attempt, None),
            RecordWhy::Split(turn) => (0, Some(turn)),
        };
        out.jobs.push((
            0,
            ChatJob::Record(RecordJob {
                images: self.images.clone(),
                workbench: workbench.to_owned(),
                workbenches_dir: self.workbenches_dir.clone(),
                clock_offset: self.clock_offset,
                node: node.to_owned(),
                identity: host.identity(workbench, node),
                transcript: source.path,
                not_before: source.not_before,
                prices: host.prices(),
                now,
                attempt,
                sends: self
                    .routes
                    .view(workbench)
                    .map(|v| v.sends_to(node))
                    .unwrap_or_default(),
                split,
            }),
        ));
    }

    /// O relógio de 300 ms do runtime: remonta o que mudou (sem disco), e relê a
    /// cauda enquanto algum agente trabalha.
    pub fn tick(&mut self, host: &dyn ChatHost, now: SystemTime) -> Out {
        let mut out = Out::default();
        self.sync(host, &mut out);
        let chat_benches: Vec<BenchInfo> = host
            .benches()
            .into_iter()
            .filter(|b| b.mode == "chat" || self.files_watch.contains(&b.id))
            .collect();
        for bench in &chat_benches {
            let working =
                self.routes.participants(&bench.id).iter().any(|p| {
                    p.is_agent && matches!(p.activity, Activity::Working | Activity::Asking)
                });
            let due = self
                .refreshed
                .get(&bench.id)
                .is_none_or(|at| now.duration_since(*at).unwrap_or_default() >= LIVE_EVERY);
            if working && due {
                self.plan_refresh(host, &bench.id, now, &mut out);
            }
        }
        let due: Vec<((String, String), u8)> = self
            .rerecords
            .iter()
            .filter(|(_, (at, _))| *at <= now)
            .map(|(key, (_, attempt))| (key.clone(), *attempt))
            .collect();
        for ((workbench, node), attempt) in due {
            self.rerecords.remove(&(workbench.clone(), node.clone()));
            self.plan_record(
                host,
                &workbench,
                &node,
                now,
                RecordWhy::Stop(attempt),
                &mut out,
            );
        }
        for bench in host.benches() {
            if self.sync_held(host, &bench) {
                self.dirty.insert(bench.id);
            }
        }
        self.settle(host, now, &mut out);
        self.plan_usage(host, now, false, &mut out);
        out
    }

    /// Relê da fila de entrega os envios que ainda não puderam ir.
    fn sync_held(&mut self, host: &dyn ChatHost, bench: &BenchInfo) -> bool {
        let read = |view: &mut super::view::ChatView| {
            let held = view
                .awaiting()
                .into_iter()
                .flat_map(|node| {
                    host.held(&format!("{}/{node}", bench.name))
                        .into_iter()
                        .map(move |(text, hold)| ((node.clone(), text), hold))
                })
                .collect();
            view.set_held(&held)
        };
        let mut changed = self.routes.view_mut(&bench.id).is_some_and(read);
        for view in self.routes.node_views_mut(&bench.id) {
            changed |= read(view);
        }
        changed
    }

    /// O agente e o texto do envio de chave `key` que ainda espera.
    pub fn pending_of(&mut self, workbench: &str, key: &str) -> Option<(String, String)> {
        if let Some(found) = self.routes.view(workbench).and_then(|v| v.pending_of(key)) {
            return Some(found);
        }
        self.routes
            .node_views_mut(workbench)
            .find_map(|v| v.pending_of(key))
    }

    /// A rota `/usage`.
    pub fn usage_route(
        &mut self,
        host: &dyn ChatHost,
        req: &crate::protocol::handler::RouteRequest,
        now: SystemTime,
    ) -> (
        crate::protocol::handler::RouteReply,
        Vec<crate::features::usage::routes::UsageEffect>,
    ) {
        let mut sink = Out::default();
        self.sync(host, &mut sink);
        self.usage_routes.prices = host.prices();
        crate::features::usage::routes::usage(&mut self.usage_routes, req, now)
    }

    /// A pílula e o painel de uma bancada, do que o registro tem na memória agora —
    /// o ator publica isto a cada refresh do consumo. `None` se a bancada não existe.
    pub fn usage_state(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
    ) -> Option<(
        crate::features::usage::panel::Pill,
        crate::features::usage::panel::Panel,
    )> {
        use crate::features::usage::{panel, store::pricing_file};
        let mut sink = Out::default();
        self.sync(host, &mut sink);
        self.usage_routes.prices = host.prices();
        let name = self
            .usage_routes
            .workbenches
            .iter()
            .find(|(id, _)| id == workbench)
            .map(|(_, name)| name.clone())?;
        let ledger = self
            .usage_routes
            .ledgers
            .get(workbench)
            .cloned()
            .unwrap_or_default();
        let prices = &self.usage_routes.prices;
        let (home, user_home) = &self.usage_dirs;
        Some((
            panel::pill(&ledger, prices),
            panel::panel(
                &format!("Consumo · {name}"),
                &ledger,
                prices,
                &pricing_file(home),
                user_home,
            ),
        ))
    }

    /// O job morreu (pânico): quem esperava recebe um erro, a bancada volta a ser
    /// lida e o consumo ganha um registro novo — um nó com problema não trava a
    /// bancada.
    pub fn failed(
        &mut self,
        host: &dyn ChatHost,
        token: u64,
        kind: &JobKind,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        match kind {
            JobKind::Refresh { workbench } => {
                self.flying.remove(workbench);
                // O que já está na memória segue valendo; o próximo tique tenta de novo.
                self.dirty.insert(workbench.clone());
                self.refreshed.remove(workbench);
                self.settle(host, now, &mut out);
            }
            JobKind::Archive | JobKind::Complete => out.replies.push((
                token,
                Answer::err(500, "o trabalho de disco do chat não terminou"),
            )),
            JobKind::Usage => {
                self.usage_flying = false;
                let (home, user_home) = self.usage_dirs.clone();
                self.usage = Some(UsageStore::new(home, user_home));
            }
            JobKind::Record => {}
            #[cfg(test)]
            JobKind::Boom => {}
        }
        out
    }

    /// Um job terminou. `token` é o que o ator guardou para responder.
    pub fn done(
        &mut self,
        host: &dyn ChatHost,
        token: u64,
        done: ChatDone,
        now: SystemTime,
    ) -> Out {
        let mut out = Out::default();
        match done {
            ChatDone::Refresh(result) => self.refreshed_with(host, result, now, &mut out),
            ChatDone::Record {
                workbench,
                node,
                wrote,
                ended,
                attempt,
                said,
            } => {
                if let Some((turn, text)) = said {
                    out.said.push(Said {
                        workbench: workbench.clone(),
                        node: node.clone(),
                        turn,
                        text,
                    });
                }
                if !ended && attempt + 1 < RECORD_ATTEMPTS {
                    self.rerecords.insert(
                        (workbench.clone(), node),
                        (now + RECORD_RETRY_EVERY, attempt + 1),
                    );
                }
                if wrote {
                    // O histórico cresceu em disco: a releitura pega só o fim.
                    self.plan_refresh(host, &workbench, now, &mut out);
                }
            }
            ChatDone::Archive {
                workbench,
                name,
                archived,
            } => {
                let effects = self.routes.cleared(&workbench);
                self.histories.remove(&workbench);
                self.lives.retain(|(wb, _), _| wb != &workbench);
                let mut want = BTreeSet::new();
                out.effects(effects, &mut want);
                let body = ChatArchived::new(name, archived.as_deref());
                out.replies.push((token, Answer::Ok(wire(&body))));
            }
            ChatDone::Usage { store, changed } => {
                self.usage_flying = false;
                for (id, ledger) in &changed {
                    self.usage_routes.ledgers.insert(id.clone(), ledger.clone());
                    out.usage.push(id.clone());
                }
                self.usage = Some(store);
                // O gasto relatado enquanto a leitura andava não espera o
                // relógio dela.
                if !self.usage_pending.is_empty() {
                    self.plan_usage(host, now, true, &mut out);
                }
            }
            ChatDone::Complete { items, range } => {
                let list = items.iter().map(slash_item).collect();
                out.replies
                    .push((token, Answer::Ok(complete_answer(list, range))));
            }
        }
        out
    }

    // ---- por dentro -------------------------------------------------------

    fn known_turns(&self, workbench: &str, node: &str) -> BTreeSet<String> {
        let mut ids: BTreeSet<String> = self
            .histories
            .get(workbench)
            .map(|h| {
                h.records
                    .iter()
                    .filter(|r| r.node == node)
                    .map(|r| r.turn.id.clone())
                    .collect()
            })
            .unwrap_or_default();
        if let Some(live) = self
            .lives
            .get(&(workbench.to_owned(), node.to_owned()))
            .and_then(|l| l.live.as_ref())
        {
            ids.insert(live.turn.id.clone());
        }
        ids
    }

    fn apply_effects(
        &mut self,
        host: &dyn ChatHost,
        effects: Vec<ChatEffect>,
        now: SystemTime,
        out: &mut Out,
    ) {
        let mut rebuild = BTreeSet::new();
        out.effects(effects, &mut rebuild);
        self.dirty.extend(rebuild);
        self.settle(host, now, out);
    }

    /// Remonta, em memória, as bancadas sujas.
    fn settle(&mut self, host: &dyn ChatHost, now: SystemTime, out: &mut Out) {
        let dirty: Vec<String> = std::mem::take(&mut self.dirty).into_iter().collect();
        let prices = host.prices();
        let roots: BTreeMap<String, Vec<String>> = host
            .benches()
            .into_iter()
            .map(|b| (b.id, b.roots))
            .collect();
        for workbench in dirty {
            #[cfg(test)]
            {
                self.rebuilds += 1;
            }
            let participants = self.routes.participants(&workbench).to_vec();
            let records: &[ChatRecord] = self
                .histories
                .get(&workbench)
                .map_or(&[], |h| h.records.as_slice());
            let recorded: BTreeSet<(String, String)> = records
                .iter()
                .map(|r| (r.node.clone(), r.turn.id.clone()))
                .collect();
            // O turno ao vivo vale enquanto o agente trabalha; depois do `Stop`,
            // até o histórico trazer o gravado (ou 20 s).
            let mut live: BTreeMap<String, LiveTurn> = BTreeMap::new();
            let mut stale: Vec<(String, String)> = Vec::new();
            for ((wb, node), entry) in &self.lives {
                if wb != &workbench {
                    continue;
                }
                let Some(turn) = &entry.live else { continue };
                let working = participants.iter().any(|p| {
                    &p.id == node && matches!(p.activity, Activity::Working | Activity::Asking)
                });
                if working {
                    live.insert(node.clone(), turn.clone());
                    continue;
                }
                let waited = now.duration_since(entry.read_at).unwrap_or_default();
                if recorded.contains(&(node.clone(), turn.turn.id.clone())) || waited > LIVE_LINGER
                {
                    stale.push((wb.clone(), node.clone()));
                } else {
                    live.insert(node.clone(), turn.clone());
                }
            }
            for key in stale {
                self.lives.remove(&key);
            }
            let input = ThreadInput {
                participants: &participants,
                records,
                live: &live,
                prices: &prices,
                notes: self.notes.get(&workbench).map_or(&[], Vec::as_slice),
                roots: roots.get(&workbench).map_or(&[], Vec::as_slice),
            };
            if let Some(view) = self.routes.view_mut(&workbench)
                && let Some(update) = view.rebuild(&input)
            {
                out.publish_update(&update);
            }
            for view in self.routes.node_views_mut(&workbench) {
                if let Some(update) = view.rebuild(&input) {
                    out.publish_update(&update);
                }
            }
        }
    }

    fn plan_refresh(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        now: SystemTime,
        out: &mut Out,
    ) {
        if self.flying.contains(workbench) {
            self.dirty.insert(workbench.to_owned());
            return;
        }
        if !host.benches().iter().any(|b| b.id == workbench) {
            return;
        }
        let participants = self.routes.participants(workbench).to_vec();
        let mut lives = Vec::new();
        for p in participants
            .iter()
            .filter(|p| p.is_agent && matches!(p.activity, Activity::Working | Activity::Asking))
        {
            let Some(source) = host.source(workbench, &p.id) else {
                continue;
            };
            let cached = self.lives.get(&(workbench.to_owned(), p.id.clone()));
            // Leu há menos de 300 ms: o próximo tique relê.
            if cached
                .is_some_and(|c| now.duration_since(c.read_at).unwrap_or_default() < LIVE_EVERY)
            {
                continue;
            }
            lives.push(LiveRead {
                node: p.id.clone(),
                path: source.path,
                not_before: source.not_before,
                from: cached
                    .and_then(|c| c.live.as_ref())
                    .map_or(0, |l| l.prompt_offset),
                cached: cached.and_then(|c| c.stamp),
                known: cached
                    .and_then(|c| c.live.as_ref())
                    .map(|l| (l.turn.id.clone(), l.turn.attachments.clone())),
            });
        }
        let history_known = self.histories.get(workbench).map(|h| (h.stamp, h.offset));
        self.refreshed.insert(workbench.to_owned(), now);
        self.flying.insert(workbench.to_owned());
        out.jobs.push((
            0,
            ChatJob::Refresh(RefreshJob {
                images: self.images.clone(),
                workbench: workbench.to_owned(),
                history: self
                    .workbenches_dir
                    .join(workbench)
                    .join(store::CURRENT_NAME),
                history_known,
                lives,
                prices: host.prices(),
                now,
            }),
        ));
    }

    fn refreshed_with(
        &mut self,
        host: &dyn ChatHost,
        result: RefreshResult,
        now: SystemTime,
        out: &mut Out,
    ) {
        let workbench = result.workbench;
        self.flying.remove(&workbench);
        let mut changed = result
            .history
            .as_ref()
            .is_some_and(|h| h.from == 0 || !h.records.is_empty())
            || result.lives.iter().any(|d| !d.unchanged);
        if let Some(read) = result.history {
            if read.from == 0 {
                self.histories
                    .insert(workbench.clone(), HistoryCache::new());
            }
            // Pedaço do meio de um cache que sumiu (a conversa foi arquivada
            // durante a leitura): a próxima leitura começa do zero.
            if let Some(cache) = self.histories.get_mut(&workbench) {
                cache.merge(read.records);
                cache.stamp = read.stamp;
                cache.offset = read.next;
            }
        }
        for mut done in result.lives {
            let key = (workbench.clone(), done.node);
            if done.unchanged {
                if let Some(entry) = self.lives.get_mut(&key) {
                    entry.read_at = now;
                }
                continue;
            }
            // A releitura parte da linha do prompt e não vê o que veio antes: a
            // mensagem do meio do turno voltava à hora do envio e subia na
            // conversa, acima da fala que ela interrompeu.
            if let (Some(new), Some(old)) = (
                done.live.as_mut(),
                self.lives.get(&key).and_then(|e| e.live.as_ref()),
            ) && new.turn.id == old.turn.id
            {
                new.turn.prompt_at = new.turn.prompt_at.max(old.turn.prompt_at);
            }
            // O gancho do prompt novo chega antes de a linha dele estar no
            // arquivo: até lá a leitura não acha turno, e largar o que se
            // conhecia o perdia, porque só o seguinte o leva ao histórico.
            if done.live.is_none() && self.unrecorded(&key).is_some() {
                if let Some(entry) = self.lives.get_mut(&key) {
                    entry.stamp = done.stamp;
                    entry.read_at = now;
                }
                continue;
            }
            // Você falou no meio do turno: a parte de antes não terá `Stop`
            // próprio, e sem ir já para o histórico sumia da conversa até o fim.
            if let Some(before) = self.split_by(&key, done.live.as_ref()) {
                self.plan_record(
                    host,
                    &key.0,
                    &key.1,
                    now,
                    RecordWhy::Split(before.turn.id.clone()),
                    out,
                );
                self.keep_split(host, &key, before.turn);
            }
            self.lives.insert(
                key,
                LiveEntry {
                    stamp: done.stamp,
                    live: done.live,
                    read_at: now,
                },
            );
        }
        // A leitura que não trouxe nada novo não remonta: com histórico grande a
        // remontagem custa mais que o intervalo das leituras, e o core não fazia
        // outra coisa. O turno ao vivo de quem parou ainda precisa do settle
        // para sair na hora certa.
        changed |= self.lingering(&workbench);
        if changed {
            self.dirty.insert(workbench);
        }
        self.settle(host, now, out);
    }

    /// O turno ao vivo conhecido, se ainda não foi para o histórico.
    fn unrecorded(&self, key: &(String, String)) -> Option<&LiveTurn> {
        let live = self.lives.get(key)?.live.as_ref()?;
        let recorded = self
            .histories
            .get(&key.0)
            .is_some_and(|h| h.has(&key.1, &live.turn.id));
        (!recorded).then_some(live)
    }

    /// O turno ao vivo que deu lugar a outro sem ter ido para o histórico.
    fn split_by(&self, key: &(String, String), next: Option<&LiveTurn>) -> Option<LiveTurn> {
        let next = next?;
        self.unrecorded(key)
            .filter(|before| before.turn.id != next.turn.id)
            .cloned()
    }

    /// Guarda o turno partido na memória até a gravação dele ser relida.
    fn keep_split(&mut self, host: &dyn ChatHost, key: &(String, String), mut turn: ChatTurn) {
        let (workbench, node) = key;
        let sends = self
            .routes
            .view(workbench)
            .map(|v| v.sends_to(node))
            .unwrap_or_default();
        turn.private = turn.private_by(&sends);
        turn.quoted = turn.quoted_by(&sends);
        let identity = host.identity(workbench, node);
        if let Some(history) = self.histories.get_mut(workbench) {
            history.merge(vec![ChatRecord {
                node: node.clone(),
                conversation: identity.conversation,
                cli: identity.cli,
                model: identity.model,
                turn,
            }]);
        }
    }

    /// Há turno ao vivo de agente que já parou, esperando o gravado (ou o
    /// prazo) para sair.
    fn lingering(&self, workbench: &str) -> bool {
        let participants = self.routes.participants(workbench);
        self.lives.iter().any(|((wb, node), entry)| {
            wb == workbench
                && entry.live.is_some()
                && !participants.iter().any(|p| {
                    &p.id == node && matches!(p.activity, Activity::Working | Activity::Asking)
                })
        })
    }

    /// O gasto de um turno que o agente relatou pronto (o fim do prompt ACP):
    /// entra na leitura do consumo, pedida já.
    pub fn usage_reported(
        &mut self,
        host: &dyn ChatHost,
        workbench: &str,
        node: &str,
        entry: UsageEntry,
        now: SystemTime,
    ) -> Out {
        self.usage_pending
            .entry(workbench.to_owned())
            .or_default()
            .push((node.to_owned(), entry));
        let mut out = Out::default();
        self.plan_usage(host, now, true, &mut out);
        out
    }

    fn plan_usage(&mut self, host: &dyn ChatHost, now: SystemTime, force: bool, out: &mut Out) {
        if self.usage_flying {
            return;
        }
        let due = self
            .usage_at
            .is_none_or(|at| now.duration_since(at).unwrap_or_default() >= USAGE_EVERY);
        if !(force || due) {
            return;
        }
        let Some(store) = self.usage.take() else {
            return;
        };
        let mut sources: BTreeMap<String, Vec<UsageSource>> = BTreeMap::new();
        for bench in host.benches() {
            for node in bench
                .nodes
                .iter()
                .filter(|n| n.kind == crate::features::node::model::NodeKind::Agent)
            {
                if let Some(source) = host.source(&bench.id, &node.id) {
                    sources
                        .entry(bench.id.clone())
                        .or_default()
                        .push(UsageSource {
                            node: node.id.clone(),
                            transcript: source.path,
                        });
                }
            }
        }
        self.usage_flying = true;
        self.usage_at = Some(now);
        out.jobs.push((
            0,
            ChatJob::Usage(UsageJob {
                store,
                sources,
                direct: std::mem::take(&mut self.usage_pending),
                prices: host.prices(),
            }),
        ));
    }
}

fn source_name(source: &SlashSource) -> String {
    match source {
        SlashSource::Builtin => "builtin".to_owned(),
        SlashSource::Bundled => "bundled".to_owned(),
        SlashSource::User => "user".to_owned(),
        SlashSource::Project => "project".to_owned(),
        SlashSource::Plugin(name) => format!("plugin:{name}"),
        SlashSource::Skill => "skill".to_owned(),
        SlashSource::SkillLibrary => "skill:library".to_owned(),
    }
}

/// Os turnos que o runtime guarda de um agente (para os testes e a rota).
pub fn turns_of(records: &[ChatRecord], node: &str) -> Vec<ChatTurn> {
    records
        .iter()
        .filter(|r| r.node == node)
        .map(|r| r.turn.clone())
        .collect()
}
