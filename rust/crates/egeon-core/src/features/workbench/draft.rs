//! O template aberto no modo canvas (decisão 117): uma planta em memória, que
//! só chega ao `templates.json` quando se salva. Nada aqui sobe processo.
//!
//! Por dentro é uma bancada sem organização, para as regras de id, de lugar e
//! de ligação serem as mesmas do canvas.

use super::frames;
use super::model::{ViewMode, WorkbenchConfig, WorkbenchTemplate};
use super::service::capture_template;
use crate::commons::ids::NodeId;
use crate::features::canvas::{edges, placement};
use crate::features::edge::model::{EdgeConfig, EdgeLink};
use crate::features::node::edit::{self, NewNode};
use crate::features::node::model::{Frame, NodeConfig, NodeKind, NodeTemplate};
use crate::features::node::{form, service as node_service};

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum DraftError {
    #[error("nó desconhecido '{0}'")]
    UnknownNode(String),
    #[error("'{0}' não é um terminal comum")]
    NotAShell(String),
    #[error("não existe ligação entre '{0}' e '{1}'")]
    NoLink(String, String),
    #[error("{0}")]
    Link(String),
}

#[derive(Debug, Clone)]
pub struct TemplateDraft {
    /// Os nós, as ligações e o nome digitado; o `id` é o do rascunho.
    pub bench: WorkbenchConfig,
    /// O template que se edita. Ausente, salvar cria um.
    pub origin: Option<String>,
    /// A bancada copiada, que passa a ter origem quando se salva.
    pub source: Option<String>,
    /// Há o que salvar.
    pub dirty: bool,
    base_path: Option<String>,
    view: Option<ViewMode>,
}

/// O tamanho mínimo de um nó. O lugar fica como veio: a planta se estende para
/// os quatro lados, e quem a traz para dentro do canvas é o salvar.
fn sized(frame: Frame) -> Frame {
    Frame {
        x: frame.x,
        y: frame.y,
        ..placement::fit(frame)
    }
}

/// O canvas de uma bancada começa em (0,0): o que passou para trás leva o
/// conjunto todo para a frente, sem mudar o arranjo.
fn inside(nodes: &mut [NodeConfig]) {
    let frames = || nodes.iter().filter_map(NodeConfig::frame);
    let back = |least: f64| if least < 0.0 { -least } else { 0.0 };
    let dx = back(frames().map(|f| f.x).fold(0.0, f64::min));
    let dy = back(frames().map(|f| f.y).fold(0.0, f64::min));
    if (dx, dy) == (0.0, 0.0) {
        return;
    }
    for node in nodes {
        if let Some(frame) = node.frame() {
            node.set_frame(Frame {
                x: frame.x + dx,
                y: frame.y + dy,
                ..frame
            });
        }
    }
}

impl TemplateDraft {
    pub fn empty() -> Self {
        Self {
            bench: WorkbenchConfig::new("", "", Vec::new()),
            origin: None,
            source: None,
            dirty: false,
            base_path: None,
            view: None,
        }
    }

    pub fn from_template(
        name: &str,
        template: &WorkbenchTemplate,
        window: Option<(f64, f64)>,
    ) -> Self {
        let mut draft = Self::filled(name, template, window);
        draft.origin = Some(name.to_owned());
        draft
    }

    /// A bancada copiada, com `name` sugerido. Nasce por salvar.
    pub fn from_bench(name: &str, bench: &WorkbenchConfig, window: Option<(f64, f64)>) -> Self {
        let mut draft = Self::filled(name, &capture_template(bench), window);
        draft.source = Some(bench.id.clone());
        draft.dirty = true;
        draft
    }

    fn filled(name: &str, template: &WorkbenchTemplate, window: Option<(f64, f64)>) -> Self {
        let path = template.base_path.clone().unwrap_or_default();
        let mut bench = WorkbenchConfig::new(name, path, template.instantiate());
        bench.edges = template.instantiate_edges();
        frames::apply_default_frames(&mut bench, window);
        Self {
            bench,
            base_path: template.base_path.clone(),
            view: template.view,
            ..Self::empty()
        }
    }

    pub fn template(&self) -> WorkbenchTemplate {
        let mut template = WorkbenchTemplate {
            base_path: self.base_path.clone(),
            view: self.view,
            ..capture_template(&self.bench)
        };
        inside(&mut template.nodes);
        template
    }

    /// Salvo com `name`: daqui em diante é dele que se trata.
    pub fn saved_as(&mut self, name: &str) {
        name.clone_into(&mut self.bench.name);
        self.origin = Some(name.to_owned());
        self.source = None;
        self.dirty = false;
    }

    /// O template que se edita foi excluído: o que está na tela passa a ser um
    /// novo, e salvar o cria de propósito.
    pub fn orphan(&mut self) {
        self.origin = None;
        self.dirty = true;
    }

    pub fn rename(&mut self, name: &str) {
        let name = name.trim();
        if self.bench.name != name {
            name.clone_into(&mut self.bench.name);
            self.dirty = true;
        }
    }

    fn position(&self, id: &str) -> Result<usize, DraftError> {
        self.bench
            .nodes
            .iter()
            .position(|n| n.id == id)
            .ok_or_else(|| DraftError::UnknownNode(id.to_owned()))
    }

    fn push(&mut self, mut node: NodeConfig, frame: Frame) -> String {
        node.set_frame(sized(frame));
        let id = node.id.clone();
        self.bench.nodes.push(node);
        self.dirty = true;
        id
    }

