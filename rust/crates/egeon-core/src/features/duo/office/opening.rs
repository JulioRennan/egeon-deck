//! Tarefa nova e a bancada dela: criar, esperar a vez e abrir.

use super::super::bench;
use super::super::book::{Duo, Wait};
use super::super::model::{Apart, Author, Bond, DuoId, Item, Outcome, Role, Site, StepState, Task};
use super::super::talk::Card;
use super::{Office, Order, World, short};

pub(super) const MAX_ITEMS: usize = 12;

/// Uma tarefa nova, como o modelo a pediu.
pub(super) struct Wanted<'a> {
    pub title: &'a str,
    pub project: &'a str,
    pub brief: &'a str,
    pub items: &'a [String],
    pub photos: Vec<String>,
    /// Plano, pesquisa, design ou protótipo: não vai para a principal (D50).
    pub apart: bool,
    /// As tarefas de cujo resultado ela precisa.
    pub after: &'a [String],
    /// O pedido da rotina que a abriu; sem ele, o pedido é a sua última fala.
    pub asked: Option<&'a str>,
}

impl Office {
    pub(super) fn open_task(
        &mut self,
        id: &DuoId,
        wanted: Wanted<'_>,
        now: u64,
    ) -> Result<DuoId, String> {
        let Wanted {
            title,
            project,
            brief,
            items,
            photos,
            apart,
            after,
            asked,
        } = wanted;
        let after = pending_among(self.duo(id)?, after)?;
        let project = self.project_named(id, project)?;
        let items: Vec<Item> = items_of(items)
            .enumerate()
            .map(|(i, text)| Item::new(&(i + 1).to_string(), &text, Author::Duo))
            .collect();
        if items.is_empty() {
            return Err("a tarefa veio sem o que conferir".to_owned());
        }
        let request = self.asked(id, asked, title);
        let key = self.new_task(id, title, &request, items, &project, now)?;
        if let Some(task) = self.task_mut(id, &key) {
            brief.trim().clone_into(&mut task.brief);
            task.photos = photos;
            task.apart = apart.then_some(Apart::Duo);
            task.after = after;
        }
        self.log(id, &key, format!("Tarefa aberta: {}", short(title)), now);
        self.save(id, &key);
        Ok(key)
    }

    /// O pedido com as palavras de quem pediu: a rotina, ou a sua última fala.
    pub(super) fn asked(&self, id: &DuoId, routine: Option<&str>, title: &str) -> String {
        let said = || self.last_said(id).map(|l| l.text.clone());
        routine
            .map(str::to_owned)
            .or_else(said)
            .filter(|t| !t.is_empty())
            .unwrap_or_else(|| short(title))
    }

    pub fn is_opening(&self, task: &DuoId) -> bool {
        self.opening.contains(task)
    }

    /// A tarefa está pronta para começar: abre, se nada a segura (D31).
    pub(super) fn next_up(
        &mut self,
        id: &DuoId,
        task_id: &DuoId,
        step: &str,
        world: &World,
        now: u64,
    ) {
        let Ok(duo) = self.duo(id) else { return };
        let Some(task) = duo.tasks.iter().find(|t| t.id == *task_id) else {
            return;
        };
        if let Some(lost) = duo.lost_dependency(task) {
            let why = format!(
                "Ela precisava de \"{}\", que foi encerrada sem entrar na principal. \"Tentar de \
                 novo\" começa assim mesmo.",
                lost.title
            );
            return self.block_queued(id, task_id, step, why, now);
        }
        // Uma abre por vez: criar a worktree trava o repositório, e a vaga só
        // conta depois de aberta.
        if duo.wait_of(task).is_none() && self.opening.is_empty() {
            self.open(id, task_id, world, now);
        }
    }

    /// Por que a tarefa ainda não começou, para a tela e para o modelo.
    pub fn wait_of(&self, duo: &Duo, task: &Task) -> Option<Wait> {
        duo.wait_of(task).filter(|_| !self.is_opening(&task.id))
    }

    pub(super) fn open(&mut self, id: &DuoId, task_id: &DuoId, world: &World, now: u64) {
        let Some(task) = self.task(id, task_id) else {
            return;
        };
        // "Tentar de novo" volta para a mesma bancada, com o que já foi feito.
        if let Some(site) = task
            .site
            .clone()
            .filter(|s| world.benches.contains(&s.workbench))
        {
            let task = task.clone();
            if task.bond.stays()
                && let Some(order) = self.survey(id, &task)
            {
                self.opening.insert(task_id.clone());
                self.out.push(order);
                self.out.touch();
                return;
            }
            return self.opened(id, task_id, Ok(site), now);
        }
        // A bancada foi removida, mas a branch guarda o que já foi feito. A que
        // trabalhava direto na pasta do projeto não tinha branch: começa outra.
        let gone = task.site.is_some();
        let before = task
            .site
            .as_ref()
            .filter(|s| !s.in_place() && !s.branch.is_empty())
            .map(|s| s.branch.clone());
        let again = before.is_some();
        let order = Order::Open {
            duo: id.clone(),
            task: task_id.clone(),
            project: task.project.clone(),
            again,
            branch: before.unwrap_or_else(|| format!("duo/{}", task_id.as_str())),
            name: task.title.clone(),
        };
        // A nova é da tarefa, e não a que você tinha deixado com ele.
        if gone && let Some(task) = self.task_mut(id, task_id) {
            task.bond = Bond::Task;
            if !again {
                task.site = None;
            }
        }
        self.opening.insert(task_id.clone());
        self.out.push(order);
        self.out.touch();
    }

