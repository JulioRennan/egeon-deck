//! Ver o resultado de uma tarefa ao lado da conversa (D41), e o que dá para
//! conferir nela antes do sim (D42). O que responde abre na hora; o site que
//! parou, a bancada sobe antes.

use super::super::bench;
use super::super::model::{DuoId, Task};
use super::super::show;
use super::super::task::Status;
use super::errands::Note;
use super::{Done, Office, Order};

/// De quanto em quanto se bate de novo na porta de um site que está subindo.
const KNOCK_MS: u64 = 2 * 1000;
/// Acordada a bancada, o site dela volta sozinho. Se não voltar neste tempo, o
/// maestro o sobe.
const WAKING_MS: u64 = 15 * 1000;
/// Sem o site no ar depois disto, não vem mais.
const RISING_MS: u64 = 3 * 60 * 1000;
/// O maestro já respondeu: o que ele subiu tem de atender logo.
const ANSWERED_MS: u64 = 10 * 1000;

/// O que dá para conferir cabe numa olhada.
const MAX_CHECKS: usize = 5;
const MAX_CHECK: usize = 160;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ShowState {
    /// Nada atende no endereço ainda.
    Rising,
    Open,
    Failed(String),
}

/// O resultado que está ao lado da conversa.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Showing {
    pub task: DuoId,
    pub state: ShowState,
    /// `None` com alguém batendo na porta agora.
    knocked_at: Option<u64>,
    roused: bool,
    ask_at: u64,
    until: u64,
    /// O recado que pediu ao maestro para subir o site, e o que ele disse.
    errand: Option<u32>,
    said: Option<String>,
}

impl Office {
    pub fn showing(&self, id: &DuoId) -> Option<&Showing> {
        self.showing.get(id)
    }

    /// Abre o resultado de uma tarefa; sem tarefa, fecha o que está aberto.
    pub fn show(&mut self, id: &DuoId, task: Option<&DuoId>, now: u64) -> Done {
        self.duo(id)?;
        let Some(task) = task else {
            if self.showing.remove(id).is_some() {
                self.out.touch();
            }
            return Ok(());
        };
        let found = self.task(id, task).ok_or("tarefa desconhecida")?;
        if found.result().is_none() {
            return Err(format!("\"{}\" não tem o que abrir", found.title));
        }
        let showing = Showing {
            task: task.clone(),
            state: ShowState::Rising,
            knocked_at: None,
            roused: false,
            ask_at: now + WAKING_MS,
            until: now + RISING_MS,
            errand: None,
            said: None,
        };
        let gone = found.outcome.is_some() && !self.has_bench(found);
        let task = found.clone();
        self.showing.insert(id.clone(), showing);
        self.out.touch();
        // A bancada foi removida, e a branch guarda o que ela fez: volta com ela.
        if gone {
            return self.reopen(id, &task).inspect_err(|_| {
                self.showing.remove(id);
            });
        }
        self.knock(id);
        Ok(())
    }

    /// Você pediu para ver. Sem dizer qual, é a última que ficou pronta.
    pub(super) fn open_result(&mut self, id: &DuoId, wanted: Option<&str>, now: u64) -> Done {
        let task = match wanted.filter(|w| !w.trim().is_empty()) {
            Some(wanted) => self.task_named(id, wanted)?.id.clone(),
            None => {
                let mut with = self.duo(id)?.tasks.iter().rev();
                let mut also = with.clone();
                let has = |t: &&Task| t.result().is_some();
                with.find(|t| has(t) && t.status() == Status::Ready)
                    .or_else(|| also.find(has))
                    .map(|t| t.id.clone())
                    .ok_or("nenhuma tarefa tem o que mostrar")?
            }
        };
        self.show(id, Some(&task), now)
    }

    pub(super) fn knock(&mut self, id: &DuoId) {
        let task = self.showing.get(id).map(|s| s.task.clone());
        let Some(task) = task else { return };
        let url = self.task(id, &task).and_then(Task::result);
        let url = url.map(str::to_owned);
        let Some(showing) = self.showing.get_mut(id) else {
            return;
        };
        match url {
            Some(url) if show::is_page(&url) => {
                showing.knocked_at = None;
                let duo = id.clone();
                self.out.push(Order::Knock { duo, task, url });
            }
            _ => showing.state = ShowState::Open,
        }
    }

    /// Bateram na porta do site: respondeu ou não.
    pub fn knocked(&mut self, id: &DuoId, task: &DuoId, up: bool, now: u64) {
        let site = self.task(id, task).and_then(|t| t.site.as_ref());
        let workbench = site.map(|s| s.workbench.clone());
        let rising = |s: &&mut Showing| s.task == *task && s.state == ShowState::Rising;
        let Some(showing) = self.showing.get_mut(id).filter(rising) else {
            return;
        };
        if up {
            showing.state = ShowState::Open;
            self.out.touch();
            return;
        }
        showing.knocked_at = Some(now);
        if !std::mem::replace(&mut showing.roused, true)
            && let Some(workbench) = workbench
        {
            let duo = id.clone();
            self.out.push(Order::Rouse { duo, workbench });
        }
    }

