//! O que vem da bancada: a lista, os itens feitos, a entrega, o veredito e as
//! paradas.

use super::super::bench;
use super::super::git::Inspection;
use super::super::model::{
    Author, Delivery, DuoId, ItemState, Proof, Review, Role, Step, StepState, Wake,
};
use super::super::step::Event;
use super::{MAX_ITEMS, Office, Report};

/// Paradas seguidas sem avanço antes de a etapa ficar impedida.
pub const MAX_NUDGES: u32 = 6;

impl Office {
    /// O que a bancada mandou pelo `egeon duo`. O texto da resposta é o que o
    /// agente lê no terminal dele.
    pub fn report(
        &mut self,
        workbench: &str,
        node: &str,
        report: Report,
        now: u64,
    ) -> Result<String, String> {
        let (id, task, step) = self
            .holder(workbench)
            .ok_or("esta bancada não tem tarefa de um Duo")?;
        let state = self.step(&id, &task, &step).map(|s| s.state);
        if state == Some(StepState::WithYou) {
            return Err("a bancada está com o usuário; o Duo volta quando ele devolver".to_owned());
        }
        if state == Some(StepState::Standby) || state == Some(StepState::Queued) {
            return Err("não há tarefa em andamento nesta bancada".to_owned());
        }
        let from_reviewer = self.cast(workbench).role(node) == Some(Role::Reviewer);
        if from_reviewer != matches!(report, Report::Review(_)) {
            return Err(if from_reviewer {
                "a revisora só manda o veredito, com `egeon duo review`"
            } else {
                "quem escreveu não revisa: o veredito é da revisora"
            }
            .to_owned());
        }
        let said = match report {
            Report::Items(texts) => self.listed(&id, &task, &step, texts, now)?,
            Report::Start { items, only } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                if items.is_empty() {
                    return Err("diga o número do item: `egeon duo start 2`".into());
                }
                self.apply(&id, &task, &step, Event::Begin { items, only }, now)?;
                let doing = self.ids_in(&id, &task, &step, |s| s == ItemState::Doing);
                format!("Em andamento agora: {}.", doing.join(", "))
            }
            Report::Done { item, how } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                let event = Event::Claim {
                    item: item.clone(),
                    how,
                };
                self.apply(&id, &task, &step, event, now)?;
                let left = self.undone(&id, &task, &step);
                if left.is_empty() {
                    format!("Item {item} marcado. Era o último: falta o `egeon duo deliver`.")
                } else {
                    format!("Item {item} marcado. Falta: {}.", left.join(", "))
                }
            }
            Report::Deliver {
                seen,
                summary,
                show,
            } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                let commit = seen.commit.clone();
                let delivery = delivery(seen, node, summary);
                let event = Event::Deliver { delivery, show };
                self.apply(&id, &task, &step, event, now)?;
                let state = self.step(&id, &task, &step).map(|s| s.state);
                let next = if state == Some(StepState::Accepted) {
                    "O usuário já a aceitou"
                } else {
                    "A revisora vai conferir"
                };
                format!("Entrega recebida, commit {commit}. {next}; encerre o turno.")
            }
            Report::Review(text) => self.reviewed(&id, &task, &step, node, &text, now)?,
        };
        self.pump(now);
        Ok(said)
    }

    fn undone(&self, id: &DuoId, task: &DuoId, step: &str) -> Vec<String> {
        self.ids_in(id, task, step, |s| {
            matches!(s, ItemState::Pending | ItemState::Doing)
        })
    }

    fn ids_in(
        &self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wanted: fn(ItemState) -> bool,
    ) -> Vec<String> {
        self.step(id, task, step)
            .into_iter()
            .flat_map(Step::live_items)
            .filter(|i| wanted(i.state))
            .map(|i| i.id.clone())
            .collect()
    }

    fn listed(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        texts: Vec<String>,
        now: u64,
    ) -> Result<String, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let first: usize = next_item(current).parse().unwrap_or(1);
        let listing = current.state == StepState::Listing;
        let items: Vec<(String, String)> = texts
            .iter()
            .map(|t| t.trim().trim_start_matches(['-', '*', ' ']))
            .filter(|t| !t.is_empty())
            .enumerate()
            .map(|(i, text)| ((first + i).to_string(), text.to_owned()))
            .collect();
        if current.live_items().count() + items.len() > 3 * MAX_ITEMS {
            return Err("a lista ficou grande demais: junte os itens parecidos".to_owned());
        }
        let numbers: Vec<String> = items.iter().map(|(id, _)| id.clone()).collect();
        let note = (!listing).then(|| "entrou com o trabalho andando".to_owned());
        let by = Author::Maestro;
        self.apply(id, task, step, Event::Propose { items, by, note }, now)?;
        if !listing {
            return Ok(format!("Na lista: {}.", numbers.join(", ")));
        }
        self.wake(id, task, step, Wake::Listed);
        Ok(
            "Recebi. Encerre o turno sem alterar nada: eu confiro a lista e aviso para começar."
                .to_owned(),
        )
    }

    fn reviewed(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        node: &str,
        text: &str,
        now: u64,
    ) -> Result<String, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let commit = current
            .delivery
            .as_ref()
            .filter(|_| current.state == StepState::Checking)
            .map(|d| d.commit.clone())
            .ok_or("não há entrega para conferir agora")?;
        let verdict = bench::verdict(current, text)?;
        let approved = verdict.approved();
        for (item, ok, what) in verdict.items {
            let event = if ok {
                let commit = commit.clone();
                Event::Verify {
                    item,
                    proof: Proof { what, commit },
                }
            } else {
                Event::Refute { item, why: what }
            };
            self.apply(id, task, step, event, now)?;
        }
        let review = Review {
            by: node.to_owned(),
            commit,
            approved,
            note: verdict.note,
        };
        self.apply(id, task, step, Event::Reviewed(review), now)?;
        self.wake(id, task, step, Wake::Reviewed);
        Ok("Veredito recebido. Encerre o turno.".to_owned())
    }

    pub(super) fn wake(&mut self, id: &DuoId, task: &DuoId, step: &str, wake: Wake) {
        self.setbacks.decided(task, step);
        if let Some(step) = self.step_mut(id, task, step) {
            step.wake = Some(wake);
        }
        self.save(id, task);
    }

    /// Um agente da bancada fechou o turno. `said` é a última fala dele;
    /// `asking`, se ele parou com uma pergunta.
    pub fn stopped(&mut self, workbench: &str, node: &str, asking: bool, said: &str, now: u64) {
        if self.errand_back(workbench, node, said, now) {
            return self.pump(now);
        }
        let Some(role) = self.cast(workbench).role(node) else {
            return;
        };
        let Some((id, task, step_id)) = self.holder(workbench) else {
            return;
        };
        let Some(step) = self.step(&id, &task, &step_id) else {
            return;
        };
        let theirs = match role {
            Role::Maestro => matches!(
                step.state,
                StepState::Listing | StepState::Working | StepState::Fixing
            ),
            Role::Reviewer => step.state == StepState::Checking && step.review.is_none(),
        };
        // Com recado por ler, pergunta aberta ou decisão a caminho, o próximo
        // passo não é de quem parou.
        let busy = step.wake.is_some()
            || step.question.is_some()
            || step.letters.iter().any(|l| l.to == role);
        if !theirs || busy {
            return;
        }
        let reminder = if step.waived {
            bench::AS_IT_IS
        } else {
            bench::nudge(step.state, role)
        };
        let nudges = step.nudges + 1;
        if nudges > MAX_NUDGES {
            let why = format!(
                "A bancada parou {MAX_NUDGES} vezes sem avançar. A última fala: {}",
                said.chars().take(300).collect::<String>()
            );
            let _ = self.apply(&id, &task, &step_id, Event::Block { why }, now);
            return self.pump(now);
        }
        if let Some(step) = self.step_mut(&id, &task, &step_id) {
            step.nudges = nudges;
        }
        // A primeira parada calada costuma ser esquecimento: o lembrete é do
        // core, sem gastar uma chamada.
        if role == Role::Reviewer || (!asking && nudges == 1) {
            self.letter(&id, &task, &step_id, role, reminder);
        } else {
            let said = said.trim().to_owned();
            self.wake(&id, &task, &step_id, Wake::Stopped { said });
        }
        self.pump(now);
    }

    /// Houve trabalho de verdade na bancada: a conversa de um agente andou.
    pub fn moved(&mut self, workbench: &str, now: u64) {
        let Some((id, task, step)) = self.holder(workbench) else {
            return;
        };
        if let Some(step) = self.step_mut(&id, &task, &step)
            && step.state.is_active()
        {
            step.progress_at = now;
            step.stalls = 0;
        }
    }
}

pub(super) fn delivery(seen: Inspection, author: &str, summary: Option<String>) -> Delivery {
    Delivery {
        commit: seen.commit,
        authors: vec![author.to_owned()],
        touches_code: seen.touches_code,
        alters: seen.alters,
        files: seen.files,
        summary: summary.filter(|s| !s.trim().is_empty()),
    }
}

/// O número do próximo item: conta também os retirados, para nenhum número ser
/// usado duas vezes.
pub(super) fn next_item(step: &Step) -> String {
    let last = step
        .items
        .iter()
        .filter_map(|i| i.id.parse::<u32>().ok())
        .max();
    (last.unwrap_or(0) + 1).to_string()
}
