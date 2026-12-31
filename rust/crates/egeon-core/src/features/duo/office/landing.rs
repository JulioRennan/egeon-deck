//! O caminho até a principal que fica num servidor (D39): você dá o sim, a
//! bancada leva do jeito do projeto, e o git diz quando entrou.

use super::super::bench;
use super::super::errand::ErrandState;
use super::super::model::{DuoId, Landing, Task};
use super::super::task::Status;
use super::errands::Note;
use super::{Done, Office, Order};

/// O pull request pode entrar sem ninguém avisar: de quanto em quanto se olha.
const COMPARE_MS: u64 = 10 * 60 * 1000;

impl Office {
    /// Você deu o sim, e o git disse que quem leva é a bancada.
    pub fn land(&mut self, id: &DuoId, task: &DuoId, now: u64) -> Done {
        let found = self.task(id, task).ok_or("tarefa desconhecida")?;
        let site = found.site.clone().ok_or("a tarefa não tem bancada")?;
        let title = found.title.clone();
        let bench = self
            .scene
            .iter()
            .find(|b| b.id == site.workbench)
            .cloned()
            .ok_or("a bancada dela foi removida, e é ela que leva")?;
        let note = Note {
            text: bench::land(&title, &site),
            ..Note::default()
        };
        let errand = self.send_errand(id, &bench, &site.cast.maestro, note, now)?;
        self.approved(id, task, now);
        if let Some(found) = self.task_mut(id, task) {
            found.landing = Some(Landing { errand, link: None });
            found.merge_error = None;
        }
        self.log(id, task, format!("Indo para a {}", site.base), now);
        self.save(id, task);
        let text = format!(
            "Mandei a bancada levar \"{title}\" para a {}. Quando entrar, eu conto.",
            site.base
        );
        self.speak(id, &text, None, now);
        Ok(())
    }

    /// A tarefa que este recado leva para a principal.
    fn landing_by(&self, id: &DuoId, errand: u32) -> Option<&Task> {
        let tasks = self.duo(id).ok()?.tasks.iter();
        tasks
            .filter(|t| t.outcome.is_none())
            .find(|t| t.landing.as_ref().is_some_and(|l| l.errand == errand))
    }

    /// A bancada respondeu. Quem diz se entrou é o git, antes de ele contar.
    pub(super) fn landing_back(&mut self, id: &DuoId, errand: u32) -> bool {
        let work = self
            .landing_by(id, errand)
            .and_then(|t| self.work_of(id, t));
        let Some(work) = work else { return false };
        self.orders.push(Order::Compare { work, fetch: true });
        true
    }

    /// Ela já entrou: o que a bancada ainda disser sobre isso não é novidade. O
    /// pull request que ela citou fica no registro.
    pub(super) fn landing_done(&mut self, id: &DuoId, task: &DuoId) {
        let landing = self.task(id, task).and_then(|t| t.landing.as_ref());
        let Some(key) = landing.map(|l| l.errand) else {
            return;
        };
        let Some(errand) = self.errand_mut(id, key) else {
            return;
        };
        errand.told = true;
        let link = link_in(errand.back.as_deref().unwrap_or_default());
        self.save_errands(id);
        let landing = self.task_mut(id, task).and_then(|t| t.landing.as_mut());
        if let Some(landing) = landing.filter(|l| l.link.is_none()) {
            landing.link = link;
        }
    }

    /// O recado seguinte à mesma bancada continua levando a tarefa.
    pub(super) fn landing_goes_on(&mut self, id: &DuoId, old: u32, new: u32) {
        let Some(task) = self.landing_by(id, old).map(|t| t.id.clone()) else {
            return;
        };
        if let Some(found) = self.task_mut(id, &task) {
            found.landing = Some(Landing {
                errand: new,
                link: None,
            });
            found.merge_error = None;
        }
        self.save(id, &task);
    }

    /// Não vem resposta: a tarefa volta a esperar o seu sim.
    pub(super) fn landing_lost(&mut self, id: &DuoId, errand: u32, why: &str) {
        let Some(task) = self.landing_by(id, errand).map(|t| t.id.clone()) else {
            return;
        };
        if let Some(found) = self.task_mut(id, &task) {
            found.landing = None;
            found.merge_error = Some(format!("Ela ainda não entrou: {why}."));
        }
        self.save(id, &task);
    }

    /// O que está pronto pode entrar sem passar por ele: alguém aprova o pull
    /// request, ou você junta por fora.
    pub(super) fn watch_landings(&mut self, id: &DuoId, now: u64) {
        let Ok(duo) = self.duo(id) else { return };
        let due: Vec<_> = duo
            .tasks
            .iter()
            .filter(|t| t.status() == Status::Ready)
            .filter(|t| t.site.as_ref().is_some_and(|s| !s.in_place()))
            .filter(|t| {
                let last = self.compared.get(&(id.clone(), t.id.clone()));
                last.is_none_or(|at| now.saturating_sub(*at) >= COMPARE_MS)
            })
            .filter_map(|t| Some((self.work_of(id, t)?, t.landing.is_some())))
            .collect();
        for (work, fetch) in due {
            let key = (id.clone(), work.task.clone());
            self.compared.insert(key, now);
            self.orders.push(Order::Compare { work, fetch });
        }
    }

    /// O git disse se o que foi aceito já está na principal.
    pub fn compared(&mut self, id: &DuoId, task: &DuoId, entered: bool, now: u64) {
        let Some(found) = self.task(id, task).filter(|t| t.status() == Status::Ready) else {
            return;
        };
        if entered {
            return self.entered(id, task, now);
        }
        let Some(landing) = found.landing.clone().filter(Landing::is_going) else {
            return;
        };
        let Some(errand) = self.errand_mut(id, landing.errand) else {
            return self.landing_lost(id, landing.errand, "perdi o recado que a levava");
        };
        if errand.state != ErrandState::Back {
            return;
        }
        // A bancada parou antes de entrar: o que ela disse vai para você.
        errand.told = false;
        let link = link_in(errand.back.as_deref().unwrap_or_default());
        self.save_errands(id);
        if let Some(found) = self.task_mut(id, task) {
            match link {
                Some(link) => {
                    found.landing = Some(Landing {
                        link: Some(link),
                        ..landing
                    });
                }
                None => {
                    found.landing = None;
                    found.merge_error = Some("A bancada parou antes de ela entrar.".to_owned());
                }
            }
        }
        self.save(id, task);
        self.pump(now);
    }
}

/// O primeiro endereço de um texto, sem a pontuação da frase.
fn link_in(text: &str) -> Option<String> {
    let start = text.find("https://")?;
    let end = |c: char| c.is_whitespace() || matches!(c, ')' | ']' | '>' | '"' | '\'' | '`' | '*');
    let link = text[start..].split(end).next()?;
    let link = link.trim_end_matches(['.', ',', ';', ':', '!']);
    (link.len() > "https://".len()).then(|| link.to_owned())
}

#[cfg(test)]
mod tests {
    use super::link_in;

    #[test]
    fn o_link_sai_limpo_da_frase() {
        let link = Some("https://github.com/a/b/pull/7".to_owned());
        for text in [
            "Aberto em https://github.com/a/b/pull/7. Falta aprovar.",
            "[#7](https://github.com/a/b/pull/7) espera a Ana",
            "**https://github.com/a/b/pull/7**",
        ] {
            assert_eq!(link_in(text), link, "{text}");
        }
        assert_eq!(link_in("não deu, falta permissão"), None);
        assert_eq!(link_in("https:// quebrado"), None);
    }
}
