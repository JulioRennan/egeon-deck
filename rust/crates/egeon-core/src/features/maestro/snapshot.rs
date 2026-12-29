//! O que o maestro lê antes de desenhar: a bancada como está e o que cada CLI
//! aceita (ADR-066). Porte de `MaestroSnapshot.swift`; JSON pronto, porque é
//! isso que volta pelo socket.

use std::collections::BTreeMap;
use std::path::Path;

use serde_json::Value;

use crate::features::activity::model::Activity;
use crate::features::agent::model::AgentProfile;
use crate::features::agent::model_catalog::ModelCatalog;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::handler::wire;
use crate::protocol::route_replies::{
    MaestroBench, MaestroCli, MaestroEdge, MaestroFrame, MaestroModel, MaestroModels, MaestroNode,
};

/// A bancada no MESMO vocabulário do plano, para o maestro copiar um nó daqui
/// para lá. `state`, `you` e `maestro` são só de leitura.
pub fn bench(
    bench: &WorkbenchConfig,
    caller: &str,
    activity: &dyn Fn(&str) -> Option<Activity>,
) -> MaestroBench {
    MaestroBench {
        workbench: bench.name.clone(),
        path: bench.path.clone(),
        you: caller.to_owned(),
        rules: bench.rules.clone(),
        nodes: bench
            .nodes
            .iter()
            .map(|n| node(n, caller, activity(&n.id).as_ref()))
            .collect(),
        edges: bench
            .edge_list()
            .iter()
            .map(|e| MaestroEdge {
                from: e.from.clone(),
                to: e.to.clone(),
                max_sends: e.max_sends,
            })
            .collect(),
        note: "edges são as desenhadas; o maestro alcança todo terminal sem aresta, e todo agente alcança o maestro".to_owned(),
    }
}

pub fn node(node: &NodeConfig, caller: &str, activity: Option<&Activity>) -> MaestroNode {
    let mut out = MaestroNode {
        id: node.id.clone(),
        kind: kind_name(node.kind).to_owned(),
        cwd: node.cwd.clone(),
        // `Int(CGFloat)` trunca, como o `as` daqui.
        frame: node.frame().map(|f| MaestroFrame {
            x: f.x as i64,
            y: f.y as i64,
            w: f.w as i64,
            h: f.h as i64,
        }),
        maestro: node.is_maestro().then_some(true),
        approves_permissions: node.approves_team_permissions().then_some(true),
        you: (node.id == caller).then_some(true),
        state: activity.map(|a| state(a).to_owned()),
        ..MaestroNode::default()
    };
    match node.kind {
        NodeKind::Agent => {
            out.cli = Some(node.agent.clone());
            out.model = Some(node.model.clone());
            out.effort = Some(node.effort.clone());
            out.mode = node.mode.clone();
            out.ultracode = (node.ultracode == Some(true)).then_some(true);
            out.role = node.effective_prompt().map(|r| r.to_string());
            out.rules = node.effective_rules().map(|r| r.to_string());
            out.config = node.config.clone();
            out.avatar = node.avatar.clone();
            out.color = node.color.clone();
            out.description = node.description.clone();
            out.name = node.name.clone();
        }
        NodeKind::Shell => out.cmd = node.cmd.clone(),
        _ => {}
    }
    out
}

fn kind_name(kind: NodeKind) -> &'static str {
    match kind {
        NodeKind::Shell => "shell",
        NodeKind::Agent => "agent",
        NodeKind::Web => "web",
        NodeKind::Queue => "queue",
    }
}

/// Os modelos de um CLI ACP vêm da conversa: sem nenhuma aberta ainda, não há
/// o que listar nem como validar.
pub fn unknown_catalog(profile: &AgentProfile) -> String {
    format!(
        "modelos ainda desconhecidos: o {} os informa na conversa, e nenhum nó dele abriu uma ainda — suba um nó dele sem model/effort e consulte de novo",
        profile.display_name
    )
}

