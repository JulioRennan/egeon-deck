//! Os recados que ele manda fora de tarefa e o que volta deles (D37). Nenhum
//! se perde: ou o agente responde, ou ele conta por que não veio resposta.

use super::super::bench;
use super::super::decider::{self, Action, Decision};
use super::super::errand::{Errand, ErrandState, KEPT, MAX_TURNS};
use super::super::look::Bench;
use super::super::model::DuoId;
use super::{Lane, Office, Order, WORK_CALLS, What, World, Write};

/// Parado por este tempo depois de ler, o agente não vai responder: alguém o
/// interrompeu, ou o turno acabou sem o app ver.
pub(super) const SILENCE_MS: u64 = 2 * 60 * 1000;

const STOPPED: &str = "você mandou parar tudo";

/// O que vai num recado.
#[derive(Debug, Default)]
pub(super) struct Note {
    pub text: String,
    pub photos: Vec<String>,
    /// Quantos já foram ao mesmo agente sem você falar no meio.
    pub turn: u32,
}

impl Office {
    /// Manda um recado a um agente. O que voltar chega em [`Office::stopped`].
    pub(super) fn send_errand(
        &mut self,
        id: &DuoId,
        bench: &Bench,
        node: &str,
        note: Note,
        now: u64,
    ) -> Result<u32, String> {
        if note.text.trim().is_empty() {
            return Err("o recado veio vazio".to_owned());
        }
        self.new_errand(id, bench, node, Some(note), now)
    }

    /// Acompanha o turno que já estava em curso, sem dizer nada ao agente.
    pub(super) fn follow(&mut self, id: &DuoId, bench: &Bench, node: &str, now: u64) {
        let _ = self.new_errand(id, bench, node, None, now);
    }

    fn new_errand(
        &mut self,
        id: &DuoId,
        bench: &Bench,
        node: &str,
        note: Option<Note>,
        now: u64,
    ) -> Result<u32, String> {
        let errands = &mut self.duo_mut(id)?.errands;
        let key = errands.iter().map(|e| e.id).max().unwrap_or(0) + 1;
        let state = if note.is_some() {
            ErrandState::Waiting
        } else {
            ErrandState::Working
        };
        let (text, photos, turn) = note.map_or((None, vec![], 0), |n| {
            (Some(n.text.trim().to_owned()), n.photos, n.turn)
        });
        errands.push(Errand {
            id: key,
            at: now,
            workbench: bench.id.clone(),
            bench: bench.name.clone(),
            node: node.to_owned(),
            state,
            text,
            photos,
            back: None,
            told: false,
            turn,
            sent: false,
            idle_since: None,
        });
        let extra = errands.len().saturating_sub(KEPT);
        errands.drain(..extra);
        self.save_errands(id);
        Ok(key)
    }

    pub(super) fn save_errands(&mut self, id: &DuoId) {
        if let Ok(duo) = self.duo(id) {
            let write = Write::Errands(id.clone(), duo.errands.clone());
            self.orders.push(Order::Write(write));
        }
        self.changed = true;
    }

    /// Há recado aberto para alguém desta bancada.
    pub(super) fn is_expected(&self, workbench: &str) -> bool {
        let errands = self.book.duos.iter().flat_map(|d| &d.errands);
        errands
            .into_iter()
            .any(|e| e.is_open() && e.workbench == workbench)
    }

    pub(super) fn errand_mut(&mut self, id: &DuoId, key: u32) -> Option<&mut Errand> {
        let errands = &mut self.duo_mut(id).ok()?.errands;
        errands.iter_mut().find(|e| e.id == key)
    }

    /// O primeiro para este agente que está neste ponto.
    fn errand_at(
        &self,
        workbench: &str,
        node: &str,
        wanted: impl Fn(&Errand) -> bool,
    ) -> Option<(DuoId, u32)> {
        self.book.duos.iter().find_map(|d| {
            let found = d
                .errands
                .iter()
                .find(|e| e.is_for(workbench, node) && wanted(e))?;
            Some((d.profile.id.clone(), found.id))
        })
    }

