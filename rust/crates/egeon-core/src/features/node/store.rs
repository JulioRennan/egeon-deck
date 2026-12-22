//! `components.json`: os componentes (presets de nó), nome → componente.
//!
//! O arquivo continua se chamando `components.json` — é editado à mão e já
//! existe nas duas casas. Caminho como parâmetro; chamado de `spawn_blocking`.

use std::collections::BTreeMap;
use std::path::Path;

use super::model::{NodeTemplate, decode_components};
use crate::features::json_file::{PersistError, free_key, read_bytes, write_pretty};

pub const FILE: &str = "components.json";

/// Arquivo ausente ou ilegível é mapa vazio. Nó de tipo aposentado é pulado;
/// qualquer outro erro esvazia o mapa, como no Swift.
pub fn load(path: &Path) -> BTreeMap<String, NodeTemplate> {
    read_bytes(path)
        .and_then(|bytes| decode_components(&bytes))
        .unwrap_or_default()
}

pub fn save(path: &Path, map: &BTreeMap<String, NodeTemplate>) -> Result<(), PersistError> {
    write_pretty(path, map)
}

/// Os nomes em ordem estável, para o menu de componentes não se embaralhar.
pub fn names(path: &Path) -> Vec<String> {
    load(path).into_keys().collect()
}

pub fn component(path: &Path, name: &str) -> Option<NodeTemplate> {
    load(path).remove(name)
}

pub fn put(path: &Path, component: NodeTemplate) -> Result<(), PersistError> {
    let mut map = load(path);
    map.insert(component.name.clone(), component);
    save(path, &map)
}

/// O nome livre mais perto de `name`: `revisor`, `revisor-2`… Salvar um agente
/// como componente cria outro, nunca troca o que já existe (decisão 115).
pub fn free_name(path: &Path, name: &str) -> String {
    name_for(path, name, None)
}

/// O mesmo para gravar por cima do componente `previous`, que não disputa o
/// nome consigo.
pub fn name_for(path: &Path, name: &str, previous: Option<&str>) -> String {
    let map = load(path);
    free_key(name, |key| Some(key) != previous && map.contains_key(key))
}

/// Troca `previous` por `component`, que pode ter outro nome, numa gravação só.
pub fn replace(
    path: &Path,
    previous: Option<&str>,
    component: NodeTemplate,
) -> Result<(), PersistError> {
    let mut map = load(path);
    if let Some(previous) = previous {
        map.remove(previous);
    }
    map.insert(component.name.clone(), component);
    save(path, &map)
}

pub fn remove(path: &Path, name: &str) -> Result<(), PersistError> {
    let mut map = load(path);
    map.remove(name);
    save(path, &map)
}
