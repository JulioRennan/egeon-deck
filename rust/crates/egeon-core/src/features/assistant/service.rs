//! Quem responde pelo Egeon e com que linha de comando.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::time::Duration;

use super::model::AssistantChoice;
use crate::features::agent::model::AgentProfile;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::path_text::abbreviate_tilde;
use crate::features::workbench::model::WorkbenchConfig;
use crate::ports::runner::OneShot;
use crate::protocol::app::{AssistantCli, AssistantConfig, AssistantView};

type Profiles = BTreeMap<String, AgentProfile>;

/// O CLI sabe dar uma resposta só, sem TUI.
fn answers(profile: &AgentProfile) -> bool {
    profile.one_shot_line("", None).is_some()
}

/// A escolha em vigor: a do usuário enquanto o CLI dela existir; senão, a
/// automática.
pub fn current(
    saved: Option<AssistantChoice>,
    profiles: &Profiles,
    benches: &[WorkbenchConfig],
) -> Option<AssistantChoice> {
    saved
        .filter(|c| profiles.get(&c.agent).is_some_and(answers))
        .or_else(|| automatic(profiles, benches))
}

/// O CLI que você mais usa, na conta em que mais o usa e com o modelo leve
/// dele. Sem agente nenhum nas bancadas, o Claude ou o primeiro que souber.
fn automatic(profiles: &Profiles, benches: &[WorkbenchConfig]) -> Option<AssistantChoice> {
    let nodes: Vec<&NodeConfig> = benches
        .iter()
        .flat_map(|b| &b.nodes)
        .filter(|n| n.kind == NodeKind::Agent)
        .collect();
    let known = |key: &String| profiles.get(key).is_some_and(answers);
    let agent = most_common(nodes.iter().filter_map(|n| n.agent.clone()).filter(known))
        .or_else(|| Some("claude".to_owned()).filter(known))
        .or_else(|| profiles.keys().find(|k| known(k)).cloned())?;
    let config = most_common(
        nodes
            .iter()
            .filter(|n| n.agent.as_ref() == Some(&agent))
            .map(|n| n.config.clone()),
    )
    .flatten();
    let model = profiles.get(&agent)?.light_model.clone();
    Some(AssistantChoice {
        agent,
        config,
        model,
    })
}

/// O valor que mais se repete; no empate, o primeiro na ordem dele.
fn most_common<T: Ord>(values: impl Iterator<Item = T>) -> Option<T> {
    let mut counts: BTreeMap<T, usize> = BTreeMap::new();
    for value in values {
        *counts.entry(value).or_default() += 1;
    }
    let top = counts.values().copied().max()?;
    counts.into_iter().find(|(_, n)| *n == top).map(|(v, _)| v)
}

/// O processo que responde a `request`. Sem o endereço de terminal nenhum no
/// ambiente: um gancho que rode lá dentro não pode se passar por um agente.
pub fn command(
    choice: &AssistantChoice,
    profile: &AgentProfile,
    base: &[(String, String)],
    home: &Path,
    cwd: PathBuf,
    request: &str,
    timeout: Duration,
) -> Option<OneShot> {
    let line = profile.one_shot_line(request, choice.model.as_deref())?;
    let mut env: BTreeMap<String, String> = base.iter().cloned().collect();
    env.extend(profile.resolved_environment(home));
    if let (Some(config), Some(variable)) = (&choice.config, &profile.config_env) {
        env.insert(variable.clone(), config.clone());
    }
    Some(OneShot {
        line,
        cwd,
        env: env.into_iter().collect(),
        input: None,
        timeout,
    })
}

/// O formulário pronto: a escolha em vigor e o que cada CLI oferece. O que
/// está escolhido e não foi achado no disco (ou na lista de modelos) entra
/// mesmo assim, para a tela não mostrar outra coisa.
pub fn view(choice: Option<AssistantChoice>, profiles: &Profiles, home: &Path) -> AssistantView {
    let clis = profiles
        .iter()
        .filter(|(_, p)| answers(p))
        .map(|(key, profile)| {
            let chosen = choice.as_ref().filter(|c| &c.agent == key);
            cli(key, profile, chosen, home)
        })
        .collect();
    AssistantView {
        agent: choice.as_ref().map(|c| c.agent.clone()),
        config: choice.as_ref().and_then(|c| c.config.clone()),
        model: choice.and_then(|c| c.model),
        clis,
    }
}

fn cli(
    key: &str,
    profile: &AgentProfile,
    chosen: Option<&AssistantChoice>,
    home: &Path,
) -> AssistantCli {
    let default = profile.default_config_path(home);
    let mut paths: Vec<String> = Vec::new();
    if profile.config_env.is_some() {
        paths = profile
            .discovered_configs(home)
            .into_iter()
            .filter(|p| Some(p) != default.as_ref())
            .map(|p| p.to_string_lossy().into_owned())
            .collect();
        if let Some(config) = chosen.and_then(|c| c.config.clone())
            && !paths.contains(&config)
        {
            paths.push(config);
        }
    }
    let mut models = if profile.offers_models() {
        profile.models.clone().unwrap_or_default()
    } else {
        Vec::new()
    };
    if let Some(model) = chosen.and_then(|c| c.model.clone())
        && !models.contains(&model)
    {
        models.push(model);
    }
    AssistantCli {
        agent: key.to_owned(),
        name: profile.display_name.clone(),
        configs: paths
            .into_iter()
            .map(|path| AssistantConfig {
                label: abbreviate_tilde(&path, &home.to_string_lossy()),
                path,
            })
            .collect(),
        models,
        light_model: profile.light_model.clone(),
    }
}
