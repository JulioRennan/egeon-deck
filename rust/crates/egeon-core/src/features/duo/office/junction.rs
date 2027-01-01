//! A junção: cada tarefa entra na principal com o seu sim, uma por vez, e as
//! que ficaram trazem o que entrou e são conferidas de novo (D32).

use super::super::git::Refused;
use super::super::model::{DuoId, Landing, Place, Site, StepState, Task};
use super::super::step::{ELSEWHERE, Event};
use super::super::task::Status;
use super::{Done, Office, Work};

impl Office {
    /// O que o merge precisa: onde, o commit que foi aceito e o título.
    pub fn mergeable(&self, id: &DuoId, task: &DuoId) -> Result<(Work, String, String), String> {
        let task = self.task(id, task).ok_or("tarefa desconhecida")?;
        if task.status() != Status::Ready {
            return Err("a tarefa ainda não está pronta para o merge".to_owned());
        }
        let commit = task.accepted().ok_or("a tarefa não tem entrega")?;
        let work = self.work_of(id, task).ok_or("a tarefa não tem bancada")?;
        if let Some(other) = self.landing_beside(&work.site) {
            return Err(if other.id == task.id {
                "a bancada já está levando esta para a principal".to_owned()
            } else {
                format!(
                    "\"{}\" está entrando agora. Quando ela entrar, eu confiro esta de novo e peço \
                     o seu sim",
                    other.title
                )
            });
        }
        Ok((work, commit.to_owned(), task.title.clone()))
    }

    /// A que uma bancada está levando agora para a principal de um destes
    /// repositórios: a próxima só entra depois dela (D32).
    fn landing_beside(&self, site: &Site) -> Option<&Task> {
        let going = |t: &&Task| t.landing.as_ref().is_some_and(Landing::is_going);
        let shares = |t: &&Task| {
            let theirs = t.site.iter().flat_map(|s| &s.places);
            theirs
                .into_iter()
                .any(|t| site.places.iter().any(|p| p.root == t.root))
        };
        let tasks = self.book.duos.iter().flat_map(|d| &d.tasks);
        tasks
            .filter(|t| t.outcome.is_none())
            .filter(going)
            .find(shares)
    }

    /// Entrou na principal, com o seu sim.
    pub(super) fn merged(&mut self, id: &DuoId, task: &DuoId, now: u64) -> Done {
        self.approved(id, task, now);
        let found = self.task_mut(id, task).ok_or("tarefa desconhecida")?;
        found.merged(now).map_err(|e| e.to_string())?;
        self.closed(id, task, now);
        Ok(())
    }

    /// O git mostrou que ela já está na principal, por aqui ou por fora.
    pub fn entered(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        self.cut_bench(id, task);
        self.landing_done(id, task);
        let done = self.task_mut(id, task).map(|t| t.entered(now));
        if done.is_some_and(|d| d.is_ok()) {
            self.closed(id, task, now);
        }
        self.pump(now);
    }

    /// Ela acabou: conta a você, e quem sai da mesma principal fica para trás.
    fn closed(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        let Some(found) = self.task(id, task) else {
            return;
        };
        let (title, base) = (found.title.clone(), found.base().to_owned());
        let places = found.site.clone().map(|s| s.places).unwrap_or_default();
        let in_place = found.site.as_ref().is_some_and(Site::in_place);
        let stays = found.bond.stays();
        let to_commit = in_place && found.changed_files();
        let progress = found.progress();
        if !in_place {
            self.log(id, task, format!("Entrou na {base}"), now);
        }
        let leaves = self.dismiss_bench(id, task);
        self.save(id, task);
        self.compared.remove(&(id.clone(), task.clone()));
        self.stand_by(id, task, to_commit.then_some(title.as_str()), now);
        if in_place {
            let text = if to_commit {
                format!(
                    "\"{title}\" aprovada. Mandei a bancada fazer o commit na pasta do projeto; \
                     quando ela acabar, eu conto."
                )
            } else {
                format!("\"{title}\" aprovada. Tarefa concluída.")
            };
            return self.speak(id, &text, None, now);
        }
        let updating = self.left_behind(id, &title, &places, now);
        let after = match updating.as_slice() {
            [] => String::new(),
            [one] => format!(
                " \"{one}\", que também estava pronta, está trazendo isso; eu confiro de novo e \
                 peço o seu sim."
            ),
            many => format!(
                " Estas também estavam prontas e estão trazendo isso: \"{}\". Eu confiro de novo e \
                 peço o seu sim para cada uma.",
                many.join("\", \"")
            ),
        };
        let waits = if stays {
            " A bancada volta a esperar um pedido."
        } else if leaves {
            " Apago a bancada dela se não sobrou nada lá; o registro fica em Tarefas."
        } else {
            ""
        };
        let unseen = match progress.total - progress.done {
            0 => String::new(),
            1 => " Um item entrou sem eu conferir.".to_owned(),
            n => format!(" {n} itens entraram sem eu conferir."),
        };
        let text = format!("\"{title}\" está na {base}. Tarefa concluída.{unseen}{waits}{after}");
        self.speak(id, &text, None, now);
    }

