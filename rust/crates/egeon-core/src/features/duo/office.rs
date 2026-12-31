//! O Duo de pé: recebe o que aconteceu (você falou, a bancada respondeu, um
//! prazo venceu) e devolve ao runtime o que fazer ([`Order`]). Não espera nem
//! chama ninguém; a hora vem de fora.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

mod routines;

use jiff::tz::TimeZone;

use super::bench::{self, REVIEWER};
use super::book::{Book, Duo, Owner};
use super::decider::{self, Action, Decision, ProjectLine, Request};
use super::git::{Inspection, Refused};
use super::model::{
    Author, Delivery, DuoId, Item, ItemState, Letter, Outcome, Profile, Proof, Review, Role, Site,
    Step, StepState, Task, Wake,
};
use super::notice::{self, DuoNotice, Said};
use super::routine::{Routine, Source};
use super::step::{Effect, Event, STALL_MS};
use super::store::LogEntry;
use super::talk::{Card, Fact, Line, Speaker, is_stop};
use super::task::Status;

pub use routines::RoutineMove;

/// Permissão que nenhuma regra cobre é negada depois disto (D13).
pub const PERMISSION_WAIT_MS: u64 = 2 * 60 * 1000;
/// Pergunta da bancada sem resposta do Duo.
pub const QUESTION_WAIT_MS: u64 = 5 * 60 * 1000;
/// Paradas seguidas sem avanço antes de a etapa ficar impedida.
pub const MAX_NUDGES: u32 = 6;
/// A mesma ação negada tantas vezes impede a etapa.
const MAX_REFUSALS: u32 = 3;
/// Entre tiques, mais que isto é a máquina dormindo: não conta como espera.
const ASLEEP_MS: u64 = 60 * 1000;
/// A segunda falha do modelo espera isto antes da terceira tentativa.
const RETRY_MS: u64 = 10 * 60 * 1000;
/// Bancada parada por erro do serviço: de quanto em quanto se tenta de novo.
const FAILURE_WAIT_MS: u64 = 60 * 60 * 1000;
/// Reaberto o app, quem trabalhava volta sozinho (decisão 129). Quem não volta
/// neste tempo é chamado, sem esperar o prazo inteiro.
const REOPENED_MS: u64 = 2 * 60 * 1000;
/// Falas que ficam na memória e na tela; o arquivo guarda todas.
pub const LINES: usize = 200;
const MAX_ITEMS: usize = 12;
const MAX_FACT: usize = 280;

/// Conversa e trabalho não esperam um pelo outro (D2).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lane {
    Talk,
    Work,
    Routine,
}

impl Lane {
    /// Quanto a chamada pode durar: o relógio é do core, porque o CLI não tem
    /// teto de tempo.
    pub fn timeout(self) -> Duration {
        match self {
            Lane::Talk => Duration::from_secs(2 * 60),
            Lane::Work | Lane::Routine => Duration::from_secs(5 * 60),
        }
    }
}

/// O que gravar, na ordem.
#[derive(Debug, Clone, PartialEq)]
pub enum Write {
    Profile(Profile),
    Task(DuoId, Box<Task>),
    Line(DuoId, Line),
    Facts(DuoId, Vec<Fact>),
    Log(DuoId, LogEntry),
    Routines(DuoId, Vec<Routine>),
    /// Guardar a pasta de quem você dispensou, com a hora no nome.
    Dismiss(DuoId, u64),
}

/// O que o runtime executa.
#[derive(Debug, Clone, PartialEq)]
pub enum Order {
    /// Chamar o modelo; a resposta volta em [`Office::answered`].
    Ask {
        call: u64,
        duo: DuoId,
        lane: Lane,
        request: Request,
    },
    /// Abrir a bancada da tarefa; volta em [`Office::opened`].
    Open {
        duo: DuoId,
        task: DuoId,
        project: String,
        branch: String,
        /// A branch já é desta tarefa: usar como está, e não outra livre.
        again: bool,
        name: String,
    },
    /// Entregar um recado; quando o agente o lê, volta em [`Office::read`].
    Send {
        workbench: String,
        to: Role,
        text: String,
    },
    /// Tirar da fila do terminal um recado que ele ainda não leu.
    Withdraw {
        workbench: String,
        to: Role,
        text: String,
    },
    /// Sem `who`, a bancada inteira.
    Interrupt {
        workbench: String,
        who: Option<Role>,
    },
    Restart {
        workbench: String,
        who: Role,
    },
    /// Aprovar um pedido da mesa.
    Allow {
        ask: String,
    },
    /// Negar um pedido da mesa, com o motivo.
    Refuse {
        ask: String,
        why: String,
    },
    /// Responder uma pergunta da mesa com uma das opções dela.
    Choose {
        ask: String,
        choice: String,
    },
    /// Ler o que a rotina pode olhar; volta em [`Office::looked`].
    Look {
        duo: DuoId,
        routine: String,
        /// A rodada: a que venceu não recebe a resposta da anterior.
        since: u64,
        sources: Vec<Source>,
    },
    /// Ele falou: o aviso do sistema, se a conversa não está na sua frente.
    Notify(DuoNotice),
    Write(Write),
}

/// Um pedido aberto numa bancada do Duo, como a mesa de permissões o tem.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Ask {
    pub id: String,
    pub workbench: String,
    pub node: String,
    /// A ferramenta e o que ela faria, numa linha.
    pub what: String,
    /// É só o `egeon`, o canal da própria bancada: quem confere é o core.
    pub ours: bool,
    /// `Some` quando é pergunta, e não permissão: o texto e as opções.
    pub question: Option<(String, Vec<String>)>,
    pub opened_at: u64,
}

/// O que o runtime viu desde o último tique.
#[derive(Debug, Clone, Default)]
pub struct World {
    /// Ids das bancadas que existem.
    pub benches: BTreeSet<String>,
    /// Bancadas em que o maestro parou por erro do serviço, com o erro.
    pub failed: BTreeMap<String, String>,
    pub asks: Vec<Ask>,
}

/// O que alguém da bancada mandou pelo `egeon duo`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Report {
    Items(Vec<String>),
    Done {
        item: String,
        how: Option<String>,
    },
    Deliver {
        seen: Inspection,
        summary: Option<String>,
    },
    Review(String),
}

/// O que você faz numa tarefa pelos botões.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Move {
    TakeOver,
    HandBack,
    /// "Terminei, pode conferir": a entrega é o que o core viu no git.
    HandBackDone(Inspection),
    Retry,
    Drop,
    Answer(String),
    Merged,
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum What {
    Talk {
        heard: usize,
    },
    Work {
        task: DuoId,
        step: String,
        wake: Wake,
    },
    Routine {
        key: String,
        since: u64,
    },
}

#[derive(Debug, Clone)]
struct Call {
    duo: DuoId,
    what: What,
}

/// A conversa e a memória de um Duo.
#[derive(Debug, Clone, Default)]
pub struct Room {
    pub lines: Vec<Line>,
    pub facts: Vec<Fact>,
    /// Quantas falas suas já houve: a que chega durante uma resposta pede outra.
    heard: usize,
    pending: bool,
    /// A resposta falhou uma vez e está sendo refeita.
    retried: bool,
}

impl Room {
    /// Como estava no disco. A fala sua que ficou sem resposta com o app
    /// fechado ainda pede uma.
    pub fn remembering(lines: Vec<Line>, facts: Vec<Fact>) -> Self {
        let pending = lines.last().is_some_and(|l| l.by == Speaker::You);
        Room {
            lines,
            facts,
            heard: 0,
            pending,
            retried: false,
        }
    }
}

/// As falhas seguidas de uma decisão, e quando tentar de novo.
#[derive(Debug, Clone, Default)]
struct Failures {
    count: u32,
    until: u64,
    why: String,
}

#[derive(Debug)]
pub struct Office {
    zone: TimeZone,
    book: Book,
    rooms: BTreeMap<DuoId, Room>,
    projects: Vec<ProjectLine>,
    calls: BTreeMap<u64, Call>,
    next_call: u64,
    opening: BTreeSet<DuoId>,
    failures: BTreeMap<(DuoId, String), Failures>,
    refusals: BTreeMap<(DuoId, String), u32>,
    /// Quando cada bancada parou por erro do serviço.
    down_since: BTreeMap<String, u64>,
    last_tick: Option<u64>,
    orders: Vec<Order>,
    /// O que ele falou desde a última entrega de ordens.
    said: Vec<Said>,
    changed: bool,
}

