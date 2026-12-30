//! O `agents.json` do flavor: perfis de CLI por chave, com migração de campos
//! novos para arquivos escritos por versões anteriores.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use super::claude::profile::claude_code;
use super::model::{AgentProfile, AttentionConfig, IdleConfig, InjectConfig, TRANSPORT_ACP};
use crate::features::json_file::write_pretty;

pub type Profiles = BTreeMap<String, AgentProfile>;

pub fn config_path(home: &Path) -> PathBuf {
    home.join("agents.json")
}

/// O arquivo, ou os padrões (que são gravados). Arquivo ilegível ou vazio cai
/// nos padrões como no Swift.
pub fn load(home: &Path) -> Profiles {
    let file = config_path(home);
    if let Ok(bytes) = fs::read(&file)
        && let Ok(map) = crate::features::json_file::parse::<Profiles>(&bytes)
        && !map.is_empty()
    {
        return migrated(home, map);
    }
    let defaults = default_profiles();
    save(home, &defaults);
    defaults
}

pub fn save(home: &Path, profiles: &Profiles) {
    if let Err(error) = write_pretty(&config_path(home), profiles) {
        crate::log!("agents.json: {error}");
    }
}

/// A ordem em que os CLIs aparecem nas listas (formulário do nó e `egeon
/// models`): os de fábrica primeiro, nesta ordem, e os criados pelo usuário
/// depois, por chave. O mapa é por ordem alfabética, o que punha o Claude Code
/// atrás do Antigravity.
pub const FACTORY_ORDER: [&str; 4] = ["claude", "antigravity", "codex", "opencode"];

pub fn ordered(profiles: &Profiles) -> Vec<(&String, &AgentProfile)> {
    let rank = |key: &str| {
        FACTORY_ORDER
            .iter()
            .position(|k| *k == key)
            .unwrap_or(FACTORY_ORDER.len())
    };
    let mut list: Vec<(&String, &AgentProfile)> = profiles.iter().collect();
    // Estável: dentro do mesmo posto (os do usuário) fica a ordem do mapa.
    list.sort_by_key(|(key, _)| rank(key));
    list
}

pub fn default_profiles() -> Profiles {
    let mut codex = AgentProfile::new("Codex CLI", &["codex"]);
    codex.idle = Some(IdleConfig::default());
    codex.inject = Some(InjectConfig::default());
    codex.model = Some(vec!["--model".into(), "{model}".into()]);
    codex.models = Some(Vec::new());
    codex.native_models = Some(
        ["gpt-", "codex-", "o1", "o3", "o4"]
            .map(String::from)
            .to_vec(),
    );
    codex.attention = Some(AttentionConfig::default());
    codex.config_env = Some("CODEX_HOME".into());
    codex.config_glob = Some("~/.codex*".into());
    // Fora de repositório git o `exec` recusa rodar sem a flag; só leitura
    // para o pedido não ser executado em vez de resumido.
    codex.one_shot = Some(vec![
        "exec".into(),
        "--skip-git-repo-check".into(),
        "--sandbox".into(),
        "read-only".into(),
        "{prompt}".into(),
    ]);

    let mut opencode = AgentProfile::new("OpenCode", &["opencode"]);
    opencode.idle = Some(IdleConfig {
        strategy: "silence".into(),
        ms: 1200,
        ..IdleConfig::default()
    });
    opencode.inject = Some(InjectConfig::default());
    // `provider/model` (`anthropic/…`, `google/…`, `ollama/…`), como a doc do
    // opencode descreve; a lista fica vazia porque o modelo é texto livre.
    // Não conferido com o binário: o opencode não estava instalado aqui.
    opencode.model = Some(vec!["--model".into(), "{model}".into()]);
    opencode.models = Some(Vec::new());
    opencode.attention = Some(AttentionConfig::default());
    // O `run` libera as ferramentas por padrão; o agente `plan` não edita.
    opencode.one_shot = Some(vec![
        "run".into(),
        "--agent".into(),
        "plan".into(),
        "{prompt}".into(),
    ]);

    // Pelo ACP, e não pela TUI: é a única via em que a permissão chega ao chat
    // com fidelidade (decisão 85). Modelo e esforço trocam pela sessão, sem
    // flag na linha de comando.
    let mut antigravity = AgentProfile::new("Antigravity CLI", &["agy", "acp"]);
    antigravity.transport = Some(TRANSPORT_ACP.into());
    antigravity.models = Some(Vec::new());
    antigravity.native_models = Some(vec!["gemini-".to_owned()]);
    antigravity.attention = Some(AttentionConfig::default());

    BTreeMap::from([
        // O que é do Claude mora no submódulo `claude`; aqui só a chave.
        ("claude".to_owned(), claude_code()),
        ("codex".to_owned(), codex),
        ("opencode".to_owned(), opencode),
        ("antigravity".to_owned(), antigravity),
    ])
}

