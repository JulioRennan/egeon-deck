//! As rotinas dentro do Duo: rodam na hora marcada, numa raia só delas (D2), e
//! o que acham vira aviso, sugestão ou tarefa (D30).

use jiff::tz::TimeZone;

use super::super::decider::{self, Decision, Request};
use super::super::model::DuoId;
use super::super::routine::{OnFind, Routine, RoutineEffect, RoutineForm, RunResult};
use super::super::talk::Card;
use super::{Done, Lane, Office, Order, What, Write, is_limit, slug};

const MAX_ROUTINES: usize = 20;

/// O que você faz com uma rotina pelos botões.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RoutineMove {
    Pause,
    Resume,
    /// Rodar agora, sem mexer na hora marcada.
    Run,
    Remove,
}

impl Office {
    /// O fuso de quem marca a hora. Fica aqui para o teste escolher o dele.
    pub fn set_zone(&mut self, zone: TimeZone) {
        self.zone = zone;
    }

    /// Cria a rotina, ou muda a que tem este id.
    pub fn save_routine(
        &mut self,
        id: &DuoId,
        key: Option<&str>,
        form: RoutineForm,
        now: u64,
    ) -> Result<String, String> {
        let zone = self.zone.clone();
        let form = form.checked()?;
        let routines = &mut self.duo_mut(id)?.routines;
        let key = match key.filter(|k| !k.is_empty()) {
            Some(key) => {
                let routine = routines
                    .iter_mut()
                    .find(|r| r.id == key)
                    .ok_or_else(|| format!("rotina desconhecida: {key}"))?;
                routine.edit(form, now, &zone).map_err(|e| e.to_string())?;
                key.to_owned()
            }
            None => {
                if routines.len() >= MAX_ROUTINES {
                    return Err(format!("são no máximo {MAX_ROUTINES} rotinas"));
                }
                let taken = |key: &str| routines.iter().any(|r| r.id == key);
                let key = crate::features::json_file::free_key(&slug(&form.name), taken);
                let routine = Routine::new(&key, form, now, &zone).map_err(|e| e.to_string())?;
                routines.push(routine);
                key
            }
        };
        self.save_routines(id);
        Ok(key)
    }

    pub fn act_routine(&mut self, id: &DuoId, key: &str, what: RoutineMove, now: u64) -> Done {
        let zone = self.zone.clone();
        let duo = self.duo_mut(id)?;
        let at = duo
            .routines
            .iter()
            .position(|r| r.id == key)
            .ok_or_else(|| format!("rotina desconhecida: {key}"))?;
        let routine = &mut duo.routines[at];
        match what {
            RoutineMove::Pause => routine.pause(),
            RoutineMove::Resume => routine.resume(now, &zone).map_err(|e| e.to_string())?,
            RoutineMove::Remove => {
                duo.routines.remove(at);
            }
            RoutineMove::Run => {
                if !routine.start(now) {
                    return Err("ela já está rodando".to_owned());
                }
                self.look(id, key);
            }
        }
        self.save_routines(id);
        Ok(())
    }

    /// O pedido do "Testar agora": o mesmo da hora marcada, sem guardar nada.
    pub fn rehearse(
        &self,
        id: &DuoId,
        form: RoutineForm,
        data: &str,
        now: u64,
    ) -> Result<Request, String> {
        let routine =
            Routine::new("teste", form.checked()?, now, &self.zone).map_err(|e| e.to_string())?;
        self.routine_request(id, &routine, data, now)
            .ok_or_else(|| format!("Duo desconhecido: {}", id.as_str()))
    }

    fn routine_request(
        &self,
        id: &DuoId,
        routine: &Routine,
        data: &str,
        now: u64,
    ) -> Option<Request> {
        let duo = self.duo(id).ok()?;
        let facts = self.rooms.get(id).map_or(&[][..], |r| &r.facts);
        let projects = self.projects_of(&duo.profile);
        let clock = decider::Clock {
            now,
            zone: &self.zone,
        };
        Some(decider::routine(
            duo, &projects, routine, data, facts, &clock,
        ))
    }