type Done = Result<(), String>;

impl Office {
    pub fn load(book: Book, rooms: BTreeMap<DuoId, Room>) -> Self {
        Office {
            zone: TimeZone::UTC,
            book,
            rooms,
            projects: Vec::new(),
            calls: BTreeMap::new(),
            next_call: 0,
            opening: BTreeSet::new(),
            failures: BTreeMap::new(),
            refusals: BTreeMap::new(),
            down_since: BTreeMap::new(),
            last_tick: None,
            orders: Vec::new(),
            said: Vec::new(),
            changed: true,
        }
    }

    pub fn duos(&self) -> &[Duo] {
        &self.book.duos
    }

    pub fn room(&self, duo: &DuoId) -> Option<&Room> {
        self.rooms.get(duo)
    }

    /// Está pensando agora numa resposta para você.
    pub fn is_answering(&self, duo: &DuoId) -> bool {
        self.calls
            .values()
            .any(|c| c.duo == *duo && matches!(c.what, What::Talk { .. }))
    }

    pub fn is_opening(&self, task: &DuoId) -> bool {
        self.opening.contains(task)
    }

    /// O que fazer agora, na ordem.
    pub fn take(&mut self) -> Vec<Order> {
        let said = std::mem::take(&mut self.said);
        let notices = notice::gather(said).into_iter().map(Order::Notify);
        self.orders.extend(notices);
        std::mem::take(&mut self.orders)
    }

    /// Mudou algo que se vê desde a última pergunta.
    pub fn take_changed(&mut self) -> bool {
        std::mem::take(&mut self.changed)
    }

    /// Os nomes dos projetos, para o modelo e para reconhecer o que ele pede.
    pub fn set_projects(&mut self, projects: Vec<ProjectLine>) {
        self.projects = projects;
    }

    fn projects_of(&self, profile: &Profile) -> Vec<ProjectLine> {
        self.projects
            .iter()
            .filter(|p| profile.projects.contains(&p.id))
            .cloned()
            .collect()
    }

    // ── A ficha ────────────────────────────────────────────────────────────

    /// O pedido de teste de quem está nascendo.
    pub fn hello(&self, profile: &Profile) -> Request {
        let duo = Duo {
            profile: profile.clone(),
            tasks: vec![],
            routines: vec![],
        };
        decider::hello(&duo, &self.projects_of(profile))
    }

    /// Nasce com a resposta do teste como primeira fala.
    pub fn born(&mut self, profile: Profile, said: &str, now: u64) {
        let id = profile.id.clone();
        self.orders
            .push(Order::Write(Write::Profile(profile.clone())));
        self.book.duos.push(Duo {
            profile,
            tasks: vec![],
            routines: vec![],
        });
        self.rooms.insert(id.clone(), Room::default());
        // Você está criando o Duo: a primeira fala não é novidade.
        self.write_line(&id, said, None, now);
        self.changed = true;
    }

    pub fn edit(&mut self, profile: Profile) -> Done {
        let duo = self.duo_mut(&profile.id)?;
        duo.profile = profile.clone();
        self.orders.push(Order::Write(Write::Profile(profile)));
        self.changed = true;
        Ok(())
    }

    /// Tira o Duo. As bancadas ficam, e passam a ser suas.
    pub fn remove(&mut self, id: &DuoId, now: u64) -> Done {
        self.duo_mut(id)?;
        self.orders
            .push(Order::Write(Write::Dismiss(id.clone(), now)));
        self.book.duos.retain(|d| d.profile.id != *id);
        self.rooms.remove(id);
        self.calls.retain(|_, c| c.duo != *id);
        self.changed = true;
        Ok(())
    }

    // ── A conversa ─────────────────────────────────────────────────────────

    pub fn say(&mut self, id: &DuoId, text: &str, now: u64) -> Done {
        let text = text.trim();
        if text.is_empty() {
            return Err("escreva alguma coisa".to_owned());
        }
        self.duo_mut(id)?;
        self.line(
            id,
            Line {
                at: now,
                by: Speaker::You,
                text: text.to_owned(),
                card: None,
            },
        );
        if is_stop(text) {
            let stopped = self.stop_all(id, now);
            let said = match stopped {
                0 => "Parei. Nada estava andando, e nada novo começa até você mandar.".to_owned(),
                _ => {
                    "Parei tudo. A bancada está com você, e nada novo começa até você dizer \"pode \
                      seguir\" ou pedir outra coisa."
                        .to_owned()
                }
            };
            self.speak(id, &said, None, now);
            return Ok(());
        }
        if let Some(room) = self.rooms.get_mut(id) {
            room.pending = true;
            room.heard += 1;
        }
        self.pump(now);
        Ok(())
    }

    /// Só com o core (D26): interrompe e passa as bancadas para você.
    fn stop_all(&mut self, id: &DuoId, now: u64) -> usize {
        self.hold(id, true);
        self.cut_routines(id, now);
        let active: Vec<(DuoId, String, Option<String>)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .map(|(t, s)| (t.id.clone(), s.id.clone(), s.workbench.clone()))
            .collect();
        for (task, step, workbench) in &active {
            if self.apply(id, task, step, Event::TakeOver, now).is_err() {
                continue;
            }
            if let Some(step) = self.step_mut(id, task, step) {
                step.paused = true;
            }
            self.save(id, task);
            if let Some(workbench) = workbench {
                self.orders.push(Order::Interrupt {
                    workbench: workbench.clone(),
                    who: None,
                });
            }
        }
        active.len()
    }

    /// "Pode seguir": a fila anda, e o que o "para tudo" parou volta a trabalhar.
    fn carry_on(&mut self, id: &DuoId, now: u64) -> Done {
        self.hold(id, false);
        let paused: Vec<(DuoId, String)> = self
            .steps(id)
            .filter(|(_, s)| s.paused)
            .map(|(t, s)| (t.id.clone(), s.id.clone()))
            .collect();
        for (task, step) in &paused {
            self.apply(id, task, step, Event::HandBack, now)?;
        }
        Ok(())
    }

    /// Parado por você, ele não abre bancada nova.
    fn hold(&mut self, id: &DuoId, held: bool) {
        let Ok(duo) = self.duo_mut(id) else { return };
        if duo.profile.held != held {
            duo.profile.held = held;
            let profile = duo.profile.clone();
            self.orders.push(Order::Write(Write::Profile(profile)));
            self.changed = true;
        }
    }

    fn line(&mut self, id: &DuoId, line: Line) {
        let Some(room) = self.rooms.get_mut(id) else {
            return;
        };
        room.lines.push(line.clone());
        let extra = room.lines.len().saturating_sub(LINES);
        room.lines.drain(..extra);
        self.orders
            .push(Order::Write(Write::Line(id.clone(), line)));
        self.changed = true;
    }

    /// A fala na conversa e o aviso dela.
    fn speak(&mut self, id: &DuoId, text: &str, card: Option<Card>, now: u64) {
        self.speak_with(id, text, card, None, now);
    }

    /// `heard` é o que o aviso diz quando a fala é só o cartão.
    fn speak_with(
        &mut self,
        id: &DuoId,
        text: &str,
        card: Option<Card>,
        heard: Option<&str>,
        now: u64,
    ) {
        let spoken = Some(text.trim()).filter(|t| !t.is_empty());
        let words = spoken.or(heard).or(card.as_ref().map(notice::card_text));
        if let Some(words) = words {
            let waits = card.as_ref().is_some_and(notice::card_waits) || notice::asks(words);
            let about = card.as_ref().and_then(|c| self.subject(id, c));
            self.announce(id, about, words, waits);
        }
        self.write_line(id, text, card, now);
    }

    fn announce(&mut self, id: &DuoId, about: Option<String>, text: &str, waits: bool) {
        let Ok(duo) = self.duo(id) else { return };
        let name = duo.profile.name.clone();
        self.said.push(Said {
            duo: id.clone(),
            name,
            about,
            text: text.to_owned(),
            waits,
        });
    }

    /// O nome do que o cartão mostra.
    fn subject(&self, id: &DuoId, card: &Card) -> Option<String> {
        match card {
            Card::Status => None,
            Card::Task { task }
            | Card::Bench { task }
            | Card::Delivery { task }
            | Card::Question { task }
            | Card::Stuck { task } => self.task(id, task).map(|t| t.title.clone()),
            Card::Routine { routine, .. } => self.routine(id, routine).map(|r| r.name.clone()),
        }
    }

