//! O editor de arquivos (decisão 94): os tópicos `files/<bancada>` e
//! `file/<bancada>/<caminho>`, os comandos `files_*` e `file_*` e as citações
//! do `chat_send`.
//!
//! O vigia é por consulta, sem driver novo: enquanto alguém assina, o tique
//! confere a cada ~1 s o `mtime`/tamanho dos arquivos abertos e a cada ~2 s o
//! `git status` das bancadas; disco e git rodam em `spawn_blocking` e voltam
//! por `Msg::Run`. Cada tópico só sai de novo quando o que ele diz mudou.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, SystemTime};

use super::{Actor, ClientId, encode};
use crate::commons::ids::WorkbenchId;
use crate::features::files::attribution::{self, AgentTurns, Roots, Touch};
use crate::features::files::disk::{self, FileRead};
use crate::features::files::git::{self, StatusSnapshot};
use crate::features::files::model::{FilesError, language_of};
use crate::features::files::{service, symbols, tree};
use crate::features::node::model::NodeKind;
use crate::features::syntax;
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::files::{
    FileHistory, FileState, FileSymbolsReply, FileSyntaxReply, FileWriteReply, FilesFindReply,
    FilesListReply, FilesSearchReply, FilesState, GitStatus, Quote, Syntax, error_reply,
};
use crate::protocol::message::{CommandKind, Event, EventBody, Reply, Topic};

/// A conferência do disco dos arquivos abertos.
const STAT_EVERY: Duration = Duration::from_secs(1);
/// A conferência do `git status`.
const GIT_EVERY: Duration = Duration::from_secs(2);
const FIND_LIMIT: usize = 50;
/// Quanto a lista de arquivos do ⌘P vale sem o vigia ter visto nada: o
/// arquivo criado numa pasta ignorada pelo git, ou fora do git, não aparece
/// no `status`.
const LISTING_TTL: Duration = Duration::from_secs(10);
const SEARCH_LIMIT: usize = 500;

/// O que o git disse de uma bancada.
#[derive(Debug, Default)]
struct BenchCache {
    roots: Option<Roots>,
    git: StatusSnapshot,
    /// A hora do último commit de cada arquivo editado por agente, no `head`.
    commits: HashMap<String, Option<SystemTime>>,
}

/// O que o disco e o git disseram de um arquivo aberto.
#[derive(Debug, Default)]
struct FileCache {
    read: FileRead,
    /// As cores do `read`, tiradas junto com ele.
    syntax: Option<Arc<[u32]>>,
    log: Vec<(SystemTime, FileHistory)>,
    log_head: Option<String>,
}

/// Estado do editor de arquivos que só o ator guarda.
#[derive(Debug, Default)]
pub(super) struct FilesDesk {
    benches: HashMap<String, BenchCache>,
    files: HashMap<(String, String), FileCache>,
    /// O último estado de cada tópico que saiu.
    published: HashMap<Topic, EventBody>,
    /// A impressão do que montou o último `file/…`: o disco, o git e os
    /// toques nele. Igual, o tópico não se remonta (ancorar as linhas lê o
    /// arquivo inteiro).
    marks: HashMap<Topic, u64>,
    stat_at: Option<SystemTime>,
    git_at: Option<SystemTime>,
    stat_flying: bool,
    git_flying: bool,
    /// As bancadas que o chat já sabe que estão com o editor aberto.
    watched: BTreeSet<String>,
    /// Os arquivos de cada bancada para o ⌘P, e quando foram lidos: uma
    /// busca por tecla não pode percorrer a árvore de novo.
    listings: HashMap<String, (Arc<Vec<String>>, SystemTime)>,
    /// A pasta real (`canonicalize`) de cada pasta de bancada, `None` quando
    /// não se resolve: o chat a usa para achar os arquivos dos passos sem ir
    /// ao disco. Vale para todas as bancadas, com ou sem editor aberto.
    pub(super) real_roots: HashMap<String, Option<String>>,
    roots_flying: bool,
}

