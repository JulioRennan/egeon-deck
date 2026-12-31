//! O Duo dentro do ator: leva os acontecimentos ao [`Office`] e executa o que
//! ele manda. Nenhuma regra mora aqui.

use std::collections::{BTreeMap, BTreeSet, HashSet};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, SystemTime};

use super::{Actor, ClientId, HttpReply, Replier};
use crate::features::activity::model::{Activity, ActivitySummary};
use crate::features::agent::claude::transcript;
use crate::features::dispatch::Keystroke;
use crate::features::dispatch::request::TAG;
use crate::features::duo::book::Book;
use crate::features::duo::decider::{self, Consult, ProjectLine, Request};
use crate::features::duo::git::{self, Joined, Refused, Settled, Undelivered};
use crate::features::duo::model::{Cast, DuoId, Outcome, Profile, Role, Site, Task};
use crate::features::duo::notice::DuoNotice;
use crate::features::duo::office::{
    Ask, Lane, Move, Office, Order, Report, RoutineMove, Work, World, Write,
};
use crate::features::duo::photos::PhotoError;
use crate::features::duo::routine::Source;
use crate::features::duo::store::DuoStore;
use crate::features::duo::talk::Speaker;
use crate::features::duo::{bench, look, office, photos, show, view};
use crate::features::json_file::free_key;
use crate::features::permission::egeon_command::{self, Caller};
use crate::features::permission::model::{PermissionAnswer, PermissionAsk};
use crate::features::usage::PriceTable;
use crate::features::worktree::new_bench;
use crate::features::worktree::routes::{OrgSnapshot, WorktreeEffect};
use crate::log;
use crate::ports::notifier::{Notice, NoticeClick};
use crate::protocol::app::AppEffect;
use crate::protocol::duo::{
    DuoAnswer, DuoForget, DuoMove, DuoProfile, DuoRoutineAction, DuoRoutineMove, DuoRoutineSave,
    DuoRoutineTried, DuoSay, DuoTaskMove,
};
use crate::protocol::handler::RouteRequest;
use crate::protocol::message::{Event, EventBody, Reply, Topic};
use crate::protocol::route_replies::DuoSaid;
use crate::runtime::org::screen_id;

/// O CLI com que ele pensa e trabalha.
const AGENT: &str = "claude";
/// De quanto em quanto ele olha as bancadas.
const LOOK: Duration = Duration::from_secs(1);
/// De quanto em quanto se confere se as conversas delas andaram.
const WATCH: Duration = Duration::from_secs(20);

/// O que fazer com o que se leu para uma rotina.
type Looked = Box<dyn FnOnce(&mut Actor, Result<String, String>) + Send>;
/// O que fazer com o que o git mostrou de uma tarefa.
type Seen = Box<dyn FnOnce(&mut Actor, Result<Settled, Undelivered>) + Send>;

#[derive(Default)]
pub(super) struct DuoDesk {
    /// Lido no primeiro uso, que é o primeiro tique: as rotinas não esperam a
    /// tela abrir.
    pub(super) office: Option<Office>,
    /// As chamadas ao modelo em curso, e como encerrar cada uma.
    asking: BTreeMap<u64, Arc<AtomicBool>>,
    looked: Option<SystemTime>,
    watched: Option<SystemTime>,
    /// A última escrita vista na conversa de cada bancada.
    written: BTreeMap<String, SystemTime>,
    /// O que falta gravar, na ordem; uma gravação por vez.
    unsaved: Vec<Write>,
    saving: bool,
    creating: bool,
    /// Uma junção por vez.
    merging: bool,
    /// A conversa que a janela tem na sua frente, e a janela que o disse.
    viewed: Option<(ClientId, String)>,
    /// Os avisos de cada Duo que ainda podem estar na central.
    notices: BTreeMap<String, Vec<String>>,
}

fn millis(at: SystemTime) -> u64 {
    at.duration_since(SystemTime::UNIX_EPOCH)
        .map_or(0, |d| u64::try_from(d.as_millis()).unwrap_or(u64::MAX))
}

pub(super) fn now() -> u64 {
    millis(SystemTime::now())
}

fn envelope(profile: &Profile, text: &str) -> String {
    format!("{TAG} mensagem de {}\n\n{text}", bench::signature(profile))
}

impl Actor {
    pub(super) fn duo_store(&self) -> DuoStore {
        DuoStore::new(self.config.paths.home())
    }

    pub(super) fn office(&mut self) -> &mut Office {
        if self.duo.office.is_none() {
            let loaded = self.duo_store().load();
            for file in &loaded.broken {
                log!("duo: {} não abriu e ficou guardado", file.display());
            }
            let mut office = Office::load(loaded.book, loaded.rooms);
            office.set_zone(jiff::tz::TimeZone::system());
            office.set_projects(self.duo_projects());
            self.duo.office = Some(office);
        }
        self.duo
            .office
            .get_or_insert_with(|| Office::load(Book::default(), BTreeMap::new()))
    }

    pub(super) fn duo_projects(&self) -> Vec<ProjectLine> {
        self.org
            .state
            .workspaces
            .iter()
            .flat_map(|space| {
                space.projects.iter().map(|project| ProjectLine {
                    id: project.id.clone(),
                    name: project.name.clone(),
                    space: space.name.clone(),
                    space_id: space.id.clone(),
                })
            })
            .collect()
    }

    pub(super) fn duo_snapshot(&mut self) -> Event {
        let store = self.duo_store();
        let mut state = view::state(self.office());
        for duo in &mut state.duos {
            let Ok(id) = DuoId::new(&duo.profile.id) else {
                continue;
            };
            let folder = store.photos(&id);
            for image in duo.lines.iter_mut().flat_map(|l| &mut l.images) {
                *image = folder.join(&*image).to_string_lossy().into_owned();
            }
        }
        let benches = state.duos.iter().filter_map(|d| {
            let id = DuoId::new(&d.profile.id).ok()?;
            Some(self.duo.office.as_ref()?.reach(&id).into_iter().cloned())
        });
        let benches: Vec<look::Bench> = benches.flatten().collect();
        state.benches = benches.iter().filter_map(|b| self.duo_drawn(b)).collect();
        Event {
            topic: Topic::Duos,
            body: EventBody::Duos(state),
        }
    }

    // ── O relógio ──────────────────────────────────────────────────────────

    pub(super) fn duo_tick(&mut self, at: SystemTime) {
        let due = |last: Option<SystemTime>, every: Duration| {
            last.is_none_or(|l| at.duration_since(l).is_ok_and(|d| d >= every))
        };
        if !due(self.duo.looked, LOOK) {
            return;
        }
        self.duo.looked = Some(at);
        if self.office().duos().is_empty() {
            return;
        }
        self.duo_see();
        if due(self.duo.watched, WATCH) {
            self.duo.watched = Some(at);
            self.duo_watch();
        }
        let world = self.duo_world(at);
        self.office().tick(millis(at), &world);
        self.duo_run();
    }