    fn write_line(&mut self, id: &DuoId, text: &str, card: Option<Card>, now: u64) {
        if text.trim().is_empty() && card.is_none() {
            return;
        }
        self.line(
            id,
            Line {
                at: now,
                by: Speaker::Duo,
                text: text.trim().to_owned(),
                card,
            },
        );
    }

    fn log(&mut self, id: &DuoId, task: &DuoId, text: impl Into<String>, now: u64) {
        self.orders.push(Order::Write(Write::Log(
            id.clone(),
            LogEntry {
                at: now,
                text: text.into(),
                task: Some(task.as_str().to_owned()),
                step: None,
            },
        )));
    }

    // ── As chamadas ao modelo ──────────────────────────────────────────────

    /// Chama o modelo onde há o que decidir e a raia está livre: uma chamada
    /// de conversa e uma de trabalho por Duo, no máximo.
    fn pump(&mut self, now: u64) {
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter()
            .map(|d| d.profile.id.clone())
            .collect();
        for id in ids {
            if !self.is_answering(&id) {
                self.ask_talk(&id);
            }
            let working = self
                .calls
                .values()
                .any(|c| c.duo == id && matches!(c.what, What::Work { .. }));
            if !working {
                self.ask_work(&id, now);
            }
        }
    }

    fn ask_talk(&mut self, id: &DuoId) {
        let Some(room) = self.rooms.get_mut(id).filter(|r| r.pending) else {
            return;
        };
        room.pending = false;
        let heard = room.heard;
        let Some(duo) = self.book.duos.iter().find(|d| d.profile.id == *id) else {
            return;
        };
        let room = &self.rooms[id];
        let request = decider::talk(
            duo,
            &self.projects_of(&duo.profile),
            &room.lines,
            &room.facts,
        );
        self.call(id, Lane::Talk, What::Talk { heard }, request);
    }

    fn ask_work(&mut self, id: &DuoId, now: u64) {
        let Some(duo) = self.book.duos.iter().find(|d| d.profile.id == *id) else {
            return;
        };
        let due = |task: &Task, step: &Step| {
            self.failures
                .get(&(task.id.clone(), step.id.clone()))
                .is_none_or(|f| f.until <= now)
        };
        let next = duo
            .tasks
            .iter()
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
            .find_map(|(t, s)| {
                let wake = s.wake.clone().filter(|_| due(t, s))?;
                Some((t, s, wake))
            });
        let Some((task, step, wake)) = next else {
            return;
        };
        let facts = self.rooms.get(id).map_or(&[][..], |r| &r.facts);
        let projects = self.projects_of(&duo.profile);
        let refused = self
            .failures
            .get(&(task.id.clone(), step.id.clone()))
            .map(|f| f.why.as_str());
        let request = decider::work(duo, &projects, task, step, &wake, facts, refused);
        let what = What::Work {
            task: task.id.clone(),
            step: step.id.clone(),
            wake,
        };
        self.call(id, Lane::Work, what, request);
    }

    fn call(&mut self, id: &DuoId, lane: Lane, what: What, request: Request) {
        self.next_call += 1;
        let call = self.next_call;
        self.calls.insert(
            call,
            Call {
                duo: id.clone(),
                what,
            },
        );
        self.orders.push(Order::Ask {
            call,
            duo: id.clone(),
            lane,
            request,
        });
        self.changed = true;
    }

    /// O modelo respondeu, ou o processo dele falhou.
    pub fn answered(&mut self, call: u64, answer: Result<String, String>, now: u64) {
        let Some(Call { duo, what }) = self.calls.remove(&call) else {
            return;
        };
        self.changed = true;
        let decision = answer.and_then(|out| decider::read(&out));
        match what {
            What::Talk { heard } => {
                let retried = self.rooms.get(&duo).is_some_and(|r| r.retried);
                let again = match decision {
                    Ok(decision) => {
                        self.talked(&duo, decision, now);
                        false
                    }
                    Err(why) if retried || is_limit(&why) => {
                        let text = format!(
                            "Não consegui responder agora: {why}. Mande de novo quando quiser."
                        );
                        self.speak(&duo, &text, None, now);
                        false
                    }
                    Err(_) => true,
                };
                if let Some(room) = self.rooms.get_mut(&duo) {
                    room.retried = again;
                    room.pending = again || room.heard > heard;
                }
            }
            What::Work { task, step, wake } => {
                // A etapa andou enquanto o modelo pensava: a resposta é de
                // outra situação.
                let still = self
                    .step(&duo, &task, &step)
                    .is_some_and(|s| s.wake.as_ref() == Some(&wake));
                if still {
                    self.decided(&duo, &task, &step, &wake, decision, now);
                }
            }
            What::Routine { key, since } => {
                self.routine_answered(&duo, &key, since, decision, now);
            }
        }
        self.pump(now);
    }

    fn talked(&mut self, id: &DuoId, decision: Decision, now: u64) {
        let mut cards = Vec::new();
        let mut refused = decision.broken;
        for action in decision.actions {
            match self.talk_action(id, action, now) {
                Ok(card) => cards.extend(card),
                Err(why) => refused.push(why),
            }
        }
        let mut cards = cards.into_iter();
        self.speak(id, &decision.reply, cards.next(), now);
        for card in cards {
            self.speak(id, "", Some(card), now);
        }
        if !refused.is_empty() {
            let text = format!("Isto eu não consegui fazer: {}.", refused.join("; "));
            self.speak(id, &text, None, now);
        }
    }

    fn talk_action(
        &mut self,
        id: &DuoId,
        action: Action,
        now: u64,
    ) -> Result<Option<Card>, String> {
        match action {
            Action::OpenTask {
                title,
                project,
                brief,
                items,
            } => {
                let task = self.open_task(id, &title, &project, &brief, &items, None, now)?;
                self.hold(id, false);
                Ok(Some(Card::Task { task }))
            }
            Action::Routine(spoken) => {
                let form = spoken.form()?;
                // O mesmo nome é a mesma rotina: ela muda, e não se repete.
                let wanted = form.name.to_lowercase();
                let before = self
                    .duo(id)?
                    .routines
                    .iter()
                    .find(|r| r.name.to_lowercase() == wanted)
                    .map(|r| r.id.clone());
                let routine = self.save_routine(id, before.as_deref(), form, now)?;
                Ok(Some(Card::Routine {
                    routine,
                    suggests: false,
                }))
            }
            Action::DropRoutine { name } => {
                let wanted = name.trim().to_lowercase();
                let key = self
                    .duo(id)?
                    .routines
                    .iter()
                    .find(|r| r.id == wanted || r.name.to_lowercase() == wanted)
                    .map(|r| r.id.clone())
                    .ok_or_else(|| format!("não achei a rotina \"{name}\""))?;
                self.act_routine(id, &key, RoutineMove::Remove, now)?;
                Ok(None)
            }
            Action::Tell { text, task } => {
                self.tell(id, task.as_deref(), &text, now)?;
                Ok(None)
            }
            Action::DropTask { task } => {
                let task = self.find_task(id, &task)?;
                self.act(id, &task, Move::Drop, now)?;
                Ok(None)
            }
            Action::Status => Ok(Some(Card::Status)),
            Action::Resume => {
                self.carry_on(id, now)?;
                Ok(None)
            }
            Action::Remember { text } => {
                let text: String = text.trim().chars().take(MAX_FACT).collect();
                if text.is_empty() {
                    return Err("o combinado veio vazio".to_owned());
                }
                let room = self.rooms.entry(id.clone()).or_default();
                let number = room.facts.iter().map(|f| f.number).max().unwrap_or(0) + 1;
                room.facts.push(Fact {
                    number,
                    at: now,
                    text,
                    gone: false,
                });
                self.save_facts(id);
                Ok(None)
            }
            Action::Forget { fact } => self.forget(id, fact).map(|()| None),
            _ => Err("isso não se decide na conversa".to_owned()),
        }
    }

    pub fn forget(&mut self, id: &DuoId, number: u32) -> Done {
        let fact = self
            .rooms
            .get_mut(id)
            .and_then(|r| r.facts.iter_mut().find(|f| f.number == number && !f.gone))
            .ok_or_else(|| format!("não há combinado {number}"))?;
        fact.gone = true;
        self.save_facts(id);
        Ok(())
    }

