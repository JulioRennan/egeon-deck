use std::io;
use std::process::Command;

/// O nome de Ajustes › Compartilhamento; o `gethostname` daria o da rede.
pub fn name() -> Option<String> {
    let output = Command::new("/usr/sbin/scutil")
        .args(["--get", "ComputerName"])
        .output()
        .ok()?;
    String::from_utf8(output.stdout).ok()
}

/// `-w`: se o core morrer sem largar a trava, o `caffeinate` sai junto.
pub fn keep_awake() -> io::Result<Box<dyn Send>> {
    let mut command = Command::new("/usr/bin/caffeinate");
    command.args(["-i", "-w", &std::process::id().to_string()]);
    super::hold(command)
}
