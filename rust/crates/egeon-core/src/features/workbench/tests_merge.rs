//! Um template solto numa bancada aberta (decisão 118).

use super::merge::add_template;
use super::model::{WorkbenchConfig, WorkbenchTemplate};
use crate::features::edge::EdgeConfig;
use crate::features::node::model::{Frame, NodeConfig, NodeKind};

fn node(id: &str, x: f64, y: f64) -> NodeConfig {
    let mut node = NodeConfig::new(NodeKind::Shell, id);
    node.set_frame(Frame {
        x,
        y,
        w: 720.0,
        h: 460.0,
    });
    node
}

fn template(nodes: Vec<NodeConfig>, edges: Vec<EdgeConfig>) -> WorkbenchTemplate {
    let mut bench = WorkbenchConfig::new("molde", "~/molde", nodes);
    bench.edges = Some(edges);
    super::service::capture_template(&bench)
}

fn ids(nodes: &[NodeConfig]) -> Vec<&str> {
    nodes.iter().map(|n| n.id.as_str()).collect()
}

fn spot(node: &NodeConfig) -> (f64, f64) {
    node.frame().map(|f| (f.x, f.y)).unwrap()
}

#[test]
fn entra_no_ponto_solto_com_o_mesmo_arranjo_e_sem_mexer_no_que_havia() {
    let mut bench = WorkbenchConfig::new("deck", "~/deck", vec![node("front", 5.0, 6.0)]);
    bench.edges = Some(vec![EdgeConfig::new("front", "front", Some(9))]);
    let before = bench.clone();
    let duo = template(
        vec![node("a", 300.0, 200.0), node("b", 100.0, 900.0)],
        vec![EdgeConfig::new("a", "b", Some(7))],
    );
    let added = add_template(&mut bench, &duo, (1000.0, 2000.0), None);
    assert_eq!(ids(&added), ["a", "b"]);
    assert_eq!(spot(&added[0]), (1200.0, 2000.0));
    assert_eq!(spot(&added[1]), (1000.0, 2700.0));
    assert_eq!(bench.nodes[0], before.nodes[0]);
    assert_eq!(&bench.nodes[1..], added);
    let edges = bench.edge_list();
    assert_eq!(edges[0], before.edge_list()[0]);
    assert_eq!((edges[1].from.as_str(), edges[1].to.as_str()), ("a", "b"));
    assert_eq!(
        edges[1].max_sends,
        Some(7),
        "o limite do template vai junto"
    );
    assert_eq!(edges.len(), 2);
}

#[test]
fn perto_da_borda_o_conjunto_se_resgata_inteiro() {
    let mut bench = WorkbenchConfig::new("deck", "~/deck", vec![]);
    let duo = template(vec![node("a", 0.0, 0.0), node("b", 800.0, 0.0)], vec![]);
    let added = add_template(&mut bench, &duo, (-300.0, -20.0), None);
    assert_eq!(spot(&added[0]), (0.0, 0.0));
    assert_eq!(spot(&added[1]), (800.0, 0.0));
    assert!(bench.edges.is_none());
}

#[test]
fn nome_ocupado_ganha_numero_e_a_ligacao_vai_com_ele() {
    let mut bench = WorkbenchConfig::new("deck", "~/deck", vec![node("sh", 0.0, 0.0)]);
    let trio = template(
        vec![
            node("sh", 0.0, 0.0),
            node("sh-2", 800.0, 0.0),
            node("qa", 0.0, 500.0),
        ],
        vec![EdgeConfig::new("sh", "sh-2", None)],
    );
    let pair = |bench: &WorkbenchConfig| {
        let last = bench.edge_list().last().unwrap();
        (last.from.clone(), last.to.clone())
    };
    let first = add_template(&mut bench, &trio, (0.0, 0.0), None);
    // O `sh-2` do template estava livre: quem muda é só o `sh`.
    assert_eq!(ids(&first), ["sh-3", "sh-2", "qa"]);
    assert_eq!(pair(&bench), ("sh-3".into(), "sh-2".into()));
    let again = add_template(&mut bench, &trio, (0.0, 0.0), None);
    assert_eq!(ids(&again), ["sh-4", "sh-5", "qa-2"]);
    assert_eq!(pair(&bench), ("sh-4".into(), "sh-5".into()));
}

#[test]
fn no_sem_lugar_gravado_entra_no_layout_padrao() {
    let mut bench = WorkbenchConfig::new("deck", "~/deck", vec![]);
    let loose = template(
        vec![
            NodeConfig::new(NodeKind::Shell, "a"),
            NodeConfig::new(NodeKind::Shell, "b"),
        ],
        vec![],
    );
    let added = add_template(&mut bench, &loose, (400.0, 300.0), None);
    let corner = added
        .iter()
        .map(spot)
        .fold((f64::MAX, f64::MAX), |c, s| (c.0.min(s.0), c.1.min(s.1)));
    assert_eq!(corner, (400.0, 300.0));
    assert_ne!(spot(&added[0]), spot(&added[1]));
}
