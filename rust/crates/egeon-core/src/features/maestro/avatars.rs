//! Os personagens que o maestro pode dar a um agente (decisão 128): os mesmos
//! 56 retratos e as 12 cores do formulário. Quem desenha é a UI; aqui fica só
//! o que o `egeon avatars` lista e o plano confere.

use crate::protocol::handler::wire;
use crate::protocol::route_replies::{AvatarCatalog, AvatarGroup, AvatarRow};
use serde_json::Value;

/// `(id, nome)`, nos grupos em que o formulário os mostra.
pub const GROUPS: [(&str, &[(&str, &str)]); 5] = [
    (
        "Artistas",
        &[
            ("pintora", "Pintora élfica"),
            ("d-pintora-afro", "Pintora"),
            ("ilustradora", "Ilustradora de chifres"),
            ("d-violeiro", "Violeiro"),
            ("raposa", "Raposa tecelã"),
            ("d-escultor-locs", "Escultor"),
            ("fotografo", "Fotógrafo"),
            ("d-poeta", "Poeta"),
            ("bardo", "Bardo"),
            ("escultor", "Escultor"),
            ("halfling", "Halfling das gemas"),
            ("pintora-paleta", "Pintora da paleta"),
        ],
    ),
    (
        "Maestros e magos",
        &[
            ("mago", "Mago"),
            ("d-feiticeira-trancas", "Feiticeira"),
            ("druida", "Druida"),
            ("d-mago-anciao", "Mago ancião"),
            ("astrologa", "Astróloga"),
            ("d-regente", "Regente"),
            ("bruxa", "Bruxa"),
            ("d-mago-estrelas", "Mago das estrelas"),
            ("regente", "Regente"),
            ("feiticeira", "Feiticeira"),
            ("mago-tempestade", "Mago da tempestade"),
            ("maestro", "Maestro"),
        ],
    ),
    (
        "Artífices",
        &[
            ("ferreiro", "Ferreiro anão"),
            ("d-inventora", "Inventora"),
            ("orc", "Orc mecânico"),
            ("d-operador", "Operador"),
            ("alquimista", "Alquimista"),
            ("d-ferreiro", "Ferreiro"),
            ("golem", "Golem"),
            ("d-mecanica", "Mecânica"),
            ("inventora", "Inventora"),
            ("operador", "Operador"),
            ("minerador", "Minerador"),
            ("relojoeiro", "Relojoeiro"),
        ],
    ),
    (
        "Pesquisa e revisão",
        &[
            ("gnomo-lupa", "Gnomo da lupa"),
            ("d-investigador", "Investigador"),
            ("gato-batedor", "Gato batedor"),
            ("d-leitora", "Leitora"),
            ("juiz", "Juiz"),
            ("d-revisora", "Revisora"),
            ("oraculo", "Oráculo"),
            ("d-patrulheiro", "Patrulheiro"),
            ("patrulheira", "Patrulheira"),
            ("cartografa", "Cartógrafa"),
            ("revisor", "Revisor"),
            ("leitora", "Leitora"),
        ],
    ),
    (
        "Bichinhos",
        &[
            ("caranguejo", "Caranguejo"),
            ("slime", "Slime"),
            ("agua-viva", "Água-viva"),
            ("nuvem-maga", "Nuvem maga"),
            ("besouro", "Besouro"),
            ("cogumelo", "Cogumelo"),
            ("fantasminha", "Fantasminha"),
            ("dragaozinho", "Dragãozinho"),
        ],
    ),
];

/// As cores de identidade do design system.
pub const COLORS: [&str; 12] = [
    "sky", "iris", "orchid", "teal", "slate", "sand", "mauve", "jade", "olive", "rose", "clay",
    "moss",
];

pub fn exists(id: &str) -> bool {
    GROUPS
        .iter()
        .any(|(_, avatars)| avatars.iter().any(|(known, _)| *known == id))
}

/// `GET /maestro/avatars`.
pub fn listing() -> Value {
    let groups = GROUPS
        .iter()
        .map(|(group, avatars)| {
            let avatars = avatars
                .iter()
                .map(|(id, name)| AvatarRow {
                    id: (*id).to_owned(),
                    name: (*name).to_owned(),
                })
                .collect();
            AvatarGroup {
                group: (*group).to_owned(),
                avatars,
            }
        })
        .collect();
    wire(&AvatarCatalog {
        groups,
        colors: COLORS.iter().map(|c| (*c).to_owned()).collect(),
        note: "avatar é um id daqui, escolhido pelo papel do agente; não repita avatar nem cor na mesma bancada — os já usados estão em `egeon bench`".to_owned(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A lista é da UI: retrato novo lá tem de entrar aqui, com o mesmo nome.
    #[test]
    fn sao_os_mesmos_da_ui() {
        let ui = concat!(env!("CARGO_MANIFEST_DIR"), "/../../../packages/egeon_ds");
        let mut files: Vec<String> = std::fs::read_dir(format!("{ui}/assets/avatars"))
            .expect("a pasta dos retratos")
            .filter_map(|f| f.ok()?.file_name().into_string().ok())
            .filter_map(|f| f.strip_suffix(".png").map(str::to_owned))
            .collect();
        files.sort();
        let mut known: Vec<&str> = GROUPS
            .iter()
            .flat_map(|(_, avatars)| avatars.iter().map(|(id, _)| *id))
            .collect();
        known.sort_unstable();
        assert_eq!(known, files);

        let dart = std::fs::read_to_string(format!("{ui}/lib/commons/utils/agent_avatar.dart"))
            .expect("a lista da UI");
        for (group, avatars) in GROUPS {
            assert!(dart.contains(&format!("'{group}': [")), "{group}");
            for (id, name) in avatars {
                assert!(dart.contains(&format!("'{id}': '{name}',")), "{id}");
            }
        }
        let identity =
            std::fs::read_to_string(format!("{ui}/lib/commons/widgets/eg/identity.dart"))
                .expect("as cores da UI");
        for color in COLORS {
            assert!(
                identity.contains(&format!("    {color} => colors.")),
                "{color}"
            );
        }
    }
}
