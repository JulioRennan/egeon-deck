//! As bancadas que deviam andar e estão paradas, e o que as segura (D49).

use std::collections::BTreeMap;

use super::super::look::Agent;
use super::Office;
use crate::features::activity::model::Activity;
use crate::protocol::duo::DuoPause;

/// Entre um turno e outro a bancada fica quieta por um instante, e isso não é
/// estar parada.
const QUIET_MS: u64 = 5_000;

#[derive(Debug, Default)]
pub(super) struct Pauses {
    /// Desde quando ninguém trabalha em cada uma.
    quiet: BTreeMap<String, u64>,
    now: BTreeMap<String, DuoPause>,
}

impl Office {
    /// O que segura a bancada em que devia haver alguém trabalhando.
    pub fn pause_of(&self, workbench: &str) -> Option<DuoPause> {
        self.pauses.now.get(workbench).copied()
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
            let since = self.pauses.quiet.get(id).copied().unwrap_or(now);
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
        if self.pauses.now != pauses {
            self.out.touch();
        }
        self.pauses = Pauses { quiet, now: pauses };
    }
}