    /// Um por vez para cada agente: a resposta é a do recado que ele leu.
    pub(super) fn send_errands(&mut self, id: &DuoId) {
        let Ok(duo) = self.duo_mut(id) else { return };
        let mut busy: Vec<(String, String)> = Vec::new();
        let mut out = Vec::new();
        for errand in duo.errands.iter_mut().filter(|e| e.is_open()) {
            let who = (errand.workbench.clone(), errand.node.clone());
            if busy.contains(&who) {
                continue;
            }
            busy.push(who);
            if errand.state == ErrandState::Working || errand.sent {
                continue;
            }
            errand.sent = true;
            out.push(Order::Send {
                duo: id.clone(),
                workbench: errand.workbench.clone(),
                node: errand.node.clone(),
                text: bench::aside(errand.text.as_deref().unwrap_or_default()),
                photos: errand.photos.clone(),
            });
        }
        self.orders.append(&mut out);
    }

    /// O terminal ainda não estava pronto: sai de novo no próximo tique.
    pub(super) fn errand_unsent(&mut self, workbench: &str, node: &str) {
        let waiting = |e: &Errand| e.state == ErrandState::Waiting && e.sent;
        if let Some((id, key)) = self.errand_at(workbench, node, waiting)
            && let Some(errand) = self.errand_mut(&id, key)
        {
            errand.sent = false;
        }
    }

    /// O agente começou um turno. `queued` é o que ainda está na fila dele: se
    /// o recado está lá, o turno é de outra coisa.
    pub(super) fn errand_read(&mut self, workbench: &str, node: &str, queued: &[String]) {
        let read = |e: &Errand| {
            let text = bench::aside(e.text.as_deref().unwrap_or_default());
            e.state == ErrandState::Waiting && e.sent && !super::is_queued(queued, &text)
        };
        if let Some((id, key)) = self.errand_at(workbench, node, read)
            && let Some(errand) = self.errand_mut(&id, key)
        {
            errand.state = ErrandState::Working;
            errand.idle_since = None;
            self.save_errands(&id);
        }
    }

    /// O agente fechou o turno em que leu o recado. `false` quando não havia
    /// nenhum.
    pub(super) fn errand_back(
        &mut self,
        workbench: &str,
        node: &str,
        said: &str,
        now: u64,
    ) -> bool {
        let working = |e: &Errand| e.state == ErrandState::Working;
        let Some((id, key)) = self.errand_at(workbench, node, working) else {
            return false;
        };
        // Destes quem conta no que deu é o app, e não o modelo.
        let known = self.landing_back(&id, key) || self.result_back(&id, key, said, now);
        if let Some(errand) = self.errand_mut(&id, key) {
            errand.state = ErrandState::Back;
            errand.back = Some(said.trim().to_owned());
            errand.told |= known;
        }
        self.save_errands(&id);
        true
    }

