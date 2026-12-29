//! Os nomes em camelCase que o HTTP usava (decisão 131). Por um tempo a resposta
//! leva os dois, e o plano do maestro aceita os dois: agentes e scripts de hoje
//! não podem perceber a troca. Para aposentar os antigos, apague este arquivo.

use serde_json::Value;

/// (novo, antigo)
pub const OLD_NAMES: [(&str, &str); 15] = [
    ("max_sends", "maxSends"),
    ("used_by", "usedBy"),
    ("sent_to", "sentTo"),
    ("would_kill", "wouldKill"),
    ("multi_select", "multiSelect"),
    ("accepts_model", "acceptsModel"),
    ("accepts_effort", "acceptsEffort"),
    ("accepts_mode", "acceptsMode"),
    ("default_effort", "defaultEffort"),
    ("approves_permissions", "approvesPermissions"),
    ("cache_write_5m", "cacheWrite5m"),
    ("cache_write_1h", "cacheWrite1h"),
    ("cache_read", "cacheRead"),
    ("queue_panel", "queuePanel"),
    ("queue_panel_width", "queuePanelWidth"),
];

/// Repete com o nome antigo cada campo que mudou de nome.
pub fn add(value: &mut Value) {
    match value {
        Value::Object(map) => {
            map.values_mut().for_each(add);
            for (new, old) in OLD_NAMES {
                if let Some(same) = map.get(new).cloned() {
                    map.entry(old).or_insert(same);
                }
            }
        }
        Value::Array(items) => items.iter_mut().for_each(add),
        _ => {}
    }
}

/// Passa para o nome novo o que veio com o antigo. Com os dois, vale o novo.
pub fn accept(value: &mut Value) {
    match value {
        Value::Object(map) => {
            for (new, old) in OLD_NAMES {
                if let Some(same) = map.remove(old) {
                    map.entry(new).or_insert(same);
                }
            }
            map.values_mut().for_each(accept);
        }
        Value::Array(items) => items.iter_mut().for_each(accept),
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_resposta_leva_os_dois_nomes() {
        let mut reply = json!({"edges": [{"from": "a", "max_sends": null}]});
        add(&mut reply);
        assert_eq!(
            reply,
            json!({"edges": [{"from": "a", "max_sends": null, "maxSends": null}]})
        );
    }

    #[test]
    fn a_entrada_aceita_o_antigo_e_o_novo_ganha() {
        let mut plan = json!({"edges": [{"maxSends": 3}, {"maxSends": 3, "max_sends": 5}]});
        accept(&mut plan);
        assert_eq!(plan, json!({"edges": [{"max_sends": 3}, {"max_sends": 5}]}));
    }
}
