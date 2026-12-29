use std::path::Path;
use std::time::Duration;

use super::model::AssistantChoice;
use super::service::{command, current, view};
use crate::features::agent::store::default_profiles;
use crate::features::node::model::NodeConfig;
use crate::features::workbench::model::WorkbenchConfig;

fn node(agent: &str, config: Option<&str>) -> NodeConfig {
    serde_json::from_value(serde_json::json!({
        "type": "agent", "id": "a", "agent": agent, "config": config
    }))
    .unwrap()
}

fn benches(nodes: Vec<NodeConfig>) -> Vec<WorkbenchConfig> {
    vec![WorkbenchConfig::new("deck", "/tmp/deck", nodes)]
}

fn choice(agent: &str, config: Option<&str>, model: Option<&str>) -> AssistantChoice {
    AssistantChoice {
        agent: agent.into(),
        config: config.map(Into::into),
        model: model.map(Into::into),
    }
}

#[test]
fn sem_escolha_vale_o_cli_e_a_conta_mais_usados_com_o_modelo_leve() {
    let profiles = default_profiles();
    let used = benches(vec![
        node("claude", Some("/h/.claude-b")),
        node("codex", None),
        node("claude", Some("/h/.claude-b")),
        node("claude", None),
        // Não sabe responder sem terminal: não conta.
        node("antigravity", None),
    ]);
    assert_eq!(
        current(None, &profiles, &used),
        Some(choice("claude", Some("/h/.claude-b"), Some("haiku")))
    );
    assert_eq!(
        current(None, &profiles, &[]),
        Some(choice("claude", None, Some("haiku")))
    );
}

#[test]
fn a_escolha_do_usuario_vale_enquanto_o_cli_existir() {
    let profiles = default_profiles();
    let saved = choice("codex", None, None);
    assert_eq!(
        current(Some(saved.clone()), &profiles, &[]),
        Some(saved.clone())
    );
    let gone = choice("sumiu", None, None);
    assert_eq!(current(Some(gone), &profiles, &[]).unwrap().agent, "claude");
    assert_eq!(current(Some(saved), &Default::default(), &[]), None);
}

#[test]
fn a_linha_leva_o_modelo_antes_do_pedido_e_a_conta_no_ambiente() {
    let profiles = default_profiles();
    let shot = command(
        &choice("claude", Some("/h/.claude-b"), Some("haiku")),
        &profiles["claude"],
        &[("PATH".into(), "/bin".into())],
        Path::new("/h"),
        "/data".into(),
        "P",
        Duration::from_secs(1),
    )
    .unwrap();
    assert_eq!(shot.line[shot.line.len() - 3..], ["--model", "haiku", "P"]);
    assert!(
        shot.env
            .contains(&("CLAUDE_CONFIG_DIR".into(), "/h/.claude-b".into()))
    );
    assert!(shot.env.contains(&("PATH".into(), "/bin".into())));
}

#[test]
fn o_formulario_traz_so_quem_responde_e_o_escolhido_mesmo_fora_da_lista() {
    let shown = view(
        Some(choice("claude", Some("/x/conta"), Some("claude-outro"))),
        &default_profiles(),
        Path::new("/nao-existe"),
    );
    let keys: Vec<&str> = shown.clis.iter().map(|c| c.agent.as_str()).collect();
    assert_eq!(keys, ["claude", "codex", "opencode"]);
    let claude = &shown.clis[0];
    assert_eq!(claude.configs.last().unwrap().path, "/x/conta");
    assert_eq!(claude.models.last().unwrap(), "claude-outro");
    assert_eq!(claude.light_model.as_deref(), Some("haiku"));
}
