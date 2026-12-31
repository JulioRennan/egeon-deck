//! A conversa: o que você diz, o que ele responde e o que faz do que você pediu.

use super::super::decider::{Action, Decision};
use super::super::model::DuoId;
use super::super::notice::{self, Said};
use super::super::step::Event;
use super::super::talk::{Card, Line, Speaker, is_stop};
use super::reach::To;
use super::room;
use super::routines::RoutineMove;
use super::{Done, Move, Office, Order, Wanted, Write};

impl Office {
    pub fn say(&mut self, id: &DuoId, text: &str, now: u64) -> Done {
        self.say_with(id, text, vec![], now)
    }

    /// Com fotos, o texto pode vir vazio.
    pub fn say_with(&mut self, id: &DuoId, text: &str, photos: Vec<String>, now: u64) -> Done {
        let text = text.trim();
        if text.is_empty() && photos.is_empty() {
            return Err("escreva alguma coisa".to_owned());
        }
        self.duo_mut(id)?;
        self.line(
            id,
            Line {
                at: now,
                by: Speaker::You,
                text: text.to_owned(),
                card: None,
                photos,
            },
        );
        // A resposta em curso não leu isto: sai uma só, que leu tudo.
        self.drop_talk(id);
        if is_stop(text) {
            // O que ele ainda ia fazer não acontece depois do "para tudo".
            if let Some(room) = self.rooms.get_mut(id) {
                room.drop_reply();
            }
            let stopped = self.stop_all(id, now);
            let said = match stopped {
                0 => "Parei. Nada estava andando, e nada novo começa até você mandar.".to_owned(),
                n => format!(
                    "Parei tudo. {} com você, e nada novo começa até você dizer \"pode seguir\" ou \
                     pedir outra coisa.",
                    if n == 1 {
                        "A bancada está".to_owned()
                    } else {
                        format!("As {n} bancadas estão")
                    }
                ),
            };
            self.speak(id, &said, None, now);
            return Ok(());
        }
        if let Some(room) = self.rooms.get_mut(id) {
            room.hear();
        }
        self.pump(now);
        Ok(())
    }

    /// Só com o core (D26): interrompe e passa as bancadas para você.
    fn stop_all(&mut self, id: &DuoId, now: u64) -> usize {
        self.hold(id, true);
        self.cut_routines(id, now);
        self.cut_errands(id);
        let active: Vec<(DuoId, String)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .map(|(t, s)| (t.id.clone(), s.id.clone()))
            .collect();
        for (task, step) in &active {
            let _ = self.pause(id, task, step, now);
        }
        active.len()
    }

    /// Para uma bancada dele e a passa para você, até "pode seguir".
    pub(super) fn pause(&mut self, id: &DuoId, task: &DuoId, step: &str, now: u64) -> Done {
        self.apply(id, task, step, Event::TakeOver, now)?;
        let mut workbench = None;
        if let Some(step) = self.step_mut(id, task, step) {
            step.paused = true;
            workbench = step.workbench.clone();
        }
        self.save(id, task);
        if let Some(workbench) = workbench {
            let node = None;
            self.out.push(Order::Interrupt { workbench, node });
        }
        Ok(())
    }

    /// "Pode seguir": a fila anda, e o que o "para tudo" parou volta a trabalhar.
    fn carry_on(&mut self, id: &DuoId, now: u64) -> Done {
        self.hold(id, false);
        let paused: Vec<(DuoId, String)> = self
            .steps(id)
            .filter(|(_, s)| s.paused)
            .map(|(t, s)| (t.id.clone(), s.id.clone()))
            .collect();
        for (task, step) in &paused {
            self.apply(id, task, step, Event::HandBack, now)?;
        }
        Ok(())
    }

    /// Parado por você, ele não abre bancada nova.
    pub(super) fn hold(&mut self, id: &DuoId, held: bool) {
        let Ok(duo) = self.duo_mut(id) else { return };
        if duo.profile.held != held {
            duo.profile.held = held;
            let profile = duo.profile.clone();
            self.out.write(Write::Profile(profile));
            self.out.touch();
        }
    }

    pub(super) fn is_held(&self, id: &DuoId) -> bool {
        self.duo(id).is_ok_and(|d| d.profile.held)
    }

    pub(super) fn line(&mut self, id: &DuoId, line: Line) {
        let Some(room) = self.rooms.get_mut(id) else {
            return;
        };
        room.add(line.clone());
        self.out.write(Write::Line(id.clone(), line));
        self.out.touch();
    }

