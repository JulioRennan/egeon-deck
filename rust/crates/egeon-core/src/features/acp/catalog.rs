//! O modelo e o esforço que um agente ACP oferece, lidos dos seletores da
//! sessão (`configOptions`): a família no seletor `model`, o nível no
//! `thought_level`. É o catálogo do cabeçalho do nó, como o do Claude Code,
//! só que vindo da conversa aberta em vez do binário.
//!
//! O seletor de esforço só descreve a família em uso. Os níveis das outras
//! saem da lista de modelos do `session/new`, em que o `agy` dá um id por par
//! família-nível (`gemini-4-neon-high`); família sem par nenhum, mas com id
//! próprio (`gemini-pro-orchestrator`), não tem esforço.
//!
//! O catálogo só existe com a conversa aberta; o maestro precisa dele antes,
//! para escolher o modelo de um nó que ainda vai subir. Por isso o último fica
//! guardado no flavor, um arquivo por binário (como o do Claude Code vale para
//! o `claude`).

use std::fs;
use std::path::{Path, PathBuf};

use super::model::{ConfigOption, SessionModels};
use crate::features::agent::model_catalog::{CatalogMode, CatalogModel, ModelCatalog};

/// A categoria do seletor de modelo (a família).
pub const MODEL: &str = "model";
/// A categoria do seletor de esforço.
pub const THOUGHT_LEVEL: &str = "thought_level";
/// A categoria do seletor de modo (quanto o agente pergunta antes de agir).
pub const MODE: &str = "mode";

/// Uma família que o seletor oferece e os níveis de esforço dela, do menor para
/// o maior. Vazio: a família não tem esforço.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Family {
    pub value: String,
    pub name: String,
    pub efforts: Vec<String>,
}

/// O cabeçalho da conversa: as famílias, o que está em uso e o id de cada
/// seletor, para o `session/set_config_option`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AcpCatalog {
    pub families: Vec<Family>,
    pub model: Option<String>,
    pub effort: Option<String>,
    pub model_config: Option<String>,
    pub effort_config: Option<String>,
    /// Os modos que o seletor oferece, o em uso e o id do seletor.
    pub modes: Vec<CatalogMode>,
    pub mode: Option<String>,
    pub mode_config: Option<String>,
}

impl AcpCatalog {
    pub fn family(&self, value: &str) -> Option<&Family> {
        self.families.iter().find(|f| f.value == value)
    }

    /// Os níveis da família `value`; da em uso quando é `None`.
    pub fn efforts_of(&self, value: Option<&str>) -> &[String] {
        value
            .or(self.model.as_deref())
            .and_then(|v| self.family(v))
            .map_or(&[], |f| f.efforts.as_slice())
    }

    pub fn offers_effort(&self) -> bool {
        self.families.iter().any(|f| !f.efforts.is_empty())
    }

    /// As famílias no formato do catálogo do maestro: o id é o valor do
    /// seletor, que é o que o `set_config_option` recebe.
    pub fn models(&self) -> ModelCatalog {
        let models = self
            .families
            .iter()
            .map(|f| {
                let mut model = CatalogModel::new(&f.value, &f.value, &f.name);
                model.efforts.clone_from(&f.efforts);
                model
            })
            .collect();
        let mut catalog = ModelCatalog::new(models, None);
        catalog.modes.clone_from(&self.modes);
        catalog
    }

    pub fn mode_label(&self, value: &str) -> String {
        self.modes
            .iter()
            .find(|m| m.id == value)
            .map_or_else(|| value.to_owned(), |m| m.label.clone())
    }
}

/// O binário do perfil (`agy`, mesmo vindo por caminho): a chave do catálogo
/// guardado.
pub fn cache_key(command: &[String]) -> Option<String> {
    let name = Path::new(command.first()?).file_name()?.to_str()?;
    let safe = !name.is_empty()
        && name
            .chars()
            .all(|c| c.is_alphanumeric() || "-_.".contains(c));
    (safe && !name.starts_with('.')).then(|| name.to_owned())
}

pub fn cache_file(home: &Path, key: &str) -> PathBuf {
    home.join("acp-models").join(format!("{key}.json"))
}

pub fn load_cache(file: &Path) -> Option<ModelCatalog> {
    crate::features::json_file::parse(&fs::read(file).ok()?).ok()
}

/// Grava o catálogo. Um arquivo por binário: nenhum nó apaga o de outro CLI.
/// Cada gravação tem o seu `.tmp`: dois nós do mesmo CLI abrindo juntos não
/// intercalam bytes no mesmo arquivo, e o último a renomear vale.
pub fn save_cache(file: &Path, catalog: &ModelCatalog) -> std::io::Result<()> {
    use std::sync::atomic::{AtomicU64, Ordering};
    static NEXT: AtomicU64 = AtomicU64::new(0);
    if let Some(dir) = file.parent() {
        fs::create_dir_all(dir)?;
    }
    let text = serde_json::to_string_pretty(catalog).map_err(std::io::Error::other)?;
    let mut partial = file.as_os_str().to_owned();
    partial.push(format!(
        ".{}.{}.tmp",
        std::process::id(),
        NEXT.fetch_add(1, Ordering::Relaxed)
    ));
    let partial = PathBuf::from(partial);
    let written = fs::write(&partial, text).and_then(|()| fs::rename(&partial, file));
    if written.is_err() {
        let _ = fs::remove_file(&partial);
    }
    written
}