    pub fn add_component(&mut self, component: &NodeTemplate, frame: Frame) -> String {
        let prefix = NodeId::slug(&component.name);
        let id = edit::next_id(prefix.as_str(), &self.bench);
        self.push(node_service::instantiate(component, &id), frame)
    }

    /// Um terminal comum: sem comando, o shell da pasta da bancada.
    pub fn add_shell(&mut self, frame: Frame) -> String {
        let node = edit::new_node(NodeKind::Shell, NewNode::default(), &self.bench);
        self.push(node, frame)
    }

    /// O nome, o comando e a pasta de um terminal comum. As ligações seguem o
    /// nome novo. Devolve o id que ficou.
    pub fn set_shell(
        &mut self,
        id: &str,
        name: &str,
        command: Option<String>,
        cwd: Option<String>,
    ) -> Result<String, DraftError> {
        let position = self.position(id)?;
        if self.bench.nodes[position].kind != NodeKind::Shell {
            return Err(DraftError::NotAShell(id.to_owned()));
        }
        let filled =
            |text: Option<String>| text.map(|t| t.trim().to_owned()).filter(|t| !t.is_empty());
        let (command, cwd) = (filled(command), filled(cwd));
        let wanted = NodeId::slug(&form::shell_name(name, command.as_deref()));
        // Livre entre os OUTROS: o `sh-2` que continua sem nome não vira `sh-3`.
        let mut others = self.bench.clone();
        others.nodes.remove(position);
        let renamed = edit::next_id(wanted.as_str(), &others);
        let node = &mut self.bench.nodes[position];
        if (&node.id, &node.cmd, &node.cwd) == (&renamed, &command, &cwd) {
            return Ok(renamed);
        }
        (node.id, node.cmd, node.cwd) = (renamed.clone(), command, cwd);
        for edge in self.bench.edges.iter_mut().flatten() {
            for end in [&mut edge.from, &mut edge.to] {
                if end == id {
                    end.clone_from(&renamed);
                }
            }
        }
        self.dirty = true;
        Ok(renamed)
    }

    /// Os lugares novos. O canvas que se abre para a esquerda desloca todos
    /// juntos: a planta é a mesma, e não há o que salvar por isso.
    pub fn place(&mut self, moved: &[(String, Frame)]) -> Result<(), DraftError> {
        let mut steps = Vec::new();
        for (id, frame) in moved {
            let position = self.position(id)?;
            let frame = sized(*frame);
            let before = self.bench.nodes[position].frame();
            steps
                .push(before.map(|b| (frame.x - b.x, frame.y - b.y, frame.w - b.w, frame.h - b.h)));
            self.bench.nodes[position].set_frame(frame);
        }
        let still = steps.iter().all(|s| *s == Some((0.0, 0.0, 0.0, 0.0)));
        let shifted = moved.len() > 1
            && moved.len() == self.bench.nodes.len()
            && steps.iter().all(|s| {
                *s == steps[0] && matches!(s, Some((_, _, w, h)) if *w == 0.0 && *h == 0.0)
            });
        if !still && !shifted {
            self.dirty = true;
        }
        Ok(())
    }

    pub fn remove(&mut self, id: &str) -> Result<(), DraftError> {
        edit::remove_node(&mut self.bench, id)
            .map(|_| self.dirty = true)
            .ok_or_else(|| DraftError::UnknownNode(id.to_owned()))
    }

    /// Liga como o arrasto liga: nos dois sentidos. O par já ligado fica.
    pub fn link(&mut self, from: &str, to: &str) -> Result<(), DraftError> {
        edges::check_link(&self.bench, from, to).map_err(DraftError::Link)?;
        let edge = EdgeConfig::with_default_limit(from, to);
        self.dirty |= edges::add(&mut self.bench, edge).changed;
        Ok(())
    }

    fn linked(&self, a: &str, b: &str) -> Result<EdgeLink, DraftError> {
        let pair = EdgeLink::pair(a, b);
        EdgeLink::collapse(self.bench.edge_list())
            .into_iter()
            .find(|l| (l.a.as_str(), l.b.as_str()) == pair)
            .ok_or_else(|| DraftError::NoLink(a.to_owned(), b.to_owned()))
    }

    pub fn unlink(&mut self, a: &str, b: &str) -> Result<(), DraftError> {
        let link = self.linked(a, b)?;
        self.dirty |= edges::remove(&mut self.bench, &link).changed;
        Ok(())
    }

    /// Ida, ida e volta, volta.
    pub fn turn(&mut self, a: &str, b: &str) -> Result<(), DraftError> {
        let link = self.linked(a, b)?;
        self.dirty |= edges::cycle_direction(&mut self.bench, &link).changed;
        Ok(())
    }

    /// Quantas idas e voltas; `None` tira o limite.
    pub fn limit(&mut self, a: &str, b: &str, limit: Option<u32>) -> Result<(), DraftError> {
        let link = self.linked(a, b)?;
        let typed = limit.map(|n| n.to_string()).unwrap_or_default();
        self.dirty |= edges::edit_limit(&mut self.bench, &link, &typed).changed;
        Ok(())
    }

    /// O componente mudou de nome com o template aberto.
    pub fn relink_component(&mut self, previous: &str, name: &str) {
        for node in &mut self.bench.nodes {
            if node.component.as_deref() == Some(previous) {
                node.component = Some(name.to_owned());
            }
        }
    }
}
