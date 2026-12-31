//! Depois que a tarefa entra na principal: a bancada que nasceu com ela sai
//! (D43), e o registro fica no histórico até você o tirar (D44).

use super::super::model::{Clearing, DuoId, Outcome, Task};
use super::super::talk::Card;
use super::super::task::Status;
use super::{Done, Office, Order, World};
use crate::features::activity::model::Activity;

impl Office {
    /// As que já podem sair, cada uma quando ninguém mais trabalha nela.
    pub(super) fn clear_benches(&mut self, id: &DuoId, now: u64, world: &World) {
        let Ok(duo) = self.duo(id) else { return };
        let left: Vec<Task> = duo
            .tasks
            .iter()
            .filter(|t| matches!(t.clearing, Some(Clearing::Due | Clearing::Kept { .. })))
            .filter(|t| !self.clearing.contains(&(id.clone(), t.id.clone())))
            .cloned()
            .collect();
        for task in left {
            let bench = task.site.as_ref().map(|s| s.workbench.as_str());
            let Some(bench) = bench.filter(|b| world.benches.contains(*b)) else {
                self.cleared(id, &task.id, Ok(()), now);
                continue;
            };
            if task.clearing != Some(Clearing::Due) {
                continue;
            }
            // Você pediu outra coisa a ela nesse meio-tempo: agora é dessa.
            if self.book.held(bench).is_some() {
                if let Some(found) = self.task_mut(id, &task.id) {
                    found.clearing = None;
                }
                self.save(id, &task.id);
            } else if !self.is_in_use(bench) {
                self.send_away(id, &task, false);
            }
        }
    }

    /// Alguém está no meio de um turno nela, ou você espera uma resposta de lá.
    /// Programa deixado rodando em segundo plano não segura.
    fn is_in_use(&self, workbench: &str) -> bool {
        let bench = self.scene.iter().find(|b| b.id == workbench);
        let mut agents = bench.into_iter().flat_map(|b| &b.agents);
        let mut errands = self.book.duos.iter().flat_map(|d| &d.errands);
        agents.any(|a| a.activity == Activity::Working)
            || errands.any(|e| e.is_open() && !e.told && e.workbench == workbench)
    }

    fn send_away(&mut self, id: &DuoId, task: &Task, force: bool) {
        if let Some(work) = self.work_of(id, task) {
            self.clearing.insert((id.clone(), task.id.clone()));
            self.orders.push(Order::Clear { work, force });
        }
    }

    /// "Apagar assim mesmo": você já viu o que só existe nela.
    pub(super) fn clear(&mut self, id: &DuoId, task: &DuoId) -> Done {
        let found = self.task(id, task).ok_or("tarefa desconhecida")?.clone();
        if !matches!(found.clearing, Some(Clearing::Kept { .. })) {
            return Err(format!("não há bancada de \"{}\" a apagar", found.title));
        }
        if !self.clearing.contains(&(id.clone(), task.clone())) {
            self.send_away(id, &found, true);
        }
        Ok(())
    }

    /// Ela está saindo por outro caminho: olha de novo no próximo tique.
    pub fn clear_later(&mut self, id: &DuoId, task: &DuoId) {
        self.clearing.remove(&(id.clone(), task.clone()));
    }

    /// A bancada saiu, ou ficou e por quê.
    pub fn cleared(&mut self, id: &DuoId, task: &DuoId, done: Done, now: u64) {
        self.clear_later(id, task);
        let Some(found) = self.task_mut(id, task) else {
            return;
        };
        let title = found.title.clone();
        found.clearing = Some(match &done {
            Ok(()) => Clearing::Gone,
            Err(why) => Clearing::Kept { why: why.clone() },
        });
        self.save(id, task);
        match done {
            Ok(()) => self.log(id, task, "Bancada apagada", now),
            Err(why) => {
                self.log(id, task, format!("A bancada ficou: {why}"), now);
                let text = format!("A bancada de \"{title}\" ficou: {why}.");
                let card = Card::Kept { task: task.clone() };
                self.speak(id, &text, Some(card), now);
            }
        }
    }

    /// Tira do histórico uma tarefa que já terminou, ou a põe de volta. Nada é
    /// apagado do disco.
    pub(super) fn hide(&mut self, id: &DuoId, task: &DuoId, hidden: bool) -> Done {
        let found = self.task_mut(id, task).ok_or("tarefa desconhecida")?;
        if found.outcome.is_none() {
            return Err(format!("\"{}\" ainda está aberta", found.title));
        }
        found.hidden = hidden;
        self.save(id, task);
        Ok(())
    }

    /// O seu sim no registro dela, com quanto você conferiu antes.
    pub(super) fn approved(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        let ready = |t: &&Task| t.status() == Status::Ready;
        let Some(found) = self.task(id, task).filter(ready) else {
            return;
        };
        let checks = found.checks();
        let text = match checks.iter().filter(|c| c.seen).count() {
            0 => "Você aprovou".to_owned(),
            seen => format!("Você conferiu {seen} de {} e aprovou", checks.len()),
        };
        self.log(id, task, text, now);
    }

    /// Entrou na principal, e a bancada nasceu com ela: já não serve a ninguém.
    pub(super) fn dismiss_bench(&mut self, id: &DuoId, task: &DuoId) -> bool {
        let Some(found) = self.task_mut(id, task) else {
            return false;
        };
        let own = found.site.as_ref().is_some_and(|s| !s.in_place());
        let goes = own && !found.bond.stays() && found.outcome == Some(Outcome::Merged);
        if goes {
            found.clearing = Some(Clearing::Due);
        }
        goes
    }
}
