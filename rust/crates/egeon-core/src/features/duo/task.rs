//! A tarefa: as etapas, a dependência entre elas, a conta da lista e o estado,
//! que sai sempre das etapas e nunca é gravado à parte.

use std::collections::BTreeSet;

use super::error::DuoError;
use super::model::{Apart, Bond, Check, DuoId, Outcome, Step, StepState, Task};
use super::step::{Effect, Event};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Status {
    /// A bancada espera um pedido.
    Standby,
    Listing,
    Running,
    /// O que resta está com você.
    WithYou,
    /// Nada mais anda sem uma escolha sua.
    Blocked,
    /// Tudo aceito; falta o seu sim para o merge.
    Ready,
    Closed(Outcome),
}

/// O "4 de 8": só conta o que foi conferido, ou o que você aceitou (D19).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Progress {
    pub done: usize,
    pub total: usize,
}

impl Task {
    pub fn new(
        id: DuoId,
        title: &str,
        request: &str,
        steps: Vec<Step>,
        now: u64,
    ) -> Result<Self, DuoError> {
        check_graph(&steps)?;
        Ok(Task {
            id,
            title: title.to_owned(),
            request: request.to_owned(),
            brief: String::new(),
            photos: vec![],
            project: String::new(),
            site: None,
            bond: Bond::Task,
            apart: None,
            merge_error: None,
            landing: None,
            created_at: now,
            after: vec![],
            steps,
            replanned: false,
            outcome: None,
            closed_at: None,
            clearing: None,
            link: None,
            hidden: false,
        })
    }

    pub fn progress(&self) -> Progress {
        let live = || {
            self.steps
                .iter()
                .filter(|s| s.state != StepState::Abandoned)
                .flat_map(Step::live_items)
        };
        Progress {
            done: live().filter(|i| i.state.is_done()).count(),
            total: live().count(),
        }
    }

    pub fn status(&self) -> Status {
        if let Some(outcome) = self.outcome {
            return Status::Closed(outcome);
        }
        let any = |wanted: fn(StepState) -> bool| self.steps.iter().any(|s| wanted(s.state));
        if any(|s| s == StepState::Standby) {
            return Status::Standby;
        }
        if self.steps.iter().all(|s| s.state.is_over()) {
            // Tudo desistido não tem o que mesclar.
            return if any(|s| s == StepState::Accepted) {
                Status::Ready
            } else {
                Status::Blocked
            };
        }
        let moving = self
            .steps
            .iter()
            .any(|s| s.is_moving() || self.can_start(s));
        if !moving {
            let asked = self.steps.iter().any(|s| s.question.is_some());
            return if asked || any(|s| s == StepState::WithYou) {
                Status::WithYou
            } else {
                Status::Blocked
            };
        }
        if any(|s| !matches!(s, StepState::Queued | StepState::Listing)) {
            Status::Running
        } else {
            Status::Listing
        }
    }

    /// Ocupa uma vaga: a bancada trabalha, e o próximo passo não é seu.
    pub fn is_working(&self) -> bool {
        self.outcome.is_none() && self.steps.iter().any(Step::is_moving)
    }

    /// Ainda não começou, e nada dela mesma impede.
    pub fn is_queued(&self) -> bool {
        self.outcome.is_none() && !self.is_working() && self.steps.iter().any(|s| self.can_start(s))
    }

    /// Nada a fazer ainda: a bancada abre e fica em espera.
    pub fn is_idle(&self) -> bool {
        self.steps.iter().all(|s| s.live_items().next().is_none())
    }

    pub(super) fn park(&mut self, step: &str, workbench: &str, now: u64) -> Result<(), DuoError> {
        self.open()?;
        self.step_mut(step)?.park(workbench, now)
    }

    /// Entrega a bancada criada à etapa. Quem confere se a bancada está livre é
    /// o [`super::book::Book`].
    pub(super) fn start(&mut self, step: &str, workbench: &str, now: u64) -> Result<(), DuoError> {
        self.open()?;
        let pending = self.pending_of(self.step(step)?);
        if !pending.is_empty() {
            return Err(DuoError::DependenciesPending(pending));
        }
        self.step_mut(step)?.start(workbench, now)
    }