/// O seletor da categoria, ou, para agente que não a declara, o de id igual.
pub fn selector<'a>(config: &'a [ConfigOption], category: &str) -> Option<&'a ConfigOption> {
    config
        .iter()
        .find(|o| o.category.as_deref() == Some(category))
        .or_else(|| config.iter().find(|o| o.id == category))
}

/// Junta aos níveis já vistos os do seletor de agora, na ordem dele: o seletor
/// some ou encolhe quando a família em uso não tem esforço, e as outras famílias
/// continuam precisando da escala inteira.
pub fn remember_levels(seen: &mut Vec<String>, config: &[ConfigOption]) {
    let Some(effort) = selector(config, THOUGHT_LEVEL) else {
        return;
    };
    for choice in &effort.options {
        if !seen.contains(&choice.value) {
            seen.push(choice.value.clone());
        }
    }
}

/// O catálogo da conversa. `seen` são os níveis já vistos
/// ([`remember_levels`]), na ordem do agente.
pub fn catalog(
    config: &[ConfigOption],
    models: Option<&SessionModels>,
    seen: &[String],
) -> AcpCatalog {
    let model = selector(config, MODEL);
    let effort = selector(config, THOUGHT_LEVEL);
    let mode = selector(config, MODE);
    let current = model.and_then(|o| o.current_value.clone());
    let selector_levels: Vec<String> = effort
        .map(|o| o.options.iter().map(|c| c.value.clone()).collect())
        .unwrap_or_default();
    let families = model
        .map(|o| {
            o.options
                .iter()
                .map(|choice| {
                    let in_use = current.as_deref() == Some(choice.value.as_str());
                    Family {
                        value: choice.value.clone(),
                        name: if choice.name.is_empty() {
                            choice.value.clone()
                        } else {
                            choice.name.clone()
                        },
                        efforts: levels_of(&choice.value, in_use, &selector_levels, seen, models),
                    }
                })
                .collect()
        })
        .unwrap_or_default();
    AcpCatalog {
        families,
        model: current,
        effort: effort.and_then(|o| o.current_value.clone()),
        model_config: model.map(|o| o.id.clone()),
        effort_config: effort.map(|o| o.id.clone()),
        modes: mode
            .map(|o| {
                o.options
                    .iter()
                    .map(|c| CatalogMode {
                        id: c.value.clone(),
                        label: if c.name.is_empty() {
                            c.value.clone()
                        } else {
                            c.name.clone()
                        },
                        description: c.description.clone().filter(|d| !d.is_empty()),
                    })
                    .collect()
            })
            .unwrap_or_default(),
        mode: mode.and_then(|o| o.current_value.clone()),
        mode_config: mode.map(|o| o.id.clone()),
    }
}