    /// Avanço é a conversa do agente crescer: a tela dele se mexe mesmo quando
    /// ele está preso (D7).
    fn duo_watch(&mut self) {
        for bench in self.office().benches() {
            let newest = self
                .org
                .state
                .workbenches
                .iter()
                .find(|w| w.id == bench)
                .into_iter()
                .flat_map(|w| &w.nodes)
                .filter_map(|n| n.transcript.as_deref())
                .filter_map(|t| last_write(Path::new(t)))
                .max();
            let Some(newest) = newest else { continue };
            if self.duo.written.insert(bench.clone(), newest) != Some(newest) {
                self.office().moved(&bench, now());
            }
        }
    }

    fn duo_world(&mut self, at: SystemTime) -> World {
        let mine = self.office().benches();
        let mut world = World {
            benches: self
                .org
                .state
                .workbenches
                .iter()
                .map(|w| w.id.clone())
                .collect(),
            ..World::default()
        };
        let coordination = &self.dispatch.coordination;
        for bench in &self.org.state.workbenches {
            if !mine.contains(&bench.id) {
                continue;
            }
            let cast = self.duo_cast(&bench.id);
            for role in [&cast.maestro, &cast.reviewer] {
                let address = format!("{}/{role}", bench.name);
                match coordination
                    .dispatcher
                    .target(&address)
                    .map(|t| t.activity())
                {
                    Some(Activity::Failed(why)) => {
                        world.failed.insert(bench.id.clone(), why.clone());
                    }
                    Some(Activity::Retrying { .. }) => {
                        world.failed.insert(bench.id.clone(), String::new());
                    }
                    _ => {}
                }
            }
            let asks = coordination.desk.pending_at(&bench.name, at);
            world
                .asks
                .extend(asks.into_iter().map(|a| ask(&bench.id, a)));
        }
        world
    }

    // ── As ordens ──────────────────────────────────────────────────────────

    pub(super) fn duo_run(&mut self) {
        loop {
            let orders = self.office().take();
            if orders.is_empty() {
                break;
            }
            for order in orders {
                self.duo_order(order);
            }
        }
        if self.office().take_changed() {
            let event = self.duo_snapshot();
            self.publish(&event);
        }
        self.duo_save();
    }

    fn duo_order(&mut self, order: Order) {
        match order {
            Order::Ask {
                call,
                duo,
                lane,
                request,
            } => self.duo_ask(call, &duo, lane, &request),
            Order::Cancel { call } => {
                if let Some(stop) = self.duo.asking.remove(&call) {
                    stop.store(true, Ordering::Relaxed);
                }
            }
            Order::Open {
                duo,
                task,
                project,
                branch,
                again,
                name,
            } => self.duo_open(duo, task, project, branch, again, name),
            Order::Survey {
                duo,
                task,
                project,
                site,
            } => self.duo_survey(duo, task, project, site),
            Order::Send {
                duo,
                workbench,
                node,
                text,
                photos,
            } => self.duo_send(&duo, &workbench, &node, &text, &photos),
            Order::Withdraw {
                duo,
                workbench,
                node,
                text,
            } => {
                let prompt = self
                    .duo_profile_of(duo.as_str())
                    .map(|p| envelope(p, &text));
                let address = self.duo_address(&workbench, &node);
                if let (Some(prompt), Some(address)) = (prompt, address) {
                    let dispatcher = &mut self.dispatch.coordination.dispatcher;
                    dispatcher.withdraw(&address, &prompt);
                }
            }
            Order::Interrupt { workbench, node } => {
                self.duo_interrupt(&workbench, node.as_deref());
            }
            Order::Restart { workbench, node } => {
                let Some(index) = self.duo_bench(&workbench) else {
                    return;
                };
                let nodes = &self.org.state.workbenches[index].nodes;
                let found = nodes.iter().position(|n| n.id == node);
                if let Some(position) = found {
                    let config = nodes[position].clone();
                    self.restart_node(index, position, config);
                }
            }
            Order::Allow { ask } => self.duo_answer_ask(&ask, |desk, at| {
                desk.answer(&ask, PermissionAnswer::Allow, "pelo Duo", at)
            }),
            Order::Refuse { ask, why } => {
                self.duo_answer_ask(&ask, |desk, at| desk.refuse(&ask, &why, "pelo Duo", at))
            }
            Order::Choose { ask, choice } => self.duo_answer_ask(&ask, |desk, at| {
                desk.first_question_choice(&ask, &choice, at)
                    .is_some_and(|choices| desk.answer_choices(&ask, &choices, at))
            }),
            Order::Look {
                duo,
                routine,
                since,
                sources,
            } => self.duo_look(
                &duo.clone(),
                sources,
                Box::new(move |actor: &mut Actor, data| {
                    actor.office().looked(&duo, &routine, since, data, now());
                    actor.duo_run();
                }),
            ),
            Order::Settle { work, midway } => {
                let (duo, task) = (work.duo.clone(), work.task.clone());
                self.duo_settle(
                    work,
                    midway,
                    Box::new(move |actor, seen| {
                        actor.office().settled(&duo, &task, seen, now());
                        actor.duo_closed(&duo, &task);
                        actor.duo_run();
                    }),
                );
            }
            Order::Closed { duo, task } => self.duo_closed(&duo, &task),
            Order::Compare { work, fetch } => self.duo_compare(work, fetch),
            Order::Knock { duo, task, url } => self.duo_knock(duo, task, url),
            Order::Rouse { duo, workbench } => self.duo_rouse(&duo, &workbench),
            Order::Clear { work, force } => self.duo_clear(work, force),
            Order::Inspect { duo, benches } => self.duo_inspect(duo, &benches),
            Order::Change {
                duo,
                workbench,
                what,
            } => self.duo_change(&duo, &workbench, what),
            Order::Notify(notice) => self.duo_notify(notice),
            Order::Write(write) => {
                if let Write::Line(duo, line) = &write
                    && line.by == Speaker::Duo
                    && !line.text.is_empty()
                {
                    let owes = self.office().is_answering(duo);
                    self.speech_duo_said(duo.as_str(), &line.text, owes);
                }
                self.duo.unsaved.push(write);
            }
        }
    }

    fn duo_call(&self, profile: &Profile, request: &Request, timeout: Duration) -> Option<Consult> {
        let command = decider::command(
            profile,
            self.org.profiles.get(AGENT)?,
            &self.base_environment(),
            &self.config.default_cwd,
            self.config.paths.home().to_path_buf(),
            request,
            timeout,
        )?;
        let folder = self.duo_store().photos(&profile.id);
        let photos = request.photos.iter().map(|p| folder.join(p)).collect();
        Some(Consult { command, photos })
    }

