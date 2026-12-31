//! Os recados às bancadas das tarefas: um por vez para cada agente.

use super::super::model::{DuoId, Letter, Role};
use super::super::step::Event;
use super::super::talk::Card;
use super::reach::To;
use super::{Office, Order};

impl Office {
    /// Recado do Duo ao maestro. O que você pediu na conversa passa por aqui.
    pub(super) fn tell(
        &mut self,
        id: &DuoId,
        to: &To<'_>,
        text: &str,
        photos: Vec<String>,
        now: u64,
    ) -> Result<Option<Card>, String> {
        if text.trim().is_empty() {
            return Err("o recado veio vazio".to_owned());
        }
        if to.bench.is_some_and(|b| !b.trim().is_empty()) {
            return self.tell_bench(id, to, text, photos, now);
        }
        let task = match to.task.filter(|t| !t.trim().is_empty()) {
            Some(task) => self.find_task(id, task)?,
            None => {
                let mut with_me = self
                    .steps(id)
                    .filter(|(_, s)| s.state.is_active() && s.workbench.is_some());
                let (first, _) = with_me
                    .next()
                    .ok_or("faltou dizer para qual bancada é o recado")?;
                if with_me.next().is_some() {
                    return Err("há mais de uma bancada andando: faltou dizer qual".to_owned());
                }
                first.id.clone()
            }
        };
        let working = self
            .steps(id)
            .find(|(t, s)| t.id == task && s.state.is_active() && s.workbench.is_some())
            .map(|(_, s)| s.id.clone());
        let Some(step) = working else {
            // Parada, pronta ou com você, a bancada dela ainda ouve.
            let site = self.task(id, &task).and_then(|t| t.site.as_ref());
            let bench = site.map(|s| s.workbench.clone());
            let bench = bench.ok_or("essa tarefa ainda não tem bancada")?;
            let to = To {
                bench: Some(&bench),
                agent: to.agent,
                task: None,
            };
            return self.tell_bench(id, &to, text, photos, now);
        };
        self.apply(id, &task, &step, Event::Answered, now)?;
        self.letter_with(id, &task, &step, Role::Maestro, text.trim(), photos);
        Ok(None)
    }

    pub(super) fn letter(&mut self, id: &DuoId, task: &DuoId, step: &str, to: Role, text: &str) {
        self.letter_with(id, task, step, to, text, vec![]);
    }

    pub(super) fn letter_with(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        to: Role,
        text: &str,
        photos: Vec<String>,
    ) {
        if let Some(step) = self.step_mut(id, task, step) {
            step.letters.push(Letter {
                to,
                text: text.to_owned(),
                photos,
                sent: false,
            });
        }
        self.save(id, task);
    }

    /// Um recado por vez para cada um: o seguinte sai quando este for lido.
    pub(super) fn send_letters(&mut self, id: &DuoId) {
        let mut out = Vec::new();
        for (cast, step) in self
            .book
            .duos
            .iter_mut()
            .filter(|d| d.profile.id == *id)
            .flat_map(|d| &mut d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| {
                let cast = t.site.as_ref().map(|s| s.cast.clone()).unwrap_or_default();
                t.steps.iter_mut().map(move |s| (cast.clone(), s))
            })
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
                        duo: id.clone(),
                        workbench: workbench.clone(),
                        node: cast.node(role).to_owned(),
                        text: letter.text.clone(),
                        photos: letter.photos.clone(),
                    });
                }
            }
        }
        self.out.extend(out);
    }

    /// O terminal ainda não estava pronto para receber: tenta de novo.
    pub fn unsent(&mut self, workbench: &str, node: &str) {
        self.errand_unsent(workbench, node);
        let role = self.cast(workbench).role(node);
        let (Some(to), Some((id, task, step))) = (role, self.holder(workbench)) else {
            return;
        };
        if let Some(letter) = self
            .step_mut(&id, &task, &step)
            .and_then(|s| s.letters.iter_mut().find(|l| l.to == to))
        {
            letter.sent = false;
        }
    }

    /// O agente começou um turno. `queued` é o que ainda está na fila do
    /// terminal dele: recado que está lá não foi lido, e o turno é de outra
    /// coisa.
    pub fn read(&mut self, workbench: &str, node: &str, queued: &[String]) {
        self.errand_read(workbench, node, queued);
        let role = self.cast(workbench).role(node);
        let (Some(role), Some((id, task, step))) = (role, self.holder(workbench)) else {
            return;
        };
        let Some(step) = self.step_mut(&id, &task, &step) else {
            return;
        };
        let read = |l: &Letter| l.to == role && l.sent && !is_queued(queued, &l.text);
        let Some(at) = step.letters.iter().position(read) else {
            return;
        };
        step.letters.remove(at);
        self.save(&id, &task);
    }

    pub(super) fn withdraw(&mut self, id: &DuoId, workbench: &str, letters: Vec<Letter>) {
        let cast = self.cast(workbench);
        for letter in letters {
            self.out.push(Order::Withdraw {
                duo: id.clone(),
                workbench: workbench.to_owned(),
                node: cast.node(letter.to).to_owned(),
                text: letter.text,
            });
        }
    }

    /// Sacode quem não avança. O recado que ele ainda não leu vale mais que
    /// outro novo, e no terminal reiniciado a fila de antes não existe.
    pub(super) fn push(&mut self, id: &DuoId, task: &DuoId, step: &str, text: &str) {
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
}

/// O recado, com o envelope que o app põe nele, ainda está na fila.
pub(super) fn is_queued(queued: &[String], text: &str) -> bool {
    !text.is_empty() && queued.iter().any(|q| q.ends_with(text))
}
