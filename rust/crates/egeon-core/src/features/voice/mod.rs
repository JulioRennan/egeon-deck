//! O botão de áudio do chat com a voz do próprio CLI: segurar o botão faz no
//! pty o que o terminal faz com o Espaço segurado, e soltar espera a
//! transcrição aparecer no prompt para mandar o Enter.
//!
//! O que o Claude Code 2.1.x espera, lido do binário 2.1.337 (o `voice:pushToTalk`
//! ligado a `space` no contexto `Chat`):
//!
//! - **Segurar é repetição de tecla, não evento de soltura.** O CLI conta os
//!   Espaços seguidos: os dois primeiros entram no prompt, do terceiro em diante
//!   ele mostra `keep holding…`, e no quinto começa a gravar e apaga os dois que
//!   escreveu. Um intervalo de mais de ~120 ms entre dois Espaços zera a
//!   contagem. Não usa o protocolo de teclado do kitty: o Espaço cru basta, e é
//!   ele que o terminal manda na repetição.
//! - **Soltar é parar de mandar.** Gravando (`listening…`), cada Espaço rearma
//!   um prazo de 200 ms; sem Espaço nesse prazo ele para, mostra
//!   `Transcribing…` e põe o texto no prompt. Não envia sozinho.
//! - **O voice mode é do CLI**: `voice.enabled` e `voice.mode` (`hold`/`tap`) no
//!   `settings.json` da config, que o `/voice hold` grava. O `/voice` sem
//!   argumento alterna, e desligaria quem já está ligado.
//!
//! Aqui fica a regra, pura e com a hora como parâmetro; o ator escreve no pty,
//! lê a tela e publica o estado.

pub mod screen;
pub mod session;
pub mod settings;

#[cfg(test)]
mod tests;

pub use screen::VoiceScreen;
pub use session::{Effect, Session, VoiceEvent, VoiceState};
pub use settings::VoiceSetting;

/// O valor de `voice` no perfil do CLI que grava enquanto o Espaço se repete.
pub const HOLD_SPACE: &str = "hold-space";
