//! O Duo como a tela o vê. Uma foto só para o menu, a conversa e as tarefas,
//! para nenhuma tela discordar da outra (D25).

use std::collections::BTreeSet;

use super::book::Duo;
use super::model::{Item, ItemState, Outcome, Profile, Step, StepState, Task};
use super::office::Office;
use super::routine::{Routine, RoutineForm};
use super::talk::Card;
use super::task::Status;
use crate::protocol::duo::{
    DuoCard, DuoCardKind, DuoDelivery, DuoFact, DuoItem, DuoItemState, DuoLine, DuoMood,
    DuoProfile, DuoRoutine, DuoRoutineForm, DuoTask, DuoTaskState, DuoView, DuosState,
};

pub fn state(office: &Office) -> DuosState {
    DuosState {
        duos: office.duos().iter().map(|d| duo(office, d)).collect(),
    }
}

/// Quantas tarefas esperam você, somados os Duos.
pub fn waiting(office: &Office) -> u32 {
    u32::try_from(asking(office).count()).unwrap_or(u32::MAX)
}

/// As bancadas das tarefas que esperam você.
pub fn waiting_benches(office: &Office) -> BTreeSet<String> {
    asking(office)
        .filter_map(|t| t.site.as_ref())
        .map(|s| s.workbench.clone())
        .collect()
}

/// O relógio pergunta a cada tique: olha só o estado, sem montar a foto.
fn asking(office: &Office) -> impl Iterator<Item = &Task> {
    let tasks = office.duos().iter().flat_map(|d| &d.tasks);
    tasks.filter(|t| waits_you(standing(t, step_of(t), false, false)))
}

pub fn profile(profile: &Profile) -> DuoProfile {
    DuoProfile {
        id: profile.id.as_str().to_owned(),
        name: profile.name.clone(),
        face: profile.face.clone(),
        projects: profile.projects.clone(),
        config: profile.config.clone(),
        model: profile.model.clone(),
        effort: profile.effort.clone(),
    }
}

fn duo(office: &Office, duo: &Duo) -> DuoView {
    let held = duo.profile.held;
    let current = duo.current().filter(|_| !held).map(|t| t.id.as_str());
    let tasks: Vec<DuoTask> = duo
        .tasks
        .iter()
        .map(|t| {
            let opening = office.is_opening(&t.id);
            task(t, current == Some(t.id.as_str()), opening)
        })
        .collect();
    let (mood, about) = mood(&tasks);
    let count = |wanted: fn(DuoTaskState) -> bool| tasks.iter().filter(|t| wanted(t.state)).count();
    let room = office.room(&duo.profile.id);
    DuoView {
        profile: profile(&duo.profile),
        held,
        mood,
        about: about.map(str::to_owned),
        thinking: office.is_answering(&duo.profile.id),
        waiting: count(waits_you),
        queued: count(|s| s == DuoTaskState::Queued),
        lines: room.map_or_else(Vec::new, |r| {
            r.lines
                .iter()
                .map(|l| DuoLine {
                    at: l.at,
                    by: l.by,
                    text: l.text.clone(),
                    card: l.card.as_ref().map(card),
                })
                .collect()
        }),
        memory: room.map_or_else(Vec::new, |r| {
            r.facts
                .iter()
                .filter(|f| !f.gone)
                .map(|f| DuoFact {
                    number: f.number,
                    text: f.text.clone(),
                    at: f.at,
                })
                .collect()
        }),
        routines: duo.routines.iter().map(routine).collect(),
        tasks,
    }
}

fn routine(routine: &Routine) -> DuoRoutine {
    DuoRoutine {
        id: routine.id.clone(),
        form: DuoRoutineForm {
            name: routine.name.clone(),
            request: routine.request.clone(),
            when: routine.when,
            looks_at: routine.looks_at.clone(),
            on_find: routine.on_find,
            always_tell: routine.always_tell,
        },
        next_at: routine.next_at,
        paused: routine.paused,
        running: routine.running_since.is_some(),
        last: routine.last.clone(),
        history: routine.history.clone(),
    }
}

/// O que veio da tela, conferido depois por quem a guarda.
pub fn form(form: DuoRoutineForm) -> RoutineForm {
    RoutineForm {
        name: form.name,
        request: form.request,
        when: form.when,
        looks_at: form.looks_at,
        on_find: form.on_find,
        always_tell: form.always_tell,
    }
}

fn waits_you(state: DuoTaskState) -> bool {
    matches!(
        state,
        DuoTaskState::Asking | DuoTaskState::Blocked | DuoTaskState::Ready
    )
}