/// Preenche `$field` em perfil que não o declara E cujo comando é o que o padrão
/// conhece: quem trocou o comando pode ter trocado de binário, e anexar uma flag
/// a um CLI desconhecido faria o terminal morrer no arranque.
macro_rules! fill {
    ($map:expr, $updated:expr, $defaults:expr, $changed:expr, $field:ident, [$($also:ident),*]) => {
        for (key, profile) in $map.iter().filter(|(_, p)| p.$field.is_none()) {
            let Some(default) = $defaults.get(key) else { continue };
            if default.$field.is_none() || default.command != profile.command {
                continue;
            }
            if let Some(target) = $updated.get_mut(key) {
                target.$field = default.$field.clone();
                $(if profile.$also.is_none() { target.$also = default.$also.clone(); })*
            }
            $changed.push(format!("{key}.{}", stringify!($field)));
        }
    };
}

/// O perfil de fábrica do `agy` antes do ACP, para a migração reconhecê-lo.
fn antigravity_terminal() -> AgentProfile {
    let mut profile = AgentProfile::new("Antigravity CLI", &["agy"]);
    profile.idle = Some(IdleConfig::default());
    profile.inject = Some(InjectConfig::default());
    profile.model = Some(vec!["--model".into(), "{model}".into()]);
    profile.models = Some(Vec::new());
    profile.attention = Some(AttentionConfig::default());
    profile
}

fn migrated(home: &Path, mut map: Profiles) -> Profiles {
    let defaults = default_profiles();
    let mut changed: Vec<String> = Vec::new();

    // O Antigravity CLI tomou o lugar do Gemini CLI: quem já tinha um
    // `agents.json` passa a ver o `agy`, e o `gemini` deixa de existir. A troca
    // vai presa à saída do `gemini` para valer uma vez só: quem apagar o
    // `antigravity` depois não o vê voltar a cada abertura.
    if map.remove("gemini").is_some() {
        changed.push("gemini (removido)".to_owned());
        if !map.contains_key("antigravity")
            && let Some(profile) = defaults.get("antigravity")
        {
            map.insert("antigravity".to_owned(), profile.clone());
            changed.push("antigravity".to_owned());
        }
    }
    // O `antigravity` de fábrica da primeira versão subia a TUI do `agy` num
    // terminal; quem ainda o tem intocado passa ao ACP. Editado, fica como está:
    // quem quiser a TUI continua com ela.
    if map.get("antigravity") == Some(&antigravity_terminal())
        && let Some(profile) = defaults.get("antigravity")
    {
        map.insert("antigravity".to_owned(), profile.clone());
        changed.push("antigravity.transport".to_owned());
    }
    let mut updated = map.clone();

    fill!(map, updated, defaults, changed, system_prompt, []);
    // A pasta de skills (decisão 93) é flag DAQUELE CLI: mesma trava de comando.
    fill!(map, updated, defaults, changed, skills_dir, []);
    fill!(map, updated, defaults, changed, skill_deny, []);
    // `new_session` é o par de `resume`, e sem ele o app não sabe CRIAR uma
    // conversa com id próprio — só retomar, que na estreia não existe.
    fill!(map, updated, defaults, changed, new_session, []);
    fill!(map, updated, defaults, changed, report_session, []);
    fill!(map, updated, defaults, changed, one_shot, []);
    fill!(map, updated, defaults, changed, light_model, []);
    // `config_env` e `config_glob` descrevem a configuração DAQUELE CLI.
    fill!(map, updated, defaults, changed, config_env, []);
    fill!(map, updated, defaults, changed, config_glob, []);
    // `model`/`models` descrevem a flag DAQUELE CLI, como `resume`.
    fill!(map, updated, defaults, changed, model, [models]);
    // O fornecedor é DAQUELE binário: mesma trava de comando.
    fill!(map, updated, defaults, changed, native_models, []);

    // A primeira lista de fábrica saiu sem `fable`; quem ainda tem exatamente ela
    // ganha a atual. Lista editada à mão não é tocada.
    let first_list = ["opus", "sonnet", "haiku"].map(String::from).to_vec();
    for (key, profile) in &map {
        if profile.models.as_ref() != Some(&first_list) {
            continue;
        }
        let Some(default) = defaults.get(key) else {
            continue;
        };
        if default.command != profile.command {
            continue;
        }
        if let Some(target) = updated.get_mut(key) {
            target.models = default.models.clone();
        }
        changed.push(format!("{key}.models"));
    }

    fill!(map, updated, defaults, changed, effort, [efforts]);
    fill!(map, updated, defaults, changed, ultracode, [effort_env]);
    // `clear` é comando de barra DAQUELE CLI: mesma trava de comando.
    fill!(map, updated, defaults, changed, clear, []);
    // A voz também é DAQUELE CLI: a tecla e o `/voice` são do Claude.
    fill!(map, updated, defaults, changed, voice, []);

    // `attention` não depende de qual binário roda: som, limiar de silêncio e
    // marcador valem para qualquer CLI. Por isso aqui não vale a trava de
    // comando — e o campo é escrito para o usuário poder editá-lo.
    for (key, profile) in &map {
        if profile.attention.is_none() {
            if let Some(target) = updated.get_mut(key) {
                target.attention = Some(AttentionConfig::default());
            }
            changed.push(format!("{key}.attention"));
        }
    }

    if changed.is_empty() {
        return map;
    }
    save(home, &updated);
    crate::log!("agents.json: campos preenchidos — {}", changed.join(", "));
    updated
}
