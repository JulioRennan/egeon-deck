//! A etapa andando: os seus botões e o que cada acontecimento manda fazer.

use super::super::bench;
use super::super::model::{DuoId, Letter, Outcome, Role, Step, Task};
use super::super::step::{Effect, Event};
use super::super::talk::Card;
use super::super::task::Status;
use super::reach::To;
use super::{Done, Move, Office, Order, delivery};

impl Office {
    pub fn act(&mut self, id: &DuoId, task: &DuoId, what: Move, now: u64) -> Done {
        let found = self.task(id, task).ok_or("tarefa desconhecida")?;
        let step = found
            .steps
            .iter()
            .find(|s| !s.state.is_over())
            .or(found.steps.last())
            .map(|s| s.id.clone())
            .ok_or("a tarefa não tem etapa")?;
        match what {
            Move::TakeOver => self.apply(id, task, &step, Event::TakeOver, now)?,
            Move::HandBack => {
                self.apply(id, task, &step, Event::HandBack, now)?;
                self.hold(id, false);
            }
            Move::HandBackDone(seen) => {
                self.apply(id, task, &step, Event::HandBackDone, now)?;
                let delivery = delivery(seen, "você", None);
                let event = Event::Deliver {
                    delivery,
                    show: None,
                };
                self.apply(id, task, &step, event, now)?;
                self.hold(id, false);
            }
            Move::Retry => {
                self.apply(id, task, &step, Event::Retry, now)?;
                // A que foi encerrada não vai entrar: esperar por ela de novo
                // seria nunca começar.
                let duo = self.duo_mut(id)?;
                let gone: Vec<DuoId> = duo
                    .tasks
                    .iter()
                    .filter(|t| t.outcome == Some(Outcome::Abandoned))
                    .map(|t| t.id.clone())
                    .collect();
                if let Some(found) = duo.tasks.iter_mut().find(|t| t.id == *task) {
                    found.after.retain(|a| !gone.contains(a));
                }
                self.save(id, task);
                self.hold(id, false);
            }
            Move::Answer(text) => {
                let to = To {
                    task: Some(task.as_str()),
                    ..To::default()
                };
                self.tell(id, &to, &text, vec![], now)?;
            }
            Move::Drop => {
                let found = self.task(id, task).ok_or("tarefa desconhecida")?;
                let waiting = found.status() == Status::Standby || found.is_idle();
                self.cut_bench(id, task);
                self.task_mut(id, task)
                    .ok_or("tarefa desconhecida")?
                    .abandon(now)
                    .map_err(|e| e.to_string())?;
                self.log(id, task, "Você desistiu da tarefa", now);
                self.save(id, task);
                // Desistir do pedido não tira a bancada dele; tirar é encerrar
                // a que está em espera.
                if !waiting {
                    self.stand_by(id, task, None, now);
                }
            }
            Move::Merged => self.merged(id, task, now)?,
            Move::Clear => self.clear(id, task)?,
            Move::Hide(hidden) => self.hide(id, task, hidden)?,
        }
        self.pump(now);
        Ok(())
    }

    /// Aplica o acontecimento e executa o que ele pede.
    pub(super) fn apply(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        event: Event,
        now: u64,
    ) -> Done {
        let sent = |step: Option<&Step>| -> Vec<Letter> {
            step.into_iter()
                .flat_map(|s| s.letters.iter().filter(|l| l.sent).cloned())
                .collect()
        };
        let before = sent(self.step(id, task, step));
        let effects = self
            .task_mut(id, task)
            .ok_or("tarefa desconhecida")?
            .apply(step, event, now)
            .map_err(|e| e.to_string())?;
        // O que ele deixou de querer dizer ainda pode estar na fila do terminal.
        let after = self.step(id, task, step);
        let kept = sent(after);
        if let Some(workbench) = after.and_then(|s| s.workbench.clone()) {
            let gone = before.into_iter().filter(|l| !kept.contains(l)).collect();
            self.withdraw(id, &workbench, gone);
        }
        for effect in effects {
            self.execute(id, task, effect, now);
        }
        self.save(id, task);
        Ok(())
    }