    fn duo_ask(&mut self, call: u64, duo: &DuoId, lane: Lane, request: &Request) {
        let profile = self
            .office()
            .duos()
            .iter()
            .find(|d| d.profile.id == *duo)
            .map(|d| d.profile.clone());
        let profile = profile.map(|p| p.for_lane(lane == Lane::Routine));
        let Some(consult) = profile.and_then(|p| self.duo_call(&p, request, lane.timeout())) else {
            let missing = Err(NO_CLAUDE.to_owned());
            return self.office().answered(call, missing, now());
        };
        let runner = self.drivers.runner.clone();
        let stop = Arc::new(AtomicBool::new(false));
        self.duo.asking.insert(call, stop.clone());
        self.blocking(
            move || consult.run(&*runner, &stop),
            Box::new(move |actor: &mut Actor, done| {
                actor.duo.asking.remove(&call);
                actor.duo_see();
                actor.office().answered(call, done.and_then(|a| a), now());
                actor.duo_run();
            }),
        );
    }

    /// Lê, fora do ator, o que a rotina pode olhar.
    fn duo_look(&mut self, duo: &DuoId, sources: Vec<Source>, then: Looked) {
        self.duo_see();
        let Some(profile) = self.duo_profile_of(duo.as_str()).cloned() else {
            return;
        };
        let projects = self.office().projects_of(&profile).into_iter();
        let mine: Vec<String> = projects.map(|p| p.id).collect();
        let benches = self.office().reach(duo).into_iter().cloned().collect();
        let snapshot = OrgSnapshot {
            workbenches: vec![],
            workspaces: self.org.state.workspaces.clone(),
        };
        let mut sight = look::Sight {
            sources,
            benches,
            folders: vec![],
            workbenches: self.config.paths.workbenches_dir(),
            env: self.base_environment(),
        };
        let (runner, git, home) = (
            self.drivers.runner.clone(),
            self.user_git(),
            self.org.home.clone(),
        );
        self.blocking(
            move || {
                if sight.sources.contains(&Source::IssuesAndPrs) {
                    sight.folders = look::folders(&git, &snapshot, &mine, &home);
                }
                look::read(&*runner, &sight)
            },
            Box::new(move |actor: &mut Actor, data| then(actor, data.and_then(|d| d))),
        );
    }

    fn duo_open(
        &mut self,
        duo: DuoId,
        task: DuoId,
        project: String,
        branch: String,
        again: bool,
        name: String,
    ) {
        let found = self.office().duos().iter().find(|d| d.profile.id == duo);
        let Some((profile, closed)) = found.map(|d| {
            let done = |t: &Task| t.id == task && t.outcome == Some(Outcome::Done);
            (d.profile.clone(), d.tasks.iter().any(done))
        }) else {
            return;
        };
        let snapshot = OrgSnapshot {
            workbenches: self.org.state.workbenches.clone(),
            workspaces: self.org.state.workspaces.clone(),
        };
        let (home, git, links, runner) = (
            self.org.home.clone(),
            self.user_git(),
            self.drivers.links.clone(),
            self.drivers.runner.clone(),
        );
        let template = (bench::signature(&profile), bench::template(&profile, AGENT));
        let work = move || -> Result<(Site, Vec<WorktreeEffect>), String> {
            // A pasta do projeto pode estar em outra branch, ou meses atrás: a
            // tarefa sai da principal de agora (D39).
            let starts = git::starts(&git, &*runner, &snapshot, &project, &home)?;
            let branch = if again {
                // Sem a branch, uma nova sairia vazia no lugar do que ela fez.
                if closed && git::free_branch(&git, &snapshot, &project, &branch, &home)? == branch
                {
                    return Err(format!("a branch {branch}, onde estava, não existe mais"));
                }
                branch
            } else {
                git::free_branch(&git, &snapshot, &project, &branch, &home)?
            };
            let (reply, mut effects) = new_bench::open(
                &git,
                &snapshot,
                new_bench::Request {
                    project: &project,
                    branch: &branch,
                    base: new_bench::Base::Each(&starts),
                    name: Some(&name),
                    template: Some(&template),
                },
                &home,
                &|target, link| links.symlink(target, link),
            );
            let Some(WorktreeEffect::AddWorkbench { config, .. }) = effects.first_mut() else {
                let why = reply.json["error"].as_str().unwrap_or("o git recusou");
                return Err(why.to_owned());
            };
            // Os dois agentes são dele, e não de um template da sua lista.
            config.template = None;
            let root = config.url_path(&home);
            let places = git::places(&git, &snapshot, &project, &root, &home)?;
            let base = places.first().map(|p| p.base.clone()).unwrap_or_default();
            let site = Site {
                workbench: config.id.clone(),
                branch,
                base,
                places,
                cast: Cast::default(),
            };
            Ok((site, effects))
        };
        self.blocking(
            work,
            Box::new(move |actor: &mut Actor, done| {
                let site = done.and_then(|opened| opened).map(|(site, effects)| {
                    for effect in effects {
                        actor.apply_worktree_behind(effect);
                    }
                    site
                });
                if let Err(why) = &site {
                    log!("duo: a bancada de \"{}\" não abriu — {why}", task.as_str());
                }
                actor.office().opened(&duo, &task, site, now());
                actor.duo_run();
            }),
        );
    }

    pub(super) fn duo_profile_of(&self, duo: &str) -> Option<&Profile> {
        let duos = self.duo.office.as_ref()?.duos();
        duos.iter()
            .map(|d| &d.profile)
            .find(|p| p.id.as_str() == duo)
    }

    pub(super) fn duo_bench(&self, workbench: &str) -> Option<usize> {
        self.org
            .state
            .workbenches
            .iter()
            .position(|w| w.id == workbench)
    }

    fn duo_address(&self, workbench: &str, node: &str) -> Option<String> {
        let bench = &self.org.state.workbenches[self.duo_bench(workbench)?];
        Some(format!("{}/{node}", bench.name))
    }

    fn duo_send(
        &mut self,
        duo: &DuoId,
        workbench: &str,
        node: &str,
        text: &str,
        photos: &[String],
    ) {
        // Reaberto o app, a bancada ainda não subiu; a que dormiu acorda com a
        // mensagem na fila (decisão 108).
        if !self.org.live.contains(workbench) {
            self.open_terminals(workbench);
        }
        let sender = self.duo_profile_of(duo.as_str()).cloned();
        let reviews = self.duo_cast(workbench).role(node) == Some(Role::Reviewer);
        if let Some(profile) = sender.as_ref().filter(|_| reviews) {
            self.duo_reviewer(workbench, profile);
        }
        let sent = match (sender, self.duo_address(workbench, node)) {
            (Some(sender), Some(address)) => {
                let prompt = envelope(&sender, text);
                let folder = self.duo_store().photos(&sender.id);
                let images = photos
                    .iter()
                    .map(|p| folder.join(p).to_string_lossy().into_owned())
                    .collect();
                let dispatcher = &mut self.dispatch.coordination.dispatcher;
                dispatcher.enqueue_from_duo(&address, prompt, images)
            }
            _ => false,
        };
        if !sent {
            self.office().unsent(workbench, node);
        }
    }

