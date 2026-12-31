//! Todos os Duos e as tarefas deles: é aqui que se responde de quem é uma
//! bancada, porque a pergunta atravessa os Duos.

use super::error::DuoError;
use super::model::{DuoId, Profile, StepState, Task};
use super::routine::Routine;
use super::task::Status;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Duo {
    pub profile: Profile,
    /// Na ordem em que foram pedidas.
    pub tasks: Vec<Task>,
    pub routines: Vec<Routine>,
}

impl Duo {
    /// A tarefa da vez: uma por vez, e a que só espera você não segura a fila.
    pub fn current(&self) -> Option<&Task> {
        self.tasks
            .iter()
            .find(|t| matches!(t.status(), Status::Listing | Status::Running))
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
    pub fn owner(&self, workbench: &str) -> Owner {
        self.holder(workbench)
            .filter(|(_, _, state)| *state != StepState::WithYou)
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
        if let Some((_, holder, _)) = self.holder(workbench) {
            return Err(DuoError::WorkbenchTaken(holder.to_owned()));
        }
        self.duos
            .iter_mut()
            .filter(|d| d.profile.id == *duo)
            .flat_map(|d| &mut d.tasks)
            .find(|t| t.id == *task)
            .ok_or_else(|| DuoError::BadId(task.as_str().to_owned()))?
            .start(step, workbench, now)
    }

    fn holder(&self, workbench: &str) -> Option<(&DuoId, &str, StepState)> {
        self.duos.iter().find_map(|duo| {
            duo.tasks
                .iter()
                .filter(|t| t.outcome.is_none())
                .flat_map(|t| &t.steps)
                .find(|s| s.workbench.as_deref() == Some(workbench) && !s.state.is_over())
                .map(|s| (&duo.profile.id, s.id.as_str(), s.state))
        })
    }
}
