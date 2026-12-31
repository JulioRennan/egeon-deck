//! O que deu errado e quando tentar de novo: o modelo que não decide, a
//! permissão negada, o serviço fora do ar. É o que impede volta infinita (D1).

use std::collections::{BTreeMap, BTreeSet};

use super::super::model::DuoId;

/// A segunda falha do modelo espera isto antes da terceira tentativa.
const RETRY_MS: u64 = 10 * 60 * 1000;
/// Bancada parada por erro do serviço: de quanto em quanto se tenta de novo.
const FAILURE_WAIT_MS: u64 = 60 * 60 * 1000;
/// A mesma ação negada tantas vezes impede a etapa.
const MAX_REFUSALS: u32 = 3;

/// As falhas seguidas de uma decisão, e quando tentar de novo.
#[derive(Debug, Clone, Default)]
struct Failures {
    count: u32,
    until: u64,
    why: String,
}

#[derive(Debug, Default)]
pub(super) struct Setbacks {
    /// Por tarefa e etapa.
    undecided: BTreeMap<(DuoId, String), Failures>,
    /// Os recados cuja resposta o modelo falhou em ler uma vez.
    misread: BTreeSet<(DuoId, u32)>,
    /// Por tarefa e ação negada.
    refusals: BTreeMap<(DuoId, String), u32>,
    /// Quando cada bancada parou por erro do serviço.
    down_since: BTreeMap<String, u64>,
}

impl Setbacks {
    // ── A decisão da etapa ─────────────────────────────────────────────────

    pub fn may_decide(&self, task: &DuoId, step: &str, now: u64) -> bool {
        let key = (task.clone(), step.to_owned());
        self.undecided.get(&key).is_none_or(|f| f.until <= now)
    }

    /// Por que a última decisão não valeu, para o modelo não a repetir.
    pub fn last_refusal(&self, task: &DuoId, step: &str) -> Option<&str> {
        let key = (task.clone(), step.to_owned());
        self.undecided.get(&key).map(|f| f.why.as_str())
    }

    pub fn decided(&mut self, task: &DuoId, step: &str) {
        self.undecided.remove(&(task.clone(), step.to_owned()));
    }

    /// Outra tentativa logo, outra em dez minutos, e aí verdadeiro: desistir. O
    /// limite do plano só adia (D6).
    pub fn undecided(&mut self, task: &DuoId, step: &str, why: &str, now: u64) -> bool {
        let key = (task.clone(), step.to_owned());
        let failures = self.undecided.entry(key).or_default();
        why.clone_into(&mut failures.why);
        if is_limit(why) {
            failures.until = now + RETRY_MS;
            return false;
        }
        failures.count += 1;
        match failures.count {
            1 => failures.until = now,
            2 => failures.until = now + RETRY_MS,
            _ => {
                self.decided(task, step);
                return true;
            }
        }
        false
    }

    // ── A resposta de um recado ────────────────────────────────────────────

    pub fn was_misread(&self, duo: &DuoId, errand: u32) -> bool {
        self.misread.contains(&(duo.clone(), errand))
    }

    pub fn misread(&mut self, duo: &DuoId, errand: u32) {
        self.misread.insert((duo.clone(), errand));
    }

    pub fn told(&mut self, duo: &DuoId, errand: u32) {
        self.misread.remove(&(duo.clone(), errand));
    }

    // ── A permissão ────────────────────────────────────────────────────────

    /// Conta mais uma recusa de `what`. Verdadeiro: insistiu demais.
    pub fn refused(&mut self, task: &DuoId, what: &str) -> bool {
        let key = (task.clone(), what.to_owned());
        let count = self.refusals.entry(key.clone()).or_default();
        *count += 1;
        let enough = *count >= MAX_REFUSALS;
        if enough {
            self.refusals.remove(&key);
        }
        enough
    }

    // ── O serviço ──────────────────────────────────────────────────────────

    /// A bancada está parada por erro do serviço. Verdadeiro de hora em hora: é
    /// tempo de mandá-la continuar.
    pub fn is_down(&mut self, workbench: &str, now: u64) -> bool {
        let since = self.down_since.entry(workbench.to_owned()).or_insert(now);
        let due = now.saturating_sub(*since) >= FAILURE_WAIT_MS;
        if due {
            *since = now;
        }
        due
    }

    pub fn is_up(&mut self, workbench: &str) {
        self.down_since.remove(workbench);
    }
}

pub(super) fn is_limit(why: &str) -> bool {
    let why = why.to_lowercase();
    why.contains("limit") && (why.contains("hit") || why.contains("reached"))
}
