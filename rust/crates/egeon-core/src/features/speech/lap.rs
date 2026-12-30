//! Quanto cada resposta demorou, da hora em que você se calou à última palavra
//! dele, etapa por etapa. Vai só para o log.

use std::time::{Duration, SystemTime};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Lap {
    /// Você parou de falar.
    stopped: SystemTime,
    /// O que você disse virou texto.
    heard: SystemTime,
    /// O agente recebeu a pergunta.
    accepted: Option<SystemTime>,
    /// A primeira frase da resposta chegou.
    text: Option<SystemTime>,
    /// O primeiro som da resposta.
    sound: Option<SystemTime>,
    /// O agente acabou de escrever.
    written: Option<SystemTime>,
    /// A última fala acabou de tocar.
    spoken: Option<SystemTime>,
    /// O "só um segundinho", que não é resposta.
    filler: Option<u64>,
}

impl Lap {
    /// `late` é o que se levou para perceber que você parou e transcrever.
    pub fn new(late: Duration, now: SystemTime) -> Self {
        Self {
            stopped: now.checked_sub(late).unwrap_or(now),
            heard: now,
            accepted: None,
            text: None,
            sound: None,
            written: None,
            spoken: None,
            filler: None,
        }
    }

    /// Avisado duas vezes, na saída daqui e pelo CLI: vale a do CLI.
    pub fn accepted(&mut self, now: SystemTime) {
        if self.text.is_none() {
            self.accepted = Some(now);
        }
    }

    pub fn filler(&mut self, id: u64) {
        self.filler = Some(id);
    }

    pub fn text(&mut self, id: u64, now: SystemTime) {
        if self.filler != Some(id) {
            self.text.get_or_insert(now);
        }
    }

    pub fn playing(&mut self, id: u64, now: SystemTime) {
        if self.filler != Some(id) {
            self.sound.get_or_insert(now);
        }
    }

    pub fn written(&mut self, now: SystemTime) {
        self.written.get_or_insert(now);
    }

    pub fn spoken(&mut self, id: u64, now: SystemTime) {
        if self.filler != Some(id) {
            self.spoken = Some(now);
        }
    }

    pub fn is_written(&self) -> bool {
        self.written.is_some()
    }

    /// Uma linha, só com o que aconteceu.
    pub fn summary(&self) -> String {
        let since = |from: SystemTime, to: Option<SystemTime>| {
            let took = to?.duration_since(from).unwrap_or_default();
            Some(format!("{:.1} s", took.as_secs_f64()).replace('.', ","))
        };
        let accepted = self.accepted.unwrap_or(self.heard);
        let mut parts = Vec::new();
        let mut add = |label: &str, took: Option<String>| {
            if let Some(took) = took {
                parts.push(format!("{label} {took}"));
            }
        };
        add("1º som em", since(self.stopped, self.sound));
        add("entender você", since(self.stopped, Some(self.heard)));
        add("entregar", since(self.heard, self.accepted));
        add("1ª frase", since(accepted, self.text));
        add(
            "virar som",
            self.text.and_then(|text| since(text, self.sound)),
        );
        add("resposta gerada em", since(accepted, self.written));
        add("tudo falado em", since(self.stopped, self.spoken));
        if self.filler.is_some() {
            parts.push("com aviso de espera".to_owned());
        }
        if self.written.is_none() {
            parts.push("não terminou".to_owned());
        }
        parts.join(" · ")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cada_etapa_no_seu_tempo() {
        let at = |ms: u64| SystemTime::UNIX_EPOCH + Duration::from_millis(ms);
        let mut lap = Lap::new(Duration::from_millis(1200), at(11_200));
        lap.accepted(at(11_300));
        lap.accepted(at(11_800));
        lap.filler(1);
        lap.playing(1, at(15_900));
        lap.spoken(1, at(16_500));
        lap.text(1, at(15_800));
        lap.text(2, at(16_800));
        lap.text(2, at(17_500));
        lap.accepted(at(17_600));
        lap.playing(2, at(17_000));
        assert_eq!(
            lap.summary(),
            "1º som em 7,0 s · entender você 1,2 s · entregar 0,6 s · 1ª frase 5,0 s · \
             virar som 0,2 s · com aviso de espera · não terminou"
        );
        lap.written(at(18_800));
        lap.spoken(2, at(25_000));
        assert!(
            lap.summary().ends_with(
                "resposta gerada em 7,0 s · tudo falado em 15,0 s · com aviso de espera"
            )
        );
    }
}
