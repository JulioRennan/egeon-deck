//! A suspensão do agente ocioso (decisão 108): a bancada "Pronta" fora da tela
//! há [`IDLE`] tem os processos dos agentes fechados, e cada um acorda pelo
//! mesmo caminho de reabrir o app — o `--resume` do Claude Code, o
//! `session/resume` do ACP — quando chega mensagem para ele ou você abre a
//! bancada. O alvo do dispatch fica, congelado, para os vizinhos o verem e a
//! fila guardar o que chegar.

use std::time::{Duration, SystemTime};

use super::Actor;
use crate::features::activity::model::ActivitySummary;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::WorkbenchConfig;
use crate::runtime::org::screen_id;

/// Quanto tempo de bancada "Pronta" fecha os agentes dela.
pub(super) const IDLE: Duration = Duration::from_secs(30 * 60);

/// De quanto em quanto a ociosidade é conferida.
const CHECK_EVERY: Duration = Duration::from_secs(30);

/// No app dev, `EGEON_SUSPEND_SECS` encurta o [`IDLE`]: esperar meia hora para
/// ver um agente suspender e voltar não é teste.
const IDLE_ENV: &str = "EGEON_SUSPEND_SECS";

impl Actor {
    /// No laço do ator: acorda quem tem mensagem ou está na tela, e de tempos
    /// em tempos suspende quem está ocioso.
    pub(super) fn suspend_tick(&mut self, now: SystemTime) {
        self.wake_called();
        let due = self
            .suspension_checked
            .is_none_or(|at| now.duration_since(at).unwrap_or_default() >= CHECK_EVERY);
        if due {
            self.suspension_checked = Some(now);
            self.suspend_idle(now);
        }
    }

    fn wake_called(&mut self) {
        let mut wake: Vec<(String, &str)> = self
            .dispatch
            .coordination
            .dispatcher
            .suspended_with_mail()
            .into_iter()
            .map(|a| (a, "mensagem"))
            .collect();
        let shown: Vec<String> = self
            .org
            .state
            .workbenches
            .iter()
            .filter(|b| self.bench_shown(b))
            .map(|b| b.name.clone())
            .collect();
        wake.extend(
            self.dispatch
                .coordination
                .dispatcher
                .addresses()
                .into_iter()
                .filter(|a| {
                    a.split_once('/')
                        .is_some_and(|(bench, _)| shown.iter().any(|s| s == bench))
                })
                .filter(|a| self.dispatch.coordination.dispatcher.is_suspended(a))
                .map(|a| (a, "na tela")),
        );
        wake.sort();
        wake.dedup_by(|a, b| a.0 == b.0);
        for (address, why) in wake {
            self.wake(&address, why);
        }
    }

    /// A bancada da aba ativa ou de uma divisão da janela.
    fn bench_shown(&self, bench: &WorkbenchConfig) -> bool {
        self.org.state.active_id.as_deref() == Some(bench.id.as_str()) || bench.split_slot.is_some()
    }

    fn suspend_idle(&mut self, now: SystemTime) {
        let summaries = self.dispatch.coordination.dispatcher.activity_summary();
        let mut idle: Vec<(WorkbenchConfig, NodeConfig)> = Vec::new();
        let benches: Vec<WorkbenchConfig> = self
            .org
            .state
            .workbenches
            .iter()
            .filter(|b| self.org.live.contains(&b.id) && !self.bench_shown(b))
            .cloned()
            .collect();
        for bench in &benches {
            let summary = summaries.get(&bench.name).copied().unwrap_or_default();
            if !ready(&summary) {
                continue;
            }
            let Some(last) = self.clocks().clock(&bench.id).last_event else {
                continue;
            };
            if now.duration_since(last).unwrap_or_default() < self.idle_after() {
                continue;
            }
            for node in &bench.nodes {
                if self.resumable(node) {
                    idle.push((bench.clone(), node.clone()));
                }
            }
        }
        for (bench, node) in idle {
            self.suspend(&bench, &node);
        }
    }

    fn idle_after(&self) -> Duration {
        self.config
            .flavor
            .is_dev()
            .then(|| std::env::var(IDLE_ENV).ok()?.parse().ok())
            .flatten()
            .map_or(IDLE, Duration::from_secs)
    }

    /// Agente de pé que volta à mesma conversa ao subir de novo.
    pub(super) fn resumable(&self, node: &NodeConfig) -> bool {
        if node.kind != NodeKind::Agent || node.conversation_id.is_none() {
            return false;
        }
        self.profile_of(node).is_some_and(|p| {
            p.speaks_acp() || (p.keeps_conversation() && node.has_started_conversation())
        })
    }

    pub(super) fn suspend(&mut self, bench: &WorkbenchConfig, node: &NodeConfig) {
        let Some(terminal) = screen_id(&bench.id, &node.id) else {
            return;
        };
        let Some(address) = self
            .nodes
            .get(&terminal)
            .filter(|n| n.session.is_some())
            .and_then(|n| n.address.clone())
        else {
            return;
        };
        if self.dispatch.coordination.dispatcher.is_suspended(&address) {
            return;
        }
        self.dispatch.coordination.dispatcher.suspend(&address);
        crate::log!(
            "bancada {}: \"{}\" suspenso por ociosidade",
            bench.name,
            node.id
        );
        let _ = self.close(&terminal);
        self.publish_org();
    }

    /// Sobe o agente suspenso: o alvo novo herda a fila do congelado.
    pub(super) fn wake(&mut self, address: &str, why: &str) {
        let Some((name, id)) = address.split_once('/') else {
            return;
        };
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == name && self.org.live.contains(&b.id))
            .cloned()
        else {
            return;
        };
        let Some(node) = bench.nodes.iter().find(|n| n.id == id).cloned() else {
            return;
        };
        crate::log!("bancada {name}: \"{id}\" acordou ({why})");
        self.open_terminal(&bench, &node);
        self.dispatch_sync(SystemTime::now());
        self.publish_org();
    }
}

/// "Pronta" (decisão 107): ninguém trabalha, em segundo plano ou esperando
/// você.
fn ready(summary: &ActivitySummary) -> bool {
    summary.starting == 0
        && summary.working == 0
        && summary.background == 0
        && summary.attention == 0
        && summary.done == 0
}