    /// O Esc de quem está no meio de um turno. Parado, ele só apagaria o que
    /// você tivesse escrito no terminal.
    fn duo_interrupt(&mut self, workbench: &str, node: Option<&str>) {
        let Some(index) = self.duo_bench(workbench) else {
            return;
        };
        let bench = &self.org.state.workbenches[index];
        let terminals: Vec<_> = bench
            .nodes
            .iter()
            .filter(|n| node.is_none_or(|wanted| wanted == n.id))
            .filter(|n| {
                let address = format!("{}/{}", bench.name, n.id);
                let target = self.dispatch.coordination.dispatcher.target(&address);
                target.is_some_and(|t| *t.activity() == Activity::Working)
            })
            .filter_map(|n| screen_id(&bench.id, &n.id))
            .collect();
        for terminal in terminals {
            if let Err(error) = self.write(&terminal, b"\x1b") {
                log!("duo: não interrompi {terminal} — {error}");
                continue;
            }
            self.dispatch_user_typed(&terminal, Keystroke::Cancel);
        }
    }

    fn duo_notify(&mut self, notice: DuoNotice) {
        let duo = notice.duo.as_str().to_owned();
        let reading = self.duo.viewed.as_ref().is_some_and(|(_, v)| *v == duo);
        if reading {
            return;
        }
        let at = SystemTime::now();
        // Sem central que toque, vale o som de atenção, como nos terminais.
        if notice.waits && !self.drivers.notifier.authorized() {
            let attention = self.org.profiles.get(AGENT).map(|p| p.attention_config());
            if let Some(a) = attention {
                let coordination = &mut self.dispatch.coordination;
                let sound = coordination.sound(a.sound.as_deref(), a.volume, at);
                self.dispatch_apply(sound.into_iter().collect());
            }
        }
        // Um por fala: a resposta seguinte não pode apagar a pergunta que
        // ainda espera você.
        let posted = self.duo.notices.entry(duo.clone()).or_default();
        let identifier = format!("egeon.duo/{duo}/{}-{}", millis(at), posted.len());
        posted.push(identifier.clone());
        self.drivers.notifier.post(Notice {
            identifier,
            title: notice.title,
            body: notice.body,
            click: NoticeClick::Duo(duo),
        });
    }

    fn duo_withdraw(&mut self, duo: &str) {
        for identifier in self.duo.notices.remove(duo).unwrap_or_default() {
            self.drivers.notifier.withdraw(&identifier);
        }
    }

    /// `ui_duo`: a conversa que está na sua frente. Lida, os avisos dela saem
    /// da central.
    pub(super) fn duo_viewed(&mut self, client: ClientId, duo: Option<String>) {
        if let Some(duo) = &duo {
            self.duo_withdraw(duo);
        }
        self.duo.viewed = duo.map(|d| (client, d));
    }

    /// A janela fechou ou caiu: ninguém está lendo.
    pub(super) fn duo_client_gone(&mut self, client: ClientId) {
        self.duo.viewed.take_if(|(who, _)| *who == client);
    }

    /// O clique no aviso: a conversa dele. Dispensado nesse meio-tempo, só a
    /// janela vem para a frente.
    pub(super) fn duo_clicked(&mut self, duo: String) {
        let known = self.office().duos().iter();
        if known.map(|d| d.profile.id.as_str()).any(|id| id == duo) {
            self.app_effect(AppEffect::OpenDuo { duo });
        } else {
            log!("notificação: o Duo {duo} já não existe");
        }
        self.app_effect(AppEffect::Activate);
    }

    /// Uma gravação por vez e na ordem: a do estado velho não pode chegar ao
    /// disco depois da do novo.
    fn duo_save(&mut self) {
        if self.duo.saving || self.duo.unsaved.is_empty() {
            return;
        }
        self.duo.saving = true;
        let (store, writes) = (self.duo_store(), std::mem::take(&mut self.duo.unsaved));
        self.blocking(
            move || save(&store, &writes),
            Box::new(|actor: &mut Actor, _| {
                actor.duo.saving = false;
                actor.duo_save();
            }),
        );
    }

    /// O app está fechando: o que falta vai para o disco antes.
    pub(super) fn duo_flush(&mut self) {
        save(&self.duo_store(), &std::mem::take(&mut self.duo.unsaved));
    }

    // ── O que a bancada faz ────────────────────────────────────────────────

    /// A bancada e o nó do endereço, se o que acontece ali interessa a um Duo.
    fn duo_place(&mut self, address: &str) -> Option<(String, String)> {
        let (name, node) = address.split_once('/')?;
        let bench = self
            .org
            .state
            .workbenches
            .iter()
            .find(|w| w.name == name)?
            .id
            .clone();
        let attended = self.office().attends(&bench);
        attended.then(|| (bench, node.to_owned()))
    }

    /// Os nomes das bancadas que um Duo toca: os avisos delas são dele.
    pub(super) fn duo_attended(&self) -> HashSet<String> {
        self.duo
            .office
            .as_ref()
            .map(|o| self.names_of(&o.quiet_benches()))
            .unwrap_or_default()
    }

    /// O resumo de cada bancada como a tela o mostra: nas de um Duo, quem chama
    /// você é ele, e não os terminais parados delas.
    pub(super) fn activity_on_screen(&self) -> BTreeMap<String, ActivitySummary> {
        let mut all = self.dispatch.coordination.dispatcher.activity_summary();
        let Some(office) = &self.duo.office else {
            return all;
        };
        let asking = self.names_of(&view::waiting_benches(office));
        for name in self.duo_attended() {
            if let Some(summary) = all.get_mut(&name) {
                summary.attention = u32::from(asking.contains(&name));
                summary.done = 0;
                summary.failed = summary.retrying;
            }
        }
        all
    }

    /// As tarefas que esperam você, para o número do ícone do app.
    pub(super) fn duo_waiting(&self) -> u32 {
        self.duo.office.as_ref().map_or(0, view::waiting)
    }

    fn names_of(&self, benches: &BTreeSet<String>) -> HashSet<String> {
        self.org
            .state
            .workbenches
            .iter()
            .filter(|w| benches.contains(&w.id))
            .map(|w| w.name.clone())
            .collect()
    }

