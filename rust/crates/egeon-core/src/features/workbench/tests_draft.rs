//! O template aberto no modo canvas (decisão 117).

use super::draft::{DraftError, TemplateDraft};
use super::model::{WorkbenchConfig, WorkbenchTemplate};
use crate::features::edge::EdgeConfig;
use crate::features::node::model::{Frame, NodeConfig, NodeKind, NodeTemplate};

const SPOT: Frame = Frame {
    x: 100.0,
    y: 50.0,
    w: 720.0,
    h: 460.0,
};

fn at(x: f64, y: f64) -> Frame {
    Frame { x, y, ..SPOT }
}

fn reviewer() -> NodeTemplate {
    let mut component = NodeTemplate::new("Revisor", NodeKind::Agent);
    component.agent = Some("claude".into());
    component.avatar = Some("juiz".into());
    component
}

/// Um agente e um terminal ligados, recém-abertos de um template salvo.
fn duo() -> TemplateDraft {
    let mut draft = TemplateDraft::empty();
    draft.rename("dupla");
    draft.add_component(&reviewer(), SPOT);
    draft.add_shell(at(900.0, 50.0));
    draft.link("revisor", "sh").unwrap();
    TemplateDraft::from_template("dupla", &draft.template(), None)
}

fn pairs(template: &WorkbenchTemplate) -> Vec<(String, String)> {
    template
        .edges
        .iter()
        .flatten()
        .map(|e| (e.from.clone(), e.to.clone()))
        .collect()
}

#[test]
fn monta_do_zero_e_vira_um_template_com_nos_lugares_e_ligacoes() {
    let mut draft = TemplateDraft::empty();
    assert!(!draft.dirty);
    draft.rename("  dupla ");
    assert_eq!(draft.add_component(&reviewer(), SPOT), "revisor");
    assert_eq!(
        draft.add_component(&reviewer(), at(10.0, 700.0)),
        "revisor-2"
    );
    assert_eq!(draft.add_shell(at(900.0, -5.0)), "sh");
    draft.link("revisor", "sh").unwrap();
    draft.link("sh", "revisor").unwrap();
    assert!(draft.dirty);

    let template = draft.template();
    assert_eq!(draft.bench.name, "dupla");
    assert_eq!(template.base_path, None, "não nasceu de bancada nenhuma");
    // O que ficou para trás do (0,0) leva todos: o arranjo não muda.
    assert_eq!(template.nodes[0].frame(), Some(at(100.0, 55.0)));
    assert_eq!(template.nodes[0].avatar.as_deref(), Some("juiz"));
    assert_eq!(template.nodes[2].frame().unwrap().y, 0.0);
    assert_eq!(
        pairs(&template),
        [
            ("revisor".into(), "sh".into()),
            ("sh".into(), "revisor".into())
        ],
        "o par já ligado não se repete"
    );
}

#[test]
fn a_copia_da_bancada_leva_as_ligacoes_e_deixa_a_conversa() {
    let mut agent = NodeConfig::new(NodeKind::Agent, "claude");
    agent.conversation_id = Some("ABC".into());
    let mut bench = WorkbenchConfig::new(
        "deck",
        "~/deck",
        vec![agent, NodeConfig::new(NodeKind::Shell, "sh")],
    );
    bench.edges = Some(vec![EdgeConfig::new("claude", "sh", Some(4))]);
    let draft = TemplateDraft::from_bench("deck", &bench, None);
    assert!(draft.dirty, "ainda não existe template");
    assert_eq!(draft.source.as_deref(), Some(bench.id.as_str()));
    assert_ne!(draft.bench.id, bench.id);
    let template = draft.template();
    assert_eq!(template.nodes[0].conversation_id, None);
    assert_eq!(template.base_path.as_deref(), Some("~/deck"));
    assert_eq!(template.edges.as_ref().unwrap()[0].max_sends, Some(4));
    assert!(template.nodes.iter().all(|n| n.frame().is_some()));
}

#[test]
fn renomear_o_terminal_leva_as_ligacoes() {
    let mut draft = duo();
    assert!(!draft.dirty);
    let id = draft
        .set_shell("sh", "", Some(" pnpm dev ".into()), Some("  ".into()))
        .unwrap();
    assert_eq!(id, "dev", "sem nome, sai do comando");
    let template = draft.template();
    assert_eq!(template.nodes[1].cmd.as_deref(), Some("pnpm dev"));
    assert_eq!(template.nodes[1].cwd, None);
    assert_eq!(pairs(&template)[0], ("revisor".into(), "dev".into()));
    assert_eq!(draft.add_shell(SPOT), "sh");
    assert_eq!(draft.add_shell(SPOT), "sh-2");
    assert_eq!(draft.set_shell("sh-2", "", None, None).unwrap(), "sh-2");
    // O nome do vizinho não se toma.
    assert_eq!(
        draft.set_shell("dev", "Revisor", None, None).unwrap(),
        "revisor-2"
    );
    assert_eq!(
        draft.set_shell("revisor", "x", None, None),
        Err(DraftError::NotAShell("revisor".into()))
    );
}

#[test]
fn a_ligacao_gira_ganha_limite_e_sai() {
    let mut draft = duo();
    draft.turn("sh", "revisor").unwrap();
    assert_eq!(pairs(&draft.template()).len(), 1);
    draft.limit("revisor", "sh", Some(7)).unwrap();
    assert_eq!(draft.template().edges.unwrap()[0].max_sends, Some(7));
    draft.unlink("sh", "revisor").unwrap();
    assert_eq!(draft.template().edges, None);
    assert_eq!(
        draft.turn("sh", "revisor"),
        Err(DraftError::NoLink("sh".into(), "revisor".into()))
    );
    assert!(draft.link("revisor", "revisor").is_err());
}

#[test]
fn tirar_o_no_leva_as_ligacoes_dele() {
    let mut draft = duo();
    draft.remove("sh").unwrap();
    assert!(draft.dirty);
    assert_eq!(draft.template().edges, None);
    assert_eq!(
        draft.remove("sh"),
        Err(DraftError::UnknownNode("sh".into()))
    );
}

/// O canvas que se abre para a esquerda empurra todos juntos: não há o que
/// salvar. Um card que anda, há.
#[test]
fn so_o_card_que_anda_deixa_o_que_salvar() {
    let mut draft = duo();
    let all = |dx: f64, extra: f64| {
        vec![
            ("revisor".to_owned(), at(100.0 + dx, 50.0)),
            ("sh".to_owned(), at(900.0 + dx + extra, 50.0)),
        ]
    };
    draft.place(&all(0.0, 0.0)).unwrap();
    draft.place(&all(300.0, 0.0)).unwrap();
    assert!(!draft.dirty);
    draft.place(&all(300.0, 20.0)).unwrap();
    assert!(draft.dirty);
}

#[test]
fn template_estragado_a_mao_abre_sem_as_ligacoes() {
    let raw = r#"{"nodes": [{"type": "shell", "id": "a"}, {"type": "shell", "id": "b"}],
                  "edges": "x"}"#;
    let template: WorkbenchTemplate = serde_json::from_str(raw).unwrap();
    assert_eq!((template.nodes.len(), template.edges.clone()), (2, None));

    let raw = raw.replace(
        r#""x""#,
        r#"[{"from": "a", "to": "b"}, {"from": "a", "to": "c"}]"#,
    );
    let template: WorkbenchTemplate = serde_json::from_str(&raw).unwrap();
    assert_eq!(template.instantiate_edges().unwrap().len(), 1);
}
