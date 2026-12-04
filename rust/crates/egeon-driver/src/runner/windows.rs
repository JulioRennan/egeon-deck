use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::{Child, Command, Stdio};

/// O app não tem console: sem a flag, cada CLI de console abriria uma janela
/// preta por um instante.
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

const DEFAULT_PATHEXT: &str = ".COM;.EXE;.BAT;.CMD";

/// O `Command` só acha `.exe` sozinho; o CLI instalado pelo npm é um
/// `claude.cmd`. Com o caminho e a extensão, o próprio `Command` roda o
/// `.cmd` pelo `cmd.exe` escapando os argumentos.
pub fn resolve(line: &[String], env: &[(String, String)]) -> Vec<String> {
    let Some(program) = line.first() else {
        return Vec::new();
    };
    let bare = Path::new(program);
    if bare.extension().is_some() || bare.components().count() > 1 {
        return line.to_vec();
    }
    let var = |name: &str| {
        env.iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(name))
            .map(|(_, v)| v.clone())
    };
    let pathext = var("PATHEXT").unwrap_or_else(|| DEFAULT_PATHEXT.to_owned());
    let found = var("PATH").and_then(|path| {
        path.split(';')
            .filter(|dir| !dir.is_empty())
            .flat_map(|dir| {
                pathext
                    .split(';')
                    .filter(|ext| !ext.is_empty())
                    .map(move |ext| Path::new(dir).join(format!("{program}{ext}")))
            })
            .find(|candidate| candidate.is_file())
    });
    match found {
        Some(path) => {
            let mut resolved = vec![path.to_string_lossy().into_owned()];
            resolved.extend(line[1..].iter().cloned());
            resolved
        }
        None => line.to_vec(),
    }
}

pub fn own_group(command: &mut Command) {
    command.creation_flags(CREATE_NO_WINDOW);
}

/// Sem grupo de processos: o `taskkill /T` desce a árvore a partir do filho
/// (o `cmd.exe` do shim e o node atrás dele).
pub fn kill_tree(child: &mut Child) {
    kill_group(child);
    let _ = child.kill();
}

pub fn kill_group(child: &Child) {
    let _ = Command::new("taskkill")
        .args(["/T", "/F", "/PID", &child.id().to_string()])
        .creation_flags(CREATE_NO_WINDOW)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}