    /// Os que não vão voltar: a bancada saiu, ou o agente parou sem o app ver.
    pub(super) fn watch_errands(&mut self, id: &DuoId, now: u64, world: &World) {
        let Ok(duo) = self.book.duo_mut(id) else {
            return;
        };
        let mut lost: Vec<(u32, &'static str)> = Vec::new();
        for errand in duo.errands.iter_mut().filter(|e| e.is_open()) {
            if !world.benches.contains(&errand.workbench) {
                lost.push((errand.id, "a bancada foi removida"));
                continue;
            }
            let Some(bench) = self.scene.iter().find(|b| b.id == errand.workbench) else {
                continue;
            };
            let Some(agent) = bench.agent(&errand.node) else {
                lost.push((errand.id, "esse agente não está mais nela"));
                continue;
            };
            if errand.state != ErrandState::Working || agent.is_busy() {
                errand.idle_since = None;
                continue;
            }
            let since = *errand.idle_since.get_or_insert(now);
            if now.saturating_sub(since) >= SILENCE_MS {
                lost.push((errand.id, "o agente parou sem responder"));
            }
        }
        for (key, why) in lost {
            self.errand_lost(id, key, why, now);
        }
    }

    fn errand_lost(&mut self, id: &DuoId, key: u32, why: &str, now: u64) {
        let Some(errand) = self.errand_mut(id, key) else {
            return;
        };
        errand.state = ErrandState::Lost;
        errand.back = Some(why.to_owned());
        errand.told = true;
        let text = format!("\"{}\" não respondeu: {why}.", errand.bench);
        // Quem só acompanhava não esperava resposta nenhuma.
        let asked = errand.text.is_some();
        self.save_errands(id);
        self.landing_lost(id, key, why);
        if asked && !self.result_lost(id, key, why, now) {
            self.speak(id, &text, None, now);
        }
    }

    /// "Para tudo" (D26): o que está na fila sai dela, e quem lia para.
    pub(super) fn cut_errands(&mut self, id: &DuoId) {
        let Ok(duo) = self.duo_mut(id) else { return };
        let mut out = Vec::new();
        let mut cut = Vec::new();
        for errand in duo.errands.iter_mut().filter(|e| e.is_open()) {
            cut.push(errand.id);
            let (workbench, node) = (errand.workbench.clone(), errand.node.clone());
            out.push(match (&errand.text, errand.state) {
                (Some(text), ErrandState::Waiting) => Order::Withdraw {
                    duo: id.clone(),
                    workbench,
                    node,
                    text: bench::aside(text),
                },
                _ => Order::Interrupt {
                    workbench,
                    node: Some(node),
                },
            });
            errand.state = ErrandState::Lost;
            errand.back = Some(STOPPED.to_owned());
            errand.told = true;
        }
        if !out.is_empty() {
            self.orders.append(&mut out);
            self.save_errands(id);
        }
        for key in cut {
            self.landing_lost(id, key, STOPPED);
        }
    }

    // ── O que voltou ───────────────────────────────────────────────────────

    pub(super) fn ask_errands(&mut self, id: &DuoId) {
        let Ok(duo) = self.duo(id) else { return };
        let asked: Vec<u32> = self
            .calls
            .values()
            .filter(|c| c.duo == *id)
            .filter_map(|c| match c.what {
                What::Errand { errand, .. } => Some(errand),
                _ => None,
            })
            .collect();
        let (facts, lines) = self
            .rooms
            .get(id)
            .map_or((&[][..], &[][..]), |r| (&r.facts[..], &r.lines[..]));
        let projects = self.projects_of(&duo.profile);
        let next: Vec<_> = duo
            .errands
            .iter()
            .filter(|e| e.state == ErrandState::Back && !e.told && !asked.contains(&e.id))
            .take(WORK_CALLS.saturating_sub(self.work_calls(id)))
            .map(|e| {
                let request = decider::errand(duo, &projects, e, facts, lines);
                let retried = self.retried.contains(&(id.clone(), e.id));
                let errand = e.id;
                (What::Errand { errand, retried }, request)
            })
            .collect();
        for (what, request) in next {
            self.call(id, Lane::Work, what, request);
        }
    }

    pub(super) fn errand_answered(
        &mut self,
        id: &DuoId,
        key: u32,
        retried: bool,
        decision: Result<Decision, String>,
        now: u64,
    ) {
        let done = decision.and_then(|d| self.errand_decided(id, key, d, now));
        if let Err(why) = done {
            if !retried && !super::is_limit(&why) {
                self.retried.insert((id.clone(), key));
                return;
            }
            // Sem o modelo, o que voltou ainda vale: vai como veio.
            let Some(errand) = self.errand_mut(id, key) else {
                return;
            };
            let said = errand.back.clone().unwrap_or_default();
            let said: String = said.chars().take(1_200).collect();
            let text = format!("\"{}\" respondeu:\n\n{said}", errand.bench);
            self.told(id, key, &text, now);
        }
        self.retried.remove(&(id.clone(), key));
    }

    fn told(&mut self, id: &DuoId, key: u32, text: &str, now: u64) {
        if let Some(errand) = self.errand_mut(id, key) {
            errand.told = true;
        }
        self.save_errands(id);
        self.speak(id, text, None, now);
    }

    fn errand_decided(
        &mut self,
        id: &DuoId,
        key: u32,
        decision: Decision,
        now: u64,
    ) -> Result<(), String> {
        let errand = self.errand_mut(id, key).ok_or("o recado sumiu")?.clone();
        for action in decision.actions {
            let Action::Tell { text, .. } = action else {
                continue;
            };
            if errand.turn + 1 >= MAX_TURNS {
                return Err("já foram recados demais: conte à pessoa".to_owned());
            }
            let bench = self
                .scene
                .iter()
                .find(|b| b.id == errand.workbench)
                .cloned()
                .ok_or("a bancada foi removida")?;
            let note = Note {
                text,
                photos: vec![],
                turn: errand.turn + 1,
            };
            let next = self.send_errand(id, &bench, &errand.node, note, now)?;
            self.landing_goes_on(id, key, next);
            self.told(id, key, &decision.reply, now);
            return Ok(());
        }
        if decision.reply.is_empty() {
            return Err("ele não contou o que voltou".to_owned());
        }
        self.told(id, key, &decision.reply, now);
        Ok(())
    }
}
