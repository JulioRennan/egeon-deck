//! O editor de arquivos da bancada (decisão 94): ler, gravar e procurar nos
//! arquivos da raiz, o `git status` e quem mexeu em quê, a partir do histórico
//! do chat que o core já guarda.

pub mod attribution;
pub mod changes;
pub mod disk;
pub mod git;
pub mod model;
pub mod preview;
pub mod serve;
pub mod server;
pub mod service;
pub mod symbols;
pub mod tree;
pub mod turns;

#[cfg(test)]
mod changes_tests;
#[cfg(test)]
mod preview_tests;
#[cfg(test)]
mod serve_tests;
#[cfg(test)]
mod tests;