    fn save_facts(&mut self, id: &DuoId) {
        if let Some(room) = self.rooms.get(id) {
            let facts = room.facts.clone();
            self.orders
                .push(Order::Write(Write::Facts(id.clone(), facts)));
        }
        self.changed = true;
    }

    /// `asked` é o pedido da rotina que a abriu; sem ele, o pedido é a sua
    /// última fala.
    #[allow(clippy::too_many_arguments)]
    fn open_task(
        &mut self,
        id: &DuoId,
        title: &str,
        project: &str,
        brief: &str,
        items: &[String],
        asked: Option<&str>,
        now: u64,
    ) -> Result<DuoId, String> {
        let duo = self.duo(id)?;
        let mine = self.projects_of(&duo.profile);
        let wanted = project.trim().to_lowercase();
        let project = mine
            .iter()
            .find(|p| p.id.to_lowercase() == wanted || p.name.to_lowercase() == wanted)
            .map(|p| p.id.clone())
            .ok_or_else(|| format!("o projeto \"{project}\" não é dos meus"))?;
        let title: String = title.trim().chars().take(60).collect();
        let items: Vec<Item> = items
            .iter()
            .map(|t| t.trim())
            .filter(|t| !t.is_empty())
            .take(MAX_ITEMS)
            .enumerate()
            .map(|(i, text)| Item::new(&(i + 1).to_string(), text, Author::Duo))
            .collect();
        if title.is_empty() || items.is_empty() {
            return Err("a tarefa veio sem título ou sem o que conferir".to_owned());
        }
        let said = || {
            let room = self.rooms.get(id)?;
            let last = room.lines.iter().rev().find(|l| l.by == Speaker::You)?;
            Some(last.text.clone())
        };
        let request = asked
            .map(str::to_owned)
            .or_else(said)
            .unwrap_or_else(|| title.clone());
        let taken = |key: &str| duo.tasks.iter().any(|t| t.id.as_str() == key);
        let key = crate::features::json_file::free_key(&slug(&title), taken);
        let task_id = DuoId::new(&key).map_err(|e| e.to_string())?;
        let step = Step::new("1", &title, &[], items, now);
        let mut task = Task::new(task_id.clone(), &title, &request, vec![step], now)
            .map_err(|e| e.to_string())?;
        brief.trim().clone_into(&mut task.brief);
        task.project = project;
        self.duo_mut(id)?.tasks.push(task);
        self.log(id, &task_id, format!("Tarefa aberta: {title}"), now);
        self.save(id, &task_id);
        Ok(task_id)
    }

    /// Recado do Duo ao maestro. O que você pediu na conversa passa por aqui.
    fn tell(&mut self, id: &DuoId, task: Option<&str>, text: &str, now: u64) -> Done {
        if text.trim().is_empty() {
            return Err("o recado veio vazio".to_owned());
        }
        let task = match task.filter(|t| !t.trim().is_empty()) {
            Some(task) => self.find_task(id, task)?,
            None => self
                .steps(id)
                .find(|(_, s)| s.state.is_active() && s.workbench.is_some())
                .map(|(t, _)| t.id.clone())
                .ok_or("não há bancada andando")?,
        };
        let step = self
            .steps(id)
            .find(|(t, s)| t.id == task && s.state.is_active() && s.workbench.is_some())
            .map(|(_, s)| s.id.clone())
            .ok_or("essa tarefa não tem bancada comigo agora")?;
        self.apply(id, &task, &step, Event::Answered, now)?;
        self.letter(id, &task, &step, Role::Maestro, text.trim());
        Ok(())
    }

    // ── As decisões do trabalho ────────────────────────────────────────────

    fn decided(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        decision: Result<Decision, String>,
        now: u64,
    ) {
        let decision = match decision {
            Ok(decision) => decision,
            Err(why) => return self.undecided(id, task, step, wake, &why, now),
        };
        let mut moved = false;
        let mut why = decision.broken.join("; ");
        for action in decision.actions {
            match self.work_action(id, task, step, wake, action, now) {
                Ok(decisive) => moved |= decisive,
                Err(refused) => why = refused,
            }
        }
        if !moved {
            if why.is_empty() {
                why = "ele não disse o que fazer".to_owned();
            }
            return self.undecided(id, task, step, wake, &why, now);
        }
        self.failures.remove(&(task.clone(), step.to_owned()));
        if let Some(step) = self.step_mut(id, task, step)
            && step.wake.as_ref() == Some(wake)
        {
            step.wake = None;
        }
        self.save(id, task);
        self.speak(id, &decision.reply, None, now);
    }