fn levels_of(
    family: &str,
    in_use: bool,
    selector_levels: &[String],
    seen: &[String],
    models: Option<&SessionModels>,
) -> Vec<String> {
    let ids: Vec<&str> = models
        .map(|m| {
            m.available_models
                .iter()
                .map(|m| m.model_id.as_str())
                .collect()
        })
        .unwrap_or_default();
    let paired: Vec<String> = seen
        .iter()
        .filter(|level| ids.iter().any(|id| *id == format!("{family}-{level}")))
        .cloned()
        .collect();
    if !paired.is_empty() || ids.contains(&family) {
        return paired;
    }
    // A lista de modelos não diz nada desta família (ausente, ou sem par nem
    // id próprio): a em uso tem o que o seletor diz, e as outras, por falta de
    // quem diga, a escala inteira.
    if in_use {
        selector_levels.to_vec()
    } else {
        seen.to_vec()
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;
    use crate::features::acp::model::SessionSetup;

    fn setup() -> SessionSetup {
        serde_json::from_value(json!({
            "sessionId": "s",
            "models": {"currentModelId": "gemini-4-neon-high", "availableModels": [
                {"modelId": "gemini-4-neon-high", "name": "Gemini 4 Neon (High)"},
                {"modelId": "gemini-4-neon-low", "name": "Gemini 4 Neon (Low)"},
                {"modelId": "gemini-4-neon-xhigh", "name": "Gemini 4 Neon (XHigh)"},
                {"modelId": "gemini-pro-orchestrator", "name": "Orchestrator"},
                {"modelId": "claude-opus-5-5-low", "name": "Claude Opus 5.5 (Low)"},
                {"modelId": "claude-opus-5-5-high", "name": "Claude Opus 5.5 (High)"}
            ]},
            "configOptions": [
                {"id": "model", "category": "model", "currentValue": "gemini-4-neon", "options": [
                    {"value": "gemini-4-neon", "name": "Gemini 4 Neon"},
                    {"value": "gemini-pro-orchestrator", "name": "Orchestrator"},
                    {"value": "claude-opus-5-5", "name": "Claude Opus 5.5"}
                ]},
                {"id": "thought_level", "category": "thought_level", "currentValue": "high",
                 "options": [{"value": "low"}, {"value": "medium"}, {"value": "high"}, {"value": "xhigh"}]},
                {"id": "mode", "category": "mode", "currentValue": "default", "options": [
                    {"value": "default", "name": "Default", "description": "Ask before edits."},
                    {"value": "plan", "name": "Plan"}
                ]}
            ]
        }))
        .expect("sessão")
    }

    #[test]
    fn familia_e_niveis_pelos_pares_da_lista_de_modelos() {
        let setup = setup();
        let mut seen = Vec::new();
        remember_levels(&mut seen, &setup.config_options);
        let catalog = catalog(&setup.config_options, setup.models.as_ref(), &seen);
        assert_eq!(catalog.model.as_deref(), Some("gemini-4-neon"));
        assert_eq!(catalog.effort.as_deref(), Some("high"));
        assert_eq!(catalog.effort_config.as_deref(), Some("thought_level"));
        let levels: Vec<(&str, Vec<&str>)> = catalog
            .families
            .iter()
            .map(|f| {
                (
                    f.value.as_str(),
                    f.efforts.iter().map(String::as_str).collect(),
                )
            })
            .collect();
        assert_eq!(
            levels,
            [
                ("gemini-4-neon", vec!["low", "high", "xhigh"]),
                ("gemini-pro-orchestrator", vec![]),
                ("claude-opus-5-5", vec!["low", "high"]),
            ]
        );
        assert_eq!(catalog.efforts_of(None), ["low", "high", "xhigh"]);
        assert_eq!(catalog.mode.as_deref(), Some("default"));
        assert_eq!(catalog.mode_config.as_deref(), Some("mode"));
        assert_eq!(catalog.mode_label("plan"), "Plan");
        assert_eq!(
            catalog.modes[0].description.as_deref(),
            Some("Ask before edits.")
        );
        assert_eq!(catalog.models().modes, catalog.modes);
        assert!(
            catalog
                .efforts_of(Some("gemini-pro-orchestrator"))
                .is_empty()
        );
    }

    #[test]
    fn sem_lista_de_modelos_o_seletor_vale_para_a_familia_em_uso() {
        let setup = setup();
        let mut seen = Vec::new();
        remember_levels(&mut seen, &setup.config_options);
        let catalog = catalog(&setup.config_options, None, &seen);
        assert_eq!(catalog.efforts_of(None).len(), 4);
        assert_eq!(catalog.efforts_of(Some("claude-opus-5-5")).len(), 4);
    }

    #[test]
    fn o_catalogo_guardado_volta_igual_e_a_chave_e_o_binario() {
        let setup = setup();
        let mut seen = Vec::new();
        remember_levels(&mut seen, &setup.config_options);
        let models = catalog(&setup.config_options, setup.models.as_ref(), &seen).models();
        let neon = models.model_for(Some("gemini-4-neon")).expect("família");
        assert_eq!(neon.label, "Gemini 4 Neon");
        assert_eq!(neon.efforts, ["low", "high", "xhigh"]);
        assert!(
            models
                .model_for(Some("gemini-pro-orchestrator"))
                .is_some_and(|m| m.efforts.is_empty())
        );

        let home = tempfile::tempdir().expect("pasta");
        let key = cache_key(&["/opt/bin/agy".to_owned(), "acp".to_owned()]).expect("chave");
        assert_eq!(key, "agy");
        let file = cache_file(home.path(), &key);
        assert_eq!(load_cache(&file), None);
        save_cache(&file, &models).expect("grava");
        assert_eq!(load_cache(&file), Some(models));
        assert_eq!(cache_key(&[]), None);
        assert_eq!(cache_key(&["..".to_owned()]), None);
    }

    #[test]
    fn niveis_vistos_sobrevivem_ao_seletor_que_some() {
        let mut seen = vec!["low".to_owned()];
        let setup = setup();
        remember_levels(&mut seen, &setup.config_options);
        assert_eq!(seen, ["low", "medium", "high", "xhigh"]);
        let without: Vec<ConfigOption> = setup
            .config_options
            .iter()
            .filter(|o| o.id != "thought_level")
            .cloned()
            .collect();
        remember_levels(&mut seen, &without);
        assert_eq!(seen.len(), 4);
        let catalog = catalog(&without, setup.models.as_ref(), &seen);
        assert_eq!(catalog.effort_config, None);
        assert_eq!(catalog.efforts_of(Some("claude-opus-5-5")), ["low", "high"]);
    }
}