    /// A fala na conversa e o aviso dela.
    pub(super) fn speak(&mut self, id: &DuoId, text: &str, card: Option<Card>, now: u64) {
        self.speak_with(id, text, card, None, now);
    }

    /// `heard` é o que o aviso diz quando a fala é só o cartão.
    pub(super) fn speak_with(
        &mut self,
        id: &DuoId,
        text: &str,
        card: Option<Card>,
        heard: Option<&str>,
        now: u64,
    ) {
        let spoken = Some(text.trim()).filter(|t| !t.is_empty());
        let words = spoken.or(heard).or(card.as_ref().map(notice::card_text));
        if let Some(words) = words {
            let waits = card.as_ref().is_some_and(notice::card_waits) || notice::asks(words);
            let about = card.as_ref().and_then(|c| self.subject(id, c));
            self.announce(id, about, words, waits);
        }
        self.write_line(id, text, card, now);
    }

    fn announce(&mut self, id: &DuoId, about: Option<String>, text: &str, waits: bool) {
        let Ok(duo) = self.duo(id) else { return };
        let name = duo.profile.name.clone();
        self.out.announce(Said {
            duo: id.clone(),
            name,
            about,
            text: text.to_owned(),
            waits,
        });
    }

    /// O nome do que o cartão mostra.
    fn subject(&self, id: &DuoId, card: &Card) -> Option<String> {
        match card {
            Card::Status | Card::Benches { .. } | Card::Memory { .. } => None,
            Card::Errand { errand } => {
                let mut errands = self.duo(id).ok()?.errands.iter();
                errands.find(|e| e.id == *errand).map(|e| e.bench.clone())
            }
            Card::Remove { name, .. } => Some(name.clone()),
            Card::Task { task }
            | Card::Bench { task }
            | Card::Delivery { task }
            | Card::Question { task }
            | Card::Stuck { task }
            | Card::Kept { task } => self.task(id, task).map(|t| t.title.clone()),
            Card::Routine { routine, .. } => self.routine(id, routine).map(|r| r.name.clone()),
        }
    }

    pub(super) fn write_line(&mut self, id: &DuoId, text: &str, card: Option<Card>, now: u64) {
        if text.trim().is_empty() && card.is_none() {
            return;
        }
        self.line(
            id,
            Line {
                at: now,
                by: Speaker::Duo,
                text: text.trim().to_owned(),
                card,
                photos: vec![],
            },
        );
    }

    /// `photos` são as que ele viu: é por elas que os números dele valem.
    pub(super) fn talked(&mut self, id: &DuoId, decision: Decision, photos: &[String], now: u64) {
        let mut cards = Vec::new();
        let mut refused = decision.broken;
        for action in decision.actions {
            match self.talk_action(id, action, photos, now) {
                Ok(card) => cards.extend(card),
                Err(why) => refused.push(why),
            }
        }
        let mut cards = cards.into_iter();
        self.speak(id, &decision.reply, cards.next(), now);
        for card in cards {
            self.speak(id, "", Some(card), now);
        }
        if !refused.is_empty() {
            let text = format!("Isto eu não consegui fazer: {}.", refused.join("; "));
            self.speak(id, &text, None, now);
        }
    }