    /// `Ok(true)` quando a ação resolve o que o acordou.
    fn work_action(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        action: Action,
        now: u64,
    ) -> Result<bool, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let event = match (wake, action) {
            (Wake::Listed, Action::ApproveList) => Event::ApproveList,
            (Wake::Listed, Action::AddItem { text }) => {
                let text = text.trim();
                if text.is_empty() {
                    return Err("o item veio vazio".to_owned());
                }
                let items = vec![(next_item(current), text.to_owned())];
                let by = Author::Duo;
                let event = Event::Propose {
                    items,
                    by,
                    note: None,
                };
                self.apply(id, task, step, event, now)?;
                return Ok(false);
            }
            (Wake::Listed, Action::RemoveItem { item, why }) => {
                let by = Author::Duo;
                self.apply(id, task, step, Event::Remove { item, by, why }, now)?;
                return Ok(false);
            }
            (Wake::Reviewed, Action::Accept) => Event::Accept,
            (Wake::Reviewed, Action::SendBack { why }) => Event::SendBack { why },
            (Wake::Asked { ask, options, .. }, Action::Tell { text, .. }) => {
                self.reply_ask(ask, options, &text);
                return Ok(true);
            }
            (_, Action::Tell { text, .. }) => {
                if text.trim().is_empty() {
                    return Err("o recado veio vazio".to_owned());
                }
                self.letter(id, task, step, Role::Maestro, text.trim());
                return Ok(true);
            }
            (_, Action::AskYou { text }) => {
                let text = text.trim().to_owned();
                if text.is_empty() {
                    return Err("a pergunta veio vazia".to_owned());
                }
                if let Wake::Asked { ask, .. } = wake {
                    self.orders.push(Order::Refuse {
                        ask: ask.clone(),
                        why:
                            "Perguntei ao usuário. Pare aqui e termine com [[ED:ask]]; a resposta \
                              chega por mensagem."
                                .to_owned(),
                    });
                }
                self.apply(id, task, step, Event::AskYou { text: text.clone() }, now)?;
                let card = Card::Question { task: task.clone() };
                self.speak(id, &text, Some(card), now);
                return Ok(true);
            }
            _ => return Err("essa decisão não cabe agora".to_owned()),
        };
        self.apply(id, task, step, event, now)?;
        Ok(true)
    }

    fn reply_ask(&mut self, ask: &str, options: &[String], text: &str) {
        let wanted = text.trim().to_lowercase();
        let ask = ask.to_owned();
        self.orders.push(
            match options.iter().find(|o| o.trim().to_lowercase() == wanted) {
                Some(choice) => Order::Choose {
                    ask,
                    choice: choice.clone(),
                },
                None => Order::Refuse {
                    ask,
                    why: format!("Resposta do Duo: {}", text.trim()),
                },
            },
        );
    }

    /// A chamada falhou ou não decidiu: outra logo, outra em dez minutos, e aí
    /// a etapa fica impedida. O limite do plano só adia (D6).
    fn undecided(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        why: &str,
        now: u64,
    ) {
        let key = (task.clone(), step.to_owned());
        let failures = self.failures.entry(key.clone()).or_default();
        why.clone_into(&mut failures.why);
        if is_limit(why) {
            failures.until = now + RETRY_MS;
            return;
        }
        failures.count += 1;
        match failures.count {
            1 => failures.until = now,
            2 => failures.until = now + RETRY_MS,
            _ => {
                self.failures.remove(&key);
                if let Wake::Asked { ask, .. } = wake {
                    self.orders.push(Order::Refuse {
                        ask: ask.clone(),
                        why: UNANSWERED.to_owned(),
                    });
                }
                let why = format!("Não consegui decidir o próximo passo: {why}");
                let _ = self.apply(id, task, step, Event::Block { why }, now);
            }
        }
    }

    // ── O que vem da bancada ───────────────────────────────────────────────

    /// De quem é a bancada e a etapa aberta nela.
    fn holder(&self, workbench: &str) -> Option<(DuoId, DuoId, String)> {
        self.book.duos.iter().find_map(|duo| {
            duo.tasks
                .iter()
                .filter(|t| t.outcome.is_none())
                .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
                .find(|(_, s)| s.workbench.as_deref() == Some(workbench) && !s.state.is_over())
                .map(|(t, s)| (duo.profile.id.clone(), t.id.clone(), s.id.clone()))
        })
    }

    /// O Duo que está tocando a bancada, se for um.
    pub fn owner(&self, workbench: &str) -> Option<&Profile> {
        match self.book.owner(workbench) {
            Owner::You => None,
            Owner::Duo(id) => self.duo(&id).ok().map(|d| &d.profile),
        }
    }

    /// As bancadas que algum Duo está tocando.
    pub fn benches(&self) -> BTreeSet<String> {
        self.benches_where(StepState::is_active)
    }

    /// Também as que só esperam o seu merge: quem mostra isso é o Duo, e não
    /// os terminais parados delas.
    pub fn quiet_benches(&self) -> BTreeSet<String> {
        self.benches_where(|s| s.is_active() || s == StepState::Accepted)
    }

    fn benches_where(&self, wanted: fn(StepState) -> bool) -> BTreeSet<String> {
        self.book
            .duos
            .iter()
            .flat_map(|d| &d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| &t.steps)
            .filter(|s| wanted(s.state))
            .filter_map(|s| s.workbench.clone())
            .collect()
    }

    /// A tarefa por escrito, para o `egeon duo`.
    pub fn sheet(&self, workbench: &str) -> Option<String> {
        let (id, task, step) = self.holder(workbench)?;
        let task = self.duo(&id).ok()?.tasks.iter().find(|t| t.id == task)?;
        Some(bench::sheet(task, task.step(&step).ok()?))
    }

    /// Onde a tarefa da bancada trabalha, para o runtime olhar o git.
    pub fn site(&self, workbench: &str) -> Option<Site> {
        let (id, task, _) = self.holder(workbench)?;
        let task = self.duo(&id).ok()?.tasks.iter().find(|t| t.id == task)?;
        task.site.clone()
    }

    /// O que a bancada mandou pelo `egeon duo`. O texto da resposta é o que o
    /// agente lê no terminal dele.
    pub fn report(
        &mut self,
        workbench: &str,
        node: &str,
        report: Report,
        now: u64,
    ) -> Result<String, String> {
        let (id, task, step) = self
            .holder(workbench)
            .ok_or("esta bancada não tem tarefa de um Duo")?;
        let state = self.step(&id, &task, &step).map(|s| s.state);
        if state == Some(StepState::WithYou) {
            return Err("a bancada está com o usuário; o Duo volta quando ele devolver".to_owned());
        }
        let from_reviewer = node == REVIEWER;
        if from_reviewer != matches!(report, Report::Review(_)) {
            return Err(if from_reviewer {
                "a revisora só manda o veredito, com `egeon duo review`"
            } else {
                "quem escreveu não revisa: o veredito é da revisora"
            }
            .to_owned());
        }
        let said = match report {
            Report::Items(texts) => self.listed(&id, &task, &step, texts, now)?,
            Report::Done { item, how } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                let event = Event::Claim {
                    item: item.clone(),
                    how,
                };
                self.apply(&id, &task, &step, event, now)?;
                let left = self.undone(&id, &task, &step);
                if left.is_empty() {
                    format!("Item {item} marcado. Era o último: falta o `egeon duo deliver`.")
                } else {
                    format!("Item {item} marcado. Falta: {}.", left.join(", "))
                }
            }
            Report::Deliver { seen, summary } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                let commit = seen.commit.clone();
                let delivery = delivery(seen, node, summary);
                self.apply(&id, &task, &step, Event::Deliver(delivery), now)?;
                format!(
                    "Entrega recebida, commit {commit}. A revisora vai conferir; encerre o turno."
                )
            }
            Report::Review(text) => self.reviewed(&id, &task, &step, &text, now)?,
        };
        self.pump(now);
        Ok(said)
    }

    fn undone(&self, id: &DuoId, task: &DuoId, step: &str) -> Vec<String> {
        self.step(id, task, step)
            .into_iter()
            .flat_map(Step::live_items)
            .filter(|i| matches!(i.state, ItemState::Pending | ItemState::Doing))
            .map(|i| i.id.clone())
            .collect()
    }

    fn listed(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        texts: Vec<String>,
        now: u64,
    ) -> Result<String, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let first: usize = next_item(current).parse().unwrap_or(1);
        let listing = current.state == StepState::Listing;
        let items: Vec<(String, String)> = texts
            .iter()
            .map(|t| t.trim().trim_start_matches(['-', '*', ' ']))
            .filter(|t| !t.is_empty())
            .enumerate()
            .map(|(i, text)| ((first + i).to_string(), text.to_owned()))
            .collect();
        if current.live_items().count() + items.len() > 3 * MAX_ITEMS {
            return Err("a lista ficou grande demais: junte os itens parecidos".to_owned());
        }
        let numbers: Vec<String> = items.iter().map(|(id, _)| id.clone()).collect();
        let note = (!listing).then(|| "entrou com o trabalho andando".to_owned());
        let by = Author::Maestro;
        self.apply(id, task, step, Event::Propose { items, by, note }, now)?;
        if !listing {
            return Ok(format!("Na lista: {}.", numbers.join(", ")));
        }
        self.wake(id, task, step, Wake::Listed);
        Ok(
            "Recebi. Encerre o turno sem alterar nada: eu confiro a lista e aviso para começar."
                .to_owned(),
        )
    }

    fn reviewed(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        text: &str,
        now: u64,
    ) -> Result<String, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let commit = current
            .delivery
            .as_ref()
            .filter(|_| current.state == StepState::Checking)
            .map(|d| d.commit.clone())
            .ok_or("não há entrega para conferir agora")?;
        let verdict = bench::verdict(current, text)?;
        let approved = verdict.items.iter().all(|(_, ok, _)| *ok);
        for (item, ok, what) in verdict.items {
            let event = if ok {
                let commit = commit.clone();
                Event::Verify {
                    item,
                    proof: Proof { what, commit },
                }
            } else {
                Event::Refute { item, why: what }
            };
            self.apply(id, task, step, event, now)?;
        }
        let review = Review {
            by: REVIEWER.to_owned(),
            commit,
            approved,
            note: verdict.note,
        };
        self.apply(id, task, step, Event::Reviewed(review), now)?;
        self.wake(id, task, step, Wake::Reviewed);
        Ok("Veredito recebido. Encerre o turno.".to_owned())
    }

    fn wake(&mut self, id: &DuoId, task: &DuoId, step: &str, wake: Wake) {
        self.failures.remove(&(task.clone(), step.to_owned()));
        if let Some(step) = self.step_mut(id, task, step) {
            step.wake = Some(wake);
        }
        self.save(id, task);
    }

    /// Um agente da bancada fechou o turno. `said` é a última fala dele;
    /// `asking`, se ele parou com uma pergunta.
    pub fn stopped(&mut self, workbench: &str, node: &str, asking: bool, said: &str, now: u64) {
        let Some(role) = Role::of(node) else { return };
        let Some((id, task, step_id)) = self.holder(workbench) else {
            return;
        };
        let Some(step) = self.step(&id, &task, &step_id) else {
            return;
        };
        let theirs = match role {
            Role::Maestro => matches!(
                step.state,
                StepState::Listing | StepState::Working | StepState::Fixing
            ),
            Role::Reviewer => step.state == StepState::Checking && step.review.is_none(),
        };
        // Com recado por ler, pergunta aberta ou decisão a caminho, o próximo
        // passo não é de quem parou.
        let busy = step.wake.is_some()
            || step.question.is_some()
            || step.letters.iter().any(|l| l.to == role);
        if !theirs || busy {
            return;
        }
        let (state, nudges) = (step.state, step.nudges + 1);
        if nudges > MAX_NUDGES {
            let why = format!(
                "A bancada parou {MAX_NUDGES} vezes sem avançar. A última fala: {}",
                said.chars().take(300).collect::<String>()
            );
            let _ = self.apply(&id, &task, &step_id, Event::Block { why }, now);
            return self.pump(now);
        }
        if let Some(step) = self.step_mut(&id, &task, &step_id) {
            step.nudges = nudges;
        }
        // A primeira parada calada costuma ser esquecimento: o lembrete é do
        // core, sem gastar uma chamada.
        if role == Role::Reviewer || (!asking && nudges == 1) {
            self.letter(&id, &task, &step_id, role, bench::nudge(state, role));
        } else {
            let said = said.trim().to_owned();
            self.wake(&id, &task, &step_id, Wake::Stopped { said });
        }
        self.pump(now);
    }

    /// Houve trabalho de verdade na bancada: a conversa de um agente andou.
    pub fn moved(&mut self, workbench: &str, now: u64) {
        let Some((id, task, step)) = self.holder(workbench) else {
            return;
        };
        if let Some(step) = self.step_mut(&id, &task, &step)
            && step.state.is_active()
        {
            step.progress_at = now;
            step.stalls = 0;
        }
    }

    /// O agente começou a ler o recado que esperava.
    pub fn read(&mut self, workbench: &str, node: &str) {
        let (Some(role), Some((id, task, step))) = (Role::of(node), self.holder(workbench)) else {
            return;
        };
        let Some(step) = self.step_mut(&id, &task, &step) else {
            return;
        };
        let Some(at) = step.letters.iter().position(|l| l.to == role && l.sent) else {
            return;
        };
        step.letters.remove(at);
        self.save(&id, &task);
    }

    // ── A bancada ──────────────────────────────────────────────────────────

    pub fn opened(&mut self, id: &DuoId, task: &DuoId, site: Result<Site, String>, now: u64) {
        self.opening.remove(task);
        self.changed = true;
        let Some(step) = self
            .task(id, task)
            .filter(|t| t.outcome.is_none())
            .and_then(|t| t.steps.iter().find(|s| s.state == StepState::Queued))
            .map(|s| s.id.clone())
        else {
            return;
        };
        let site = match site {
            Ok(site) => site,
            Err(why) => {
                self.block_queued(id, task, &step, &why);
                return;
            }
        };
        let again = self
            .task(id, task)
            .is_some_and(|t| t.site.as_ref() == Some(&site));
        // Você mandou parar enquanto ela abria: fica pronta, esperando.
        if self.is_held(id) {
            if let Some(task) = self.task_mut(id, task) {
                task.site = Some(site);
            }
            return self.save(id, task);
        }
        let started = self.book.start(id, task, &step, &site.workbench, now);
        if let Err(error) = started {
            self.block_queued(id, task, &step, &error.to_string());
            return;
        }
        if let Some(task) = self.task_mut(id, task) {
            task.site = Some(site);
        }
        let brief = self
            .task(id, task)
            .and_then(|t| Some(bench::brief(t, t.step(&step).ok()?, again)));
        if let Some(brief) = brief {
            self.letter(id, task, &step, Role::Maestro, &brief);
        }
        if !again {
            let card = Card::Bench { task: task.clone() };
            self.speak(id, "", Some(card), now);
        }
        self.log(id, task, "Bancada aberta", now);
    }

    /// Não abriu: a etapa nem começou, então o bloqueio não passa pelos
    /// acontecimentos de quem já trabalha.
    fn block_queued(&mut self, id: &DuoId, task: &DuoId, step: &str, why: &str) {
        if let Some(step) = self.step_mut(id, task, step) {
            step.state = StepState::Blocked;
            step.blocked_by = Some(format!("Não consegui abrir a bancada: {why}"));
        }
        self.save(id, task);
        // Não há fala na conversa: o aviso é a única notícia.
        let title = self.task(id, task).map(|t| t.title.clone());
        self.announce(id, title, "Não consegui abrir a bancada", true);
    }

    fn is_held(&self, id: &DuoId) -> bool {
        self.duo(id).is_ok_and(|d| d.profile.held)
    }

    fn letter(&mut self, id: &DuoId, task: &DuoId, step: &str, to: Role, text: &str) {
        if let Some(step) = self.step_mut(id, task, step) {
            step.letters.push(Letter {
                to,
                text: text.to_owned(),
                sent: false,
            });
        }
        self.save(id, task);
    }

    // ── O relógio ──────────────────────────────────────────────────────────

    pub fn tick(&mut self, now: u64, world: &World) {
        let before = self.last_tick.replace(now);
        if before.is_none() {
            self.reopened(now);
        }
        let gap = now.saturating_sub(before.unwrap_or(now));
        let asleep = if gap > ASLEEP_MS { gap } else { 0 };
        self.answer_asks(now, world);
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter()
            .map(|d| d.profile.id.clone())
            .collect();
        for id in ids {
            self.missing_benches(&id, now, world);
            self.tick_failures(&id, now, world);
            self.tick_tasks(&id, now, gap, asleep, world);
            self.tick_routines(&id, now);
            self.send_letters(&id);
        }
        self.pump(now);
    }

    /// O tempo com o app fechado não é falta de avanço (D5, D6).
    fn reopened(&mut self, now: u64) {
        self.routines_reopened(now);
        let since = now.saturating_sub(STALL_MS - REOPENED_MS);
        let tasks = self.book.duos.iter_mut().flat_map(|d| &mut d.tasks);
        for step in tasks.flat_map(|t| &mut t.steps) {
            step.progress_at = step.progress_at.max(since).min(now);
        }
    }

    /// A bancada foi removida no meio do trabalho.
    fn missing_benches(&mut self, id: &DuoId, now: u64, world: &World) {
        let gone: Vec<(DuoId, String)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .filter(|(_, s)| {
                s.workbench
                    .as_ref()
                    .is_some_and(|w| !world.benches.contains(w))
            })
            .map(|(t, s)| (t.id.clone(), s.id.clone()))
            .collect();
        for (task, step) in gone {
            let why = "A bancada foi removida.".to_owned();
            let _ = self.apply(id, &task, &step, Event::Block { why }, now);
        }
    }

    /// Erro do serviço na bancada: espera uma hora e manda continuar, sem
    /// contar como parada (D6).
    fn tick_failures(&mut self, id: &DuoId, now: u64, world: &World) {
        let benches: Vec<(DuoId, String, String)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .filter_map(|(t, s)| Some((t.id.clone(), s.id.clone(), s.workbench.clone()?)))
            .collect();
        for (task, step, workbench) in benches {
            if !world.failed.contains_key(&workbench) {
                self.down_since.remove(&workbench);
                continue;
            }
            let since = *self.down_since.entry(workbench.clone()).or_insert(now);
            if now.saturating_sub(since) >= FAILURE_WAIT_MS {
                self.down_since.insert(workbench, now);
                self.letter(id, &task, &step, Role::Maestro, bench::AFTER_FAILURE);
            }
        }
    }

    fn tick_tasks(&mut self, id: &DuoId, now: u64, gap: u64, asleep: u64, world: &World) {
        let held = self.is_held(id);
        let current = self
            .duo(id)
            .ok()
            .and_then(|d| d.current().map(|t| t.id.clone()));
        let tasks: Vec<DuoId> = self
            .duo(id)
            .map(|d| {
                d.tasks
                    .iter()
                    .filter(|t| t.outcome.is_none())
                    .map(|t| t.id.clone())
                    .collect()
            })
            .unwrap_or_default();
        for task_id in tasks {
            let Some(task) = self.task_mut(id, &task_id) else {
                continue;
            };
            let down = task
                .steps
                .iter()
                .filter_map(|s| s.workbench.as_ref())
                .any(|w| world.failed.contains_key(w));
            let before: Vec<(StepState, u32)> =
                task.steps.iter().map(|s| (s.state, s.stalls)).collect();
            let effects = task.tick(now, if down { gap } else { asleep });
            let after: Vec<(StepState, u32)> =
                task.steps.iter().map(|s| (s.state, s.stalls)).collect();
            for effect in effects {
                match effect {
                    // Uma bancada por vez: as outras tarefas esperam na fila.
                    Effect::Ready { .. } if held || current.as_ref() != Some(&task_id) => {}
                    Effect::Ready { .. } => self.open(id, &task_id, world, now),
                    // O plano de um passo só não tem o que refazer.
                    Effect::Replan { .. } => {}
                    other => self.execute(id, &task_id, other, now),
                }
            }
            if before != after {
                self.save(id, &task_id);
            }
        }
    }

    fn open(&mut self, id: &DuoId, task_id: &DuoId, world: &World, now: u64) {
        if self.opening.contains(task_id) {
            return;
        }
        let Some(task) = self.task(id, task_id) else {
            return;
        };
        // "Tentar de novo" volta para a mesma bancada, com o que já foi feito.
        if let Some(site) = task
            .site
            .clone()
            .filter(|s| world.benches.contains(&s.workbench))
        {
            return self.opened(id, task_id, Ok(site), now);
        }
        // A bancada foi removida, mas a branch guarda o que já foi feito.
        let before = task.site.as_ref().map(|s| s.branch.clone());
        let order = Order::Open {
            duo: id.clone(),
            task: task_id.clone(),
            project: task.project.clone(),
            again: before.is_some(),
            branch: before.unwrap_or_else(|| format!("duo/{}", task_id.as_str())),
            name: task.title.clone(),
        };
        self.opening.insert(task_id.clone());
        self.orders.push(order);
        self.changed = true;
    }

    /// Um recado por vez para cada um: o seguinte sai quando este for lido.
    fn send_letters(&mut self, id: &DuoId) {
        let mut out = Vec::new();
        for step in self
            .book
            .duos
            .iter_mut()
            .filter(|d| d.profile.id == *id)
            .flat_map(|d| &mut d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| &mut t.steps)
        {
            let Some(workbench) = step.workbench.clone() else {
                continue;
            };
            for role in [Role::Maestro, Role::Reviewer] {
                if let Some(letter) = step.letters.iter_mut().find(|l| l.to == role)
                    && !letter.sent
                {
                    letter.sent = true;
                    out.push(Order::Send {
                        workbench: workbench.clone(),
                        to: role,
                        text: letter.text.clone(),
                    });
                }
            }
        }
        self.orders.append(&mut out);
    }

    /// O terminal ainda não estava pronto para receber: tenta de novo.
    pub fn unsent(&mut self, workbench: &str, to: Role) {
        let Some((id, task, step)) = self.holder(workbench) else {
            return;
        };
        if let Some(letter) = self
            .step_mut(&id, &task, &step)
            .and_then(|s| s.letters.iter_mut().find(|l| l.to == to))
        {
            letter.sent = false;
        }
    }

    /// Os pedidos abertos nas bancadas dele: pergunta vai ao modelo, permissão
    /// sem regra é negada com o motivo (D13).
    fn answer_asks(&mut self, now: u64, world: &World) {
        for ask in &world.asks {
            let Some((id, task, step_id)) = self.holder(&ask.workbench) else {
                continue;
            };
            if ask.ours {
                self.orders.push(Order::Allow {
                    ask: ask.id.clone(),
                });
                continue;
            }
            let Some(step) = self.step(&id, &task, &step_id) else {
                continue;
            };
            if !step.state.is_active() {
                continue;
            }
            let waited = now.saturating_sub(ask.opened_at);
            if let Some((question, options)) = &ask.question {
                let mine = matches!(&step.wake, Some(Wake::Asked { ask: id, .. }) if *id == ask.id);
                if waited >= QUESTION_WAIT_MS {
                    self.orders.push(Order::Refuse {
                        ask: ask.id.clone(),
                        why: UNANSWERED.to_owned(),
                    });
                    if mine && let Some(step) = self.step_mut(&id, &task, &step_id) {
                        step.wake = None;
                    }
                } else if !mine && step.wake.is_none() {
                    let wake = Wake::Asked {
                        ask: ask.id.clone(),
                        question: question.clone(),
                        options: options.clone(),
                    };
                    self.wake(&id, &task, &step_id, wake);
                }
                continue;
            }
            if waited < PERMISSION_WAIT_MS {
                continue;
            }
            self.orders.push(Order::Refuse {
                ask: ask.id.clone(),
                why: "Nenhuma regra libera isto nesta bancada. Siga por outro caminho; se não \
                      houver, explique o que falta e termine com [[ED:ask]]."
                    .to_owned(),
            });
            self.log(&id, &task, format!("Negado: {}", ask.what), now);
            let count = self
                .refusals
                .entry((task.clone(), ask.what.clone()))
                .or_default();
            *count += 1;
            if *count >= MAX_REFUSALS {
                self.refusals.remove(&(task.clone(), ask.what.clone()));
                let why = format!("A bancada precisa de uma permissão sua: {}", ask.what);
                let _ = self.apply(&id, &task, &step_id, Event::Block { why }, now);
            }
        }
    }

    // ── Os seus botões ─────────────────────────────────────────────────────

    pub fn act(&mut self, id: &DuoId, task: &DuoId, what: Move, now: u64) -> Done {
        let found = self.task(id, task).ok_or("tarefa desconhecida")?;
        let step = found
            .steps
            .iter()
            .find(|s| !s.state.is_over())
            .or(found.steps.last())
            .map(|s| s.id.clone())
            .ok_or("a tarefa não tem etapa")?;
        match what {
            Move::TakeOver => self.apply(id, task, &step, Event::TakeOver, now)?,
            Move::HandBack => {
                self.apply(id, task, &step, Event::HandBack, now)?;
                self.hold(id, false);
            }
            Move::HandBackDone(seen) => {
                self.apply(id, task, &step, Event::HandBackDone, now)?;
                let delivery = delivery(seen, "você", None);
                self.apply(id, task, &step, Event::Deliver(delivery), now)?;
                self.hold(id, false);
            }
            Move::Retry => {
                self.apply(id, task, &step, Event::Retry, now)?;
                self.hold(id, false);
            }
            Move::Answer(text) => self.tell(id, Some(task.as_str()), &text, now)?,
            Move::Drop => {
                let working = self
                    .task(id, task)
                    .and_then(|t| t.steps.iter().find(|s| s.state.is_active()))
                    .and_then(|s| s.workbench.clone());
                self.task_mut(id, task)
                    .ok_or("tarefa desconhecida")?
                    .abandon()
                    .map_err(|e| e.to_string())?;
                if let Some(workbench) = working {
                    let who = None;
                    self.orders.push(Order::Interrupt { workbench, who });
                }
                self.log(id, task, "Tarefa encerrada sem merge", now);
                self.save(id, task);
            }
            Move::Merged => {
                let found = self.task_mut(id, task).ok_or("tarefa desconhecida")?;
                found.merged().map_err(|e| e.to_string())?;
                found.merge_error = None;
                let title = found.title.clone();
                self.log(id, task, "Merge feito", now);
                self.save(id, task);
                self.speak(id, &format!("\"{title}\" entrou na principal."), None, now);
            }
        }
        self.pump(now);
        Ok(())
    }

    /// O merge que você mandou não saiu. O que a bancada resolve volta para
    /// ela; o resto espera você.
    pub fn merge_failed(&mut self, id: &DuoId, task: &DuoId, refused: Refused, now: u64) {
        let why = match refused {
            Refused::Bench(why) => why,
            Refused::You(why) => {
                if let Some(task) = self.task_mut(id, task) {
                    task.merge_error = Some(why);
                }
                return self.save(id, task);
            }
        };
        let last = self
            .task(id, task)
            .and_then(|t| {
                t.steps
                    .iter()
                    .rev()
                    .find(|s| s.state == StepState::Accepted)
            })
            .map(|s| s.id.clone());
        let Some(step) = last else { return };
        let text = format!("O merge ainda não saiu: {why}. Mandei a bancada resolver.");
        if self
            .apply(id, task, &step, Event::Reopen { why }, now)
            .is_ok()
        {
            self.speak(id, &text, None, now);
        }
        self.pump(now);
    }

    /// O que o merge precisa: onde, e o commit que foi conferido.
    pub fn mergeable(&self, id: &DuoId, task: &DuoId) -> Result<(Site, String, String), String> {
        let task = self.task(id, task).ok_or("tarefa desconhecida")?;
        if task.status() != Status::Ready {
            return Err("a tarefa ainda não está pronta para o merge".to_owned());
        }
        let commit = task
            .steps
            .iter()
            .rev()
            .find_map(|s| s.delivery.as_ref())
            .map(|d| d.commit.clone())
            .ok_or("a tarefa não tem entrega")?;
        let site = task.site.clone().ok_or("a tarefa não tem bancada")?;
        Ok((site, commit, task.title.clone()))
    }

    // ── As regras da etapa ─────────────────────────────────────────────────

    /// Aplica o acontecimento e executa o que ele pede.
    fn apply(&mut self, id: &DuoId, task: &DuoId, step: &str, event: Event, now: u64) -> Done {
        let sent = |step: Option<&Step>| -> Vec<Letter> {
            step.into_iter()
                .flat_map(|s| s.letters.iter().filter(|l| l.sent).cloned())
                .collect()
        };
        let before = sent(self.step(id, task, step));
        let effects = self
            .task_mut(id, task)
            .ok_or("tarefa desconhecida")?
            .apply(step, event, now)
            .map_err(|e| e.to_string())?;
        // O que ele deixou de querer dizer ainda pode estar na fila do terminal.
        let after = self.step(id, task, step);
        let kept = sent(after);
        if let Some(workbench) = after.and_then(|s| s.workbench.clone()) {
            for letter in before.into_iter().filter(|l| !kept.contains(l)) {
                self.orders.push(Order::Withdraw {
                    workbench: workbench.clone(),
                    to: letter.to,
                    text: letter.text,
                });
            }
        }
        for effect in effects {
            self.execute(id, task, effect, now);
        }
        self.save(id, task);
        Ok(())
    }

    fn execute(&mut self, id: &DuoId, task_id: &DuoId, effect: Effect, now: u64) {
        let Some(task) = self.task(id, task_id) else {
            return;
        };
        match effect {
            Effect::StartWork { step } => {
                if let Some(text) = task.step(&step).ok().map(bench::start) {
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, "Lista aprovada", now);
            }
            Effect::Check { step } => {
                let text = task.step(&step).ok().and_then(|s| {
                    let (site, delivery) = (task.site.as_ref()?, s.delivery.as_ref()?);
                    Some(bench::check(task, s, site, delivery))
                });
                if let Some(text) = text {
                    self.letter(id, task_id, &step, Role::Reviewer, &text);
                    self.log(id, task_id, "Entrega recebida, em conferência", now);
                }
            }
            Effect::Correct {
                step,
                why,
                other_agent,
            } => {
                if let Ok(s) = task.step(&step) {
                    let text = bench::correct(s, &why, other_agent);
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, format!("Devolvida: {why}"), now);
            }
            Effect::Interrupt { step } => {
                let Some((workbench, who)) = at_work(task, &step) else {
                    return;
                };
                let who = Some(who);
                self.orders.push(Order::Interrupt { workbench, who });
                self.push(id, task_id, &step, bench::INTERRUPTED);
                self.log(id, task_id, "Sem avanço: interrompi o agente", now);
            }
            Effect::Restart { step } => {
                let Some((workbench, who)) = at_work(task, &step) else {
                    return;
                };
                self.orders.push(Order::Restart { workbench, who });
                self.push(id, task_id, &step, bench::RESTARTED);
                self.log(id, task_id, "Sem avanço: reiniciei o agente", now);
            }
            Effect::Reread { step } => {
                self.letter(id, task_id, &step, Role::Maestro, bench::HANDED_BACK);
                self.log(id, task_id, "Bancada devolvida ao Duo", now);
            }
            Effect::StopWriting { .. } => self.log(id, task_id, "A bancada ficou com você", now),
            Effect::TellYou { why, .. } => {
                let card = Card::Stuck {
                    task: task_id.clone(),
                };
                self.speak_with(id, "", Some(card), Some(&why), now);
                self.log(id, task_id, format!("Impedida: {why}"), now);
            }
            Effect::AskMerge => {
                let card = Card::Delivery {
                    task: task_id.clone(),
                };
                self.speak(id, "", Some(card), now);
                self.log(id, task_id, "Tudo conferido, falta o merge", now);
            }
            // Uma etapa só: a branch da bancada já é a da tarefa.
            Effect::Join { .. } | Effect::Ready { .. } | Effect::Replan { .. } => {}
        }
    }

    /// Sacode quem não avança. O recado que ele ainda não leu vale mais que
    /// outro novo, e no terminal reiniciado a fila de antes não existe.
    fn push(&mut self, id: &DuoId, task: &DuoId, step: &str, text: &str) {
        let Some(found) = self.step_mut(id, task, step) else {
            return;
        };
        let to = found.at_work();
        let mut waiting = false;
        for letter in found.letters.iter_mut().filter(|l| l.to == to) {
            letter.sent = false;
            waiting = true;
        }
        if !waiting {
            self.letter(id, task, step, to, text);
        }
    }

    // ── Achar e guardar ────────────────────────────────────────────────────

    fn save(&mut self, id: &DuoId, task: &DuoId) {
        if let Some(task) = self.task(id, task) {
            let write = Write::Task(id.clone(), Box::new(task.clone()));
            self.orders.push(Order::Write(write));
        }
        self.changed = true;
    }

    fn duo(&self, id: &DuoId) -> Result<&Duo, String> {
        self.book
            .duos
            .iter()
            .find(|d| d.profile.id == *id)
            .ok_or_else(|| format!("Duo desconhecido: {}", id.as_str()))
    }

    fn duo_mut(&mut self, id: &DuoId) -> Result<&mut Duo, String> {
        self.book
            .duos
            .iter_mut()
            .find(|d| d.profile.id == *id)
            .ok_or_else(|| format!("Duo desconhecido: {}", id.as_str()))
    }

    fn task(&self, id: &DuoId, task: &DuoId) -> Option<&Task> {
        self.duo(id).ok()?.tasks.iter().find(|t| t.id == *task)
    }

    fn task_mut(&mut self, id: &DuoId, task: &DuoId) -> Option<&mut Task> {
        self.duo_mut(id)
            .ok()?
            .tasks
            .iter_mut()
            .find(|t| t.id == *task)
    }

    fn step(&self, id: &DuoId, task: &DuoId, step: &str) -> Option<&Step> {
        self.task(id, task)?.step(step).ok()
    }

    fn step_mut(&mut self, id: &DuoId, task: &DuoId, step: &str) -> Option<&mut Step> {
        self.task_mut(id, task)?.step_mut(step).ok()
    }

    /// As etapas das tarefas abertas.
    fn steps(&self, id: &DuoId) -> impl Iterator<Item = (&Task, &Step)> {
        self.duo(id)
            .into_iter()
            .flat_map(|d| &d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
    }

    /// Pelo id ou pelo título, como o modelo a chamou.
    fn find_task(&self, id: &DuoId, wanted: &str) -> Result<DuoId, String> {
        let wanted = wanted.trim().to_lowercase();
        self.duo(id)?
            .tasks
            .iter()
            .filter(|t| t.outcome != Some(Outcome::Merged))
            .find(|t| t.id.as_str() == wanted || t.title.to_lowercase() == wanted)
            .map(|t| t.id.clone())
            .ok_or_else(|| format!("não achei a tarefa \"{wanted}\""))
    }
}