/// O que o job do disco leva de um arquivo.
struct StatJob {
    bench: String,
    rel: String,
    path: PathBuf,
    known: Option<String>,
    root: PathBuf,
    /// O `head` do git, quando o `log` está desatualizado.
    relog: Option<Option<String>>,
}

impl Actor {
    fn files_bench(&self, id: &str) -> Option<&WorkbenchConfig> {
        self.org.state.workbenches.iter().find(|b| b.id == id)
    }

    fn files_root(&self, id: &str) -> Option<PathBuf> {
        self.files_bench(id)
            .map(|b| PathBuf::from(b.url_path(&self.org.home)))
    }

    /// Os tópicos do editor que alguém assina.
    fn files_topics(&self) -> HashSet<Topic> {
        self.clients
            .values()
            .flat_map(|c| c.topics.iter())
            .filter(|t| matches!(t, Topic::Files(_) | Topic::File(..)))
            .cloned()
            .collect()
    }

    /// A assinatura: o estado vai já se o cache tem; senão, quando o disco e
    /// o git responderem.
    pub(super) fn files_subscribe(&mut self, client: ClientId, re: u64, topic: Topic) {
        let (id, rel) = match &topic {
            Topic::Files(id) => (id.clone(), None),
            Topic::File(id, rel) => (id.clone(), Some(rel.clone())),
            _ => return,
        };
        let Some(root) = self.files_root(id.as_str()) else {
            self.send_reply(
                client,
                &Reply::err(re, format!("bancada desconhecida '{id}'")),
            );
            return;
        };
        if let Some(Err(error)) = rel.map(|r| disk::resolve(&root, &r)) {
            self.send_reply(client, &Reply::err(re, error.to_string()));
            return;
        }
        if let Some(c) = self.clients.get_mut(&client) {
            c.topics.insert(topic.clone());
        }
        self.send_reply(client, &Reply::ok(re));
        self.files_watch_chat(SystemTime::now());
        if let Some(body) = self.files_body(&topic) {
            let event = Event {
                topic: topic.clone(),
                body: body.clone(),
            };
            if let Some(line) = encode(&event) {
                self.push(client, line, false);
            }
            self.files.published.insert(topic, body);
        }
        // O que falta no cache vem no próximo tique, sem esperar o relógio.
        self.files.stat_at = None;
        if !self.files.benches.contains_key(id.as_str()) {
            self.files.git_at = None;
        }
        self.files_tick(SystemTime::now());
    }

    /// O relógio do vigia.
    pub(super) fn files_tick(&mut self, now: SystemTime) {
        self.files_probe_roots();
        let topics = self.files_topics();
        if topics.is_empty() {
            if !self.files.watched.is_empty() {
                self.files_watch_chat(now);
            }
            if !self.files.published.is_empty() || !self.files.benches.is_empty() {
                let listings = std::mem::take(&mut self.files.listings);
                let real_roots = std::mem::take(&mut self.files.real_roots);
                let roots_flying = self.files.roots_flying;
                self.files = FilesDesk {
                    listings,
                    real_roots,
                    roots_flying,
                    ..FilesDesk::default()
                };
            }
            return;
        }
        let benches: BTreeSet<String> = topics.iter().map(|t| bench_of(t).to_owned()).collect();
        self.files.benches.retain(|id, _| benches.contains(id));
        self.files.files.retain(|(b, r), _| {
            WorkbenchId::new(b).is_ok_and(|id| topics.contains(&Topic::File(id, r.clone())))
        });
        self.files.published.retain(|t, _| topics.contains(t));
        self.files.marks.retain(|t, _| topics.contains(t));
        self.files_watch_chat(now);

        let due = |at: Option<SystemTime>, every| {
            at.is_none_or(|at| now.duration_since(at).unwrap_or_default() >= every)
        };
        // Arquivo editado que o git ainda não datou: sem a hora do último
        // commit a mudança pendente não se decide, então o git vai já.
        let undated = benches.iter().any(|id| {
            self.files.benches.get(id).is_some_and(|cache| {
                self.files_edited(id).iter().any(|rel| {
                    cache.git.status.contains_key(rel) && !cache.commits.contains_key(rel)
                })
            })
        });
        if undated {
            self.files.git_at = None;
        }
        if !self.files.git_flying && due(self.files.git_at, GIT_EVERY) {
            self.files.git_at = Some(now);
            self.files_probe_git(&benches);
        }
        if due(self.files.stat_at, STAT_EVERY) {
            self.files.stat_at = Some(now);
            if !self.files.stat_flying {
                self.files_probe_disk(&topics);
            }
            // A atribuição muda com o chat, sem o disco: confere junto.
            self.files_publish();
        }
    }