    pub(super) fn duo_turn_started(&mut self, address: &str) {
        let Some((bench, node)) = self.duo_place(address) else {
            return;
        };
        let queued = self.dispatch.coordination.dispatcher.queued(address);
        self.office().read(&bench, &node, &queued);
        self.duo_run();
    }

    pub(super) fn duo_turn_ended(
        &mut self,
        address: &str,
        transcript: Option<PathBuf>,
        started_at: Option<SystemTime>,
    ) {
        let Some((bench, node)) = self.duo_place(address) else {
            return;
        };
        self.office().moved(&bench, now());
        // Quem deixou trabalho rodando ou espera um vizinho volta sozinho.
        if !self.duo_stands(address) {
            return;
        }
        let address = address.to_owned();
        self.blocking(
            move || {
                let prices = PriceTable::from_built_in();
                let context = transcript::Context {
                    now: SystemTime::now(),
                    prices: &prices,
                    images: None,
                    known: None,
                };
                transcript
                    .and_then(|path| {
                        transcript::last_turn(
                            &path,
                            started_at,
                            transcript::LAST_TURN_TAIL_BYTES,
                            &context,
                        )
                    })
                    .map_or_else(String::new, |(turn, _)| turn.reply_text)
            },
            Box::new(move |actor: &mut Actor, said| {
                // Outro recado pode ter começado um turno nesse meio-tempo.
                if !actor.duo_stands(&address) {
                    return;
                }
                let asking = actor.duo_activity(&address) == Some(Activity::Asking);
                let said: String = said.unwrap_or_default();
                actor.office().stopped(&bench, &node, asking, &said, now());
                actor.duo_run();
            }),
        );
    }

    fn duo_activity(&self, address: &str) -> Option<Activity> {
        let dispatcher = &self.dispatch.coordination.dispatcher;
        Some(dispatcher.target(address)?.activity().clone())
    }

    fn duo_stands(&self, address: &str) -> bool {
        matches!(
            self.duo_activity(address),
            Some(Activity::Ready | Activity::Waiting | Activity::Asking)
        )
    }

    fn duo_answer_ask(
        &mut self,
        id: &str,
        answer: impl FnOnce(
            &mut crate::features::permission::service::PermissionDesk,
            SystemTime,
        ) -> bool,
    ) {
        let at = SystemTime::now();
        let desk = &mut self.dispatch.coordination.desk;
        let address = desk
            .open(at)
            .iter()
            .find(|a| a.id == id)
            .map(|a| a.address.clone());
        if let (true, Some(address)) = (answer(desk, at), address) {
            self.dispatch_answered(&address, at);
        }
    }

    /// `egeon duo`: a tarefa por escrito, e o que a bancada relata.
    pub(super) fn duo_route(&mut self, request: &RouteRequest, reply: Replier) {
        let Some(origin) = request.origin.as_deref() else {
            let _ = reply.send(HttpReply::err(403, "esta conexão não veio de um terminal"));
            return;
        };
        let found = origin.split_once('/').and_then(|(name, node)| {
            let benches = &self.org.state.workbenches;
            let bench = benches.iter().find(|w| w.name == name)?;
            Some((bench.id.clone(), node.to_owned()))
        });
        let Some((bench, node)) = found else {
            let _ = reply.send(HttpReply::err(404, "bancada desconhecida"));
            return;
        };
        let body = String::from_utf8_lossy(&request.body).trim().to_owned();
        let text = (!body.is_empty()).then(|| body.clone());
        let report = match (request.method.as_str(), request.param("do")) {
            ("GET", _) => {
                let _ = reply.send(match self.office().sheet(&bench) {
                    Some(text) => HttpReply::ok(DuoSaid { ok: true, text }),
                    None => HttpReply::err(404, "esta bancada não tem tarefa de um Duo"),
                });
                return;
            }
            (_, Some("items")) => Report::Items(body.lines().map(str::to_owned).collect()),
            (_, Some("start")) => Report::Start {
                items: request
                    .param("item")
                    .unwrap_or_default()
                    .split(',')
                    .map(str::trim)
                    .filter(|i| !i.is_empty())
                    .map(str::to_owned)
                    .collect(),
                only: request.param("only") == Some("1"),
            },
            (_, Some("done")) => Report::Done {
                item: request.param("item").unwrap_or_default().to_owned(),
                how: text,
            },
            (_, Some("review")) => Report::Review(body),
            (_, Some("deliver")) => {
                let shown = request.param("show").filter(|s| !s.is_empty());
                let root = self.files_root(&bench);
                let (Some(target), Some(root)) = (shown.map(str::to_owned), root) else {
                    return self.duo_deliver(bench, node, text, None, reply);
                };
                let cwd = request.param("cwd").map(PathBuf::from);
                return self.blocking(
                    move || show::checked(&root, cwd.as_deref(), &target),
                    Box::new(move |actor: &mut Actor, seen| match seen.and_then(|s| s) {
                        Ok(show) => actor.duo_deliver(bench, node, text, Some(show), reply),
                        Err(why) => {
                            let _ = reply.send(HttpReply::err(409, why));
                        }
                    }),
                );
            }
            _ => {
                let _ = reply.send(HttpReply::err(
                    400,
                    "use do=items, start, done, deliver ou review",
                ));
                return;
            }
        };
        let _ = reply.send(self.duo_report(&bench, &node, report));
    }

    fn duo_report(&mut self, bench: &str, node: &str, report: Report) -> HttpReply {
        let answer = self.office().report(bench, node, report, now());
        self.duo_run();
        match answer {
            Ok(text) => HttpReply::ok(DuoSaid { ok: true, text }),
            Err(why) => HttpReply::err(409, why),
        }
    }

    /// Entrega é o que está no git, e não o que ele disse que fez.
    fn duo_deliver(
        &mut self,
        bench: String,
        node: String,
        summary: Option<String>,
        show: Option<String>,
        reply: Replier,
    ) {
        let Some(work) = self.office().work(&bench) else {
            let _ = reply.send(HttpReply::err(404, "esta bancada não tem tarefa de um Duo"));
            return;
        };
        let (duo, task) = (work.duo.clone(), work.task.clone());
        self.duo_settle(
            work,
            false,
            Box::new(move |actor, seen| {
                let _ = reply.send(match seen {
                    Ok(Settled::Clean(seen)) => {
                        let report = Report::Deliver {
                            seen,
                            summary,
                            show,
                        };
                        actor.duo_report(&bench, &node, report)
                    }
                    Ok(Settled::Entered) => {
                        actor.office().entered(&duo, &task, now());
                        actor.duo_closed(&duo, &task);
                        actor.duo_run();
                        let text = "Isto já está na principal, e a tarefa foi encerrada. Encerre o \
                                    turno.";
                        HttpReply::ok(DuoSaid {
                            ok: true,
                            text: text.to_owned(),
                        })
                    }
                    Err(why) => {
                        actor.office().undelivered(&duo, &task, &why);
                        actor.duo_run();
                        HttpReply::err(409, why.to_string())
                    }
                });
            }),
        );
    }