/// O que o agente recebe quando a pergunta dele venceu sem resposta.
const UNANSWERED: &str = "Sem resposta a tempo. Escolha a opção que dá para desfazer, registre com \
                          `egeon trace` e siga.";

fn at_work(task: &Task, step: &str) -> Option<(String, Role)> {
    let step = task.step(step).ok()?;
    Some((step.workbench.clone()?, step.at_work()))
}

fn delivery(seen: Inspection, author: &str, summary: Option<String>) -> Delivery {
    Delivery {
        commit: seen.commit,
        authors: vec![author.to_owned()],
        touches_code: seen.touches_code,
        files: seen.files,
        summary: summary.filter(|s| !s.trim().is_empty()),
    }
}

/// O número do próximo item: conta também os retirados, para nenhum número ser
/// usado duas vezes.
fn next_item(step: &Step) -> String {
    let last = step
        .items
        .iter()
        .filter_map(|i| i.id.parse::<u32>().ok())
        .max();
    (last.unwrap_or(0) + 1).to_string()
}

fn is_limit(why: &str) -> bool {
    let why = why.to_lowercase();
    why.contains("limit") && (why.contains("hit") || why.contains("reached"))
}

/// O título como id: minúsculas, números e hífen, até 40 letras.
pub fn slug(title: &str) -> String {
    let mut out = String::new();
    for c in crate::features::workbench::model::fold(title).chars() {
        if c.is_ascii_lowercase() || c.is_ascii_digit() {
            out.push(c);
        } else if !out.is_empty() && !out.ends_with('-') {
            out.push('-');
        }
        if out.len() >= 40 {
            break;
        }
    }
    let out = out.trim_matches('-');
    if out.is_empty() {
        "tarefa".to_owned()
    } else {
        out.to_owned()
    }
}
