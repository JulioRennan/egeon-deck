//! O que o modelo decidiu sobre uma etapa, e o que fazer quando ele não decide.

use super::super::decider::{Action, Decision};
use super::super::model::{Author, DuoId, Role, Wake};
use super::super::step::Event;
use super::super::talk::Card;
use super::result;
use super::{Office, Order, next_item};

/// O que o agente recebe quando a pergunta dele venceu sem resposta.
pub(super) const UNANSWERED: &str = "Sem resposta a tempo. Escolha a opção que dá para desfazer, \
                                     registre com `egeon trace` e siga.";

impl Office {
    pub(super) fn decided(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        decision: Result<Decision, String>,
        now: u64,
    ) {
        let decision = match decision {
            Ok(decision) => decision,
            Err(why) => return self.undecided(id, task, step, wake, &why, now),
        };
        let mut moved = false;
        let mut why = decision.broken.join("; ");
        for action in decision.actions {
            match self.work_action(id, task, step, wake, action, now) {
                Ok(decisive) => moved |= decisive,
                Err(refused) => why = refused,
            }
        }
        if !moved {
            if why.is_empty() {
                why = "ele não disse o que fazer".to_owned();
            }
            return self.undecided(id, task, step, wake, &why, now);
        }
        self.setbacks.decided(task, step);
        if let Some(step) = self.step_mut(id, task, step)
            && step.wake.as_ref() == Some(wake)
        {
            step.wake = None;
        }
        self.save(id, task);
        self.speak(id, &decision.reply, None, now);
    }

    /// `Ok(true)` quando a ação resolve o que o acordou.
    fn work_action(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        action: Action,
        now: u64,
    ) -> Result<bool, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let event = match (wake, action) {
            (Wake::Listed, Action::ApproveList) => Event::ApproveList,
            (Wake::Listed, Action::AddItem { text }) => {
                let text = text.trim();
                if text.is_empty() {
                    return Err("o item veio vazio".to_owned());
                }
                let items = vec![(next_item(current), text.to_owned())];
                let by = Author::Duo;
                let event = Event::Propose {
                    items,
                    by,
                    note: None,
                };
                self.apply(id, task, step, event, now)?;
                return Ok(false);
            }
            (Wake::Listed, Action::RemoveItem { item, why }) => {
                let by = Author::Duo;
                self.apply(id, task, step, Event::Remove { item, by, why }, now)?;
                return Ok(false);
            }
            (Wake::Reviewed, Action::Accept { check }) => {
                self.apply(id, task, step, Event::Accept, now)?;
                if let Some(step) = self.step_mut(id, task, step) {
                    step.set_checks(result::points(&check));
                }
                self.save(id, task);
                return Ok(true);
            }
            (Wake::Reviewed, Action::SendBack { why }) => Event::SendBack { why },
            (Wake::Asked { ask, options, .. }, Action::Tell { text, .. }) => {
                self.reply_ask(ask, options, &text);
                return Ok(true);
            }
            (_, Action::Tell { text, .. }) => {
                if text.trim().is_empty() {
                    return Err("o recado veio vazio".to_owned());
                }
                self.letter(id, task, step, Role::Maestro, text.trim());
                return Ok(true);
            }
            (_, Action::AskYou { text }) => {
                let text = text.trim().to_owned();
                if text.is_empty() {
                    return Err("a pergunta veio vazia".to_owned());
                }
                if let Wake::Asked { ask, .. } = wake {
                    self.out.push(Order::Refuse {
                        ask: ask.clone(),
                        why:
                            "Perguntei ao usuário. Pare aqui e termine com [[ED:ask]]; a resposta \
                              chega por mensagem."
                                .to_owned(),
                    });
                }
                self.apply(id, task, step, Event::AskYou { text: text.clone() }, now)?;
                let card = Card::Question { task: task.clone() };
                self.speak(id, &text, Some(card), now);
                return Ok(true);
            }
            _ => return Err("essa decisão não cabe agora".to_owned()),
        };
        self.apply(id, task, step, event, now)?;
        Ok(true)
    }

    pub(super) fn reply_ask(&mut self, ask: &str, options: &[String], text: &str) {
        let wanted = text.trim().to_lowercase();
        let ask = ask.to_owned();
        self.out.push(
            match options.iter().find(|o| o.trim().to_lowercase() == wanted) {
                Some(choice) => Order::Choose {
                    ask,
                    choice: choice.clone(),
                },
                None => Order::Refuse {
                    ask,
                    why: format!("Resposta do Duo: {}", text.trim()),
                },
            },
        );
    }

    /// A chamada falhou ou não decidiu. Depois da última tentativa, a etapa fica
    /// impedida.
    fn undecided(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        why: &str,
        now: u64,
    ) {
        if !self.setbacks.undecided(task, step, why, now) {
            return;
        }
        if let Wake::Asked { ask, .. } = wake {
            self.out.push(Order::Refuse {
                ask: ask.clone(),
                why: UNANSWERED.to_owned(),
            });
        }
        let why = format!("Não consegui decidir o próximo passo: {why}");
        let _ = self.apply(id, task, step, Event::Block { why }, now);
    }
}
