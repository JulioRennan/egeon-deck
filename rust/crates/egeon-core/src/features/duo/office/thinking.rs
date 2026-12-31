//! As chamadas ao modelo: quando fazer cada uma, e a quem entregar a resposta.

use super::super::decider::{self, Decision, Request};
use super::super::model::DuoId;
use super::{Lane, Office, Order, Reply, Room, What, is_limit};

/// Decisões de bancadas diferentes que o modelo toma ao mesmo tempo (D2).
pub(super) const WORK_CALLS: usize = 3;

impl Office {
    /// Está pensando agora numa resposta para você.
    pub fn is_answering(&self, duo: &DuoId) -> bool {
        self.rooms.get(duo).is_some_and(Room::is_reading) || self.calls.is_talking(duo)
    }

    /// Chama o modelo onde há o que decidir: uma chamada de conversa por Duo e
    /// uma por bancada que precisa de decisão, para nenhuma esperar outra (D2).
    pub(super) fn pump(&mut self, now: u64) {
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter()
            .map(|d| d.profile.id.clone())
            .collect();
        for id in ids {
            if !self.is_answering(&id) {
                self.ask_talk(&id);
            }
            self.ask_work(&id, now);
            self.ask_errands(&id);
        }
    }

    fn ask_talk(&mut self, id: &DuoId) {
        if !self.rooms.get_mut(id).is_some_and(Room::take_pending) {
            return;
        }
        let (Ok(duo), Some(room)) = (self.duo(id), self.rooms.get(id)) else {
            return;
        };
        let request = decider::talk(
            duo,
            &self.projects_of(&duo.profile),
            &room.lines,
            &room.facts,
            &decider::Sight {
                benches: &self.scene_of(id),
                seen: room.seen(),
                may_look: room.may_look(),
            },
        );
        let photos = request.photos.clone();
        self.call(id, Lane::Talk, What::Talk { photos }, request);
    }

    fn ask_work(&mut self, id: &DuoId, now: u64) {
        let Ok(duo) = self.duo(id) else { return };
        let facts = self.rooms.get(id).map_or(&[][..], |r| &r.facts);
        let projects = self.projects_of(&duo.profile);
        let next: Vec<(What, Request)> = self
            .steps(id)
            .filter(|(t, s)| !self.calls.has_step(id, &t.id, &s.id))
            .filter(|(t, s)| self.setbacks.may_decide(&t.id, &s.id, now))
            .filter_map(|(task, step)| {
                let wake = step.wake.clone()?;
                let refused = self.setbacks.last_refusal(&task.id, &step.id);
                let request = decider::work(duo, &projects, task, step, &wake, facts, refused);
                let what = What::Work {
                    task: task.id.clone(),
                    step: step.id.clone(),
                    wake,
                };
                Some((what, request))
            })
            .take(WORK_CALLS.saturating_sub(self.calls.deciding(id)))
            .collect();
        for (what, request) in next {
            self.call(id, Lane::Work, what, request);
        }
    }

    /// Descarta a resposta a você que ainda está sendo pensada, antes de ela
    /// fazer qualquer coisa (D48).
    pub(super) fn drop_talk(&mut self, id: &DuoId) {
        for call in self.calls.drop_talk(id) {
            self.out.cancel(call);
        }
    }

    pub(super) fn call(&mut self, id: &DuoId, lane: Lane, what: What, request: Request) {
        let call = self.calls.start(id, what);
        self.out.push(Order::Ask {
            call,
            duo: id.clone(),
            lane,
            request,
        });
        self.out.touch();
    }

    /// O modelo respondeu, ou o processo dele falhou.
    pub fn answered(&mut self, call: u64, answer: Result<String, String>, now: u64) {
        let Some((duo, what)) = self.calls.finish(call) else {
            return;
        };
        self.out.touch();
        let decision = answer.and_then(|out| decider::read(&out));
        match what {
            What::Talk { photos } => {
                let reply = self.replied(&duo, decision, &photos, now);
                if let Some(room) = self.rooms.get_mut(&duo) {
                    room.settle(reply);
                }
            }
            What::Work { task, step, wake } => {
                // A etapa andou enquanto o modelo pensava: a resposta é de
                // outra situação.
                let still = self
                    .step(&duo, &task, &step)
                    .is_some_and(|s| s.wake.as_ref() == Some(&wake));
                if still {
                    self.decided(&duo, &task, &step, &wake, decision, now);
                }
            }
            What::Errand { errand, retried } => {
                self.errand_answered(&duo, errand, retried, decision, now);
            }
            What::Routine { key, since } => {
                self.routine_answered(&duo, &key, since, decision, now);
            }
        }
        self.pump(now);
    }

    fn replied(
        &mut self,
        id: &DuoId,
        decision: Result<Decision, String>,
        photos: &[String],
        now: u64,
    ) -> Reply {
        match decision {
            Ok(decision) => {
                let wanted = decision.looks();
                if !wanted.is_empty() {
                    self.look_closer(id, wanted);
                    return Reply::Looking;
                }
                self.talked(id, decision, photos, now);
            }
            Err(why) => {
                let again = !self.rooms.get(id).is_some_and(Room::has_failed);
                if again && !is_limit(&why) {
                    return Reply::Again;
                }
                let text =
                    format!("Não consegui responder agora: {why}. Mande de novo quando quiser.");
                self.speak(id, &text, None, now);
            }
        }
        Reply::Said
    }
}
