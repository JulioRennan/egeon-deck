//! Quem foi interrompido volta a trabalhar sozinho (decisão 129). A cada tique
//! o trabalho aberto de cada agente vai para o disco; quando o terminal dele
//! sobe de novo na mesma conversa, o app manda continuar. O processo que cai
//! com o app aberto sobe sozinho (decisão 131).

use std::collections::HashMap;
use std::path::Path;
use std::time::{Duration, SystemTime};

use super::Actor;
use crate::features::agent::claude::transcript::last_request_at;
use crate::features::dispatch::unfinished::{
    MAX_RESUMES, NUDGES, OpenWork, Unfinished, UnfinishedStore,
};
use crate::protocol::message::NodeId;
use crate::runtime::org::screen_id;

/// Bancada parada há mais que isto não retoma ao abrir o app: o pedido já é
/// assunto velho, e gastar por conta própria surpreenderia.
const STALE: Duration = Duration::from_secs(24 * 60 * 60);

/// Quanto do fim do transcript é lido atrás do pedido em curso: num turno longo
/// ele fica megabytes acima do fim. Uma vez por retomada.
const REQUEST_TAIL_BYTES: u64 = 8 * 1024 * 1024;

/// A espera antes de subir quem caiu: dá tempo de chegar a notícia de que foi
/// você quem encerrou, e de o computador que está desligando fechar o app.
const REVIVE_AFTER: Duration = Duration::from_secs(2);

/// Por quanto tempo o encerramento pedido por você explica uma queda.
const ENDED_WINDOW: Duration = Duration::from_secs(15);

/// Quem caiu trabalhando e vai subir de novo.
#[derive(Default)]
pub(super) struct Revivals {
    due: Vec<Revival>,
    /// Terminais com processo encerrado por você na janela Processos.
    ended: HashMap<String, SystemTime>,
}

struct Revival {
    terminal: NodeId,
    generation: u64,
    at: SystemTime,
}

impl Actor {
    /// O processo de `terminal` acabou de sair. Se caiu (saída limpa é você
    /// fechando o CLI) com trabalho aberto, marca a volta, cada vez mais longe.
    pub(super) fn schedule_revival(&mut self, terminal: &NodeId, now: SystemTime) {
        let Some((address, generation)) = self
            .nodes
            .get(terminal)
            .filter(|n| n.info.exit_code != Some(0))
            .and_then(|n| Some((n.address.clone()?, n.generation)))
        else {
            return;
        };
        let Some((bench, node, _)) = self.revivable(terminal) else {
            return;
        };
        let Some(work) = self.unfinished().get(&bench, &node) else {
            return;
        };
        if work.resumes >= MAX_RESUMES {
            crate::log!("retomada[{address}]: caiu de novo, {MAX_RESUMES} seguidas; parei");
            return;
        }
        crate::log!("retomada[{address}]: caiu no meio do trabalho, vai subir de novo");
        self.revivals.due.push(Revival {
            terminal: terminal.clone(),
            generation,
            at: now + REVIVE_AFTER * 4u32.pow(work.resumes),
        });
    }

    /// Bancada, nó e as posições dele, se o terminal é de um agente que retoma.
    fn revivable(&self, terminal: &NodeId) -> Option<(String, String, (usize, usize))> {
        let benches = self.org.state.workbenches.iter().enumerate();
        benches
            .filter(|(_, b)| self.org.live.contains(&b.id))
            .find_map(|(index, bench)| {
                let (position, node) = bench.nodes.iter().enumerate().find(|(_, n)| {
                    screen_id(&bench.id, &n.id).as_ref() == Some(terminal) && self.resumable(n)
                })?;
                Some((bench.id.clone(), node.id.clone(), (index, position)))
            })
    }

    /// Você encerrou processos destes terminais: a queda foi de propósito.
    pub(super) fn ended_by_you(&mut self, addresses: Vec<String>, now: SystemTime) {
        self.revivals
            .ended
            .extend(addresses.into_iter().map(|a| (a, now)));
    }

    pub(super) fn revive_due(&mut self, now: SystemTime) {
        self.revivals
            .ended
            .retain(|_, at| now.duration_since(*at).unwrap_or_default() < ENDED_WINDOW);
        let (due, later) = std::mem::take(&mut self.revivals.due)
            .into_iter()
            .partition(|r| r.at <= now);
        self.revivals.due = later;
        for Revival {
            terminal,
            generation,
            ..
        } in due
        {
            // Subiu de novo pela sua mão, ou saiu da bancada.
            let Some(address) = self
                .nodes
                .get(&terminal)
                .filter(|n| n.session.is_none() && n.generation == generation)
                .and_then(|n| n.address.clone())
            else {
                continue;
            };
            if self.revivals.ended.contains_key(&address) {
                crate::log!("retomada[{address}]: você encerrou, fica parado");
                continue;
            }
            let Some((_, _, (index, position))) = self.revivable(&terminal) else {
                continue;
            };
            let config = self.org.state.workbenches[index].nodes[position].clone();
            self.restart_node(index, position, config);
            self.publish_org();
        }
    }

