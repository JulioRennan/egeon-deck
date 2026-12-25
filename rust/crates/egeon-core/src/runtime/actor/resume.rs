//! Quem foi interrompido volta a trabalhar sozinho (decisão 129). A cada tique
//! o trabalho aberto de cada agente vai para o disco; quando o terminal dele
//! sobe de novo na mesma conversa, o app manda continuar.

use std::path::Path;
use std::time::{Duration, SystemTime};

use super::Actor;
use crate::features::agent::claude::transcript::last_request_at;
use crate::features::dispatch::unfinished::{
    MAX_RESUMES, NUDGES, OpenWork, Unfinished, UnfinishedStore,
};

/// Bancada parada há mais que isto não retoma ao abrir o app: o pedido já é
/// assunto velho, e gastar por conta própria surpreenderia.
const STALE: Duration = Duration::from_secs(24 * 60 * 60);

/// Quanto do fim do transcript é lido atrás do pedido em curso: num turno longo
/// ele fica megabytes acima do fim. Uma vez por retomada.
const REQUEST_TAIL_BYTES: u64 = 8 * 1024 * 1024;

impl Actor {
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
