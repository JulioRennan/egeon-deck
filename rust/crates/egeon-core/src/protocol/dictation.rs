//! O ditado (docs/05-voz.md): a fala vira texto no campo de quem pediu. O tópico
//! é `dictation`, um só para o app: há um microfone.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

pub use crate::features::speech::dictation::DictationPhase;

/// O estado inteiro, a cada mudança.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DictationState {
    /// Dá para ditar aqui; sem isto a UI não mostra o botão.
    pub available: bool,
    /// O ditado em curso, ou o último que acabou.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub current: Option<DictationText>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DictationText {
    pub key: String,
    pub phase: DictationPhase,
    /// Tudo o que se entendeu até agora; só cresce.
    pub text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub notice: Option<String>,
}

/// `dictation_start`, `dictation_finish` e `dictation_cancel`. A chave é
/// escolhida por quem pede; de um ditado que já não é o atual, nada acontece.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DictationKey {
    pub key: String,
}
