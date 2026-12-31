use std::io;
use std::sync::mpsc::{Sender, channel};

use windows_sys::Win32::System::Power::{
    ES_CONTINUOUS, ES_SYSTEM_REQUIRED, SetThreadExecutionState,
};

pub fn name() -> Option<String> {
    std::env::var("COMPUTERNAME").ok()
}

/// O pedido vale enquanto a thread que o fez viver: uma só para isto.
pub fn keep_awake() -> io::Result<Box<dyn Send>> {
    let (guard, released) = channel::<()>();
    std::thread::Builder::new()
        .name("keep-awake".to_owned())
        .spawn(move || {
            // SAFETY: chamada sem ponteiros; o estado é da própria thread.
            unsafe { SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED) };
            // Volta com erro quando a outra ponta é largada.
            let _ = released.recv();
            // SAFETY: idem.
            unsafe { SetThreadExecutionState(ES_CONTINUOUS) };
        })?;
    Ok(Box::new(Guard(guard)))
}

struct Guard(#[allow(dead_code)] Sender<()>);
