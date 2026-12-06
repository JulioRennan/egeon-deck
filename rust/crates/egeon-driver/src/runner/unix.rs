use std::os::unix::process::CommandExt;
use std::process::{Child, Command};

/// O programa sem caminho o `Command` já procura no `PATH` do ambiente dado.
pub fn resolve(line: &[String], _env: &[(String, String)]) -> Vec<String> {
    line.to_vec()
}

/// O filho abre um grupo de processos próprio: no prazo, o sinal vai ao grupo
/// e leva junto o que o CLI tiver lançado (node, ripgrep…).
pub fn own_group(command: &mut Command) {
    command.process_group(0);
}

pub fn kill_tree(child: &mut Child) {
    kill_group(child);
    let _ = child.kill();
}

/// O grupo do filho, mesmo depois de ele sair: quem ainda segura o cano é
/// membro dele, então o grupo existe e o número não foi reaproveitado.
pub fn kill_group(child: &Child) {
    if let Ok(pid) = libc::pid_t::try_from(child.id()) {
        // SAFETY: `killpg` só recebe números; o grupo é o do filho, criado por
        // `process_group(0)` com o pid dele.
        unsafe {
            libc::killpg(pid, libc::SIGKILL);
        }
    }
}