/// Estado em palavra fixa, não o rótulo da tela: é o que o maestro compara.
pub fn state(activity: &Activity) -> &'static str {
    match activity {
        Activity::Starting => "starting",
        Activity::Ready => "idle",
        Activity::Working => "working",
        Activity::Background => "background",
        Activity::Awaiting(_) => "awaiting",
        Activity::Waiting => "done",
        Activity::Asking => "asking",
        Activity::Retrying { .. } => "retrying",
        Activity::Failed(_) => "failed",
        Activity::Dead => "dead",
    }
}

/// Os CLIs que existem, com modelos e níveis: do catálogo do binário quando
/// há (ADR-064), senão os apelidos do `agents.json`.
/// `default` é o CLI que um nó novo sem `cli` recebe (o do maestro).
pub fn models(
    profiles: &BTreeMap<String, AgentProfile>,
    catalog: &dyn Fn(&AgentProfile) -> Option<ModelCatalog>,
    installed: &dyn Fn(&AgentProfile) -> bool,
    home: &str,
    default: Option<&str>,
) -> Value {
    let clis = crate::features::agent::store::ordered(profiles)
        .into_iter()
        .map(|(key, profile)| {
            let known = catalog(profile).filter(|c| !c.models.is_empty());
            let mut out = MaestroCli {
                cli: key.clone(),
                default: (default == Some(key.as_str())).then_some(true),
                name: profile.display_name.clone(),
                installed: installed(profile),
                accepts_model: profile.chooses_model(),
                accepts_effort: profile.chooses_effort(),
                accepts_mode: profile.speaks_acp(),
                ultracode: profile.ultracode.is_some(),
                catalog: (profile.speaks_acp() && known.is_none())
                    .then(|| unknown_catalog(profile)),
                models: None,
                modes: None,
                efforts: profile.efforts.clone().filter(|e| !e.is_empty()),
                configs: Some(
                    profile
                        .discovered_configs(Path::new(home))
                        .iter()
                        .map(|p| p.to_string_lossy().into_owned())
                        .collect::<Vec<_>>(),
                )
                .filter(|c| !c.is_empty()),
            };
            if let Some(catalog) = known {
                // Só os do fornecedor do CLI (pergunta 92): o `agy` também roda
                // Claude, mas quem quer Claude escolhe o CLI do Claude.
                let models = catalog
                    .featured()
                    .into_iter()
                    .chain(catalog.older())
                    .filter(|m| profile.is_native_model(&m.id, &m.family))
                    .map(|m| MaestroModel {
                        id: m.id.clone(),
                        label: Some(m.label.clone()),
                        family: Some(m.family.clone()),
                        efforts: Some(m.efforts.clone()),
                        default_effort: m.default_effort.clone(),
                    })
                    .collect();
                out.models = Some(models);
                let modes: Vec<_> = catalog
                    .modes
                    .iter()
                    .filter(|m| super::planner::MAESTRO_MODES.contains(&m.id.as_str()))
                    .cloned()
                    .collect();
                out.modes = Some(modes).filter(|m| !m.is_empty());
            } else if let Some(listed) = profile.models.as_ref().filter(|l| !l.is_empty()) {
                let models = listed
                    .iter()
                    .filter(|id| profile.is_native_model(id, id))
                    .map(|id| MaestroModel {
                        id: id.clone(),
                        ..MaestroModel::default()
                    })
                    .collect();
                out.models = Some(models);
            }
            out
        })
        .collect();
    wire(&MaestroModels {
        clis,
        note: "escolha cli, model e effort de cada agente pelo papel, só entre os CLIs com installed true; model é um id que models lista (no Claude Code, também o apelido da família: opus, sonnet, haiku); effort tem de estar em efforts do modelo escolhido; mode (só onde accepts_mode) é um id de modes, e sem ele o nó abre no modo padrão do CLI, que pergunta antes de editar e de rodar comando; cada CLI só com os modelos do próprio fornecedor — quem quer Claude escolhe o cli claude, Gemini o antigravity, GPT o codex; o cli omitido cai no marcado default (o seu)".to_owned(),
    })
}