/// A tarefa que anda manda no rosto; parado, ele mostra o que espera você.
fn mood(tasks: &[DuoTask]) -> (DuoMood, Option<&str>) {
    let doing = tasks.iter().find_map(|t| {
        let mood = match t.state {
            DuoTaskState::Opening => DuoMood::Calling,
            DuoTaskState::Listing => DuoMood::Listing,
            DuoTaskState::Working => DuoMood::Following,
            DuoTaskState::Checking => DuoMood::Checking,
            DuoTaskState::Fixing => DuoMood::SendingBack,
            _ => return None,
        };
        Some((mood, t))
    });
    let waiting = || {
        let first = |state: DuoTaskState, mood: DuoMood| {
            tasks
                .iter()
                .find(|t| t.state == state)
                .map(|task| (mood, task))
        };
        first(DuoTaskState::Asking, DuoMood::WaitingYou)
            .or_else(|| first(DuoTaskState::Blocked, DuoMood::Stuck))
            .or_else(|| first(DuoTaskState::Ready, DuoMood::Delivered))
    };
    doing
        .or_else(waiting)
        .map_or((DuoMood::Idle, None), |(mood, task)| {
            (mood, Some(task.id.as_str()))
        })
}

/// Um passo por tarefa: o que ainda não acabou, ou o último.
fn step_of(task: &Task) -> Option<&Step> {
    let open = task.steps.iter().find(|s| !s.state.is_over());
    open.or(task.steps.last())
}

fn task(task: &Task, current: bool, opening: bool) -> DuoTask {
    let step = step_of(task);
    let progress = task.progress();
    DuoTask {
        id: task.id.as_str().to_owned(),
        title: task.title.clone(),
        request: task.request.clone(),
        project: task.project.clone(),
        state: standing(task, step, current, opening),
        done: progress.done,
        total: progress.total,
        items: step.map_or_else(Vec::new, |s| s.items.iter().map(item).collect()),
        workbench: task.site.as_ref().map(|s| s.workbench.clone()),
        branch: task.site.as_ref().map(|s| s.branch.clone()),
        base: task.site.as_ref().map(|s| s.base.clone()),
        delivery: step.and_then(delivery),
        question: step.and_then(|s| s.question.clone()),
        notice: task
            .merge_error
            .clone()
            .or_else(|| step.and_then(|s| s.blocked_by.clone())),
        created_at: task.created_at,
    }
}

fn standing(task: &Task, step: Option<&Step>, current: bool, opening: bool) -> DuoTaskState {
    match task.status() {
        Status::Closed(Outcome::Merged) => DuoTaskState::Merged,
        Status::Closed(Outcome::Abandoned) => DuoTaskState::Dropped,
        Status::Ready => DuoTaskState::Ready,
        Status::Blocked => DuoTaskState::Blocked,
        Status::WithYou if step.is_some_and(|s| s.question.is_some()) => DuoTaskState::Asking,
        Status::WithYou => DuoTaskState::WithYou,
        Status::Listing | Status::Running => match step.map(|s| s.state) {
            Some(StepState::Listing) => DuoTaskState::Listing,
            Some(StepState::Working) => DuoTaskState::Working,
            Some(StepState::Checking) => DuoTaskState::Checking,
            Some(StepState::Fixing) => DuoTaskState::Fixing,
            _ if current || opening => DuoTaskState::Opening,
            _ => DuoTaskState::Queued,
        },
    }
}

fn item(item: &Item) -> DuoItem {
    DuoItem {
        id: item.id.clone(),
        text: item.text.clone(),
        state: match item.state {
            ItemState::Pending => DuoItemState::Pending,
            ItemState::Doing => DuoItemState::Doing,
            ItemState::Claimed => DuoItemState::Claimed,
            ItemState::Verified => DuoItemState::Verified,
            ItemState::Removed => DuoItemState::Removed,
        },
        technical: item.by == super::model::Author::Maestro,
        note: item
            .proof
            .as_ref()
            .map(|p| p.what.clone())
            .or_else(|| item.note.clone())
            .or_else(|| item.claim.clone()),
    }
}

fn delivery(step: &Step) -> Option<DuoDelivery> {
    let delivery = step.delivery.as_ref()?;
    Some(DuoDelivery {
        commit: delivery.commit.clone(),
        files: delivery.files,
        summary: delivery.summary.clone(),
        approved: step.review.as_ref().is_some_and(|r| r.approved),
        review: step.review.as_ref().and_then(|r| r.note.clone()),
    })
}

fn card(card: &Card) -> DuoCard {
    if let Card::Routine { routine, suggests } = card {
        return DuoCard {
            kind: DuoCardKind::Routine,
            task: None,
            routine: Some(routine.clone()),
            suggests: *suggests,
        };
    }
    let (kind, task) = match card {
        Card::Status | Card::Routine { .. } => (DuoCardKind::Status, None),
        Card::Task { task } => (DuoCardKind::Task, Some(task)),
        Card::Bench { task } => (DuoCardKind::Bench, Some(task)),
        Card::Delivery { task } => (DuoCardKind::Delivery, Some(task)),
        Card::Question { task } => (DuoCardKind::Question, Some(task)),
        Card::Stuck { task } => (DuoCardKind::Stuck, Some(task)),
    };
    DuoCard {
        kind,
        task: task.map(|t| t.as_str().to_owned()),
        routine: None,
        suggests: false,
    }
}
