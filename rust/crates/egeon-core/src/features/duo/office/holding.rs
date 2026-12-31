//! Quem toca cada bancada, e o que ela mostra da tarefa.

use std::collections::BTreeSet;

use super::super::bench;
use super::super::book::Owner;
use super::super::model::{DuoId, Landing, Profile, Site, StepState};
use super::{Office, Work};

impl Office {
    /// De quem é a bancada e a etapa aberta nela.
    pub(super) fn holder(&self, workbench: &str) -> Option<(DuoId, DuoId, String)> {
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

    /// O que os agentes dela fazem interessa a um Duo: ele a toca, ou espera
    /// resposta de um recado.
    pub fn attends(&self, workbench: &str) -> bool {
        self.owner(workbench).is_some() || self.is_expected(workbench)
    }

    /// As bancadas que algum Duo está tocando.
    pub fn benches(&self) -> BTreeSet<String> {
        self.benches_where(StepState::is_active)
    }

    /// Também as que só esperam o seu merge: quem mostra isso é o Duo, e não
    /// os terminais parados delas. A que leva a tarefa ao servidor pode pedir a
    /// sua permissão, e aí ela mesma chama.
    pub fn quiet_benches(&self) -> BTreeSet<String> {
        let mut quiet = self.benches_where(|s| s.is_active() || s == StepState::Accepted);
        let tasks = self.book.duos.iter().flat_map(|d| &d.tasks);
        for task in tasks.filter(|t| t.landing.as_ref().is_some_and(Landing::is_going)) {
            if let Some(site) = &task.site {
                quiet.remove(&site.workbench);
            }
        }
        quiet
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

    /// A tarefa aberta da bancada, para o runtime olhar o git.
    pub fn work(&self, workbench: &str) -> Option<Work> {
        let (id, task, _) = self.holder(workbench)?;
        self.work_of(&id, self.task(&id, &task)?)
    }

    /// A tarefa pelo nome dela, para o runtime olhar o git.
    pub fn work_on(&self, id: &DuoId, task: &DuoId) -> Option<Work> {
        self.work_of(id, self.task(id, task)?)
    }

    /// O git foi olhado: a principal de cada repositório da tarefa é esta agora.
    pub fn refreshed(&mut self, id: &DuoId, task: &DuoId, site: Site) {
        let Some(found) = self.task_mut(id, task) else {
            return;
        };
        let changed = |s: &Site| s.workbench == site.workbench && *s != site;
        if found.outcome.is_none() && found.site.as_ref().is_some_and(changed) {
            found.site = Some(site);
            self.save(id, task);
        }
    }
}