    /// Olha no git o trabalho de uma tarefa, contra a principal de agora.
    fn duo_settle(&mut self, work: Work, midway: bool, then: Seen) {
        let (git, runner) = (self.user_git(), self.drivers.runner.clone());
        let (duo, task) = (work.duo, work.task);
        self.blocking(
            move || {
                let site = git::refresh(&git, &*runner, work.site);
                let accepted = work.accepted.as_deref();
                let seen = if midway {
                    git::settle_midway(&git, &site, accepted, work.apart)
                } else {
                    git::settle(&git, &site, accepted, work.apart)
                };
                (site, seen)
            },
            Box::new(
                move |actor: &mut Actor,
                      done: Result<(Site, Result<Settled, Undelivered>), String>| {
                    let seen = match done {
                        Ok((site, seen)) => {
                            actor.office().refreshed(&duo, &task, site);
                            seen
                        }
                        Err(why) => Err(Undelivered::Git(why)),
                    };
                    then(actor, seen);
                },
            ),
        );
    }

    /// Vê se o que foi aceito já está na principal.
    fn duo_compare(&mut self, work: Work, fetch: bool) {
        let Work {
            duo,
            task,
            site,
            accepted,
            ..
        } = work;
        let Some(commits) = accepted else { return };
        let (git, runner) = (self.user_git(), self.drivers.runner.clone());
        self.blocking(
            move || {
                let site = if fetch {
                    git::refresh(&git, &*runner, site)
                } else {
                    site
                };
                let entered = git::landed(&git, &site, &commits);
                (site, entered)
            },
            Box::new(
                move |actor: &mut Actor, done: Result<(Site, bool), String>| {
                    let entered = match done {
                        Ok((site, entered)) => {
                            actor.office().refreshed(&duo, &task, site);
                            entered
                        }
                        Err(why) => {
                            log!("duo: não vi se \"{}\" entrou — {why}", task.as_str());
                            false
                        }
                    };
                    actor.office().compared(&duo, &task, entered, now());
                    actor.duo_closed(&duo, &task);
                    actor.duo_run();
                },
            ),
        );
    }

    // ── O que você faz ─────────────────────────────────────────────────────

    pub(super) fn duo_done(&mut self, re: u64, done: Result<(), String>) -> Reply {
        self.duo_run();
        match done {
            Ok(()) => Reply::ok(re),
            Err(why) => Reply::err(re, why),
        }
    }

    /// Confere a ficha: o nome, e se os projetos existem.
    fn duo_profile(&self, asked: DuoProfile, id: DuoId) -> Result<Profile, String> {
        let filled = |v: Option<String>| v.filter(|t| !t.trim().is_empty());
        let name = asked.name.trim().to_owned();
        if name.is_empty() {
            return Err("Dê um nome a ele".to_owned());
        }
        let known = self.duo_projects();
        let mut projects = asked.projects;
        projects.retain(|id| known.iter().any(|p| p.id == *id));
        let workspaces = match asked.workspaces {
            Some(mut given) => {
                given.retain(|id| known.iter().any(|p| p.space_id == *id));
                given
            }
            None => office::whole(&known, &projects),
        };
        if projects.is_empty() && workspaces.is_empty() {
            return Err("Escolha pelo menos um projeto".to_owned());
        }
        // A voz se escolhe na conversa, e não na ficha.
        let voice = self
            .duo_profile_of(id.as_str())
            .and_then(|p| p.voice.clone());
        let profile = Profile {
            id,
            name,
            face: asked.face,
            projects,
            workspaces: Some(workspaces),
            config: filled(asked.config),
            model: filled(asked.model),
            effort: filled(asked.effort),
            voice,
            held: false,
            limit: asked.limit,
            routine_model: filled(asked.routine_model),
            maestro_model: filled(asked.maestro_model),
            tone: asked.tone,
        };
        let office = self.duo.office.as_ref();
        if let Some((project, keeper)) = office.and_then(|o| o.taken_by_other(&profile)) {
            return Err(format!(
                "{} já é do Duo {}. Cada projeto tem um Duo só",
                project.name, keeper.name
            ));
        }
        Ok(profile)
    }

    /// Ele só nasce se responder: conta deslogada ou CLI ausente aparecem aqui,
    /// e não na primeira conversa.
    pub(super) fn duo_create(
        &mut self,
        client: ClientId,
        re: u64,
        asked: DuoProfile,
    ) -> Option<Reply> {
        if self.duo.creating {
            return Some(Reply::err(re, "Um Duo já está nascendo"));
        }
        let taken = |key: &str| {
            let duos = self.duo.office.iter().flat_map(|o| o.duos());
            duos.into_iter().any(|d| d.profile.id.as_str() == key)
        };
        let id = DuoId::new(&free_key(&office::slug(&asked.name), taken));
        let profile = match id
            .map_err(|e| e.to_string())
            .and_then(|id| self.duo_profile(asked, id))
        {
            Ok(profile) => profile,
            Err(why) => return Some(Reply::err(re, why)),
        };
        let request = self.office().hello(&profile);
        let Some(consult) = self.duo_call(&profile, &request, Lane::Talk.timeout()) else {
            return Some(Reply::err(re, NO_CLAUDE));
        };
        self.duo.creating = true;
        let runner = self.drivers.runner.clone();
        self.blocking(
            move || {
                consult
                    .run(&*runner, &AtomicBool::new(false))
                    .and_then(|out| decider::read(&out))
            },
            Box::new(
                move |actor: &mut Actor,
                      done: Result<Result<decider::Decision, String>, String>| {
                    actor.duo.creating = false;
                    let reply = match done.and_then(|d| d) {
                        Ok(decision) => {
                            actor.office().born(profile, &decision.reply, now());
                            actor.duo_run();
                            Reply::ok(re)
                        }
                        Err(why) => Reply::err(re, format!("O Claude não respondeu: {why}")),
                    };
                    actor.send_reply(client, &reply);
                },
            ),
        );
        None
    }

    pub(super) fn duo_set(&mut self, re: u64, asked: DuoProfile) -> Reply {
        let done = DuoId::new(&asked.id)
            .map_err(|e| e.to_string())
            .and_then(|id| self.duo_profile(asked, id))
            .and_then(|profile| self.office().edit(profile));
        self.duo_done(re, done)
    }

    /// O que você disse a ele, digitado ou falado.
    fn duo_tell(&mut self, id: &DuoId, text: &str, photos: Vec<String>) -> Result<(), String> {
        self.office().say_with(id, text, photos, now())?;
        // Antes das ordens: o "para tudo" responde nelas mesmas.
        self.speech_duo_prompted(id.as_str());
        Ok(())
    }

