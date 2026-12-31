//! A atividade de cada bancada na árvore: o `workspaces` carrega o resumo
//! (trabalhando, esperando você, terminou) que a barra lateral e o trilho
//! mostram, mas o resumo muda pelos ganchos dos agentes, sem passar por
//! nenhuma ação sobre a organização. O relógio compara com o último que foi
//! à tela e republica só quando mudou.

use std::collections::BTreeMap;

use super::Actor;
use crate::features::activity::model::ActivitySummary;

#[derive(Default)]
pub(super) struct ActivityWatch {
    /// O resumo da última árvore publicada, por bancada.
    pub(super) published: BTreeMap<String, ActivitySummary>,
    /// O número do ícone que foi junto (decisão 92): ele muda também com o
    /// app indo e voltando da frente, sem o resumo mudar.
    pub(super) badge: u32,
    /// Quem espera a resposta de quem: muda sem o resumo mudar, quando um
    /// agente que já trabalhava fala com outro que também trabalhava.
    pub(super) conversations: BTreeMap<String, Vec<String>>,
}

impl Actor {
    pub(super) fn activity_tick(&mut self) {
        let now = self.dispatch.coordination.dispatcher.activity_summary();
        let badge = self.badge_of(&now);
        let conversations = self.dispatch.coordination.dispatcher.conversations();
        if now == self.activity_watch.published
            && badge == self.activity_watch.badge
            && conversations == self.activity_watch.conversations
        {
            return;
        }
        self.activity_watch.published = now;
        self.activity_watch.badge = badge;
        self.activity_watch.conversations = conversations;
        self.publish_org();
    }
}
