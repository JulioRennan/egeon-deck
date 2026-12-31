//! O Duo como a tela o vê. Uma foto só para o menu, a conversa e as tarefas,
//! para nenhuma tela discordar da outra (D25).

use std::collections::BTreeSet;

use super::book::{Duo, Wait};
use super::model::{
    Clearing, DuoId, Item, ItemState, Outcome, Profile, Site, Step, StepState, Task,
};
use super::office::{Office, ShowState, Showing};
use super::routine::{Routine, RoutineForm};
use super::show;
use super::talk::Card;
use super::task::Status;
use crate::protocol::duo::{
    DuoCard, DuoCardKind, DuoCheck, DuoDelivery, DuoErrand, DuoFact, DuoItem, DuoItemState,
    DuoLine, DuoMood, DuoProfile, DuoResult, DuoRoutine, DuoRoutineForm, DuoShowState, DuoShowing,
    DuoTask, DuoTaskState, DuoView, DuoWait, DuoWaitReason, DuosState,
};

pub fn state(office: &Office) -> DuosState {
    DuosState {
        duos: office.duos().iter().map(|d| duo(office, d)).collect(),
        // O desenho delas é do canvas: quem o tem é o ator.
        benches: vec![],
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
    tasks.filter(|t| waits_you(standing(t, step_of(t), false)))
}

fn profile(office: &Office, profile: &Profile) -> DuoProfile {
    let projects = office.projects_of(profile).into_iter().map(|p| p.id);
    DuoProfile {
        id: profile.id.as_str().to_owned(),
        name: profile.name.clone(),
        face: profile.face.clone(),
        projects: projects.collect(),
        workspaces: profile.workspaces.clone(),
        config: profile.config.clone(),
        model: profile.model.clone(),
        effort: profile.effort.clone(),
        limit: profile.limit,
        routine_model: profile.routine_model.clone(),
        maestro_model: profile.maestro_model.clone(),
        tone: profile.tone,
    }
}

fn duo(office: &Office, duo: &Duo) -> DuoView {
    let shown = duo.tasks.iter().filter(|t| !t.hidden);
    let tasks: Vec<DuoTask> = shown
        .map(|t| task(office, t, office.wait_of(duo, t)))
        .collect();
    let (mood, about) = mood(&tasks);
    let count = |wanted: fn(DuoTaskState) -> bool| tasks.iter().filter(|t| wanted(t.state)).count();
    let room = office.room(&duo.profile.id);
    DuoView {
        profile: profile(office, &duo.profile),
        held: duo.profile.held,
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
                    images: l.photos.clone(),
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
        errands: errands(office, duo),
        showing: office.showing(&duo.profile.id).map(showing),
        tasks,
    }
}

fn showing(showing: &Showing) -> DuoShowing {
    let (state, why) = match &showing.state {
        ShowState::Rising => (DuoShowState::Rising, None),
        ShowState::Open => (DuoShowState::Open, None),
        ShowState::Failed(why) => (DuoShowState::Failed, Some(why.clone())),
    };
    DuoShowing {
        task: showing.task.as_str().to_owned(),
        state,
        why,
    }
}

/// Só os que a conversa cita: os outros não têm onde aparecer.
fn errands(office: &Office, duo: &Duo) -> Vec<DuoErrand> {
    let room = office.room(&duo.profile.id);
    let lines = room.into_iter().flat_map(|r| &r.lines);
    let cited: BTreeSet<u32> = lines
        .filter_map(|l| match l.card {
            Some(Card::Errand { errand }) => Some(errand),
            _ => None,
        })
        .collect();
    duo.errands
        .iter()
        .filter(|e| cited.contains(&e.id))
        .map(|e| DuoErrand {
            id: e.id,
            at: e.at,
            workbench: e.workbench.clone(),
            bench: e.bench.clone(),
            node: e.node.clone(),
            text: e.text.clone().unwrap_or_default(),
            state: e.state,
            back: e.back.clone(),
        })
        .collect()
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

/// Com várias tarefas, o rosto mostra a que mais precisa de você: a que deu
/// problema, a que espera resposta, a pronta e, por fim, a que anda (D33).
fn mood(tasks: &[DuoTask]) -> (DuoMood, Option<&str>) {
    let first = |mood: DuoMood| {
        let task = tasks.iter().find(|t| mood_of(t) == mood)?;
        Some((mood, Some(task.id.as_str())))
    };
    [
        DuoMood::Stuck,
        DuoMood::WaitingYou,
        DuoMood::Delivered,
        DuoMood::SendingBack,
        DuoMood::Checking,
        DuoMood::Following,
        DuoMood::Listing,
        DuoMood::Calling,
    ]
    .into_iter()
    .find_map(first)
    .unwrap_or((DuoMood::Idle, None))
}

fn mood_of(task: &DuoTask) -> DuoMood {
    match task.state {
        // Falta outra pessoa aprovar: ninguém está fazendo nada.
        DuoTaskState::Landing if task.link.is_some() => DuoMood::Idle,
        DuoTaskState::Blocked => DuoMood::Stuck,
        DuoTaskState::Asking => DuoMood::WaitingYou,
        DuoTaskState::Ready => DuoMood::Delivered,
        DuoTaskState::Fixing => DuoMood::SendingBack,
        DuoTaskState::Checking => DuoMood::Checking,
        DuoTaskState::Working | DuoTaskState::Landing => DuoMood::Following,
        DuoTaskState::Listing => DuoMood::Listing,
        DuoTaskState::Opening => DuoMood::Calling,
        DuoTaskState::Standby
        | DuoTaskState::Queued
        | DuoTaskState::WithYou
        | DuoTaskState::Merged
        | DuoTaskState::Done
        | DuoTaskState::Dropped => DuoMood::Idle,
    }
}

/// Um passo por tarefa: o que ainda não acabou, ou o último.
fn step_of(task: &Task) -> Option<&Step> {
    let open = task.steps.iter().find(|s| !s.state.is_over());
    open.or(task.steps.last())
}

fn task(office: &Office, task: &Task, wait: Option<Wait>) -> DuoTask {
    let step = step_of(task);
    let bench = step.and_then(|s| s.workbench.as_deref());
    let pause = bench.and_then(|b| office.pause_of(b));
    let underway = pause.is_none() && step.is_some_and(|s| s.is_moving() && s.state.is_making());
    let progress = task.progress();
    let known = |of: fn(&Site) -> &String| {
        let text = task.site.as_ref().map(of).filter(|t| !t.is_empty());
        text.cloned()
    };
    DuoTask {
        id: task.id.as_str().to_owned(),
        title: task.title.clone(),
        request: task.request.clone(),
        project: task.project.clone(),
        state: standing(task, step, wait.is_some()),
        waits: wait.map(|w| {
            let (why, tasks) = match w {
                Wait::Held => (DuoWaitReason::Held, vec![]),
                Wait::Full => (DuoWaitReason::Full, vec![]),
                Wait::After(ids) => (DuoWaitReason::After, ids),
            };
            DuoWait {
                why,
                tasks: tasks.iter().map(|t| t.as_str().to_owned()).collect(),
            }
        }),
        pause,
        updating: step.is_some_and(|s| s.catching_up),
        done: progress.done,
        total: progress.total,
        items: step.map_or_else(Vec::new, |s| {
            s.items.iter().map(|i| item(i, underway)).collect()
        }),
        workbench: task
            .site
            .as_ref()
            .filter(|_| task.clearing != Some(Clearing::Gone))
            .map(|s| s.workbench.clone()),
        branch: known(|s| &s.branch),
        base: known(|s| &s.base),
        link: task
            .landing
            .as_ref()
            .and_then(|l| l.link.clone())
            .or_else(|| task.link.clone()),
        // Antes do primeiro pedido ninguém olhou a pasta ainda.
        in_place: task
            .site
            .as_ref()
            .is_some_and(|s| !s.branch.is_empty() && s.in_place()),
        apart: task.apart.is_some(),
        stays: task.bond.stays(),
        delivery: step.and_then(delivery),
        result: task.result().map(|tab| DuoResult {
            tab: tab.to_owned(),
            web: show::is_page(tab),
        }),
        checks: task
            .checks()
            .iter()
            .map(|c| DuoCheck {
                text: c.text.clone(),
                seen: c.seen,
            })
            .collect(),
        kept: match &task.clearing {
            Some(Clearing::Kept { why }) => Some(why.clone()),
            _ => None,
        },
        question: step.and_then(|s| s.question.clone()),
        notice: task
            .merge_error
            .clone()
            .or_else(|| step.and_then(|s| s.blocked_by.clone())),
        created_at: task.created_at,
        closed_at: task.ended_at(),
    }
}

fn standing(task: &Task, step: Option<&Step>, waits: bool) -> DuoTaskState {
    match task.status() {
        Status::Closed(Outcome::Merged) => DuoTaskState::Merged,
        Status::Closed(Outcome::Done) => DuoTaskState::Done,
        Status::Closed(Outcome::Abandoned) => DuoTaskState::Dropped,
        Status::Ready if task.landing.is_some() => DuoTaskState::Landing,
        Status::Ready => DuoTaskState::Ready,
        Status::Blocked => DuoTaskState::Blocked,
        Status::Standby => DuoTaskState::Standby,
        Status::WithYou if step.is_some_and(|s| s.question.is_some()) => DuoTaskState::Asking,
        Status::WithYou => DuoTaskState::WithYou,
        Status::Listing | Status::Running => match step.map(|s| s.state) {
            Some(StepState::Listing) => DuoTaskState::Listing,
            Some(StepState::Working) => DuoTaskState::Working,
            Some(StepState::Checking) => DuoTaskState::Checking,
            Some(StepState::Fixing) => DuoTaskState::Fixing,
            _ if waits => DuoTaskState::Queued,
            _ => DuoTaskState::Opening,
        },
    }
}

/// `underway`: alguém trabalha na tarefa. Sem isso o item começado espera, e
/// volta a andar sozinho quando a bancada voltar.
fn item(item: &Item, underway: bool) -> DuoItem {
    DuoItem {
        id: item.id.clone(),
        text: item.text.clone(),
        state: match item.state {
            ItemState::Pending => DuoItemState::Pending,
            ItemState::Doing if underway => DuoItemState::Doing,
            ItemState::Doing => DuoItemState::Pending,
            ItemState::Claimed => DuoItemState::Claimed,
            ItemState::Verified => DuoItemState::Verified,
            ItemState::Waived => DuoItemState::Waived,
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
    let of = |kind: DuoCardKind| DuoCard {
        kind,
        task: None,
        routine: None,
        suggests: false,
        errand: None,
        benches: vec![],
        name: None,
        fact: None,
        text: None,
    };
    let about = |kind: DuoCardKind, task: &DuoId| DuoCard {
        task: Some(task.as_str().to_owned()),
        ..of(kind)
    };
    match card {
        Card::Status => of(DuoCardKind::Status),
        Card::Task { task } => about(DuoCardKind::Task, task),
        Card::Bench { task } => about(DuoCardKind::Bench, task),
        Card::Delivery { task } => about(DuoCardKind::Delivery, task),
        Card::Question { task } => about(DuoCardKind::Question, task),
        Card::Stuck { task } => about(DuoCardKind::Stuck, task),
        Card::Kept { task } => about(DuoCardKind::Kept, task),
        Card::Routine { routine, suggests } => DuoCard {
            routine: Some(routine.clone()),
            suggests: *suggests,
            ..of(DuoCardKind::Routine)
        },
        Card::Memory { fact, text } => DuoCard {
            fact: Some(*fact),
            text: Some(text.clone()),
            ..of(DuoCardKind::Memory)
        },
        Card::Errand { errand } => DuoCard {
            errand: Some(*errand),
            ..of(DuoCardKind::Errand)
        },
        Card::Benches { benches } => DuoCard {
            benches: benches.clone(),
            ..of(DuoCardKind::Benches)
        },
        Card::Remove { workbench, name } => DuoCard {
            benches: vec![workbench.clone()],
            name: Some(name.clone()),
            ..of(DuoCardKind::Remove)
        },
    }
}
