//! A conversa com o Duo e a memória que nasce nela.

use serde::{Deserialize, Serialize};

use super::model::DuoId;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "camelCase")]
#[schemars(rename = "DuoSpeaker")]
pub enum Speaker {
    You,
    Duo,
}

/// O que a fala mostra junto. Guarda só a referência: o estado é sempre o da
/// tarefa, senão a conversa e a tela da tarefa discordariam (D25).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", tag = "kind")]
pub enum Card {
    /// Todas as tarefas abertas.
    Status,
    Task {
        task: DuoId,
    },
    Bench {
        task: DuoId,
    },
    Delivery {
        task: DuoId,
    },
    Question {
        task: DuoId,
    },
    Stuck {
        task: DuoId,
    },
    /// A bancada da tarefa que entrou ficou: há nela algo que se perderia.
    Kept {
        task: DuoId,
    },
    /// O recado que ele mandou a uma bancada, e o que voltou.
    Errand {
        errand: u32,
    },
    /// As bancadas de que ele fala.
    Benches {
        benches: Vec<String>,
    },
    /// Remover uma bancada: quem apaga é você, no botão.
    Remove {
        workbench: String,
        /// O nome na hora: depois de removida, ela não diz mais o dela.
        name: String,
    },
    /// O que ele guardou na memória, ou tirou dela. Se ainda vale, quem diz é a
    /// memória (D46).
    Memory {
        fact: u32,
        /// As palavras na hora: a memória não mostra o que saiu dela.
        text: String,
    },
    /// O que uma rotina disse, ou a rotina que acabou de nascer.
    Routine {
        routine: String,
        /// Ela sugere uma tarefa, e espera o seu sim.
        #[serde(default)]
        suggests: bool,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Line {
    pub at: u64,
    pub by: Speaker,
    pub text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub card: Option<Card>,
    /// As fotos que foram junto: o nome de cada uma na pasta de fotos dele.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub photos: Vec<String>,
}

/// Um item da memória, com o número por que ele é chamado.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Fact {
    pub number: u32,
    pub at: u64,
    pub text: String,
    /// Deixou de valer, mas fica guardado.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub gone: bool,
}

/// "Para tudo" vale mesmo com o modelo fora do ar (D26): só a frase inteira
/// conta, para "para tudo que é tela, use azul" não parar ninguém.
pub fn is_stop(text: &str) -> bool {
    let plain: String = text
        .trim()
        .trim_end_matches(['.', '!'])
        .to_lowercase()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    matches!(
        plain.as_str(),
        "para tudo" | "pare tudo" | "pára tudo" | "parar tudo" | "stop"
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn para_tudo_so_vale_como_frase_inteira() {
        for text in ["Para tudo!", " pare  tudo ", "PARAR TUDO."] {
            assert!(is_stop(text), "{text}");
        }
        for text in ["para tudo que é tela, use azul", "para", "não para tudo"] {
            assert!(!is_stop(text), "{text}");
        }
    }

    #[test]
    fn fala_antiga_sem_cartao_abre() {
        let line: Line = serde_json::from_str(r#"{"at":1,"by":"you","text":"oi"}"#).unwrap();
        assert_eq!(line.card, None);
        assert!(line.photos.is_empty());
        let card = Card::Task {
            task: DuoId::new("chat").unwrap(),
        };
        assert_eq!(
            serde_json::to_value(&card).unwrap(),
            serde_json::json!({"kind": "task", "task": "chat"})
        );
    }
}