    pub fn apply(&mut self, step: &str, event: Event, now: u64) -> Result<Vec<Effect>, DuoError> {
        self.open()?;
        let mut effects = self.step_mut(step)?.apply(event, now)?;
        if self.status() == Status::Ready {
            effects.push(if self.stays_out() {
                Effect::Conclude
            } else {
                Effect::AskMerge
            });
        } else {
            // O que ia entrar já não é o que ela tem.
            self.landing = None;
        }
        Ok(effects)
    }

    /// Chamado pelo relógio do core. `lost` é o tempo que não conta desde o
    /// último tique: a máquina dormindo ou o plano no limite (D6).
    pub fn tick(&mut self, now: u64, lost: u64) -> Vec<Effect> {
        if self.outcome.is_some() {
            return vec![];
        }
        let mut effects = vec![];
        for step in &mut self.steps {
            step.progress_at = step.progress_at.saturating_add(lost).min(now);
            effects.extend(step.tick(now));
        }
        effects.extend(
            self.steps
                .iter()
                .filter(|s| self.can_start(s))
                .map(|s| Effect::Ready { step: s.id.clone() }),
        );
        if !self.replanned
            && let Some(step) = self.needs_replan()
        {
            self.replanned = true;
            effects.push(Effect::Replan { step });
        }
        effects
    }

    /// O merge foi feito, com o seu sim (D9).
    pub fn merged(&mut self, now: u64) -> Result<(), DuoError> {
        self.open()?;
        if self.status() != Status::Ready {
            return Err(DuoError::NotReady);
        }
        self.entered(now)
    }

    /// Você aceitou como está o que ninguém conferiu (D40).
    pub fn waive(&mut self) {
        for item in self.steps.iter_mut().flat_map(|s| &mut s.items) {
            item.waive();
        }
    }

    /// O que ela fez já está na principal: não há mais o que conferir nem pedir.
    pub fn entered(&mut self, now: u64) -> Result<(), DuoError> {
        self.open()?;
        self.link = self.landing.take().and_then(|l| l.link);
        self.merge_error = None;
        self.outcome = Some(Outcome::Merged);
        self.closed_at = Some(now);
        Ok(())
    }

    /// Pronta, ela se conclui sem pedir o seu sim (D50).
    pub fn stays_out(&self) -> bool {
        match self.apart {
            None => false,
            Some(Apart::You) => true,
            Some(Apart::Duo) => {
                let mut last = self.steps.iter().rev().filter_map(|s| s.delivery.as_ref());
                !last.next().is_some_and(|d| d.alters)
            }
        }
    }

    /// Concluída com o que ela fez guardado, fora da principal.
    pub fn conclude(&mut self, now: u64) -> Result<(), DuoError> {
        self.open()?;
        if self.status() != Status::Ready {
            return Err(DuoError::NotReady);
        }
        self.merge_error = None;
        self.outcome = Some(Outcome::Done);
        self.closed_at = Some(now);
        Ok(())
    }

    /// Você quer na principal a que tinha ficado de fora: ela volta a pedir o
    /// seu sim.
    pub(super) fn bring_back(&mut self) {
        self.apart = None;
        self.outcome = None;
        self.closed_at = None;
    }

    /// Quando terminou. A que terminou antes de a hora ser guardada diz a do
    /// último avanço dela.
    pub fn ended_at(&self) -> Option<u64> {
        self.outcome?;
        let last = self.steps.iter().map(|s| s.progress_at).max();
        self.closed_at.or(last)
    }

    /// O que abrir para ver o que ela fez: enquanto está aberta, ou sempre, na
    /// que ficou fora da principal.
    pub fn result(&self) -> Option<&str> {
        if self.outcome.is_some_and(|o| o != Outcome::Done) {
            return None;
        }
        self.steps.iter().rev().find_map(|s| s.show.as_deref())
    }

    /// O que você pode conferir antes do seu sim.
    pub fn checks(&self) -> &[Check] {
        let ready = self.status() == Status::Ready;
        let last = self.steps.iter().rev();
        let mut accepted = last.filter(|s| ready && s.state == StepState::Accepted);
        accepted.next().map_or(&[], |s| &s.checks)
    }

