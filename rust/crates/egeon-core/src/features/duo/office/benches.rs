//! As bancadas que já existem: quais ele alcança, deixá-las com ele, tê-las em
//! espera e pedir algo a elas (D34, D35 e D36).

use std::collections::BTreeMap;

use super::super::bench;
use super::super::look::{Agent, Bench};
use super::super::model::{Bond, Cast, DuoId, Item, Role, Site, Step, StepState, Task};
use super::super::step::Event;
use super::super::talk::Card;
use super::errands::Note;
use super::{Done, Office, Order, Wanted, slug};
use crate::features::activity::model::Activity;
use crate::features::workbench::model::fold;
use crate::protocol::duo::DuoPause;

/// Entre um turno e outro a bancada fica quieta por um instante, e isso não é
/// estar parada.
const QUIET_MS: u64 = 5_000;

impl Office {
    /// As bancadas do app, como estão agora.
    pub fn set_benches(&mut self, benches: Vec<Bench>) {
        // A tela mostra quem trabalha em cada uma.
        self.changed |= !self.book.duos.is_empty() && self.scene != benches;
        self.scene = benches;
    }

    /// O que segura a bancada em que devia haver alguém trabalhando.
    pub fn pause_of(&self, workbench: &str) -> Option<DuoPause> {
        self.pauses.get(workbench).copied()
    }

