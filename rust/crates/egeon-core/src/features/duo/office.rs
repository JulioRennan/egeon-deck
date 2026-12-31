//! O Duo de pé: recebe o que aconteceu (você falou, a bancada respondeu, um
//! prazo venceu) e devolve ao runtime o que fazer ([`Order`]). Não espera nem
//! chama ninguém; a hora vem de fora.
//!
//! Aqui ficam o estado e como achar as coisas nele; cada assunto tem o seu
//! arquivo.

use std::collections::{BTreeMap, BTreeSet};

mod apart;
mod benches;
mod calls;
mod clearing;
mod clock;
mod conversation;
mod deciding;
mod errands;
mod finish;
mod holding;
mod junction;
mod landing;
mod letters;
mod opening;
mod orders;
mod outbox;
mod pauses;
mod reach;
mod reports;
mod result;
mod room;
mod routines;
mod scope;
mod setbacks;
mod steps;
mod thinking;

use super::book::{Book, Duo};
use super::decider::ProjectLine;
use super::look::Bench;
use super::model::{DuoId, Outcome, Step, Task};
use super::store::LogEntry;

pub use super::look::Ask;
use calls::{Calls, What};
pub use clock::{PERMISSION_WAIT_MS, QUESTION_WAIT_MS};
use deciding::UNANSWERED;
use letters::is_queued;
use opening::{MAX_ITEMS, Wanted, items_of, pending_among};
pub use orders::{Lane, Move, Order, Report, Work, World, Write};
use outbox::Outbox;
use pauses::Pauses;
pub use reach::Change;
pub use reports::MAX_NUDGES;
use reports::{delivery, next_item};
pub use result::{ShowState, Showing};
use room::Reply;
pub use room::Room;
pub use routines::RoutineMove;
pub use scope::whole;
use setbacks::{Setbacks, is_limit};
use thinking::WORK_CALLS;

/// Falas que ficam na memória e na tela; o arquivo guarda todas.
pub const LINES: usize = 200;

#[derive(Debug)]
pub struct Office {
    zone: jiff::tz::TimeZone,
    book: Book,
    projects: Vec<ProjectLine>,
    /// As bancadas do app, como estão agora.
    scene: Vec<Bench>,
    rooms: BTreeMap<DuoId, Room>,
    calls: Calls,
    setbacks: Setbacks,
    out: Outbox,
    /// As tarefas cuja bancada está sendo aberta.
    opening: BTreeSet<DuoId>,
    /// Quando se olhou se cada tarefa pronta já entrou na principal.
    compared: BTreeMap<(DuoId, DuoId), u64>,
    /// As bancadas que estão sendo apagadas agora.
    clearing: BTreeSet<(DuoId, DuoId)>,
    showing: BTreeMap<DuoId, Showing>,
    /// As que ficaram fora da principal, que você agora quer lá, à espera de a
    /// bancada removida abrir de novo.
    bringing: BTreeSet<DuoId>,
    pauses: Pauses,
    last_tick: Option<u64>,
}

type Done = Result<(), String>;

fn short(title: &str) -> String {
    title.trim().chars().take(60).collect()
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

impl Office {
    pub fn load(book: Book, rooms: BTreeMap<DuoId, Room>) -> Self {
        let mut out = Outbox::default();
        out.touch();
        Office {
            zone: jiff::tz::TimeZone::UTC,
            book,
            projects: Vec::new(),
            scene: Vec::new(),
            rooms,
            calls: Calls::default(),
            setbacks: Setbacks::default(),
            out,
            opening: BTreeSet::new(),
            compared: BTreeMap::new(),
            clearing: BTreeSet::new(),
            showing: BTreeMap::new(),
            bringing: BTreeSet::new(),
            pauses: Pauses::default(),
            last_tick: None,
        }
    }

    pub fn duos(&self) -> &[Duo] {
        &self.book.duos
    }

    pub fn room(&self, duo: &DuoId) -> Option<&Room> {
        self.rooms.get(duo)
    }

    /// O que fazer agora, na ordem.
    pub fn take(&mut self) -> Vec<Order> {
        self.out.take()
    }

    /// Mudou algo que se vê desde a última pergunta.
    pub fn take_changed(&mut self) -> bool {
        self.out.take_changed()
    }

    fn log(&mut self, id: &DuoId, task: &DuoId, text: impl Into<String>, now: u64) {
        self.out.write(Write::Log(
            id.clone(),
            LogEntry {
                at: now,
                text: text.into(),
                task: Some(task.as_str().to_owned()),
                step: None,
            },
        ));
    }

    fn save(&mut self, id: &DuoId, task: &DuoId) {
        if let Some(task) = self.task(id, task) {
            let write = Write::Task(id.clone(), Box::new(task.clone()));
            self.out.write(write);
        }
        self.out.touch();
    }

    fn duo(&self, id: &DuoId) -> Result<&Duo, String> {
        self.book
            .duos
            .iter()
            .find(|d| d.profile.id == *id)
            .ok_or_else(|| format!("Duo desconhecido: {}", id.as_str()))
    }

    fn duo_mut(&mut self, id: &DuoId) -> Result<&mut Duo, String> {
        self.book.duo_mut(id)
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
        self.task_named(id, wanted)
            .ok()
            .filter(|t| !matches!(t.outcome, Some(Outcome::Merged | Outcome::Done)))
            .map(|t| t.id.clone())
            .ok_or_else(|| format!("não achei a tarefa \"{}\"", wanted.trim()))
    }

    /// Com o mesmo título, vale a que ainda está aberta.
    fn task_named(&self, id: &DuoId, wanted: &str) -> Result<&Task, String> {
        let name = wanted.trim().to_lowercase();
        let named = |t: &&Task| t.id.as_str() == name || t.title.to_lowercase() == name;
        let tasks = &self.duo(id)?.tasks;
        let mut open = tasks.iter().filter(|t| t.outcome.is_none());
        open.find(named)
            .or_else(|| tasks.iter().rev().find(named))
            .ok_or_else(|| format!("não achei a tarefa \"{}\"", wanted.trim()))
    }
}
