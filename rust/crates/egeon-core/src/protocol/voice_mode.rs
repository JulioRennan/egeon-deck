//! O modo voz (docs/05-voz.md): a conversa falada com um agente ou com o Duo. O tópico é
//! `voice_mode`, um só para o app: há um microfone e uma conversa por vez.

use schemars::JsonSchema;
use serde::{Deserialize, Deserializer, Serialize};

use crate::commons::ids::{NodeId, WorkbenchId};
pub use crate::features::speech::mode::Phase as VoicePhase;

/// O estado inteiro, a cada mudança. Sem conversa, `null`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceMode {
    /// A bancada e o nó do agente; com o Duo, faltam os três.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<WorkbenchId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    /// O nome da bancada, para a tela.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bench: Option<String>,
    /// O Duo com quem se fala, no lugar do agente.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub duo: Option<VoiceDuo>,
    pub phase: VoicePhase,
    pub muted: bool,
    pub voice: String,
    pub options: Vec<VoiceOption>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub heard: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reply: Option<String>,
    /// O que atrapalha a conversa: microfone sem som, processo que caiu.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub notice: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceDuo {
    pub id: String,
    pub name: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceOption {
    pub value: String,
    pub label: String,
}

/// `voice_mode_mute`: o microfone fecha, a conversa fica.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceMute {
    pub on: bool,
}

/// `voice_mode_voice`: a voz de quem está na conversa; vale da próxima fala.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceChoice {
    pub voice: String,
}

/// O campo tem de vir, nem que seja `null`: sem isto, no `untagged` do evento,
/// qualquer corpo sem ele passaria por "sem conversa".
pub fn present<'de, D: Deserializer<'de>>(raw: D) -> Result<Option<VoiceMode>, D::Error> {
    Option::deserialize(raw)
}