    /// A tarefa vai fechar: quem trabalha nela para, e o recado que ainda não
    /// foi lido sai da fila. Lido depois, ele poria a bancada para trabalhar no
    /// que já acabou.
    pub(super) fn cut_bench(&mut self, id: &DuoId, task: &DuoId) {
        let Some(found) = self.task(id, task).filter(|t| t.outcome.is_none()) else {
            return;
        };
        let working = found.steps.iter().find(|s| s.state.is_active());
        let Some(workbench) = working.and_then(|s| s.workbench.clone()) else {
            return;
        };
        let sent = found.steps.iter().flat_map(|s| &s.letters);
        let sent = sent.filter(|l| l.sent).cloned().collect();
        self.withdraw(id, &workbench, sent);
        let node = None;
        self.out.push(Order::Interrupt { workbench, node });
    }

    pub(super) fn execute(&mut self, id: &DuoId, task_id: &DuoId, effect: Effect, now: u64) {
        let Some(task) = self.task(id, task_id) else {
            return;
        };
        match effect {
            Effect::StartWork { step } => {
                if let Ok(s) = task.step(&step) {
                    let text = bench::start(task, s);
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, "Lista aprovada", now);
            }
            Effect::Check { step } => {
                let text = task.step(&step).ok().and_then(|s| {
                    let (site, delivery) = (task.site.as_ref()?, s.delivery.as_ref()?);
                    Some(bench::check(task, s, site, delivery))
                });
                let photos = task.photos.clone();
                if let Some(text) = text {
                    self.letter_with(id, task_id, &step, Role::Reviewer, &text, photos);
                    self.log(id, task_id, "Entrega recebida, em conferência", now);
                }
            }
            Effect::Correct {
                step,
                why,
                other_agent,
            } => {
                if let Ok(s) = task.step(&step) {
                    let text = bench::correct(s, &why, other_agent);
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, format!("Devolvida: {why}"), now);
            }
            Effect::CatchUp { step, entered } => {
                let text = task.site.as_ref().map(|s| bench::catch_up(s, &entered));
                if let Some(text) = text {
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, format!("Traz o que entrou: {entered}"), now);
            }
            Effect::Halt { .. } => self.halt(id, task_id),
            Effect::Commit { step } => self.commit_as_it_is(id, task_id, &step, now),
            Effect::Interrupt { step } => {
                let Some((workbench, node)) = at_work(task, &step) else {
                    return;
                };
                let node = Some(node);
                self.out.push(Order::Interrupt { workbench, node });
                self.push(id, task_id, &step, bench::INTERRUPTED);
                self.log(id, task_id, "Sem avanço: interrompi o agente", now);
            }
            Effect::Restart { step } => {
                let Some((workbench, node)) = at_work(task, &step) else {
                    return;
                };
                self.out.push(Order::Restart { workbench, node });
                self.push(id, task_id, &step, bench::RESTARTED);
                self.log(id, task_id, "Sem avanço: reiniciei o agente", now);
            }
            Effect::Reread { step } => {
                self.letter(id, task_id, &step, Role::Maestro, bench::HANDED_BACK);
                self.log(id, task_id, "Bancada devolvida ao Duo", now);
            }
            Effect::StopWriting { .. } => self.log(id, task_id, "A bancada ficou com você", now),
            Effect::TellYou { why, .. } => {
                let card = Card::Stuck {
                    task: task_id.clone(),
                };
                self.speak_with(id, "", Some(card), Some(&why), now);
                self.log(id, task_id, format!("Impedida: {why}"), now);
            }
            Effect::Conclude => self.conclude(id, task_id, now),
            Effect::AskMerge => {
                let base = task.base().to_owned();
                if task.apart.is_some() {
                    self.goes_after_all(id, task_id, now);
                }
                let card = Card::Delivery {
                    task: task_id.clone(),
                };
                let body = format!("Está pronta: falta o seu sim para entrar na {}.", base);
                self.speak_with(id, "", Some(card), Some(&body), now);
                self.log(id, task_id, "Pronta, falta o seu sim", now);
            }
            // Uma etapa só: a branch da bancada já é a da tarefa.
            Effect::Join { .. } | Effect::Ready { .. } | Effect::Replan { .. } => {}
        }
    }
}

/// A bancada da etapa e o agente que está com o trabalho.
pub(super) fn at_work(task: &Task, step: &str) -> Option<(String, String)> {
    let step = task.step(step).ok()?;
    let cast = task
        .site
        .as_ref()
        .map(|s| s.cast.clone())
        .unwrap_or_default();
    let node = cast.node(step.at_work()).to_owned();
    Some((step.workbench.clone()?, node))
}
