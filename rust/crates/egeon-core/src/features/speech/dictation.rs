//! O ditado: você fala e o texto vai para o campo de quem pediu, trecho a
//! trecho. Não tem agente nem resposta; quem manda a mensagem é você.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum DictationPhase {
    /// O microfone está abrindo: o que você disser agora se perde.
    Opening,
    Recording,
    /// Você parou, e o fim da fala ainda está sendo transcrito.
    Finishing,
    Done,
    Failed,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Dictation {
    /// De quem pediu: é como o campo reconhece o ditado dele.
    pub key: String,
    pub phase: DictationPhase,
    /// Tudo o que se entendeu até agora.
    pub text: String,
    pub notice: Option<String>,
}

impl Dictation {
    pub fn new(key: &str) -> Self {
        Self {
            key: key.to_owned(),
            phase: DictationPhase::Opening,
            text: String::new(),
            notice: None,
        }
    }

    /// Ainda usa o microfone ou a transcrição.
    pub fn running(&self) -> bool {
        !matches!(self.phase, DictationPhase::Done | DictationPhase::Failed)
    }

    pub fn ready(&mut self) {
        if self.phase == DictationPhase::Opening {
            self.phase = DictationPhase::Recording;
        }
    }

    pub fn heard(&mut self, text: &str) {
        let text = text.trim();
        // Antes de o microfone abrir, é o resto de uma escuta anterior.
        let ours = matches!(
            self.phase,
            DictationPhase::Recording | DictationPhase::Finishing
        );
        if !ours || !text.chars().any(char::is_alphanumeric) {
            return;
        }
        if !self.text.is_empty() {
            self.text.push(' ');
        }
        self.text.push_str(text);
    }

    /// Você parou. `true`: falta transcrever o fim.
    pub fn finish(&mut self) -> bool {
        let recording = self.phase == DictationPhase::Recording;
        match self.phase {
            DictationPhase::Recording => self.phase = DictationPhase::Finishing,
            // Nem chegou a ouvir.
            DictationPhase::Opening => self.phase = DictationPhase::Done,
            _ => {}
        }
        recording
    }

    pub fn finished(&mut self) {
        if self.phase == DictationPhase::Finishing {
            self.phase = DictationPhase::Done;
            self.notice = None;
        }
    }

    pub fn failed(&mut self, notice: &str) {
        if self.running() {
            self.phase = DictationPhase::Failed;
            self.notice = Some(notice.to_owned());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn os_trechos_se_somam_ate_o_fim_da_fala() {
        let mut d = Dictation::new("k");
        d.heard("resto da conversa de antes");
        d.ready();
        d.heard("Primeiro trecho. ");
        d.heard(" … ");
        assert!(d.finish());
        d.heard("E o fim.");
        assert!(d.running());
        d.finished();
        assert_eq!(d.phase, DictationPhase::Done);
        d.heard("tarde demais");
        assert_eq!(d.text, "Primeiro trecho. E o fim.");
        d.failed("caiu");
        assert_eq!(d.phase, DictationPhase::Done);
    }

    #[test]
    fn parar_antes_de_ouvir_acaba_na_hora() {
        let mut d = Dictation::new("k");
        assert!(!d.finish());
        assert!(!d.running());
    }
}
