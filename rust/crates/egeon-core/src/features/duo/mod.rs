//! O Duo, maestro de maestros: a ficha, as tarefas com a lista de pronto, os
//! prazos e quem toca cada bancada (decisão 147). O comportamento combinado e
//! as regras D1, D2… estão em `docs/duo/maquina.md`.
//!
//! Aqui só mora a parte sem modelo. Nada deste módulo espera nem chama
//! ninguém: recebe a hora e devolve o que fazer ([`step::Effect`]).

pub mod bench;
pub mod book;
pub mod decider;
pub mod errand;
pub mod error;
pub mod git;
pub mod look;
pub mod model;
pub mod notice;
pub mod office;
pub mod photos;
pub mod routine;
pub mod show;
pub mod step;
pub mod store;
pub mod talk;
pub mod task;
pub mod view;

#[cfg(test)]
mod tests;
#[cfg(test)]
mod tests_apart;
#[cfg(test)]
mod tests_benches;
#[cfg(test)]
mod tests_clearing;
#[cfg(test)]
mod tests_finish;
#[cfg(test)]
mod tests_live;
#[cfg(test)]
mod tests_many;
#[cfg(test)]
mod tests_office;
#[cfg(test)]
mod tests_reach;
#[cfg(test)]
mod tests_result;
#[cfg(test)]
mod tests_routine;
