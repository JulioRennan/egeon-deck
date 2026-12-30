//! A IA do Egeon: o CLI, a conta e o modelo que o app usa por conta própria
//! para tarefa miúda, como dar nome à bancada. Não é um agente da bancada: é
//! uma resposta só, sem terminal e sem ferramenta (`ports::runner`).

pub mod model;
pub mod service;

#[cfg(test)]
mod tests;
