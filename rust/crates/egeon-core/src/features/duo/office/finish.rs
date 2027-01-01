//! "Está bom": você dá a tarefa por feita na conversa (D40). O git diz o que
//! falta: o que já está na principal fecha, e o resto espera o seu sim.

use super::super::bench;
use super::super::git::{Settled, Undelivered};
use super::super::model::{DuoId, Outcome, Role, Site, StepState, Task};
use super::super::step::{ELSEWHERE, Event, Good};
use super::super::talk::Card;
use super::{Done, Move, Office, Order, Work, delivery};

impl Office {
    /// O que o runtime precisa para olhar no git o trabalho de uma tarefa.
    pub(super) fn work_of(&self, id: &DuoId, task: &Task) -> Option<Work> {
        Some(Work {
            duo: id.clone(),
            task: task.id.clone(),
            site: task.site.clone()?,
            accepted: task.accepted().map(str::to_owned),
            apart: task.apart.is_some(),
        })
    }

    pub(super) fn finish(&mut self, id: &DuoId, wanted: &str) -> Done {
        let task = self.task_named(id, wanted)?;
        let title = &task.title;
        if matches!(task.outcome, Some(Outcome::Merged | Outcome::Done)) {
            return Err(format!("\"{title}\" já está concluída"));
        }
        let state = task.steps.last().map(|s| s.state);
        let work = match state {
            Some(StepState::Standby) => {
                return Err(format!(
                    "\"{title}\" está em espera, sem pedido nenhum para concluir"
                ));
            }
            Some(StepState::Queued) => None,
            _ => self.work_of(id, task),
        };
        let work = work.ok_or_else(|| {
            format!("\"{title}\" ainda nem começou; se não precisa mais dela, eu desisto")
        })?;
        let midway = state != Some(StepState::Accepted);
        self.out.push(Order::Settle { work, midway });
        Ok(())
    }

    /// O que o git mostrou da tarefa que você deu por feita.
    pub fn settled(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        seen: Result<Settled, Undelivered>,
        now: u64,
    ) {
        let Some(found) = self.task(id, task).filter(|t| t.outcome.is_none()) else {
            return;
        };
        let Some(step) = found.steps.last() else {
            return;
        };
        let accepted = step.state == StepState::Accepted;
        let (title, step) = (found.title.clone(), step.id.clone());
        let base = found.base().to_owned();
        let going = found.landing.clone();
        let (event, text) = match seen {
            Ok(Settled::Entered) => return self.entered_as_it_is(id, task, now),
            // Direto na pasta do projeto e sem arquivo mexido, não há commit a
            // pedir nem o que entrar.
            Ok(Settled::Clean(seen))
                if found.site.as_ref().is_some_and(Site::in_place) && seen.files == 0 =>
            {
                if let Some(step) = self.step_mut(id, task, &step) {
                    step.delivery = Some(delivery(seen, "você", None));
                }
                return self.entered_as_it_is(id, task, now);
            }
            Ok(Settled::Clean(_)) if accepted => {
                let (text, card) = match going.map(|l| l.link) {
                    Some(None) => (
                        format!(
                            "A bancada ainda está levando \"{title}\" para a {base}. Assim que \
                             entrar, eu fecho."
                        ),
                        None,
                    ),
                    Some(Some(link)) => (
                        format!(
                            "O pull request de \"{title}\" ainda não entrou na {base}: {link}. \
                             Assim que entrar, eu fecho."
                        ),
                        None,
                    ),
                    None => (
                        format!("\"{title}\" está pronta. Com o seu sim aqui, ela fecha."),
                        Some(Card::Delivery { task: task.clone() }),
                    ),
                };
                self.speak(id, &text, card, now);
                return self.pump(now);
            }
            Ok(Settled::Clean(seen)) => {
                let good = Good::Delivered(delivery(seen, "você", None));
                (Event::Settle(good), None)
            }
            Err(Undelivered::Loose(_)) if accepted => (
                Event::Reopen {
                    why: "há mudança sem commit na bancada. Faça o commit do que é desta tarefa"
                        .to_owned(),
                },
                Some(format!(
                    "Há mudança em \"{title}\" que ainda não está em commit. Mandei guardar; eu \
                     confiro e peço o seu sim."
                )),
            ),
            Err(Undelivered::Loose(_)) => (
                Event::Settle(Good::Loose),
                Some(format!(
                    "\"{title}\" aceita como está. A bancada está pondo em commit o que falta, e \
                     aí é só o seu sim."
                )),
            ),
            Err(Undelivered::Behind { base, .. }) => {
                let event = if accepted {
                    let entered = ELSEWHERE.to_owned();
                    Event::CatchUp { entered }
                } else {
                    Event::Settle(Good::Behind)
                };
                let text = format!(
                    "Falta \"{title}\" trazer o que entrou na {base}. A bancada está fazendo isso; \
                     eu confiro e peço o seu sim."
                );
                (event, Some(text))
            }
            Err(Undelivered::Empty) => {
                return self.refused(
                    id,
                    &format!(
                        "\"{title}\" ainda não tem nada feito, a branch dela está igual à {base}. \
                         Se não precisa mais dela, diga que eu desisto"
                    ),
                    now,
                );
            }
            Err(Undelivered::Git(why)) => return self.refused(id, &why, now),
        };
        let as_it_is = matches!(event, Event::Settle(_));
        match self.apply(id, task, &step, event, now) {
            Ok(()) => {
                if as_it_is {
                    self.log(id, task, "Você aceitou como está", now);
                }
                self.speak(id, &text.unwrap_or_default(), None, now);
            }
            Err(why) => self.refused(id, &why, now),
        }
        self.pump(now);
    }

    /// Você deu por feita, e já está tudo na principal.
    fn entered_as_it_is(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        if let Some(found) = self.task_mut(id, task) {
            found.waive();
        }
        self.log(id, task, "Você deu por concluída", now);
        self.entered(id, task, now);
    }

    /// Você devolveu a bancada dizendo que terminou, e o git já foi olhado.
    pub fn handed_back(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        seen: Result<Settled, Undelivered>,
        now: u64,
    ) -> Done {
        match seen.map_err(|e| e.to_string())? {
            Settled::Entered => {
                self.hold(id, false);
                self.entered_as_it_is(id, task, now);
                Ok(())
            }
            Settled::Clean(seen) => self.act(id, task, Move::HandBackDone(seen), now),
        }
    }

    /// A entrega não valeu, e o motivo já vai para quem entregou.
    pub fn undelivered(&mut self, id: &DuoId, task: &DuoId, why: &Undelivered) {
        if !matches!(why, Undelivered::Behind { .. }) {
            return;
        }
        let Some(found) = self.task_mut(id, task) else {
            return;
        };
        for step in &mut found.steps {
            step.fell_behind();
        }
        self.save(id, task);
    }

    /// Você aceitou como está: quem escrevia ou conferia para agora.
    pub(super) fn halt(&mut self, id: &DuoId, task: &DuoId) {
        let Some(site) = self.task(id, task).and_then(|t| t.site.as_ref()) else {
            return;
        };
        let workbench = site.workbench.clone();
        let node = None;
        self.out.push(Order::Interrupt { workbench, node });
    }

    pub(super) fn commit_as_it_is(&mut self, id: &DuoId, task: &DuoId, step: &str, now: u64) {
        self.letter(id, task, step, Role::Maestro, bench::AS_IT_IS);
        self.log(id, task, "A bancada põe em commit o que falta", now);
    }
}
