//! As skills do Egeon (decisão 93): a biblioteca em `<home>/skills/library`,
//! os vínculos na bancada e no nó, o que vale em cada agente e as pastas
//! `mounts/` que o Claude Code lê por `--add-dir`.

pub mod model;
pub mod service;
pub mod store;

#[cfg(test)]
mod tests;
