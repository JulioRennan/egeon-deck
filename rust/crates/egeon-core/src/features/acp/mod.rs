//! Cliente do ACP (Agent Client Protocol): o agente como processo com canos,
//! JSON-RPC uma mensagem por linha (`agy acp`, e os adaptadores de outros
//! CLIs). Genérico: o que é de um agente só (o `_meta.antigravity` do papel, o
//! seletor `thought_level`, a ferramenta `ask_question`) fica no submódulo do
//! agente em `features::agent`.

pub mod model;
pub mod service;
pub mod turn;

#[cfg(test)]
mod tests;
