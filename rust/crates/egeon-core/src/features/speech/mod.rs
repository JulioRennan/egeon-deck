//! O modo voz (docs/05-voz.md): a conversa falada com um agente. Aqui fica a
//! vez de cada um ([`mode`]) e o que da resposta se lê em voz alta ([`text`]).
//! O microfone, a transcrição, a síntese e o som são do driver, por
//! `ports::voice`.
//!
//! Não confundir com `features::voice`, que é o ditado do próprio CLI.

pub mod dictation;
pub mod lap;
pub mod lexicon;
pub mod live;
pub mod mode;
mod numbers;
pub mod text;

pub use dictation::Dictation;
pub use lap::Lap;
pub use lexicon::Lexicon;
pub use live::{Delta, Writing};
pub use mode::{Mode, Order};

/// As vozes escolhidas, pelo valor gravado no nó e o nome que se mostra.
pub const VOICES: [(&str, &str); 2] = [("female", "Feminina"), ("male", "Masculina")];
/// A de quem ainda não escolheu.
pub const DEFAULT_VOICE: &str = VOICES[0].0;

/// Vai com a primeira mensagem de cada conversa. Curta, porque resposta de tela
/// lida em voz alta não acaba nunca; uma frase por linha, porque o CLI só conta
/// linha pronta, e é linha a linha que se fala enquanto ele escreve.
pub const BRIEF: &str = "\n\n(Conversa por voz: ouço a sua resposta enquanto você a escreve. \
                         Responda curto, em prosa falada, uma frase por linha, sem tabela nem \
                         lista; código e detalhes, só na tela. Primeiro a resposta; a trilha, só \
                         depois dela e sem comentar. Se a resposta pedir ferramentas, diga \
                         antes, numa frase, o que vai fazer.)";

/// Vai junto quando os agentes podem corrigir a pronúncia: é assim que "não é
/// quêixe, é quéche" vira correção.
pub const BRIEF_WORDS: &str = "\n\n(Se eu corrigir a sua pronúncia, rode \
                               `egeon pronounce <palavra> <como soa>`, com a palavra como se \
                               escreve e o som reescrito em português, como cache e quéche; \
                               vale da próxima fala.)";

/// O que você disse, sem as instruções da voz: no chat, elas são ruído.
pub fn without_brief(text: &str) -> &str {
    let said = text.trim_end();
    let said = said.strip_suffix(BRIEF_WORDS).unwrap_or(said);
    said.strip_suffix(BRIEF).unwrap_or(text)
}

pub fn is_voice(value: &str) -> bool {
    VOICES.iter().any(|(id, _)| *id == value)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_instrucao_da_voz_nao_aparece_no_chat() {
        assert_eq!(without_brief(&format!("Oi?{BRIEF}")), "Oi?");
        assert_eq!(without_brief(&format!("Oi?{BRIEF}\n")), "Oi?");
        assert_eq!(without_brief(&format!("Oi?{BRIEF}{BRIEF_WORDS}")), "Oi?");
        assert_eq!(without_brief("Oi? "), "Oi? ");
    }
}