    /// Marca, ou desmarca, um dos que `checks` mostra.
    pub fn check(&mut self, index: usize, seen: bool) -> Result<(), DuoError> {
        self.open()?;
        let steps = self.steps.iter_mut().rev();
        let mut accepted = steps.filter(|s| s.state == StepState::Accepted);
        let check = accepted.next().and_then(|s| s.checks.get_mut(index));
        check.ok_or(DuoError::UnknownCheck)?.seen = seen;
        Ok(())
    }

    /// O nome da principal dela, para falar com você.
    pub fn base(&self) -> &str {
        let known = self.site.as_ref().map(|s| s.base.as_str());
        known.filter(|b| !b.is_empty()).unwrap_or("principal")
    }

    /// A última entrega mexeu em algum arquivo.
    pub fn changed_files(&self) -> bool {
        let last = self.steps.iter().rev().find_map(|s| s.delivery.as_ref());
        last.is_none_or(|d| d.files > 0)
    }

    /// O commit da última entrega aceita, se ela ainda vale.
    pub fn accepted(&self) -> Option<&str> {
        let valid = |s: &&Step| s.state == StepState::Accepted || s.catching_up;
        let step = self.steps.iter().rev().find(valid)?;
        step.delivery.as_ref().map(|d| d.commit.as_str())
    }

    pub fn abandon(&mut self, now: u64) -> Result<Vec<Effect>, DuoError> {
        self.open()?;
        self.outcome = Some(Outcome::Abandoned);
        self.closed_at = Some(now);
        Ok(self
            .steps
            .iter()
            .filter(|s| s.state.is_active())
            .map(|s| Effect::StopWriting { step: s.id.clone() })
            .collect())
    }

    pub fn step(&self, id: &str) -> Result<&Step, DuoError> {
        self.steps
            .iter()
            .find(|s| s.id == id)
            .ok_or_else(|| DuoError::UnknownStep(id.to_owned()))
    }

    pub(super) fn step_mut(&mut self, id: &str) -> Result<&mut Step, DuoError> {
        self.steps
            .iter_mut()
            .find(|s| s.id == id)
            .ok_or_else(|| DuoError::UnknownStep(id.to_owned()))
    }

    fn open(&self) -> Result<(), DuoError> {
        if self.outcome.is_some() {
            Err(DuoError::Closed)
        } else {
            Ok(())
        }
    }

    fn can_start(&self, step: &Step) -> bool {
        step.state == StepState::Queued && self.pending_of(step).is_empty()
    }

    fn pending_of(&self, step: &Step) -> Vec<String> {
        step.after
            .iter()
            .filter(|id| {
                self.steps
                    .iter()
                    .any(|s| s.id == **id && s.state != StepState::Accepted)
            })
            .cloned()
            .collect()
    }

    /// A etapa impedida, ou a que espera por uma de que se desistiu.
    fn needs_replan(&self) -> Option<String> {
        let gave_up = |id: &String| {
            self.steps
                .iter()
                .any(|s| s.id == *id && s.state == StepState::Abandoned)
        };
        self.steps
            .iter()
            .find(|s| {
                s.state == StepState::Blocked
                    || s.state == StepState::Queued && s.after.iter().any(gave_up)
            })
            .map(|s| s.id.clone())
    }
}

fn check_graph(steps: &[Step]) -> Result<(), DuoError> {
    if steps.is_empty() {
        return Err(DuoError::NoSteps);
    }
    let mut ids = BTreeSet::new();
    for step in steps {
        if !ids.insert(step.id.as_str()) {
            return Err(DuoError::DuplicateStep(step.id.clone()));
        }
        let mut items = BTreeSet::new();
        for item in &step.items {
            if !items.insert(item.id.as_str()) {
                return Err(DuoError::DuplicateItem(item.id.clone()));
            }
        }
    }
    for step in steps {
        if let Some(after) = step.after.iter().find(|a| !ids.contains(a.as_str())) {
            return Err(DuoError::UnknownDependency {
                step: step.id.clone(),
                after: after.clone(),
            });
        }
    }
    let mut left: Vec<&Step> = steps.iter().collect();
    loop {
        let waiting: BTreeSet<&str> = left.iter().map(|s| s.id.as_str()).collect();
        let before = left.len();
        left.retain(|s| s.after.iter().any(|a| waiting.contains(a.as_str())));
        if left.is_empty() {
            return Ok(());
        }
        if left.len() == before {
            return Err(DuoError::Cycle(left.iter().map(|s| s.id.clone()).collect()));
        }
    }
}