    /// Os títulos das prontas que voltaram para a bancada. A que ainda trabalha
    /// traz a base antes de entregar: quem cobra é o git da entrega.
    fn left_behind(
        &mut self,
        id: &DuoId,
        entered: &str,
        places: &[Place],
        now: u64,
    ) -> Vec<String> {
        // Direto na pasta do projeto não há branch para ficar para trás.
        let shares = |task: &Task| {
            // A que não vai para a principal não tem o que trazer dela.
            if task.apart.is_some() {
                return false;
            }
            let theirs = task.site.iter().flat_map(|s| &s.places);
            theirs.filter(|t| !t.in_place()).any(|t| {
                let same = |p: &Place| p.root == t.root && p.base == t.base;
                places.iter().any(same)
            })
        };
        let behind: Vec<(DuoId, String, String, StepState)> = self
            .steps(id)
            .filter(|(t, _)| shares(t))
            .map(|(t, s)| (t.id.clone(), s.id.clone(), t.title.clone(), s.state))
            .collect();
        let mut updating = Vec::new();
        for (task, step, title, state) in behind {
            match state {
                StepState::Accepted => {
                    let entered = format!("\"{entered}\"");
                    let event = Event::CatchUp { entered };
                    if self.apply(id, &task, &step, event, now).is_ok() {
                        updating.push(title);
                    }
                }
                StepState::Checking => {
                    if let Some(step) = self.step_mut(id, &task, &step) {
                        step.behind = true;
                    }
                    self.save(id, &task);
                }
                _ => {}
            }
        }
        updating
    }

    /// O merge que você mandou não saiu. O que a bancada resolve volta para
    /// ela; o resto espera você.
    pub fn merge_failed(&mut self, id: &DuoId, task: &DuoId, refused: Refused, now: u64) {
        let (event, text) = match refused {
            Refused::You(why) => {
                if let Some(task) = self.task_mut(id, task) {
                    task.merge_error = Some(why);
                }
                return self.save(id, task);
            }
            Refused::Bench(why) => {
                let text = format!("O merge ainda não saiu: {why}. Mandei a bancada resolver.");
                (Event::Reopen { why }, text)
            }
            Refused::Behind { base, conflicts } => {
                let clash = conflicts.map_or_else(String::new, |files| {
                    format!(" E há conflito em {files}, que ela resolve.")
                });
                let text = format!(
                    "O merge ainda não saiu: {base} andou depois da conferência.{clash} A bancada \
                     está trazendo o que entrou; eu confiro de novo e peço o seu sim outra vez."
                );
                let entered = ELSEWHERE.to_owned();
                (Event::CatchUp { entered }, text)
            }
        };
        let last = self
            .task(id, task)
            .and_then(|t| {
                t.steps
                    .iter()
                    .rev()
                    .find(|s| s.state == StepState::Accepted)
            })
            .map(|s| s.id.clone());
        let Some(step) = last else { return };
        if self.apply(id, task, &step, event, now).is_ok() {
            self.speak(id, &text, None, now);
        }
        self.pump(now);
    }
}
