//! A tarefa que não vai para a principal (D50): plano, pesquisa, design ou
//! protótipo. Aceita, ela se conclui sem pedir o seu sim, e o que fez continua
//! na branch dela para abrir pelo histórico.

use super::super::model::{Apart, DuoId, Outcome, Site, Task};
use super::super::step::Effect;
use super::super::talk::Card;
use super::super::task::Status;
use super::{Done, Office, Order};

impl Office {
    pub(super) fn conclude(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        let Some(found) = self.task_mut(id, task) else {
            return;
        };
        if found.conclude(now).is_err() {
            return;
        }
        let title = found.title.clone();
        let opens = found.result().is_some();
        self.compared.remove(&(id.clone(), task.clone()));
        self.log(id, task, "Concluída, fora da principal", now);
        self.save(id, task);
        self.stand_by(id, task, None, now);
        self.out.push(Order::Closed {
            duo: id.clone(),
            task: task.clone(),
        });
        let kept = if opens {
            "O que ela fez fica guardado e abre por aqui ou pelo histórico, em Tarefas."
        } else {
            "O que ela fez fica guardado, e o resumo está no histórico, em Tarefas."
        };
        let text = format!("\"{title}\" está concluída. {kept}");
        let card = Card::Task { task: task.clone() };
        self.speak(id, &text, Some(card), now);
    }

    /// Era para ficar de fora, e a entrega mudou o app: o sim é seu (D9).
    pub(super) fn goes_after_all(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        let Some(found) = self.task_mut(id, task) else {
            return;
        };
        found.apart = None;
        let text = format!(
            "\"{}\" mudou código que o projeto já tinha, por isso o destino dela é com você.",
            found.title
        );
        self.save(id, task);
        self.log(id, task, "Mudou o app: volta a pedir o seu sim", now);
        self.speak(id, &text, None, now);
    }

    /// Você disse que ela não precisa entrar na principal.
    pub(super) fn skip_merge(&mut self, id: &DuoId, task: &DuoId, now: u64) -> Done {
        let found = self.task_mut(id, task).ok_or("tarefa desconhecida")?;
        if found.outcome.is_some() {
            return Err(format!("\"{}\" já terminou", found.title));
        }
        if found.landing.is_some() {
            return Err(format!(
                "\"{}\" já está a caminho da {}",
                found.title,
                found.base()
            ));
        }
        found.apart = Some(Apart::You);
        let ready = found.status() == Status::Ready;
        self.log(id, task, "Você a deixou fora da principal", now);
        self.save(id, task);
        if ready {
            self.conclude(id, task, now);
        }
        Ok(())
    }

    /// A que ficou de fora, pelo nome. A bancada que voltou a esperar pode ter o
    /// mesmo nome dela, e não é dessa que você fala.
    pub(super) fn set_apart(&self, id: &DuoId, wanted: &str) -> Result<DuoId, String> {
        let name = wanted.trim().to_lowercase();
        let named = |t: &&Task| t.id.as_str() == name || t.title.to_lowercase() == name;
        let mut done = self.duo(id)?.tasks.iter().rev();
        let found = done.find(|t| t.outcome == Some(Outcome::Done) && named(t));
        match found {
            Some(task) => Ok(task.id.clone()),
            None => self.task_named(id, wanted).map(|t| t.id.clone()),
        }
    }

    /// Você quer na principal a que ia ficar, ou já ficou, de fora. O merge
    /// continua no botão.
    pub(super) fn bring(&mut self, id: &DuoId, task: &DuoId, now: u64) -> Done {
        let found = self.task(id, task).ok_or("tarefa desconhecida")?.clone();
        let title = &found.title;
        match found.outcome {
            None if found.apart.is_none() => {
                return Err(format!("\"{title}\" já vai para a {}", found.base()));
            }
            None => {
                if let Some(found) = self.task_mut(id, task) {
                    found.apart = None;
                }
                self.log(id, task, "Você a quer na principal", now);
                self.save(id, task);
                return Ok(());
            }
            Some(Outcome::Done) => {}
            Some(_) => return Err(format!("\"{title}\" já terminou")),
        }
        if !found.changed_files() {
            return Err(format!("\"{title}\" não tem arquivo para levar"));
        }
        if !self.has_bench(&found) {
            self.reopen(id, &found)?;
            self.bringing.insert(task.clone());
            return Ok(());
        }
        // A que ficou em espera depois dela dá o lugar de volta; outro pedido,
        // não.
        let bench = found.site.as_ref().map(|s| s.workbench.clone());
        let held = bench.and_then(|b| {
            let (duo, holder, _) = self.book.held(&b)?;
            Some((duo.clone(), holder.id.clone(), holder.is_idle()))
        });
        match held {
            Some((duo, holder, true)) if duo == *id => {
                if let Some(holder) = self.task_mut(id, &holder) {
                    let _ = holder.abandon(now);
                    holder.hidden = true;
                }
                self.save(id, &holder);
            }
            Some(_) => {
                return Err(format!(
                    "a bancada de \"{title}\" está com outro pedido; peça de novo quando ela acabar"
                ));
            }
            None => {}
        }
        self.returned(id, task, now);
        Ok(())
    }

    pub(super) fn has_bench(&self, task: &Task) -> bool {
        let bench = task.site.as_ref().map(|s| s.workbench.as_str());
        self.scene.iter().any(|b| Some(b.id.as_str()) == bench)
    }

    /// Abre de novo a bancada que foi removida, na branch que guarda o que ela
    /// fez.
    pub(super) fn reopen(&mut self, id: &DuoId, task: &Task) -> Done {
        let branch = task
            .site
            .as_ref()
            .filter(|s| !s.in_place() && !s.branch.is_empty())
            .map(|s| s.branch.clone())
            .ok_or("a bancada dela foi removida, e os arquivos ficaram na pasta do projeto")?;
        if self.opening.insert(task.id.clone()) {
            self.out.push(Order::Open {
                duo: id.clone(),
                task: task.id.clone(),
                project: task.project.clone(),
                branch,
                again: true,
                name: task.title.clone(),
            });
        }
        Ok(())
    }

    /// A bancada voltou, ou não: segue o que você tinha pedido.
    pub(super) fn bench_back(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        site: Result<Site, String>,
        now: u64,
    ) {
        let bringing = self.bringing.remove(task);
        let shown = self.showing(id).is_some_and(|s| s.task == *task);
        let site = match site {
            Ok(site) => site,
            Err(why) if shown => {
                return self.not_shown(id, format!("a bancada dela não voltou: {why}"), now);
            }
            Err(why) => {
                let text = format!("Não consegui abrir a bancada de volta: {why}");
                return self.speak(id, &text, None, now);
            }
        };
        if let Some(found) = self.task_mut(id, task) {
            for step in &mut found.steps {
                step.workbench = Some(site.workbench.clone());
            }
            found.site = Some(site);
        }
        self.save(id, task);
        if bringing {
            self.returned(id, task, now);
        }
        if shown {
            self.knock(id);
        }
    }

    fn returned(&mut self, id: &DuoId, task: &DuoId, now: u64) {
        if let Some(found) = self.task_mut(id, task) {
            found.bring_back();
        }
        self.log(id, task, "Você a quer na principal", now);
        self.save(id, task);
        self.execute(id, task, Effect::AskMerge, now);
    }
}
