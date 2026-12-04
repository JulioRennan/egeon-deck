//! O voice mode do Claude no `settings.json` da config do nó.

use std::path::Path;

use serde_json::Value;

/// Como o voice mode está.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum VoiceSetting {
    /// Ligado, gravando enquanto o Espaço se repete: é o que o botão usa.
    Hold,
    /// Ligado, mas um toque começa e outro termina: o botão não segura assim.
    Tap,
    /// Desligado, ou sem arquivo.
    Off,
}

impl VoiceSetting {
    /// `voice.enabled` (ou o `voiceEnabled` antigo) e `voice.mode`, que sem
    /// valor é `hold` — os mesmos padrões do CLI.
    pub fn of(settings: &Value) -> Self {
        let voice = settings.get("voice");
        let enabled = voice
            .and_then(|v| v.get("enabled"))
            .or_else(|| settings.get("voiceEnabled"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if !enabled {
            return Self::Off;
        }
        match voice.and_then(|v| v.get("mode")).and_then(Value::as_str) {
            Some("tap") => Self::Tap,
            _ => Self::Hold,
        }
    }

    /// Arquivo que falta ou não abre conta como desligado: o `/voice hold`
    /// que vem depois liga de qualquer jeito.
    pub fn read(file: &Path) -> Self {
        std::fs::read(file)
            .ok()
            .and_then(|bytes| serde_json::from_slice::<Value>(&bytes).ok())
            .map_or(Self::Off, |v| Self::of(&v))
    }
}
