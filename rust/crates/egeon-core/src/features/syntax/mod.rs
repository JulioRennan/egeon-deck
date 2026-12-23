//! As cores do editor de arquivos (decisão 96): o texto passa pelo tree-sitter
//! com a gramática e o `highlights.scm` da linguagem, e sai como trechos
//! coloridos que a UI só pinta.

pub mod grammars;
pub mod model;
pub mod service;

#[cfg(test)]
mod tests;