    pub(super) fn tick_routines(&mut self, id: &DuoId, now: u64) {
        let zone = self.zone.clone();
        let Ok(duo) = self.duo_mut(id) else { return };
        let held = duo.profile.held;
        let before = duo.routines.clone();
        let effects: Vec<RoutineEffect> = duo
            .routines
            .iter_mut()
            // Hora que não existe no fuso: a rotina fica como está.
            .flat_map(|r| r.tick(now, &zone, held).unwrap_or_default())
            .collect();
        // Gravada antes de rodar: a próxima hora já está nela, e uma queda no
        // meio não repete a rodada.
        if duo.routines != before {
            self.save_routines(id);
        }
        for effect in effects {
            match effect {
                RoutineEffect::Run { routine } => self.look(id, &routine),
                RoutineEffect::Stop { routine } => self.calls.retain(|_, c| {
                    c.duo != *id || !matches!(&c.what, What::Routine { key, .. } if *key == routine)
                }),
                RoutineEffect::TellPaused { routine } => {
                    self.tell_paused(id, &routine, "passou do tempo", now);
                }
            }
        }
    }

    /// O app fechou no meio de uma rodada.
    pub(super) fn routines_reopened(&mut self, now: u64) {
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter_mut()
            .filter_map(|duo| {
                let cut: Vec<_> = duo
                    .routines
                    .iter_mut()
                    .filter(|r| r.running_since.is_some())
                    .map(|r| r.interrupted(now))
                    .collect();
                (!cut.is_empty()).then(|| duo.profile.id.clone())
            })
            .collect();
        for id in ids {
            self.save_routines(&id);
        }
    }

    /// "Para tudo": a rodada em curso não chega ao fim.
    pub(super) fn cut_routines(&mut self, id: &DuoId, now: u64) {
        let Ok(duo) = self.duo_mut(id) else { return };
        let mut cut = false;
        for routine in &mut duo.routines {
            if routine.running_since.is_some() {
                routine.finish(RunResult::Skipped, now);
                cut = true;
            }
        }
        if cut {
            self.save_routines(id);
        }
    }

    fn look(&mut self, id: &DuoId, key: &str) {
        let Some(routine) = self.routine(id, key) else {
            return;
        };
        if let Some(since) = routine.running_since {
            let order = Order::Look {
                duo: id.clone(),
                routine: key.to_owned(),
                since,
                sources: routine.looks_at.clone(),
            };
            self.orders.push(order);
        }
        self.changed = true;
    }

    /// O core leu o que a rotina pode olhar.
    pub fn looked(
        &mut self,
        id: &DuoId,
        key: &str,
        since: u64,
        data: Result<String, String>,
        now: u64,
    ) {
        let Some(routine) = self
            .routine(id, key)
            .filter(|r| r.running_since == Some(since))
        else {
            return;
        };
        let request = match data {
            Ok(data) => self.routine_request(id, routine, &data, now),
            Err(why) => return self.failed(id, key, &why, now),
        };
        if let Some(request) = request {
            let what = What::Routine {
                key: key.to_owned(),
                since,
            };
            self.call(id, Lane::Routine, what, request);
        }
    }