    /// O chat lê o histórico e o turno ao vivo das bancadas com o editor
    /// aberto, mesmo fora do modo chat.
    fn files_watch_chat(&mut self, now: SystemTime) {
        let ids: BTreeSet<String> = self
            .files_topics()
            .iter()
            .map(|t| bench_of(t).to_owned())
            .collect();
        if ids == self.files.watched {
            return;
        }
        self.files.watched.clone_from(&ids);
        let out = self.chat_with(|rt, host| rt.watch_files(host, ids, now));
        self.chat_out(out);
    }

    fn files_probe_git(&mut self, benches: &BTreeSet<String>) {
        let mut jobs = Vec::new();
        for id in benches {
            let Some(root) = self.files_root(id) else {
                continue;
            };
            let cache = self.files.benches.get(id);
            let edited = self.files_edited(id);
            let head = cache.and_then(|c| c.git.head.clone());
            let known = cache.map(|c| c.commits.clone()).unwrap_or_default();
            jobs.push((id.clone(), root, edited, head, known));
        }
        if jobs.is_empty() {
            return;
        }
        self.files.git_flying = true;
        let git = self.user_git();
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            let done = tokio::task::spawn_blocking(move || {
                jobs.into_iter()
                    .map(|(id, root, edited, head, mut known)| {
                        let status = git::status(&git, &root);
                        let real = std::fs::canonicalize(&root).ok();
                        // As horas valem para o `head` em que foram lidas.
                        if status.head.is_none() || status.head != head {
                            known.clear();
                        }
                        for rel in edited.iter().filter(|r| status.status.contains_key(*r)) {
                            if !known.contains_key(rel) {
                                let at = git::last_commit_at(&git, &root, rel);
                                known.insert(rel.clone(), at);
                            }
                        }
                        let mut roots = vec![root.to_string_lossy().into_owned()];
                        if let Some(real) = real.map(|r| r.to_string_lossy().into_owned())
                            && !roots.contains(&real)
                        {
                            roots.push(real);
                        }
                        (id, Roots(roots), status, known)
                    })
                    .collect::<Vec<_>>()
            })
            .await;
            let job = move |actor: &mut Actor| {
                actor.files.git_flying = false;
                let Ok(done) = done else { return };
                for (id, roots, status, commits) in done {
                    let cache = actor.files.benches.entry(id.clone()).or_default();
                    // Arquivo que entrou ou saiu do `status` pode ser novo ou
                    // apagado: a lista do ⌘P é relida.
                    if !cache.git.status.keys().eq(status.status.keys()) {
                        actor.files.listings.remove(&id);
                    }
                    cache.roots = Some(roots);
                    cache.git = status;
                    cache.commits = commits;
                }
                actor.files_publish();
            };
            let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
        });
    }

    /// Resolve no disco a pasta real das bancadas que ainda não a têm. A
    /// bancada cuja pasta real é outra se remonta no chat com ela.
    fn files_probe_roots(&mut self) {
        if self.files.roots_flying {
            return;
        }
        let missing: Vec<(String, String)> = self
            .org
            .state
            .workbenches
            .iter()
            .map(|b| (b.id.clone(), b.url_path(&self.org.home)))
            .filter(|(_, given)| !self.files.real_roots.contains_key(given))
            .collect();
        if missing.is_empty() {
            return;
        }
        self.files.roots_flying = true;
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            let done = tokio::task::spawn_blocking(move || {
                missing
                    .into_iter()
                    .map(|(id, given)| {
                        let real = std::fs::canonicalize(&given)
                            .ok()
                            .map(|r| r.to_string_lossy().into_owned());
                        (id, given, real)
                    })
                    .collect::<Vec<_>>()
            })
            .await;
            let job = move |actor: &mut Actor| {
                actor.files.roots_flying = false;
                let Ok(done) = done else { return };
                for (id, given, real) in done {
                    let other = real.as_ref().is_some_and(|r| *r != given);
                    actor.files.real_roots.insert(given, real);
                    if other {
                        actor.chat_refresh(&id);
                    }
                }
            };
            let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
        });
    }

    fn files_probe_disk(&mut self, topics: &HashSet<Topic>) {
        let mut jobs = Vec::new();
        for topic in topics {
            let Topic::File(id, rel) = topic else {
                continue;
            };
            let Some(root) = self.files_root(id.as_str()) else {
                continue;
            };
            let Ok(path) = disk::resolve(&root, rel) else {
                continue;
            };
            let key = (id.to_string(), rel.clone());
            let cache = self.files.files.get(&key);
            let head = self
                .files
                .benches
                .get(id.as_str())
                .map(|b| b.git.head.clone());
            let relog = match (cache, head) {
                (None, head) => Some(head.flatten()),
                (Some(c), Some(head)) if c.log_head != head => Some(head),
                _ => None,
            };
            jobs.push(StatJob {
                bench: key.0,
                rel: key.1,
                path,
                known: cache.and_then(|c| c.read.version.clone()),
                root,
                relog,
            });
        }
        if jobs.is_empty() {
            return;
        }
        self.files.stat_flying = true;
        let git = self.user_git();
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            let done = tokio::task::spawn_blocking(move || {
                jobs.into_iter()
                    .filter_map(|job| {
                        let now = disk::stat(&job.path);
                        let fresh = (job.known.is_none() || now != job.known)
                            .then(|| load(&job.path, &job.rel));
                        let log = job
                            .relog
                            .map(|head| (head, git::log(&git, &job.root, &job.rel)));
                        (fresh.is_some() || log.is_some())
                            .then_some((job.bench, job.rel, fresh, log))
                    })
                    .collect::<Vec<_>>()
            })
            .await;
            let job = move |actor: &mut Actor| {
                actor.files.stat_flying = false;
                let Ok(done) = done else { return };
                let changed = !done.is_empty();
                for (bench, rel, fresh, log) in done {
                    let cache = actor.files.files.entry((bench.clone(), rel)).or_default();
                    if let Some((read, syntax)) = fresh {
                        if read.exists != cache.read.exists {
                            actor.files.listings.remove(&bench);
                        }
                        cache.read = read;
                        cache.syntax = syntax;
                    }
                    if let Some((head, log)) = log {
                        cache.log_head = head;
                        cache.log = log;
                    }
                }
                if changed {
                    actor.files_publish();
                }
            };
            let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
        });
    }

    /// Os arquivos que os agentes editaram na conversa atual: os que pedem a
    /// hora do último commit.
    fn files_edited(&self, id: &str) -> BTreeSet<String> {
        let Some(bench) = self.files_bench(id) else {
            return BTreeSet::new();
        };
        let roots = self.files_roots(id);
        let agents = self.files_agents(bench);
        attribution::touches(&agents, &roots)
            .into_iter()
            .filter(|t| t.kind == crate::protocol::files::TouchKind::Edit)
            .map(|t| t.path)
            .collect()
    }

    fn files_roots(&self, id: &str) -> Roots {
        self.files
            .benches
            .get(id)
            .and_then(|b| b.roots.clone())
            .unwrap_or_else(|| {
                Roots(
                    self.files_bench(id)
                        .map(|b| vec![b.url_path(&self.org.home)])
                        .unwrap_or_default(),
                )
            })
    }

    /// Os turnos de cada agente da bancada na conversa atual dele. Shell não
    /// tem turno.
    fn files_agents<'a>(&'a self, bench: &'a WorkbenchConfig) -> Vec<AgentTurns<'a>> {
        let Some(rt) = self.chat_runtime() else {
            return Vec::new();
        };
        bench
            .nodes
            .iter()
            .filter(|n| n.kind == NodeKind::Agent)
            .filter_map(|n| {
                let (turns, live) = rt.agent_turns(&bench.id, &n.id, n.conversation_id.as_deref());
                Some(AgentTurns {
                    node: crate::commons::ids::NodeId::new(n.id.clone()).ok()?,
                    turns,
                    live,
                    working: rt.working(&bench.id, &n.id),
                })
            })
            .collect()
    }

    /// O estado de um tópico do editor com o que o cache tem; `None` enquanto
    /// falta o git (bancada) ou o disco (arquivo).
    fn files_body(&self, topic: &Topic) -> Option<EventBody> {
        let id = bench_of(topic);
        let bench = self.files_bench(id)?;
        let cache = self.files.benches.get(id);
        let roots = self.files_roots(id);
        let agents = self.files_agents(bench);
        let touches = attribution::touches(&agents, &roots);
        match topic {
            Topic::Files(_) => {
                let cache = cache?;
                Some(EventBody::Files(self.files_state(bench, cache, &touches)))
            }
            Topic::File(_, rel) => {
                let file = self.files.files.get(&(id.to_owned(), rel.clone()))?;
                Some(EventBody::File(Box::new(file_state(rel, file, &touches))))
            }
            _ => None,
        }
    }

    fn files_state(
        &self,
        bench: &WorkbenchConfig,
        cache: &BenchCache,
        touches: &[Touch<'_>],
    ) -> FilesState {
        let commits: HashMap<String, SystemTime> = cache
            .commits
            .iter()
            .filter_map(|(k, v)| Some((k.clone(), (*v)?)))
            .collect();
        // Só entra como pendente o arquivo que o git já datou: antes disso a
        // edição podia já estar no último commit.
        let dated: BTreeMap<String, GitStatus> = cache
            .git
            .status
            .iter()
            .filter(|(rel, _)| cache.commits.contains_key(*rel))
            .map(|(rel, letter)| (rel.clone(), *letter))
            .collect();
        let activity = attribution::bench(touches, &dated, &commits);
        FilesState {
            root: bench.url_path(&self.org.home),
            branch: cache.git.branch.clone(),
            status: cache.git.status.clone(),
            changes: activity.changes,
            read_only: activity.read_only,
            touched: activity.touched,
            layout: bench.editor.clone().unwrap_or_default(),
        }
    }

    /// Publica o que mudou. Os toques de cada bancada saem uma vez por
    /// chamada, e o `file/…` cujo texto e toques não mudaram nem se remonta.
    pub(super) fn files_publish(&mut self) {
        let mut by_bench: BTreeMap<String, Vec<Topic>> = BTreeMap::new();
        for topic in self.files_topics() {
            by_bench
                .entry(bench_of(&topic).to_owned())
                .or_default()
                .push(topic);
        }
        let mut built: Vec<(Topic, EventBody, Option<u64>)> = Vec::new();
        for (id, topics) in &by_bench {
            let Some(bench) = self.files_bench(id) else {
                continue;
            };
            let roots = self.files_roots(id);
            let agents = self.files_agents(bench);
            let touches = attribution::touches(&agents, &roots);
            for topic in topics {
                match topic {
                    Topic::Files(_) => {
                        if let Some(cache) = self.files.benches.get(id) {
                            let state = self.files_state(bench, cache, &touches);
                            built.push((topic.clone(), EventBody::Files(state), None));
                        }
                    }
                    Topic::File(_, rel) => {
                        let Some(file) = self.files.files.get(&(id.clone(), rel.clone())) else {
                            continue;
                        };
                        let mark = file_mark(file, rel, &touches);
                        if self.files.marks.get(topic) == Some(&mark)
                            && self.files.published.contains_key(topic)
                        {
                            continue;
                        }
                        let body = EventBody::File(Box::new(file_state(rel, file, &touches)));
                        built.push((topic.clone(), body, Some(mark)));
                    }
                    _ => {}
                }
            }
        }
        for (topic, body, mark) in built {
            if let Some(mark) = mark {
                self.files.marks.insert(topic.clone(), mark);
            }
            if self.files.published.get(&topic) == Some(&body) {
                continue;
            }
            self.publish(&Event {
                topic: topic.clone(),
                body: body.clone(),
            });
            self.files.published.insert(topic, body);
        }
    }

    /// Os comandos `files_*` e `file_*`. `None`: a resposta sai quando o
    /// trabalho fora do ator terminar.
    pub(super) fn files_command(
        &mut self,
        client: ClientId,
        re: u64,
        kind: CommandKind,
    ) -> Option<Reply> {
        let id = match &kind {
            CommandKind::FilesList(c) => c.workbench.clone(),
            CommandKind::FilesFind(c) => c.workbench.clone(),
            CommandKind::FilesSearch(c) => c.workbench.clone(),
            CommandKind::FileWrite(c) => c.workbench.clone(),
            CommandKind::FileSymbols(c) => c.workbench.clone(),
            CommandKind::FileSyntax(c) => c.workbench.clone(),
            CommandKind::FilesLayout(c) => c.workbench.clone(),
            _ => return None,
        };
        let Some(root) = self.files_root(id.as_str()) else {
            return Some(Reply::err(re, format!("bancada desconhecida '{id}'")));
        };
        match kind {
            CommandKind::FilesLayout(c) => {
                let layout = c.layout.normalized();
                if let Some(bench) = self
                    .org
                    .state
                    .workbenches
                    .iter_mut()
                    .find(|b| b.id == id.as_str())
                {
                    bench.editor = Some(layout);
                }
                self.persist();
                self.files_publish();
                Some(Reply::ok(re))
            }
            CommandKind::FilesList(c) => {
                self.files_spawn(client, re, move || {
                    tree::list(&root, &c.dir)
                        .map(|entries| Reply::with(re, &FilesListReply { entries }))
                });
                None
            }
            CommandKind::FilesFind(c) => {
                let first = self.files_first(&id);
                let limit = c.limit.unwrap_or(FIND_LIMIT);
                let now = SystemTime::now();
                let cached = self
                    .files
                    .listings
                    .get(id.as_str())
                    .filter(|(_, at)| now.duration_since(*at).unwrap_or_default() < LISTING_TTL)
                    .map(|(all, _)| Arc::clone(all));
                let inbox = self.inbox.clone();
                let bench = id.to_string();
                tokio::spawn(async move {
                    let done = tokio::task::spawn_blocking(move || {
                        let fresh = cached.is_none();
                        let all = cached.unwrap_or_else(|| Arc::new(tree::files(&root)));
                        let items = tree::find(&all, &c.query, &first, limit);
                        (fresh.then_some(all), items)
                    })
                    .await;
                    let job = move |actor: &mut Actor| {
                        let reply = match done {
                            Ok((fresh, items)) => {
                                if let Some(all) = fresh {
                                    actor.files.listings.insert(bench, (all, now));
                                }
                                Reply::with(re, &FilesFindReply { items })
                            }
                            Err(_) => Reply::err(re, "a busca não terminou"),
                        };
                        actor.send_reply(client, &reply);
                    };
                    let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
                });
                None
            }
            CommandKind::FilesSearch(c) => {
                let limit = c.limit.unwrap_or(SEARCH_LIMIT);
                self.files_spawn(client, re, move || {
                    let (matches, truncated) =
                        tree::search(&root, &c.query, c.regex, c.case_sensitive, limit)?;
                    Ok(Reply::with(re, &FilesSearchReply { matches, truncated }))
                });
                None
            }
            CommandKind::FileSymbols(c) => {
                self.files_spawn(client, re, move || {
                    let path = disk::resolve(&root, &c.path)?;
                    let read = disk::read(&path);
                    let text = read.text_or_error()?;
                    let symbols = symbols::symbols(language_of(&c.path), text);
                    Ok(Reply::with(re, &FileSymbolsReply { symbols }))
                });
                None
            }
            CommandKind::FileSyntax(c) => {
                self.files_spawn(client, re, move || {
                    let rel = normalize_rel(&root, &c.path)?;
                    let spans = syntax::service::spans(&rel, &c.text);
                    Ok(Reply::with(re, &FileSyntaxReply { rev: c.rev, spans }))
                });
                None
            }
            CommandKind::FileWrite(c) => {
                let rel = match normalize_rel(&root, &c.path) {
                    Ok(rel) => rel,
                    Err(error) => return Some(Reply::err(re, error.to_string())),
                };
                let inbox = self.inbox.clone();
                let bench = id.to_string();
                tokio::spawn(async move {
                    let done = tokio::task::spawn_blocking(move || {
                        let path = disk::resolve(&root, &rel)?;
                        let existed = path.is_file();
                        let version = disk::write(&path, &c.text, &c.version, c.force)?;
                        let loaded = load(&path, &rel);
                        Ok::<_, FilesError>((rel, version, loaded, existed))
                    })
                    .await;
                    let job = move |actor: &mut Actor| {
                        let reply = match done {
                            Ok(Ok((rel, version, (read, syntax), existed))) => {
                                if !existed {
                                    actor.files.listings.remove(&bench);
                                }
                                // A tela que gravou já tem o texto: o tópico vai
                                // com a versão nova para os outros e para ela.
                                if let Some(cache) = actor.files.files.get_mut(&(bench, rel)) {
                                    cache.read = read;
                                    cache.syntax = syntax;
                                }
                                actor.files_publish();
                                Reply::with(re, &FileWriteReply { version })
                            }
                            Ok(Err(error)) => error_reply(re, &error),
                            Err(_) => Reply::err(re, "a gravação não terminou"),
                        };
                        actor.send_reply(client, &reply);
                    };
                    let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
                });
                None
            }
            _ => None,
        }
    }

    /// Os primeiros do ⌘P vazio: as mudanças pendentes e as abas abertas.
    fn files_first(&self, id: &WorkbenchId) -> Vec<String> {
        let mut first: Vec<String> = Vec::new();
        if let Some(EventBody::Files(state)) = self.files_body(&Topic::Files(id.clone())) {
            for change in &state.changes {
                for file in &change.files {
                    if !first.contains(&file.path) {
                        first.push(file.path.clone());
                    }
                }
            }
            for tab in state.layout.open_tabs() {
                if !first.contains(&tab) {
                    first.push(tab);
                }
            }
        } else if let Some(layout) = self
            .files_bench(id.as_str())
            .and_then(|b| b.editor.as_ref())
        {
            first = layout.open_tabs();
        }
        first
    }

    /// Roda `work` fora do ator e responde a `client` quando acabar.
    fn files_spawn(
        &self,
        client: ClientId,
        re: u64,
        work: impl FnOnce() -> Result<Reply, FilesError> + Send + 'static,
    ) {
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            let reply = match tokio::task::spawn_blocking(work).await {
                Ok(Ok(reply)) => reply,
                Ok(Err(error)) => error_reply(re, &error),
                Err(_) => Reply::err(re, "a leitura não terminou"),
            };
            let job = move |actor: &mut Actor| actor.send_reply(client, &reply);
            let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
        });
    }

    /// As citações do `chat_send`: lê os trechos fora do ator e devolve o
    /// texto com os blocos na frente, ou o erro de um arquivo que não abre.
    pub(super) fn files_quotes(
        &self,
        workbench: &WorkbenchId,
        quotes: Vec<Quote>,
        text: String,
        then: impl FnOnce(&mut Actor, Result<String, String>) + Send + 'static,
    ) {
        let root = self.files_root(workbench.as_str());
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            let done = tokio::task::spawn_blocking(move || {
                let root = root.ok_or_else(|| "bancada desconhecida".to_owned())?;
                let mut blocks = Vec::new();
                for quote in &quotes {
                    let rel = normalize_rel(&root, &quote.path).map_err(|e| e.to_string())?;
                    let path = disk::resolve(&root, &rel).map_err(|e| e.to_string())?;
                    let read = disk::read(&path);
                    let body = read.text_or_error().map_err(|e| e.to_string())?;
                    blocks.push(service::quote_block(&rel, quote.from, quote.to, body));
                }
                Ok(service::with_quotes(&blocks, &text))
            })
            .await
            .unwrap_or_else(|_| Err("a leitura das citações não terminou".to_owned()));
            let job = move |actor: &mut Actor| then(actor, done);
            let _ = inbox.send(super::Msg::Run(Box::new(job))).await;
        });
    }
}

