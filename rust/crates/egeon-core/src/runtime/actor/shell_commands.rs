//! A casca da janela (decisão 102): os painéis de cada bancada e as divisões
//! da janela em bancadas lado a lado.

use super::Actor;
use crate::features::workbench::panels::{Panel, Panels, normalized_order, valid_width};
use crate::features::workspace::routes::OrgEffect;
use crate::protocol::message::{CommandKind, Reply};

/// Quantas bancadas cabem lado a lado. O limite pela largura da janela é da
/// tela; este é o teto que nenhuma janela passa.
pub const MAX_SPLIT: usize = 3;

impl Actor {
    pub(super) fn shell_command(&mut self, re: u64, kind: CommandKind) -> Reply {
        match kind {
            CommandKind::SetPanels(p) => {
                let Some(index) = self.org.index_of(&p.workbench) else {
                    return unknown(re, p.workbench.as_str());
                };
                let order = normalized_order(&p.order);
                let open: Vec<Panel> = order
                    .iter()
                    .copied()
                    .filter(|x| p.open.contains(x))
                    .collect();
                if open.is_empty() {
                    return Reply::err(re, "pelo menos um painel fica aberto");
                }
                let bench = &mut self.org.state.workbenches[index];
                let chat_width =
                    valid_width(p.chat_width).or(bench.panels.as_ref().and_then(|x| x.chat_width));
                bench.panels = Some(Panels {
                    order,
                    open: open
                        .iter()
                        .copied()
                        .filter(|x| *x != Panel::Files)
                        .collect(),
                    chat_width,
                });
                let side = open.contains(&Panel::Files);
                let mut layout = bench.editor.clone().unwrap_or_default();
                layout.side = side;
                if let Some(w) = valid_width(p.files_width) {
                    layout.side_width = w;
                }
                let id = bench.id.clone();
                // O `files/…` republica junto: o editor sabe que fechou.
                self.files_set_layout(&id, layout);
                self.apply_org(vec![OrgEffect::PersistWorkbenches]);
                Reply::ok(re)
            }
            CommandKind::SplitOpen(o) => {
                let shown = self.shown();
                if shown.len() >= MAX_SPLIT {
                    return Reply::err(re, format!("no máximo {MAX_SPLIT} bancadas lado a lado"));
                }
                let target = match &o.workbench {
                    Some(w) => {
                        if self.org.index_of(w).is_none() {
                            return unknown(re, w.as_str());
                        }
                        w.to_string()
                    }
                    None => match self.next_hidden(&shown) {
                        Some(id) => id,
                        None => return Reply::err(re, "não há outra bancada para dividir"),
                    },
                };
                if shown.contains(&target) {
                    return Reply::err(re, "essa bancada já está à vista");
                }
                let mut split = shown;
                split.push(target.clone());
                self.org.state.split = split;
                self.apply_org(vec![
                    OrgEffect::Activate { id: target },
                    OrgEffect::PersistWorkbenches,
                ]);
                Reply::ok(re)
            }
            CommandKind::SplitClose(r) => {
                let id = r.workbench.to_string();
                let Some(at) = self.org.state.split.iter().position(|s| *s == id) else {
                    return Reply::err(re, "essa bancada não está numa divisão");
                };
                self.org.state.split.remove(at);
                let next = self
                    .org
                    .state
                    .split
                    .get(at.min(self.org.state.split.len().saturating_sub(1)))
                    .cloned();
                if self.org.state.split.len() < 2 {
                    self.org.state.split.clear();
                }
                let mut effects = vec![OrgEffect::PersistWorkbenches];
                if self.org.state.active_id.as_deref() == Some(id.as_str())
                    && let Some(next) = next
                {
                    effects.insert(0, OrgEffect::Activate { id: next });
                }
                self.apply_org(effects);
                Reply::ok(re)
            }
            CommandKind::SplitPlace(p) => {
                let id = p.workbench.to_string();
                if self.org.index_of(&p.workbench).is_none() {
                    return unknown(re, &id);
                }
                let mut split = self.shown();
                let slot = p.slot as usize;
                if slot >= split.len() {
                    return Reply::err(re, format!("divisão {} não existe", p.slot + 1));
                }
                match split.iter().position(|s| *s == id) {
                    Some(from) => split.swap(from, slot),
                    None => split[slot] = id.clone(),
                }
                if split.len() >= 2 {
                    self.org.state.split = split;
                }
                self.apply_org(vec![
                    OrgEffect::Activate { id },
                    OrgEffect::PersistWorkbenches,
                ]);
                Reply::ok(re)
            }
            other => Reply::err(re, format!("{} não é da casca", other.name())),
        }
    }

    /// As bancadas à vista: as divisões ou, sem divisão, a da frente.
    fn shown(&self) -> Vec<String> {
        let state = &self.org.state;
        if !state.split.is_empty() {
            return state.split.clone();
        }
        state.active_id.iter().cloned().collect()
    }

    /// A próxima bancada fora da vista: a aba à direita da da frente, dando a
    /// volta na faixa; sem aba sobrando, a primeira bancada que não é aba.
    fn next_hidden(&self, shown: &[String]) -> Option<String> {
        let state = &self.org.state;
        let tabs = &state.open_tabs;
        let start = state
            .active_id
            .as_ref()
            .and_then(|a| tabs.iter().position(|t| t == a))
            .map_or(0, |i| i + 1);
        (0..tabs.len())
            .map(|k| &tabs[(start + k) % tabs.len()])
            .find(|t| !shown.contains(t))
            .cloned()
            .or_else(|| {
                state
                    .workbenches
                    .iter()
                    .map(|w| &w.id)
                    .find(|id| !shown.contains(id) && !tabs.contains(id))
                    .cloned()
            })
    }
}

fn unknown(re: u64, id: &str) -> Reply {
    Reply::err(re, format!("bancada desconhecida '{id}'"))
}
