//! O nome do computador e a suspensão por inatividade: implementa
//! `ports::machine::Machine`.

use std::io;

use egeon_core::ports::machine::Machine;

#[cfg(target_os = "macos")]
mod macos;
#[cfg(target_os = "macos")]
use macos as platform;
#[cfg(target_os = "linux")]
mod linux;
#[cfg(target_os = "linux")]
use linux as platform;
#[cfg(windows)]
mod windows;
#[cfg(windows)]
use windows as platform;

#[derive(Debug, Default, Clone, Copy)]
pub struct SystemMachine;

impl Machine for SystemMachine {
    fn name(&self) -> String {
        platform::name()
            .map(|name| name.trim().to_owned())
            .filter(|name| !name.is_empty())
            .unwrap_or_else(|| "Computador".to_owned())
    }

    fn keep_awake(&self) -> io::Result<Box<dyn Send>> {
        platform::keep_awake()
    }
}

/// Um programa do sistema que segura a suspensão enquanto vive.
#[cfg(unix)]
struct Holder(std::process::Child);

#[cfg(unix)]
impl Drop for Holder {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

#[cfg(unix)]
fn hold(mut command: std::process::Command) -> io::Result<Box<dyn Send>> {
    use std::process::Stdio;
    let child = command
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()?;
    Ok(Box::new(Holder(child)))
}

#[cfg(all(test, target_os = "macos"))]
mod tests {
    use super::*;

    #[test]
    fn o_computador_tem_nome_e_a_trava_solta_ao_ser_largada() {
        assert!(!SystemMachine.name().is_empty());
        let guard = SystemMachine.keep_awake().unwrap();
        drop(guard);
    }
}