    fn talk_action(
        &mut self,
        id: &DuoId,
        action: Action,
        photos: &[String],
        now: u64,
    ) -> Result<Option<Card>, String> {
        match action {
            Action::OpenTask {
                title,
                project,
                brief,
                items,
                photos: chosen,
                after,
                bench,
                apart,
            } => {
                let wanted = Wanted {
                    title: &title,
                    project: &project,
                    brief: &brief,
                    items: &items,
                    photos: self.pictured(id, photos, &chosen),
                    apart,
                    after: &after,
                    asked: None,
                };
                let task = match bench.as_deref().filter(|b| !b.trim().is_empty()) {
                    Some(bench) => self.request(id, bench, wanted, now)?,
                    None => self.open_task(id, wanted, now)?,
                };
                self.hold(id, false);
                Ok(Some(Card::Task { task }))
            }
            Action::OpenBench { title, project } => {
                let task = self.open_bench(id, &title, &project, now)?;
                self.hold(id, false);
                Ok(Some(Card::Task { task }))
            }
            Action::Adopt { bench } => {
                let task = self.adopt(id, &bench, now)?;
                Ok(Some(Card::Bench { task }))
            }
            Action::Routine(spoken) => {
                let form = spoken.form()?;
                // O mesmo nome é a mesma rotina: ela muda, e não se repete.
                let wanted = form.name.to_lowercase();
                let before = self
                    .duo(id)?
                    .routines
                    .iter()
                    .find(|r| r.name.to_lowercase() == wanted)
                    .map(|r| r.id.clone());
                let routine = self.save_routine(id, before.as_deref(), form, now)?;
                Ok(Some(Card::Routine {
                    routine,
                    suggests: false,
                }))
            }
            Action::DropRoutine { name } => {
                let wanted = name.trim().to_lowercase();
                let key = self
                    .duo(id)?
                    .routines
                    .iter()
                    .find(|r| r.id == wanted || r.name.to_lowercase() == wanted)
                    .map(|r| r.id.clone())
                    .ok_or_else(|| format!("não achei a rotina \"{name}\""))?;
                self.act_routine(id, &key, RoutineMove::Remove, now)?;
                Ok(None)
            }
            Action::Tell {
                text,
                task,
                bench,
                agent,
                photos: chosen,
            } => {
                let photos = self.pictured(id, photos, &chosen);
                let to = To {
                    task: task.as_deref(),
                    bench: bench.as_deref(),
                    agent: agent.as_deref(),
                };
                self.tell(id, &to, &text, photos, now)
            }
            Action::DropTask { task } => {
                let task = self.find_task(id, &task)?;
                self.act(id, &task, Move::Drop, now)?;
                Ok(None)
            }
            Action::Done { task } => self.finish(id, &task).map(|()| None),
            Action::SkipMerge { task } => {
                let task = self.task_named(id, &task)?.id.clone();
                self.skip_merge(id, &task, now).map(|()| None)
            }
            Action::BringMerge { task } => {
                let task = self.set_apart(id, &task)?;
                self.bring(id, &task, now).map(|()| None)
            }
            Action::OpenResult { task } => {
                self.open_result(id, task.as_deref(), now).map(|()| None)
            }
            Action::HideTask { task } => {
                let task = self.task_named(id, &task)?.id.clone();
                self.hide(id, &task, true).map(|()| None)
            }
            Action::Status => Ok(Some(Card::Status)),
            Action::Resume => {
                self.carry_on(id, now)?;
                Ok(None)
            }
            Action::Remember { text } => {
                let room = self.rooms.entry(id.clone()).or_default();
                let Some(fact) = room.remember(&text, now)? else {
                    return Ok(None);
                };
                let card = Card::Memory {
                    fact: fact.number,
                    text: fact.text.clone(),
                };
                self.save_facts(id);
                Ok(Some(card))
            }
            Action::Forget { fact } => {
                self.forget(id, fact, false)?;
                let found = self.rooms.get(id).and_then(|r| r.fact(fact));
                let text = found.map(|f| f.text.clone());
                Ok(text.map(|text| Card::Memory { fact, text }))
            }
            other => self.bench_action(id, other, now),
        }
    }

    /// Tira da memória ou, com `back`, põe de novo o que saiu.
    pub fn forget(&mut self, id: &DuoId, number: u32, back: bool) -> Done {
        let room = self.rooms.get_mut(id);
        room.ok_or_else(|| room::not_kept(number))?
            .forget(number, back)?;
        self.save_facts(id);
        Ok(())
    }

    fn save_facts(&mut self, id: &DuoId) {
        if let Some(room) = self.rooms.get(id) {
            let facts = room.facts.clone();
            self.out.write(Write::Facts(id.clone(), facts));
        }
        self.out.touch();
    }

    /// As fotos que ele escolheu pelo número. Sem escolher, vão as da sua
    /// última fala: melhor uma a mais que a bancada sem ver o que você mostrou.
    fn pictured(&self, id: &DuoId, seen: &[String], chosen: &[usize]) -> Vec<String> {
        let chosen: Vec<String> = chosen
            .iter()
            .filter_map(|n| seen.get(n.checked_sub(1)?).cloned())
            .collect();
        if !chosen.is_empty() {
            return chosen;
        }
        self.last_said(id)
            .map(|l| l.photos.clone())
            .unwrap_or_default()
    }

    pub(super) fn last_said(&self, id: &DuoId) -> Option<&Line> {
        self.rooms.get(id)?.last_said()
    }
}