    pub(super) fn routine_answered(
        &mut self,
        id: &DuoId,
        key: &str,
        since: u64,
        decision: Result<Decision, String>,
        now: u64,
    ) {
        let Some(routine) = self
            .routine(id, key)
            .filter(|r| r.running_since == Some(since))
        else {
            return;
        };
        let (on_find, always, request) = (
            routine.allowed(),
            routine.always_tell,
            routine.request.clone(),
        );
        let decision = match decision {
            Ok(decision) => decision,
            Err(why) => return self.failed(id, key, &why, now),
        };
        let found = match decider::finding(&decision) {
            Ok(found) => found,
            Err(why) => return self.failed(id, key, &why, now),
        };
        let reply = decision.reply.trim().to_owned();
        let result = if found {
            RunResult::Found
        } else {
            RunResult::Quiet
        };
        let note = if reply.is_empty() {
            "Nada novo.".to_owned()
        } else {
            reply.clone()
        };
        self.finish_routine(id, key, result, &note, now);
        if !found {
            if always {
                self.tell_routine(id, key, &note, false, now);
            }
            return;
        }
        self.tell_routine(id, key, &note, on_find == OnFind::Suggest, now);
        self.notify_routine(id, key, &note);
        if on_find != OnFind::OpenTask {
            return;
        }
        for action in decision.actions {
            let decider::Action::OpenTask {
                title,
                project,
                brief,
                items,
            } = action
            else {
                continue;
            };
            let asked = Some(request.as_str());
            match self.open_task(id, &title, &project, &brief, &items, asked, now) {
                Ok(task) => self.speak(id, "", Some(Card::Task { task }), now),
                Err(why) => {
                    let text = format!("Não consegui abrir a tarefa: {why}.");
                    self.speak(id, &text, None, now);
                }
            }
        }
    }

    /// Falhou: tenta de novo sozinha; na terceira seguida, para e avisa (D29).
    /// O limite do plano só adia (D6).
    fn failed(&mut self, id: &DuoId, key: &str, why: &str, now: u64) {
        if is_limit(why) {
            if let Some(routine) = self.routine_mut(id, key) {
                routine.postponed(now);
            }
            return self.save_routines(id);
        }
        let note = format!("Falhou: {why}");
        if self.finish_routine(id, key, RunResult::Failed, &note, now) {
            self.tell_paused(id, key, why, now);
        }
    }

    /// `true` quando ela se pausou.
    fn finish_routine(
        &mut self,
        id: &DuoId,
        key: &str,
        result: RunResult,
        note: &str,
        now: u64,
    ) -> bool {
        let Some(routine) = self.routine_mut(id, key) else {
            return false;
        };
        routine.last = Some(note.chars().take(400).collect());
        let paused = routine.finish(result, now).is_some();
        self.save_routines(id);
        paused
    }

    fn tell_paused(&mut self, id: &DuoId, key: &str, why: &str, now: u64) {
        let Some(name) = self.routine(id, key).map(|r| r.name.clone()) else {
            return;
        };
        let text = format!("A rotina \"{name}\" falhou três vezes seguidas e eu a pausei: {why}.");
        self.tell_routine(id, key, &text, false, now);
        self.notify_routine(id, key, &text);
    }

    fn tell_routine(&mut self, id: &DuoId, key: &str, text: &str, suggests: bool, now: u64) {
        let card = Card::Routine {
            routine: key.to_owned(),
            suggests,
        };
        self.speak(id, text, Some(card), now);
    }

    fn notify_routine(&mut self, id: &DuoId, key: &str, body: &str) {
        let (Ok(duo), Some(routine)) = (self.duo(id), self.routine(id, key)) else {
            return;
        };
        let title = format!("{} · {}", duo.profile.name, routine.name);
        self.orders.push(Order::Notify {
            workbench: None,
            title,
            body: body.chars().take(200).collect(),
        });
    }

    fn routine(&self, id: &DuoId, key: &str) -> Option<&Routine> {
        self.duo(id).ok()?.routines.iter().find(|r| r.id == key)
    }

    fn routine_mut(&mut self, id: &DuoId, key: &str) -> Option<&mut Routine> {
        let duo = self.duo_mut(id).ok()?;
        duo.routines.iter_mut().find(|r| r.id == key)
    }

    pub(super) fn save_routines(&mut self, id: &DuoId) {
        if let Ok(duo) = self.duo(id) {
            let write = Write::Routines(id.clone(), duo.routines.clone());
            self.orders.push(Order::Write(write));
        }
        self.changed = true;
    }
}