    /// O mesmo, pela conversa por voz.
    pub(super) fn duo_hear(&mut self, duo: &str, text: &str) -> Result<(), String> {
        let done = DuoId::new(duo)
            .map_err(|e| e.to_string())
            .and_then(|id| self.duo_tell(&id, text, vec![]));
        self.duo_run();
        done
    }

    /// Um Duo já na mesa, sem o modelo: para os testes da voz.
    #[cfg(test)]
    pub(super) fn duo_born(&mut self, profile: Profile) {
        self.office().born(profile, "Oi.", 1);
        self.duo_run();
    }

    #[cfg(test)]
    pub(super) fn duo_lines(&mut self, duo: &str) -> Vec<String> {
        let duos = view::state(self.office()).duos;
        let found = duos.into_iter().filter(|d| d.profile.id == duo);
        found
            .flat_map(|d| d.lines.into_iter().map(|l| l.text))
            .collect()
    }

    /// Lê os Duos do disco, se ninguém os pediu ainda.
    pub(super) fn duo_ready(&mut self) {
        self.office();
    }

    pub(super) fn duo_voice(&mut self, duo: &str, voice: String) -> Result<(), String> {
        let mut profile = self
            .duo_profile_of(duo)
            .cloned()
            .ok_or_else(|| "o Duo foi dispensado".to_owned())?;
        profile.voice = Some(voice);
        let done = self.office().edit(profile);
        self.duo_run();
        done
    }

    pub(super) fn duo_say(&mut self, client: ClientId, re: u64, said: DuoSay) -> Option<Reply> {
        let id = match DuoId::new(&said.duo) {
            Ok(id) if said.images.is_empty() => {
                let done = self.duo_tell(&id, &said.text, vec![]);
                return Some(self.duo_done(re, done));
            }
            Ok(id) if self.office().room(&id).is_some() => id,
            Ok(id) => {
                let why = format!("Duo desconhecido: {}", id.as_str());
                return Some(Reply::err(re, why));
            }
            Err(error) => return Some(Reply::err(re, error.to_string())),
        };
        let folder = self.duo_store().photos(&id);
        let at = now();
        self.blocking(
            move || photos::keep(&folder, &said.images, at).map(|names| (said.text, names)),
            Box::new(
                move |actor: &mut Actor,
                      kept: Result<Result<(String, Vec<String>), PhotoError>, String>| {
                    let done = kept
                        .and_then(|k| k.map_err(|e| e.to_string()))
                        .and_then(|(text, names)| actor.duo_tell(&id, &text, names));
                    let reply = actor.duo_done(re, done);
                    actor.send_reply(client, &reply);
                },
            ),
        );
        None
    }

    pub(super) fn duo_answer(&mut self, re: u64, answer: DuoAnswer) -> Reply {
        let done = ids(&answer.duo, &answer.task).and_then(|(duo, task)| {
            let what = Move::Answer(answer.text);
            self.office().act(&duo, &task, what, now())
        });
        self.duo_done(re, done)
    }

    pub(super) fn duo_forget(&mut self, re: u64, forget: DuoForget) -> Reply {
        let done = DuoId::new(&forget.duo)
            .map_err(|e| e.to_string())
            .and_then(|id| self.office().forget(&id, forget.fact, forget.back));
        self.duo_done(re, done)
    }

    pub(super) fn duo_routine_save(&mut self, re: u64, asked: DuoRoutineSave) -> Reply {
        let done = DuoId::new(&asked.duo)
            .map_err(|e| e.to_string())
            .and_then(|id| {
                let form = view::form(asked.form);
                self.office()
                    .save_routine(&id, asked.routine.as_deref(), form, now())
            })
            .map(|_| ());
        self.duo_done(re, done)
    }

    pub(super) fn duo_routine(&mut self, re: u64, asked: &DuoRoutineMove) -> Reply {
        let what = match asked.action {
            DuoRoutineAction::Pause => RoutineMove::Pause,
            DuoRoutineAction::Resume => RoutineMove::Resume,
            DuoRoutineAction::Run => RoutineMove::Run,
            DuoRoutineAction::Remove => RoutineMove::Remove,
        };
        let done = DuoId::new(&asked.duo)
            .map_err(|e| e.to_string())
            .and_then(|id| self.office().act_routine(&id, &asked.routine, what, now()));
        self.duo_done(re, done)
    }

    /// "Testar agora": o mesmo caminho da hora marcada, e nada fica guardado.
    pub(super) fn duo_routine_try(
        &mut self,
        client: ClientId,
        re: u64,
        asked: DuoRoutineSave,
    ) -> Option<Reply> {
        let checked = DuoId::new(&asked.duo)
            .map_err(|e| e.to_string())
            .and_then(|id| Ok((id, view::form(asked.form).checked()?)));
        let (id, form) = match checked {
            Ok(found) => found,
            Err(why) => return Some(Reply::err(re, why)),
        };
        if !self.office().duos().iter().any(|d| d.profile.id == id) {
            return Some(Reply::err(re, format!("Duo desconhecido: {}", id.as_str())));
        }
        self.duo_look(
            &id.clone(),
            form.looks_at.clone(),
            Box::new(move |actor: &mut Actor, data| {
                let consult = data
                    .and_then(|data| actor.office().rehearse(&id, form, &data, now()))
                    .and_then(|request| {
                        let duos = actor.office().duos();
                        let found = duos.iter().find(|d| d.profile.id == id);
                        let profile = found.ok_or("o Duo foi dispensado")?.profile.clone();
                        actor
                            .duo_call(&profile, &request, Lane::Routine.timeout())
                            .ok_or_else(|| NO_CLAUDE.to_owned())
                    });
                let consult = match consult {
                    Ok(consult) => consult,
                    Err(why) => return actor.send_reply(client, &Reply::err(re, why)),
                };
                let runner = actor.drivers.runner.clone();
                actor.blocking(
                    move || {
                        let decision = decider::read(&consult.run(&*runner, &AtomicBool::new(false))?)?;
                        Ok(DuoRoutineTried {
                            found: decider::finding(&decision)?,
                            text: decision.reply,
                        })
                    },
                    Box::new(
                        move |actor: &mut Actor,
                              tried: Result<Result<DuoRoutineTried, String>, String>| {
                            let reply = match tried.and_then(|t| t) {
                                Ok(tried) => Reply::with(re, &tried),
                                Err(why) => Reply::err(re, why),
                            };
                            actor.send_reply(client, &reply);
                        },
                    ),
                );
            }),
        );
        None
    }

    pub(super) fn duo_remove(&mut self, re: u64, duo: &str) -> Reply {
        let done = DuoId::new(duo)
            .map_err(|e| e.to_string())
            .and_then(|id| self.office().remove(&id, now()));
        if done.is_ok() {
            self.duo_withdraw(duo);
        }
        self.duo_done(re, done)
    }