    pub fn opened(&mut self, id: &DuoId, task: &DuoId, site: Result<Site, String>, now: u64) {
        self.opening.remove(task);
        self.out.touch();
        if self
            .task(id, task)
            .is_some_and(|t| t.outcome == Some(Outcome::Done))
        {
            return self.bench_back(id, task, site, now);
        }
        let Some(step) = self
            .task(id, task)
            .filter(|t| t.outcome.is_none())
            .and_then(|t| t.steps.iter().find(|s| s.state == StepState::Queued))
            .map(|s| s.id.clone())
        else {
            return;
        };
        let site = match site {
            Ok(site) => site,
            Err(why) => {
                let why = format!("Não consegui abrir a bancada: {why}");
                return self.block_queued(id, task, &step, why, now);
            }
        };
        let (known, idle) = self
            .task(id, task)
            .map_or((false, false), |t| (t.site.is_some(), t.is_idle()));
        // Você mandou parar enquanto ela abria: fica pronta, esperando.
        if self.is_held(id) {
            if let Some(task) = self.task_mut(id, task) {
                task.site = Some(site);
            }
            return self.save(id, task);
        }
        let bench = site.workbench.as_str();
        let started = if idle {
            self.book.park(id, task, &step, bench, now)
        } else {
            self.book.start(id, task, &step, bench, now)
        };
        if let Err(error) = started {
            let why = format!("Não consegui abrir a bancada: {error}");
            return self.block_queued(id, task, &step, why, now);
        }
        if let Some(task) = self.task_mut(id, task) {
            task.site = Some(site);
        }
        let brief = self
            .duo(id)
            .ok()
            .zip(self.task(id, task).filter(|_| !idle))
            .and_then(|(duo, t)| {
                let near: Vec<&Task> = duo
                    .tasks
                    .iter()
                    .filter(|o| t.after.contains(&o.id))
                    .collect();
                let text = bench::brief(&duo.profile, t, t.step(&step).ok()?, &near);
                Some((text, t.photos.clone()))
            });
        if let Some((brief, photos)) = brief {
            self.letter_with(id, task, &step, Role::Maestro, &brief, photos);
        }
        if !known {
            let card = Card::Bench { task: task.clone() };
            self.speak(id, "", Some(card), now);
        }
        let logged = if idle {
            "Bancada aberta, em espera"
        } else {
            "Bancada começou o pedido"
        };
        self.log(id, task, logged, now);
        self.save(id, task);
    }

    /// A etapa nem começou, então o bloqueio não passa pelos acontecimentos de
    /// quem já trabalha.
    fn block_queued(&mut self, id: &DuoId, task: &DuoId, step: &str, why: String, now: u64) {
        if let Some(step) = self.step_mut(id, task, step) {
            step.state = StepState::Blocked;
            step.blocked_by = Some(why.clone());
        }
        self.save(id, task);
        let card = Card::Stuck { task: task.clone() };
        self.speak_with(id, "", Some(card), Some(&why), now);
        self.log(id, task, format!("Impedida: {why}"), now);
    }
}

/// As tarefas de que a nova depende, pelo id ou pelo título. A que já entrou na
/// principal não conta; a que ficou fora dela não segura, mas a bancada precisa
/// saber onde está o que ela fez.
pub(super) fn pending_among(duo: &Duo, wanted: &[String]) -> Result<Vec<DuoId>, String> {
    let mut found = Vec::new();
    for name in wanted.iter().map(|w| w.trim()).filter(|w| !w.is_empty()) {
        let lower = name.to_lowercase();
        let task = duo
            .tasks
            .iter()
            .rev()
            .find(|t| t.id.as_str() == lower || t.title.to_lowercase() == lower)
            .ok_or_else(|| format!("não achei a tarefa \"{name}\", de que a nova depende"))?;
        let counts = matches!(task.outcome, None | Some(Outcome::Done));
        if counts && !found.contains(&task.id) {
            found.push(task.id.clone());
        }
    }
    Ok(found)
}

/// Os resultados de um pedido, limpos e até o teto.
pub(super) fn items_of(raw: &[String]) -> impl Iterator<Item = String> {
    raw.iter()
        .map(|t| t.trim())
        .filter(|t| !t.is_empty())
        .take(MAX_ITEMS)
        .map(str::to_owned)
}