    /// Quem trabalha se vê pelos terminais, e não pelo que a bancada disse por
    /// último: com todos parados, nenhum item está em andamento.
    pub(super) fn note_pauses(&mut self, now: u64) {
        let steps = self.book.duos.iter().flat_map(|d| &d.tasks);
        let steps = steps
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| &t.steps)
            .filter(|s| s.is_moving() && s.state.is_making());
        let mut quiet = BTreeMap::new();
        let mut pauses = BTreeMap::new();
        for step in steps {
            let Some(id) = &step.workbench else { continue };
            let Some(bench) = self.scene.iter().find(|b| b.id == *id) else {
                continue;
            };
            if bench.agents.iter().any(Agent::is_working) {
                continue;
            }
            let since = self.quiet.get(id).copied().unwrap_or(now);
            quiet.insert(id.clone(), since);
            if now.saturating_sub(since) < QUIET_MS {
                continue;
            }
            let any =
                |wanted: fn(&Activity) -> bool| bench.agents.iter().any(|a| wanted(&a.activity));
            let why = if step.wake.is_some() {
                DuoPause::Deciding
            } else if any(|a| matches!(a, Activity::Failed(_) | Activity::Retrying { .. })) {
                DuoPause::Failed
            } else if !bench.asks.is_empty() || any(|a| *a == Activity::Asking) {
                DuoPause::Asking
            } else {
                DuoPause::Stopped
            };
            pauses.insert(id.clone(), why);
        }
        self.quiet = quiet;
        self.changed |= self.pauses != pauses;
        self.pauses = pauses;
    }

    /// As dos projetos dele, sejam suas ou de um Duo.
    pub fn reach(&self, id: &DuoId) -> Vec<&Bench> {
        let Ok(duo) = self.duo(id) else {
            return vec![];
        };
        let mine = self.projects_of(&duo.profile);
        self.scene
            .iter()
            .filter(|b| mine.iter().any(|p| p.id == b.project))
            .collect()
    }

    /// Pelo id, pelo nome ou pela tarefa que está nela, como o modelo a chamou.
    pub(super) fn bench_named(&self, id: &DuoId, wanted: &str) -> Result<Bench, String> {
        let name = fold(wanted.trim());
        let reach = self.reach(id);
        let named = |b: &&&Bench| b.id == wanted || fold(&b.name) == name;
        if let Some(bench) = reach.iter().find(named) {
            return Ok((*bench).clone());
        }
        let task = self.find_task(id, wanted).ok();
        let site = task
            .and_then(|t| self.task(id, &t)?.site.as_ref())
            .and_then(|s| reach.iter().find(|b| b.id == s.workbench));
        site.map(|b| (*b).clone()).ok_or_else(|| {
            format!(
                "não achei a bancada \"{}\" nos meus projetos",
                wanted.trim()
            )
        })
    }

    /// Você deixou uma bancada com ele. Nada nela para nem recomeça: a que
    /// trabalha segue, e quando parar ele conta no que deu.
    pub fn adopt(&mut self, id: &DuoId, workbench: &str, now: u64) -> Result<DuoId, String> {
        self.duo(id)?;
        let bench = self.bench_named(id, workbench)?;
        if let Some((_, task, _)) = self.book.held(&bench.id) {
            return Err(format!(
                "\"{}\" já está com um Duo, na tarefa \"{}\"",
                bench.name, task.title
            ));
        }
        let cast = bench
            .cast()
            .ok_or_else(|| format!("\"{}\" não tem nenhum agente", bench.name))?;
        let lead = cast.maestro.clone();
        let busy = bench.agent(&lead).is_some_and(|a| a.is_busy());
        let task = self.new_task(id, &bench.name, "", vec![], &bench.project, now)?;
        self.book
            .park(id, &task, "1", &bench.id, now)
            .map_err(|e| e.to_string())?;
        if let Some(found) = self.task_mut(id, &task) {
            found.bond = Bond::Adopted;
            found.site = Some(Site {
                workbench: bench.id.clone(),
                branch: String::new(),
                base: String::new(),
                places: vec![],
                cast,
            });
        }
        if busy {
            self.follow(id, &bench, &lead, now);
        }
        self.log(id, &task, "Bancada deixada com o Duo", now);
        self.save(id, &task);
        Ok(task)
    }

    /// Pelo menu da bancada: aqui quem conta o que houve é o core.
    pub fn adopt_here(&mut self, id: &DuoId, workbench: &str, now: u64) -> Done {
        let task = self.adopt(id, workbench, now)?;
        let name = self.task(id, &task).map(|t| t.title.clone());
        let text = format!(
            "Agora eu cuido de \"{}\". {}",
            name.unwrap_or_default(),
            if self.is_expected(workbench) {
                "Ela está trabalhando; quando parar, eu conto no que deu."
            } else {
                "Ela fica em espera até você pedir algo."
            }
        );
        self.speak(id, &text, Some(Card::Bench { task }), now);
        Ok(())
    }

    /// Abre uma bancada nova e a deixa em espera.
    pub(super) fn open_bench(
        &mut self,
        id: &DuoId,
        title: &str,
        project: &str,
        now: u64,
    ) -> Result<DuoId, String> {
        let project = self.project_named(id, project)?;
        let task = self.new_task(id, title, "", vec![], &project, now)?;
        if let Some(found) = self.task_mut(id, &task) {
            found.bond = Bond::Standing;
        }
        self.log(id, &task, "Bancada pedida, para ficar em espera", now);
        self.save(id, &task);
        Ok(task)
    }

    /// Um pedido para uma bancada que já existe. A sua passa a ser dele: quem
    /// pediu foi você.
    pub(super) fn request(
        &mut self,
        id: &DuoId,
        bench: &str,
        wanted: Wanted<'_>,
        now: u64,
    ) -> Result<DuoId, String> {
        if wanted.items.iter().all(|i| i.trim().is_empty()) {
            return Err("o pedido veio sem o que conferir".to_owned());
        }
        let after = super::pending_among(self.duo(id)?, wanted.after)?;
        let bench = self.bench_named(id, bench)?;
        let held = self
            .book
            .held(&bench.id)
            .map(|(duo, task, _)| (duo.clone(), task.id.clone()));
        let task = match held {
            Some((duo, _)) if duo != *id => {
                return Err(format!("\"{}\" está com outro Duo", bench.name));
            }
            Some((_, task)) => task,
            None => self.adopt(id, &bench.id, now)?,
        };
        let current = self.step(id, &task, "1").ok_or("a tarefa sumiu")?;
        let first: usize = super::next_item(current).parse().unwrap_or(1);
        let fresh = matches!(current.state, StepState::Standby);
        let items = super::items_of(wanted.items)
            .enumerate()
            .map(|(i, text)| ((first + i).to_string(), text))
            .collect();
        self.apply(id, &task, "1", Event::Request { items }, now)?;
        let said = self.asked(id, wanted.asked, wanted.title);
        let brief = wanted.brief.trim();
        let Some(found) = self.task_mut(id, &task) else {
            return Err("a tarefa sumiu".to_owned());
        };
        found.merge_error = None;
        found.photos.extend(wanted.photos.iter().cloned());
        found.after.extend(after);
        if fresh {
            super::short(wanted.title).clone_into(&mut found.title);
            found.request = said;
            brief.clone_into(&mut found.brief);
        } else {
            found.request = format!("{}\n{said}", found.request);
            if !brief.is_empty() {
                found.brief = format!("{}\n\n{brief}", found.brief);
            }
        }
        let text = found
            .step("1")
            .ok()
            .filter(|s| s.state.is_active())
            .map(|s| {
                bench::more(
                    found,
                    s,
                    if brief.is_empty() {
                        wanted.title
                    } else {
                        brief
                    },
                )
            });
        if let Some(text) = text {
            self.letter_with(id, &task, "1", Role::Maestro, &text, wanted.photos);
        }
        self.log(id, &task, format!("Pedido: {}", wanted.title.trim()), now);
        self.save(id, &task);
        Ok(task)
    }

    /// O pedido acabou, e a bancada continua com ele: volta a esperar.
    /// `approved` é o título do que você acabou de aprovar.
    pub(super) fn stand_by(
        &mut self,
        id: &DuoId,
        old: &DuoId,
        approved: Option<&str>,
        now: u64,
    ) -> Option<()> {
        let old = self.task(id, old).filter(|t| t.bond.stays())?;
        let (bond, project, site) = (old.bond, old.project.clone(), old.site.clone()?);
        let bench = self.scene.iter().find(|b| b.id == site.workbench).cloned();
        let name = bench.as_ref().map(|b| b.name.clone());
        let name = name.unwrap_or_else(|| old.title.clone());
        let task = self.new_task(id, &name, "", vec![], &project, now).ok()?;
        self.book.park(id, &task, "1", &site.workbench, now).ok()?;
        let commit = approved.filter(|_| site.in_place()).map(bench::commit);
        let lead = site.cast.maestro.clone();
        let found = self.task_mut(id, &task)?;
        found.bond = bond;
        found.site = Some(site);
        self.save(id, &task);
        if let (Some(text), Some(bench)) = (commit, bench) {
            let note = Note {
                text,
                ..Note::default()
            };
            let _ = self.send_errand(id, &bench, &lead, note, now);
        }
        Some(())
    }

    /// A bancada em espera que você removeu sai da lista dele, sem aviso.
    pub(super) fn close_standby(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        if let Some(found) = self.task_mut(id, task) {
            let _ = found.abandon(now);
        }
        self.log(id, task, "A bancada em espera foi removida", now);
        self.save(id, task);
    }

    /// Volta à bancada que já existe: a branch e os agentes dela podem ter
    /// mudado, e o git se olha fora do ator.
    pub(super) fn survey(&mut self, id: &DuoId, task: &Task) -> Option<Order> {
        let mut site = task.site.clone()?;
        let bench = self.scene.iter().find(|b| b.id == site.workbench)?;
        site.cast = bench.cast().unwrap_or_default();
        Some(Order::Survey {
            duo: id.clone(),
            task: task.id.clone(),
            project: task.project.clone(),
            site,
        })
    }

    pub(super) fn project_named(&self, id: &DuoId, wanted: &str) -> Result<String, String> {
        let name = wanted.trim().to_lowercase();
        self.projects_of(&self.duo(id)?.profile)
            .iter()
            .find(|p| p.id.to_lowercase() == name || p.name.to_lowercase() == name)
            .map(|p| p.id.clone())
            .ok_or_else(|| format!("o projeto \"{wanted}\" não é dos meus"))
    }

    /// Cria a tarefa, ainda sem gravar: quem chama completa o que falta.
    pub(super) fn new_task(
        &mut self,
        id: &DuoId,
        title: &str,
        request: &str,
        items: Vec<Item>,
        project: &str,
        now: u64,
    ) -> Result<DuoId, String> {
        let title = super::short(title);
        if title.is_empty() {
            return Err("a tarefa veio sem título".to_owned());
        }
        self.duo(id)?;
        // O nome dela é o da branch, e dois Duos podem estar no mesmo servidor.
        let tasks = || self.book.duos.iter().flat_map(|d| &d.tasks);
        let taken = |key: &str| tasks().any(|t| t.id.as_str() == key);
        let key = crate::features::json_file::free_key(&slug(&title), taken);
        let key = DuoId::new(&key).map_err(|e| e.to_string())?;
        let step = Step::new("1", &title, &[], items, now);
        let mut task =
            Task::new(key.clone(), &title, request, vec![step], now).map_err(|e| e.to_string())?;
        project.clone_into(&mut task.project);
        self.duo_mut(id)?.tasks.push(task);
        Ok(key)
    }

    /// Quem faz e quem confere numa bancada dele, também na tarefa que acabou
    /// de ser encerrada: ainda há recado a tirar da fila de lá.
    pub fn cast(&self, workbench: &str) -> Cast {
        let tasks = self.book.duos.iter().flat_map(|d| d.tasks.iter().rev());
        tasks
            .filter_map(|t| t.site.as_ref())
            .find(|s| s.workbench == workbench)
            .map_or_else(Cast::default, |s| s.cast.clone())
    }

    /// A bancada não tem como seguir, e o motivo não veio dela.
    pub fn broke(&mut self, workbench: &str, why: String, now: u64) {
        if let Some((id, task, step)) = self.holder(workbench) {
            let _ = self.apply(&id, &task, &step, Event::Block { why }, now);
        }
    }
}
