//! Todos os Duos e as tarefas deles: é aqui que se responde de quem é uma
//! bancada, porque a pergunta atravessa os Duos.

use super::errand::Errand;
use super::error::DuoError;
use super::model::{DuoId, Outcome, Profile, Step, StepState, Task};
use super::routine::Routine;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Duo {
    pub profile: Profile,
    /// Na ordem em que foram pedidas.
    pub tasks: Vec<Task>,
    pub routines: Vec<Routine>,
    /// Os recados fora de tarefa, do mais antigo ao mais novo.
    pub errands: Vec<Errand>,
}

/// Por que uma tarefa ainda não começou (D31).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Wait {
    /// Você mandou parar tudo.
    Held,
    /// Precisa do que estas vão pôr na principal.
    After(Vec<DuoId>),
    /// As vagas estão ocupadas.
    Full,
}

impl Duo {
    pub fn new(profile: Profile) -> Self {
        Duo {
            profile,
            tasks: vec![],
            routines: vec![],
            errands: vec![],
        }
    }

    /// Quantas bancadas trabalham agora. A que espera você não ocupa vaga.
    pub fn working(&self) -> usize {
        self.tasks.iter().filter(|t| t.is_working()).count()
    }

    /// O que segura a tarefa que ainda não começou. `None` também para a que
    /// pode começar já.
    pub fn wait_of(&self, task: &Task) -> Option<Wait> {
        if !task.is_queued() {
            return None;
        }
        if self.profile.held {
            return Some(Wait::Held);
        }
        let pending = self.pending_of(task);
        if !pending.is_empty() {
            return Some(Wait::After(pending));
        }
        // A que abre em espera não vai trabalhar: não gasta vaga.
        let limit = self.profile.limit as usize;
        let full = || self.working() + self.ahead_of(task) >= limit;
        (limit != 0 && !task.is_idle() && full()).then_some(Wait::Full)
    }

    /// As que esta espera e ainda não acabaram.
    fn pending_of(&self, task: &Task) -> Vec<DuoId> {
        let open = |id: &&DuoId| {
            self.outcome_of(id)
                .is_some_and(|o| !matches!(o, Some(Outcome::Merged | Outcome::Done)))
        };
        task.after.iter().filter(open).cloned().collect()
    }

    /// As que pegam vaga antes desta: elas abrem na ordem da lista, uma de cada
    /// vez.
    fn ahead_of(&self, task: &Task) -> usize {
        self.tasks
            .iter()
            .take_while(|t| t.id != task.id)
            .filter(|t| t.is_queued() && !t.is_idle() && self.pending_of(t).is_empty())
            .count()
    }

    /// A que esta esperava e foi encerrada sem entrar na principal.
    pub fn lost_dependency(&self, task: &Task) -> Option<&Task> {
        self.tasks
            .iter()
            .find(|t| t.outcome == Some(Outcome::Abandoned) && task.after.contains(&t.id))
    }

    fn outcome_of(&self, id: &DuoId) -> Option<Option<Outcome>> {
        self.tasks.iter().find(|t| t.id == *id).map(|t| t.outcome)
    }
}

/// Quem toca a bancada (D15).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Owner {
    You,
    Duo(DuoId),
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Book {
    pub duos: Vec<Duo>,
}

impl Book {
    pub fn duo_mut(&mut self, id: &DuoId) -> Result<&mut Duo, String> {
        self.duos
            .iter_mut()
            .find(|d| d.profile.id == *id)
            .ok_or_else(|| format!("Duo desconhecido: {}", id.as_str()))
    }

    pub fn owner(&self, workbench: &str) -> Owner {
        self.held(workbench)
            .filter(|(_, _, step)| !matches!(step.state, StepState::WithYou | StepState::Accepted))
            .map_or(Owner::You, |(duo, _, _)| Owner::Duo(duo.clone()))
    }

    /// Entrega a bancada a uma etapa. Recusa a que já tem etapa aberta, mesmo
    /// a que você assumiu: ela ainda pode ser devolvida.
    pub fn start(
        &mut self,
        duo: &DuoId,
        task: &DuoId,
        step: &str,
        workbench: &str,
        now: u64,
    ) -> Result<(), DuoError> {
        self.free(duo, task, workbench)?.start(step, workbench, now)
    }

    /// Deixa a bancada com o Duo, em espera de um pedido.
    pub fn park(
        &mut self,
        duo: &DuoId,
        task: &DuoId,
        step: &str,
        workbench: &str,
        now: u64,
    ) -> Result<(), DuoError> {
        self.free(duo, task, workbench)?.park(step, workbench, now)
    }

    /// A tarefa, se a bancada não é de outra.
    fn free(&mut self, duo: &DuoId, task: &DuoId, workbench: &str) -> Result<&mut Task, DuoError> {
        if let Some((owner, holder, step)) = self.held(workbench)
            && (owner != duo || holder.id != *task)
        {
            return Err(DuoError::WorkbenchTaken(step.id.clone()));
        }
        self.duos
            .iter_mut()
            .filter(|d| d.profile.id == *duo)
            .flat_map(|d| &mut d.tasks)
            .find(|t| t.id == *task)
            .ok_or_else(|| DuoError::BadId(task.as_str().to_owned()))
    }

    /// A tarefa aberta de uma bancada, também a que já está pronta e só espera
    /// o seu sim.
    pub fn held(&self, workbench: &str) -> Option<(&DuoId, &Task, &Step)> {
        self.duos.iter().find_map(|duo| {
            duo.tasks
                .iter()
                .filter(|t| t.outcome.is_none())
                .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
                .find(|(_, s)| {
                    s.workbench.as_deref() == Some(workbench) && s.state != StepState::Abandoned
                })
                .map(|(t, s)| (&duo.profile.id, t, s))
        })
    }
}
