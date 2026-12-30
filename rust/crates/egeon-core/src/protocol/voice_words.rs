//! O dicionário de pronúncia da voz, nas Configurações. O tópico é
//! `voice_words`.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

pub use crate::features::speech::lexicon::VoiceWord;
use crate::protocol::voice_mode::VoiceOption;

/// O estado inteiro, a cada mudança.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceWordsState {
    /// há voz neste computador; sem isto a tela não mostra o dicionário
    pub available: bool,
    /// as palavras, em ordem alfabética
    pub words: Vec<VoiceWord>,
    /// os agentes também podem corrigir, com `egeon pronounce`
    pub agents: bool,
    /// as vozes para ouvir
    pub options: Vec<VoiceOption>,
    /// a palavra que se está ouvindo
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub trying: Option<VoiceTrying>,
    /// por que não deu para ouvir
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub notice: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceTrying {
    /// como se escreveu que se fala
    pub spoken: String,
    /// já toca; antes disso, a voz carrega
    pub playing: bool,
}

/// `set_voice_words`: o dicionário inteiro.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceWords {
    pub words: Vec<VoiceWord>,
}

/// `voice_words_agents`: deixar os agentes corrigirem.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceWordsAgents {
    pub on: bool,
}

/// `try_voice_word`: ouvir antes de guardar.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TryVoiceWord {
    pub spoken: String,
    pub voice: String,
}