    /// A bancada já estava de pé: o site não volta sem alguém o subir.
    pub fn already_up(&mut self, id: &DuoId, now: u64) {
        if let Some(showing) = self.showing.get_mut(id) {
            showing.ask_at = now;
        }
    }

    pub(super) fn watch_showing(&mut self, id: &DuoId, now: u64) {
        let Some(showing) = self.showing.get(id) else {
            return;
        };
        let found = self.task(id, &showing.task);
        let Some(url) = found.and_then(Task::result).map(str::to_owned) else {
            // Ela fechou, e a bancada vai embora com o que estava aberto.
            self.showing.remove(id);
            self.out.touch();
            return;
        };
        let Some(knocked_at) = showing
            .knocked_at
            .filter(|_| showing.state == ShowState::Rising)
        else {
            return;
        };
        if now >= showing.until {
            let why = showing.said.clone();
            let why = why.unwrap_or_else(|| format!("nada respondeu em {url}"));
            return self.not_shown(id, why, now);
        }
        if showing.errand.is_none() && now >= showing.ask_at {
            return self.raise(id, &url, now);
        }
        if now.saturating_sub(knocked_at) >= KNOCK_MS {
            self.knock(id);
        }
    }

    /// Pede ao maestro que suba o site.
    fn raise(&mut self, id: &DuoId, url: &str, now: u64) {
        let task = self.showing.get(id).map(|s| s.task.clone());
        let site = task.and_then(|t| self.task(id, &t)?.site.clone());
        let bench = site.as_ref().and_then(|s| {
            let mut scene = self.scene.iter();
            scene.find(|b| b.id == s.workbench).cloned()
        });
        let (Some(site), Some(bench)) = (site, bench) else {
            return self.not_shown(id, "a bancada dela foi removida".to_owned(), now);
        };
        let note = Note {
            text: bench::rise(url),
            ..Note::default()
        };
        match self.send_errand(id, &bench, &site.cast.maestro, note, now) {
            Ok(errand) => {
                if let Some(showing) = self.showing.get_mut(id) {
                    showing.errand = Some(errand);
                }
            }
            Err(why) => self.not_shown(id, why, now),
        }
    }

    fn rising_by(&mut self, id: &DuoId, errand: u32) -> Option<&mut Showing> {
        let showing = self.showing.get_mut(id)?;
        let waits = showing.errand == Some(errand) && showing.state == ShowState::Rising;
        waits.then_some(showing)
    }

    /// O maestro respondeu. Quem diz se o site subiu é a porta.
    pub(super) fn result_back(&mut self, id: &DuoId, errand: u32, said: &str, now: u64) -> bool {
        let Some(showing) = self.rising_by(id, errand) else {
            return false;
        };
        let said = said.trim();
        showing.said = (!said.is_empty()).then(|| said.chars().take(300).collect());
        showing.until = now + ANSWERED_MS;
        true
    }

    /// Não vem resposta do maestro.
    pub(super) fn result_lost(&mut self, id: &DuoId, errand: u32, why: &str, now: u64) -> bool {
        let waits = self.rising_by(id, errand).is_some();
        if waits {
            self.not_shown(id, why.to_owned(), now);
        }
        waits
    }

    pub(super) fn not_shown(&mut self, id: &DuoId, why: String, now: u64) {
        let Some(showing) = self.showing.get_mut(id) else {
            return;
        };
        showing.state = ShowState::Failed(why.clone());
        self.out.touch();
        let task = showing.task.clone();
        let title = self.task(id, &task).map(|t| t.title.clone());
        let title = title.unwrap_or_default();
        let text = format!("Não consegui abrir o resultado de \"{title}\": {why}");
        self.speak(id, &text, None, now);
    }

    /// Você marcou, ou desmarcou, um dos pontos a conferir.
    pub fn check(&mut self, id: &DuoId, task: &DuoId, index: usize, seen: bool) -> Done {
        let found = self.task_mut(id, task).ok_or("tarefa desconhecida")?;
        found.check(index, seen).map_err(|e| e.to_string())?;
        self.save(id, task);
        Ok(())
    }
}

/// Os pontos a conferir como o modelo os escreveu, limpos e até o teto.
pub(super) fn points(raw: &[String]) -> Vec<String> {
    let clean = |text: &String| {
        let text = text.trim().trim_start_matches(['-', '*', '•', ' ']);
        text.chars().take(MAX_CHECK).collect::<String>()
    };
    raw.iter()
        .map(clean)
        .filter(|t| !t.is_empty())
        .take(MAX_CHECKS)
        .collect()
}
