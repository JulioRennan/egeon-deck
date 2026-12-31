//! O recado a uma bancada fora de tarefa, e o que voltou dele (D37). Vale para
//! as suas e para as dele que esperam um pedido.

use serde::{Deserialize, Serialize};

/// Quantos ficam guardados: os que a conversa ainda mostra.
pub const KEPT: usize = 200;
/// Recados seguidos ao mesmo agente sem você falar no meio.
pub const MAX_TURNS: u32 = 3;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "snake_case")]
#[schemars(rename = "DuoErrandState")]
pub enum ErrandState {
    /// O agente ainda está em outra coisa.
    Waiting,
    /// Leu, e trabalha nisso.
    Working,
    /// Respondeu.
    Back,
    /// Não vem resposta; `back` diz por quê.
    Lost,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Errand {
    pub id: u32,
    pub at: u64,
    pub workbench: String,
    /// O nome na hora: a bancada pode mudar de nome, ou sumir.
    pub bench: String,
    pub node: String,
    /// Sem texto, ele só acompanha o turno que já estava em curso.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub photos: Vec<String>,
    pub state: ErrandState,
    /// A última fala do agente, ou por que não veio nenhuma.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub back: Option<String>,
    /// Ele já leu o que voltou e contou a você.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub told: bool,
    /// O terceiro seguido é o último antes de voltar a você.
    #[serde(default)]
    pub turn: u32,
    /// Está na fila do terminal. Não vai ao disco: reaberto o app, a fila não
    /// existe mais e o recado tem de sair de novo.
    #[serde(skip)]
    pub sent: bool,
    /// Desde quando o agente está parado sem ter respondido.
    #[serde(skip)]
    pub idle_since: Option<u64>,
}

impl Errand {
    /// Ainda se espera algo do agente.
    pub fn is_open(&self) -> bool {
        matches!(self.state, ErrandState::Waiting | ErrandState::Working)
    }

    pub fn is_for(&self, workbench: &str, node: &str) -> bool {
        self.workbench == workbench && self.node == node
    }
}
