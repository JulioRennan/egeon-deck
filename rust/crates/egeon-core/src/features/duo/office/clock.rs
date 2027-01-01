//! O relógio: o que vence, o que sumiu e o que ficou sem resposta.

use super::super::bench;
use super::super::model::{DuoId, Role, StepState, Wake};
use super::super::step::{Effect, Event, STALL_MS};
use super::{Office, Order, UNANSWERED, World};

/// Permissão que nenhuma regra cobre é negada depois disto (D13).
pub const PERMISSION_WAIT_MS: u64 = 2 * 60 * 1000;
/// Pergunta da bancada sem resposta do Duo.
pub const QUESTION_WAIT_MS: u64 = 5 * 60 * 1000;
/// Entre tiques, mais que isto é a máquina dormindo: não conta como espera.
const ASLEEP_MS: u64 = 60 * 1000;
/// Reaberto o app, quem trabalhava volta sozinho (decisão 129). Quem não volta
/// neste tempo é chamado, sem esperar o prazo inteiro.
const REOPENED_MS: u64 = 2 * 60 * 1000;

impl Office {
    pub fn tick(&mut self, now: u64, world: &World) {
        let before = self.last_tick.replace(now);
        if before.is_none() {
            self.reopened(now);
        }
        let gap = now.saturating_sub(before.unwrap_or(now));
        let asleep = if gap > ASLEEP_MS { gap } else { 0 };
        self.answer_asks(now, world);
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter()
            .map(|d| d.profile.id.clone())
            .collect();
        for id in ids {
            self.missing_benches(&id, now, world);
            self.tick_failures(&id, now, world);
            self.tick_tasks(&id, now, gap, asleep, world);
            self.tick_routines(&id, now);
            self.send_letters(&id);
            self.watch_errands(&id, now, world);
            self.send_errands(&id);
            self.watch_landings(&id, now);
            self.clear_benches(&id, now, world);
            self.watch_showing(&id, now);
        }
        self.note_pauses(now);
        self.pump(now);
    }

    /// O tempo com o app fechado não é falta de avanço (D5, D6).
    fn reopened(&mut self, now: u64) {
        self.routines_reopened(now);
        let since = now.saturating_sub(STALL_MS - REOPENED_MS);
        let tasks = self.book.duos.iter_mut().flat_map(|d| &mut d.tasks);
        for step in tasks.flat_map(|t| &mut t.steps) {
            step.progress_at = step.progress_at.max(since).min(now);
        }
    }

    /// A bancada foi removida no meio do trabalho.
    fn missing_benches(&mut self, id: &DuoId, now: u64, world: &World) {
        let gone: Vec<(DuoId, String, StepState)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active() || s.state == StepState::Standby)
            .filter(|(_, s)| {
                s.workbench
                    .as_ref()
                    .is_some_and(|w| !world.benches.contains(w))
            })
            .map(|(t, s)| (t.id.clone(), s.id.clone(), s.state))
            .collect();
        for (task, step, state) in gone {
            if state == StepState::Standby {
                self.close_standby(id, &task, now);
                continue;
            }
            let why = "A bancada foi removida.".to_owned();
            let _ = self.apply(id, &task, &step, Event::Block { why }, now);
        }
    }

    /// Erro do serviço na bancada: espera uma hora e manda continuar, sem
    /// contar como parada (D6).
    fn tick_failures(&mut self, id: &DuoId, now: u64, world: &World) {
        let benches: Vec<(DuoId, String, String)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .filter_map(|(t, s)| Some((t.id.clone(), s.id.clone(), s.workbench.clone()?)))
            .collect();
        for (task, step, workbench) in benches {
            if !world.failed.contains_key(&workbench) {
                self.setbacks.is_up(&workbench);
            } else if self.setbacks.is_down(&workbench, now) {
                self.letter(id, &task, &step, Role::Maestro, bench::AFTER_FAILURE);
            }
        }
    }

    fn tick_tasks(&mut self, id: &DuoId, now: u64, gap: u64, asleep: u64, world: &World) {
        let tasks: Vec<DuoId> = self
            .duo(id)
            .map(|d| {
                d.tasks
                    .iter()
                    .filter(|t| t.outcome.is_none())
                    .map(|t| t.id.clone())
                    .collect()
            })
            .unwrap_or_default();
        for task_id in tasks {
            let Some(task) = self.task_mut(id, &task_id) else {
                continue;
            };
            let down = task
                .steps
                .iter()
                .filter_map(|s| s.workbench.as_ref())
                .any(|w| world.failed.contains_key(w));
            let before: Vec<(StepState, u32)> =
                task.steps.iter().map(|s| (s.state, s.stalls)).collect();
            let effects = task.tick(now, if down { gap } else { asleep });
            let after: Vec<(StepState, u32)> =
                task.steps.iter().map(|s| (s.state, s.stalls)).collect();
            for effect in effects {
                match effect {
                    Effect::Ready { step } => self.next_up(id, &task_id, &step, world, now),
                    // O plano de um passo só não tem o que refazer.
                    Effect::Replan { .. } => {}
                    other => self.execute(id, &task_id, other, now),
                }
            }
            if before != after {
                self.save(id, &task_id);
            }
        }
    }

    /// Os pedidos abertos nas bancadas dele: pergunta vai ao modelo, permissão
    /// sem regra é negada com o motivo (D13).
    fn answer_asks(&mut self, now: u64, world: &World) {
        for ask in &world.asks {
            let Some((id, task, step_id)) = self.holder(&ask.workbench) else {
                continue;
            };
            if ask.ours {
                self.out.push(Order::Allow {
                    ask: ask.id.clone(),
                });
                continue;
            }
            let Some(step) = self.step(&id, &task, &step_id) else {
                continue;
            };
            if !step.state.is_active() {
                continue;
            }
            let waited = now.saturating_sub(ask.opened_at);
            if let Some((question, options)) = &ask.question {
                let mine = matches!(&step.wake, Some(Wake::Asked { ask: id, .. }) if *id == ask.id);
                if waited >= QUESTION_WAIT_MS {
                    self.out.push(Order::Refuse {
                        ask: ask.id.clone(),
                        why: UNANSWERED.to_owned(),
                    });
                    if mine && let Some(step) = self.step_mut(&id, &task, &step_id) {
                        step.wake = None;
                    }
                } else if !mine && step.wake.is_none() {
                    let wake = Wake::Asked {
                        ask: ask.id.clone(),
                        question: question.clone(),
                        options: options.clone(),
                    };
                    self.wake(&id, &task, &step_id, wake);
                }
                continue;
            }
            if waited < PERMISSION_WAIT_MS {
                continue;
            }
            self.out.push(Order::Refuse {
                ask: ask.id.clone(),
                why: "Nenhuma regra libera isto nesta bancada. Siga por outro caminho; se não \
                      houver, explique o que falta e termine com [[ED:ask]]."
                    .to_owned(),
            });
            self.log(&id, &task, format!("Negado: {}", ask.what), now);
            if self.setbacks.refused(&task, &ask.what) {
                let why = format!("A bancada precisa de uma permissão sua: {}", ask.what);
                let _ = self.apply(&id, &task, &step_id, Event::Block { why }, now);
            }
        }
    }
}