fn bench_of(topic: &Topic) -> &str {
    match topic {
        Topic::Files(id) | Topic::File(id, _) => id.as_str(),
        _ => "",
    }
}

/// O caminho como o contrato o escreve: relativo à raiz, com `/`, sem `./`.
/// `..` e absoluto fora da raiz são recusados.
fn normalize_rel(root: &Path, rel: &str) -> Result<String, FilesError> {
    let path = disk::resolve(root, rel)?;
    let inside = path.strip_prefix(root).map_err(|_| FilesError::Outside)?;
    let parts: Vec<String> = inside
        .components()
        .map(|c| c.as_os_str().to_string_lossy().into_owned())
        .collect();
    if parts.is_empty() {
        return Err(FilesError::Missing);
    }
    Ok(parts.join("/"))
}

fn file_state(rel: &str, cache: &FileCache, touches: &[Touch<'_>]) -> FileState {
    let read = &cache.read;
    let activity = attribution::file(touches, rel, read.text.as_deref());
    let mut history = activity.history;
    history.extend(cache.log.iter().cloned());
    history.sort_by_key(|(at, _)| std::cmp::Reverse(*at));
    FileState {
        path: rel.to_owned(),
        exists: read.exists,
        binary: read.binary,
        too_large: read.too_large,
        text: read.text.clone(),
        version: read.version.clone(),
        language: language_of(rel).to_owned(),
        lines: activity.lines,
        last: activity.last,
        locked_by: activity.locked_by,
        history: history.into_iter().map(|(_, h)| h).collect(),
        syntax: cache.syntax.clone().map(|spans| Syntax { spans }),
    }
}

/// Lê o arquivo e tira as cores junto, fora do ator: a análise só roda
/// quando o disco mudou.
fn load(path: &Path, rel: &str) -> (FileRead, Option<Arc<[u32]>>) {
    let read = disk::read(path);
    let syntax = read
        .text
        .as_deref()
        .and_then(|text| syntax::service::spans(rel, text));
    (read, syntax)
}

/// O que decide o `file/…`: o que se leu do disco, o git do arquivo e os
/// toques nele. O passo de um turno não muda depois de aparecer, então basta o
/// tamanho do diff dele.
fn file_mark(file: &FileCache, rel: &str, touches: &[Touch<'_>]) -> u64 {
    use std::hash::{Hash, Hasher};
    let mut hasher = std::collections::hash_map::DefaultHasher::new();
    // O texto também: duas gravações no mesmo milissegundo, do mesmo
    // tamanho, têm a mesma versão.
    file.read.hash(&mut hasher);
    file.log_head.hash(&mut hasher);
    file.log.len().hash(&mut hasher);
    for touch in touches.iter().filter(|t| t.path == rel) {
        touch.node.as_str().hash(&mut hasher);
        (touch.kind == crate::protocol::files::TouchKind::Edit).hash(&mut hasher);
        touch.at.hash(&mut hasher);
        touch.live.hash(&mut hasher);
        touch.busy.hash(&mut hasher);
        touch.message.hash(&mut hasher);
        touch.step.write.hash(&mut hasher);
        touch.step.diff.as_ref().map(Vec::len).hash(&mut hasher);
    }
    hasher.finish()
}