    pub(super) fn duo_task(
        &mut self,
        client: ClientId,
        re: u64,
        asked: DuoTaskMove,
    ) -> Option<Reply> {
        let (duo, task) = match ids(&asked.duo, &asked.task) {
            Ok(found) => found,
            Err(why) => return Some(Reply::err(re, why)),
        };
        let what = match asked.action {
            DuoMove::TakeOver => Move::TakeOver,
            DuoMove::HandBack => Move::HandBack,
            DuoMove::Retry => Move::Retry,
            DuoMove::Drop => Move::Drop,
            DuoMove::Merged => Move::Merged,
            DuoMove::Clear => Move::Clear,
            DuoMove::Hide => Move::Hide(true),
            DuoMove::Unhide => Move::Hide(false),
            DuoMove::HandBackDone => {
                let Some(work) = self.office().work_on(&duo, &task) else {
                    return Some(Reply::err(re, "a tarefa não tem bancada"));
                };
                self.duo_settle(
                    work,
                    false,
                    Box::new(move |actor, seen| {
                        let done = actor.office().handed_back(&duo, &task, seen, now());
                        actor.duo_closed(&duo, &task);
                        let reply = actor.duo_done(re, done);
                        actor.send_reply(client, &reply);
                    }),
                );
                return None;
            }
            DuoMove::Merge => return self.duo_merge(client, re, duo, task),
        };
        let done = self.duo_act(&duo, &task, what);
        Some(self.duo_done(re, done))
    }

    fn duo_act(&mut self, duo: &DuoId, task: &DuoId, what: Move) -> Result<(), String> {
        self.office().act(duo, task, what, now())?;
        self.duo_closed(duo, task);
        Ok(())
    }

    /// Encerrada, a bancada é sua como as outras: o "terminou" dos agentes
    /// dela, que o Duo já contou, não vira novidade.
    fn duo_closed(&mut self, duo: &DuoId, task: &DuoId) {
        let closed = self
            .duo_task_of(duo, task)
            .filter(|t| t.outcome.is_some())
            .and_then(|t| t.site.as_ref())
            .and_then(|s| self.duo_bench(&s.workbench))
            .map(|i| self.org.state.workbenches[i].name.clone());
        if let Some(name) = closed {
            self.dispatch_workbench_opened(&name);
        }
    }

    fn duo_task_of(&self, duo: &DuoId, task: &DuoId) -> Option<&Task> {
        let mut duos = self.duo.office.as_ref()?.duos().iter();
        let found = duos.find(|d| d.profile.id == *duo)?;
        found.tasks.iter().find(|t| t.id == *task)
    }

    fn duo_merge(&mut self, client: ClientId, re: u64, duo: DuoId, task: DuoId) -> Option<Reply> {
        let (work, commit, title) = match self.office().mergeable(&duo, &task) {
            Ok(found) => found,
            Err(why) => return Some(Reply::err(re, why)),
        };
        // Direto na pasta do projeto não há o que juntar: o seu sim manda a
        // bancada fazer o commit (D36).
        if work.site.in_place() {
            let done = self.duo_act(&duo, &task, Move::Merged);
            return Some(self.duo_done(re, done));
        }
        // Duas ao mesmo tempo disputariam a mesma pasta, e a segunda não teria
        // sido conferida com a primeira (D32).
        if self.duo.merging {
            return Some(Reply::err(
                re,
                "Outra está entrando agora; tente em seguida",
            ));
        }
        self.duo.merging = true;
        let (git, runner) = (self.user_git(), self.drivers.runner.clone());
        self.blocking(
            move || {
                let site = git::refresh(&git, &*runner, work.site);
                let joined = git::join(&git, &site, &commit, &title);
                (site, joined)
            },
            Box::new(
                move |actor: &mut Actor, done: Result<(Site, Result<Joined, Refused>), String>| {
                    actor.duo.merging = false;
                    let joined = match done {
                        Ok((site, joined)) => {
                            actor.office().refreshed(&duo, &task, site);
                            joined
                        }
                        Err(why) => Err(Refused::You(why)),
                    };
                    let done = match joined {
                        Ok(Joined::Done) => actor.duo_act(&duo, &task, Move::Merged),
                        Ok(Joined::ByBench) => actor.office().land(&duo, &task, now()),
                        Err(refused) => {
                            let why = match &refused {
                                Refused::You(why) => Err(why.clone()),
                                Refused::Bench(_) | Refused::Behind { .. } => Ok(()),
                            };
                            actor.office().merge_failed(&duo, &task, refused, now());
                            why
                        }
                    };
                    let reply = actor.duo_done(re, done);
                    actor.send_reply(client, &reply);
                },
            ),
        );
        None
    }
}

const NO_CLAUDE: &str = "não achei o Claude Code neste computador";

pub(super) fn ids(duo: &str, task: &str) -> Result<(DuoId, DuoId), String> {
    let id = |raw: &str| DuoId::new(raw).map_err(|e| e.to_string());
    Ok((id(duo)?, id(task)?))
}

fn save(store: &DuoStore, writes: &[Write]) {
    for write in writes {
        if let Err(error) = store.write(write) {
            log!("duo: não gravei — {error}");
        }
    }
}

pub(super) fn ask(workbench: &str, ask: &PermissionAsk) -> Ask {
    let command = ask.input.get("command").and_then(|c| c.as_str());
    let ours = ask.tool == "Bash"
        && command.is_some_and(|c| egeon_command::approves_itself(c, Caller::Maestro));
    let questions = ask.questions();
    let question = ask.is_question().then(|| match questions.as_slice() {
        [only] if !only.multi_select => (only.question.clone(), only.options.clone()),
        // Mais de uma, ou de várias escolhas: a resposta vai por escrito.
        many => (
            many.iter()
                .map(|q| format!("{} ({})", q.question, q.options.join(" / ")))
                .collect::<Vec<_>>()
                .join("\n"),
            vec![],
        ),
    });
    Ask {
        id: ask.id.clone(),
        workbench: workbench.to_owned(),
        node: ask
            .address
            .split_once('/')
            .map_or_else(String::new, |(_, node)| node.to_owned()),
        what: format!("{}: {}", ask.tool, ask.summary),
        ours,
        question,
        opened_at: millis(ask.opened_at),
    }
}

/// A última escrita da conversa, contando as dos subagentes: enquanto eles
/// trabalham, a principal fica parada.
fn last_write(transcript: &Path) -> Option<SystemTime> {
    let written = |path: &Path| std::fs::metadata(path).and_then(|m| m.modified()).ok();
    let helpers = std::fs::read_dir(transcript.with_extension("").join("subagents"))
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entry| written(&entry.path()));
    helpers.chain(written(transcript)).max()
}
