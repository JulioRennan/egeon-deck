//! O computador em si: como ele se chama e se pode dormir.

use std::io;

pub trait Machine: Send + Sync {
    /// O nome que a pessoa deu ao computador. Pode bloquear: o core chama de
    /// fora do ator.
    fn name(&self) -> String;

    /// Impede a suspensão por inatividade até o que volta ser largado. A tela
    /// pode apagar.
    fn keep_awake(&self) -> io::Result<Box<dyn Send>>;
}