    fn unfinished(&mut self) -> &mut UnfinishedStore {
        let dir = self.config.paths.workbenches_dir();
        self.unfinished
            .get_or_insert_with(|| UnfinishedStore::new(dir))
    }

    fn set_unfinished(&mut self, bench: &str, node: &str, work: Option<OpenWork>) {
        if let Err(error) = self.unfinished().set(bench, node, work) {
            crate::log!("retomada: não gravei — {error}");
        }
    }

    /// No arranque: abre também as bancadas de trás em que alguém foi
    /// interrompido. As outras seguem subindo só quando você as ativa.
    pub(super) fn open_interrupted(&mut self, now: SystemTime) {
        for bench in self.org.state.workbenches.clone() {
            let nodes = self.unfinished().nodes(&bench.id);
            if nodes.is_empty() {
                continue;
            }
            let fresh = self
                .clocks()
                .clock(&bench.id)
                .last_active
                .is_some_and(|at| now.duration_since(at).unwrap_or_default() < STALE);
            let mut waiting = false;
            for id in nodes {
                let work = self.unfinished().get(&bench.id, &id);
                let valid = fresh
                    && bench.nodes.iter().any(|n| {
                        n.id == id
                            && self.resumable(n)
                            && n.conversation_id == work.as_ref().map(|w| w.conversation.clone())
                    });
                if valid {
                    waiting = true;
                } else {
                    self.set_unfinished(&bench.id, &id, None);
                }
            }
            if waiting && !self.org.live.contains(&bench.id) {
                crate::log!("bancada {}: aberta para retomar o trabalho", bench.name);
                self.open_terminals(&bench.id);
            }
        }
    }

    /// Depois do dispatch, no laço e no encerramento: o disco acompanha quem
    /// está com trabalho aberto. Terminal fora do ar não diz nada: o registro
    /// dele espera a volta.
    pub(super) fn track_unfinished(&mut self) {
        let mut changes: Vec<(String, String, Option<OpenWork>)> = Vec::new();
        for bench in &self.org.state.workbenches {
            if !self.org.live.contains(&bench.id) {
                continue;
            }
            for node in bench.nodes.iter().filter(|n| self.resumable(n)) {
                let address = bench.address_of(node);
                let up = screen_id(&bench.id, &node.id)
                    .and_then(|id| self.nodes.get(&id))
                    .is_some_and(|n| n.session.is_some());
                if !up {
                    continue;
                }
                let Some(target) = self.dispatch.coordination.dispatcher.target(&address) else {
                    continue;
                };
                let work = target.unfinished().and_then(|kind| {
                    Some(OpenWork {
                        kind,
                        conversation: node.conversation_id.clone()?,
                        chain: target.chain().to_vec(),
                        resumes: 0,
                    })
                });
                changes.push((bench.id.clone(), node.id.clone(), work));
            }
        }
        for (bench, node, mut work) in changes {
            if let Some(work) = &mut work
                && work.kind != Unfinished::Background
            {
                // Segundo plano é turno que fechou: a contagem recomeça ali.
                work.resumes = self
                    .unfinished()
                    .get(&bench, &node)
                    .map_or(0, |before| before.resumes);
            }
            self.set_unfinished(&bench, &node, work);
        }
    }

    /// O terminal de `address` acabou de subir: se foi interrompido nesta
    /// mesma conversa, a primeira mensagem dele é para continuar.
    pub(super) fn resume_interrupted(&mut self, address: &str) {
        let Some((name, id)) = address.split_once('/') else {
            return;
        };
        let Some((bench, node)) = self.org.state.workbenches.iter().find_map(|b| {
            let node = b.nodes.iter().find(|n| b.name == name && n.id == id)?;
            Some((b.id.clone(), node.clone()))
        }) else {
            return;
        };
        let Some(mut work) = self.unfinished().get(&bench, id) else {
            return;
        };
        if !self.resumable(&node) || node.conversation_id.as_ref() != Some(&work.conversation) {
            self.set_unfinished(&bench, id, None);
            return;
        }
        if work.resumes >= MAX_RESUMES {
            crate::log!("retomada[{address}]: {MAX_RESUMES} seguidas sem fechar um turno, parei");
            self.set_unfinished(&bench, id, None);
            return;
        }
        work.resumes += 1;
        let request = node
            .transcript
            .as_ref()
            .and_then(|t| last_request_at(Path::new(t), REQUEST_TAIL_BYTES, &NUDGES));
        if self.dispatch.coordination.dispatcher.resume(
            address,
            work.kind.resume_prompt(request.as_deref()),
            work.chain.clone(),
        ) {
            crate::log!(
                "retomada[{address}]: interrompido ({:?}), continua sozinho ({}ª)",
                work.kind,
                work.resumes
            );
            self.set_unfinished(&bench, id, Some(work));
        }
    }
}

#[cfg(test)]
#[path = "resume_tests.rs"]
mod tests;
