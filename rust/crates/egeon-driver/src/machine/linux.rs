use std::io;
use std::process::Command;

pub fn name() -> Option<String> {
    std::fs::read_to_string("/proc/sys/kernel/hostname").ok()
}

/// O `tail --pid` acaba com o core, e com ele a trava, mesmo numa queda.
pub fn keep_awake() -> io::Result<Box<dyn Send>> {
    let mut command = Command::new("systemd-inhibit");
    command.args([
        "--what=idle:sleep",
        "--who=Egeon Deck",
        "--why=Acesso remoto ligado",
        "tail",
        "-f",
        "/dev/null",
        &format!("--pid={}", std::process::id()),
    ]);
    super::hold(command)
}
