//! O grupo e o sinal do processo com canos no Windows.
//!
//! Só a morte do filho, pela API do `std`: a árvore inteira, como o Job Object
//! do pty faz, fica para quando o nó de protocolo rodar no Windows.

use std::os::windows::process::CommandExt;
use std::process::{Command, ExitStatus};
use std::sync::{Mutex, PoisonError};

use egeon_core::ports::pipe::PipeError;
use egeon_core::ports::procs::ProcessSignal;
use windows_sys::Win32::System::Threading::CREATE_NO_WINDOW;

use super::{ChildState, reap};

/// Sem console próprio: lançado de um app de janela, um programa de console
/// abriria uma janela preta.
pub(super) fn own_group(command: &mut Command) {
    command.creation_flags(CREATE_NO_WINDOW);
}

pub(super) fn signal_of(_status: ExitStatus) -> Option<i32> {
    None
}

/// No Windows não há SIGTERM: os dois sinais encerram o processo.
pub(super) fn signal(state: &Mutex<ChildState>, _signal: ProcessSignal) -> Result<(), PipeError> {
    reap(state);
    let mut state = state.lock().unwrap_or_else(PoisonError::into_inner);
    let Some(child) = state.child.as_mut() else {
        return Err(PipeError::Gone);
    };
    child.kill().map_err(|e| PipeError::Io(e.to_string()))
}
