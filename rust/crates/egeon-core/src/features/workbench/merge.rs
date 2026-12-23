//! Um template solto numa bancada aberta (decisão 118): os nós entram somados
//! aos dela, no arranjo do template, e nada do que já está lá muda.

use std::collections::HashMap;

use super::frames;
use super::model::{WorkbenchConfig, WorkbenchTemplate};
use crate::features::canvas::placement;
use crate::features::edge::EdgeConfig;
use crate::features::node::model::{Frame, NodeConfig};

/// `sh-2` ocupado vira `sh-3`, e não `sh-2-2`: o template que se solta duas
/// vezes segue a numeração da bancada.
fn free_id(wanted: &str, taken: &dyn Fn(&str) -> bool) -> String {
    if !taken(wanted) {
        return wanted.to_owned();
    }
    let numbered = wanted
        .rsplit_once('-')
        .and_then(|(base, n)| Some((base, n.parse::<u32>().ok()?)))
        .filter(|(base, _)| !base.is_empty());
    let (base, last) = numbered.unwrap_or((wanted, 1));
    (last.saturating_add(1)..=u32::MAX)
        .map(|n| format!("{base}-{n}"))
        .find(|id| !taken(id))
        .unwrap_or_else(|| format!("{wanted}-2"))
}

/// Os nós de `template` em `bench`, com o canto do conjunto em `at`, e as
/// ligações entre eles. Devolve os nós como entraram.
pub fn add_template(
    bench: &mut WorkbenchConfig,
    template: &WorkbenchTemplate,
    at: (f64, f64),
    window: Option<(f64, f64)>,
) -> Vec<NodeConfig> {
    // O nó sem lugar gravado entra onde uma bancada nova o poria.
    let mut plan = WorkbenchConfig::new("", "", template.instantiate());
    frames::apply_default_frames(&mut plan, window);

    let placed: Vec<Frame> = plan.nodes.iter().filter_map(NodeConfig::frame).collect();
    let corner = |axis: fn(&Frame) -> f64| placed.iter().map(axis).fold(f64::INFINITY, f64::min);
    // O canvas começa em zero: quem se resgata é o conjunto, não cada nó, ou o
    // arranjo se desmancharia.
    let (dx, dy) = (
        at.0.max(0.0) - corner(|f| f.x),
        at.1.max(0.0) - corner(|f| f.y),
    );

    let mut ids: HashMap<String, String> = HashMap::new();
    // Quem tem o nome livre fica com ele, venha antes ou depois de quem não tem.
    for node in &plan.nodes {
        if !bench.nodes.iter().any(|n| n.id == node.id) {
            ids.insert(node.id.clone(), node.id.clone());
        }
    }
    let mut added = Vec::with_capacity(plan.nodes.len());
    for mut node in plan.nodes {
        let id = ids.get(&node.id).cloned().unwrap_or_else(|| {
            free_id(&node.id, &|id| {
                bench.nodes.iter().any(|n| n.id == id) || ids.values().any(|used| used == id)
            })
        });
        ids.insert(node.id.clone(), id.clone());
        node.id = id;
        if let Some(f) = node.frame() {
            node.set_frame(placement::fit(Frame {
                x: f.x + dx,
                y: f.y + dy,
                ..f
            }));
        }
        added.push(node);
    }
    bench.nodes.extend(added.iter().cloned());

    let edges = template.instantiate_edges().unwrap_or_default();
    if !edges.is_empty() {
        let all = bench.edges.get_or_insert_with(Vec::new);
        all.extend(edges.into_iter().filter_map(|e| {
            Some(EdgeConfig {
                from: ids.get(&e.from)?.clone(),
                to: ids.get(&e.to)?.clone(),
                ..e
            })
        }));
    }
    added
}
