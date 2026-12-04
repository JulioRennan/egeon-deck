//! O grupo e o sinal do processo com canos no unix.

use std::io;
use std::os::unix::process::{CommandExt, ExitStatusExt};
use std::process::{Command, ExitStatus};
use std::sync::{Mutex, PoisonError};

use egeon_core::ports::pipe::PipeError;
use egeon_core::ports::procs::ProcessSignal;

use super::{ChildState, reap};

/// O filho num grupo próprio: o sinal ao grupo leva o que ele lançou (o comando
/// que o agente rodou) e não toca o do app.
pub(super) fn own_group(command: &mut Command) {
    command.process_group(0);
}

pub(super) fn signal_of(status: ExitStatus) -> Option<i32> {
    status.signal()
}

pub(super) fn signal(state: &Mutex<ChildState>, signal: ProcessSignal) -> Result<(), PipeError> {
    let number = match signal {
        ProcessSignal::Terminate => libc::SIGTERM,
        ProcessSignal::Kill => libc::SIGKILL,
    };
    // Colhe antes: um filho que já acabou não pode receber sinal.
    reap(state);
    let state = state.lock().unwrap_or_else(PoisonError::into_inner);
    let Some(pid) = state
        .child
        .as_ref()
        .and_then(|child| i32::try_from(child.id()).ok())
    else {
        return Err(PipeError::Gone);
    };
    // SAFETY: chamadas de sistema só com inteiros, e o cadeado garante que o
    // pid ainda é o do filho. Se o grupo não for o do filho, poderia ser o do
    // próprio app: aí o sinal vai só a ele.
    let result = unsafe {
        if pid > 1 && libc::getpgid(pid) == pid {
            libc::killpg(pid, number)
        } else {
            libc::kill(pid, number)
        }
    };
    if result < 0 {
        return Err(PipeError::Io(io::Error::last_os_error().to_string()));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sinal_em_filho_colhido_e_gone() {
        let state = Mutex::new(ChildState {
            child: None,
            exit: None,
        });
        assert!(matches!(
            signal(&state, ProcessSignal::Terminate),
            Err(PipeError::Gone)
        ));
    }
}
