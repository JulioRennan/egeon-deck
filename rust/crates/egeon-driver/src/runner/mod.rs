//! Roda um programa até o fim, fora de pty, com prazo. O que muda por sistema
//! é como a árvore do processo morre quando o prazo estoura.

use std::io::{Read, Write};
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc;
use std::thread;
use std::time::{Duration, Instant};

use egeon_core::ports::runner::{CommandRunner, OneShot, RunError};

#[cfg(unix)]
mod unix;
#[cfg(unix)]
use unix as platform;
#[cfg(windows)]
mod windows;
#[cfg(windows)]
use windows as platform;

/// De quanto em quanto se olha se o processo saiu.
const POLL: Duration = Duration::from_millis(50);

/// O stderr que vai para a mensagem de erro: o fim, que é onde o CLI diz o
/// que deu errado.
const STDERR_TAIL: usize = 400;

pub struct SystemRunner;

impl CommandRunner for SystemRunner {
    fn run(&self, command: &OneShot) -> Result<String, RunError> {
        self.run_until(command, &AtomicBool::new(false))
    }

    fn run_until(&self, command: &OneShot, stop: &AtomicBool) -> Result<String, RunError> {
        let deadline = Instant::now() + command.timeout;
        let line = platform::resolve(&command.line, &command.env);
        let (program, arguments) = line.split_first().ok_or(RunError::Empty)?;
        let mut builder = Command::new(program);
        builder
            .args(arguments)
            .current_dir(&command.cwd)
            .env_clear()
            .envs(command.env.iter().map(|(k, v)| (k, v)))
            // Sem stdin o CLI não espera o usuário: um pedido de confirmação
            // vira erro em vez de pendurar até o prazo.
            .stdin(match command.input {
                Some(_) => Stdio::piped(),
                None => Stdio::null(),
            })
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        platform::own_group(&mut builder);
        let mut child = builder.spawn().map_err(RunError::Spawn)?;
        feed(child.stdin.take(), command.input.as_deref());
        // Ler os canos em paralelo: um CLI que escreve mais que o buffer do
        // cano trava esperando quem leia, e o prazo estouraria à toa.
        let stdout = drain(child.stdout.take());
        let stderr = drain(child.stderr.take());
        let status = wait(&mut child, deadline, command.timeout, stop)?;
        // O prazo vale também depois da saída: um neto que herdou o stdout (um
        // servidor MCP, um gancho) seguraria a leitura para sempre.
        let (Some(out), Some(err)) = (collect(&stdout, deadline), collect(&stderr, deadline))
        else {
            platform::kill_group(&child);
            return Err(RunError::Timeout(command.timeout));
        };
        if status.success() {
            return Ok(out);
        }
        let start = err
            .char_indices()
            .rev()
            .nth(STDERR_TAIL)
            .map_or(0, |(i, _)| i);
        Err(RunError::Failed {
            code: status.code(),
            stderr: err[start..].trim().to_owned(),
            stdout: out,
        })
    }
}

/// Em paralelo, pelo mesmo motivo do [`drain`]. Fechar o cano no fim é o que
/// diz ao filho que o pedido acabou; quem saiu sem ler não é erro daqui.
fn feed(pipe: Option<impl Write + Send + 'static>, input: Option<&str>) {
    let (Some(mut pipe), Some(input)) = (pipe, input.map(str::to_owned)) else {
        return;
    };
    thread::spawn(move || {
        let _ = pipe.write_all(input.as_bytes());
    });
}

fn drain(pipe: Option<impl Read + Send + 'static>) -> mpsc::Receiver<String> {
    let (tx, rx) = mpsc::sync_channel(1);
    thread::spawn(move || {
        let mut bytes = Vec::new();
        if let Some(mut pipe) = pipe {
            let _ = pipe.read_to_end(&mut bytes);
        }
        let _ = tx.send(String::from_utf8_lossy(&bytes).into_owned());
    });
    rx
}

/// O que o cano deu até fechar, ou `None` se o prazo acabou antes.
fn collect(pipe: &mpsc::Receiver<String>, deadline: Instant) -> Option<String> {
    pipe.recv_timeout(deadline.saturating_duration_since(Instant::now()))
        .ok()
}

fn wait(
    child: &mut Child,
    deadline: Instant,
    timeout: Duration,
    stop: &AtomicBool,
) -> Result<std::process::ExitStatus, RunError> {
    loop {
        match child.try_wait() {
            Ok(Some(status)) => return Ok(status),
            Ok(None) if stop.load(Ordering::Relaxed) => {
                platform::kill_tree(child);
                let _ = child.wait();
                return Err(RunError::Stopped);
            }
            Ok(None) if Instant::now() < deadline => thread::sleep(POLL),
            Ok(None) => {
                platform::kill_tree(child);
                let _ = child.wait();
                return Err(RunError::Timeout(timeout));
            }
            Err(error) => {
                platform::kill_tree(child);
                let _ = child.wait();
                return Err(RunError::Spawn(error));
            }
        }
    }
}

#[cfg(all(test, unix))]
mod tests {
    use std::path::PathBuf;

    use super::*;

    fn shell(script: &str, timeout: Duration) -> OneShot {
        OneShot {
            line: vec!["/bin/sh".into(), "-c".into(), script.into()],
            cwd: PathBuf::from("/"),
            env: vec![("PATH".into(), "/usr/bin:/bin".into())],
            input: None,
            timeout,
        }
    }

    #[test]
    fn a_entrada_chega_inteira_mesmo_maior_que_o_cano() {
        let mut command = shell("wc -c | tr -d ' '", Duration::from_secs(10));
        command.input = Some("x".repeat(300_000));
        assert_eq!(SystemRunner.run(&command).unwrap(), "300000\n");
        // Quem não lê a entrada não pendura ninguém.
        command.line[2] = "echo oi".into();
        assert_eq!(SystemRunner.run(&command).unwrap(), "oi\n");
    }

    #[test]
    fn devolve_o_stdout_e_entrega_so_o_ambiente_dado() {
        let out = SystemRunner
            .run(&shell(
                "echo \"$PATH|${HOME:-sem}\"",
                Duration::from_secs(5),
            ))
            .unwrap();
        assert_eq!(out, "/usr/bin:/bin|sem\n");
    }

    #[test]
    fn saida_com_erro_traz_o_codigo_e_o_stderr() {
        let err = SystemRunner
            .run(&shell("echo ruim >&2; exit 3", Duration::from_secs(5)))
            .unwrap_err();
        match err {
            RunError::Failed { code, stderr, .. } => {
                assert_eq!(code, Some(3));
                assert_eq!(stderr, "ruim");
            }
            other => panic!("{other:?}"),
        }
    }

    #[test]
    fn prazo_estourado_mata_o_processo_e_os_filhos() {
        let started = Instant::now();
        let err = SystemRunner
            .run(&shell("sleep 30 & sleep 30", Duration::from_millis(300)))
            .unwrap_err();
        assert!(matches!(err, RunError::Timeout(_)), "{err:?}");
        // O neto segurava o cano do stdout aberto: sem matar o grupo, ler o
        // stdout esperaria os 30 s.
        assert!(started.elapsed() < Duration::from_secs(10));
    }

    #[test]
    fn quem_desiste_da_resposta_encerra_o_processo_na_hora() {
        let stop = std::sync::Arc::new(AtomicBool::new(false));
        let late = stop.clone();
        thread::spawn(move || {
            thread::sleep(Duration::from_millis(200));
            late.store(true, Ordering::Relaxed);
        });
        let started = Instant::now();
        let err = SystemRunner
            .run_until(&shell("sleep 30", Duration::from_secs(30)), &stop)
            .unwrap_err();
        assert!(matches!(err, RunError::Stopped), "{err:?}");
        assert!(started.elapsed() < Duration::from_secs(10));
    }

    #[test]
    fn neto_que_segura_o_stdout_nao_pendura_depois_da_saida() {
        let started = Instant::now();
        let err = SystemRunner
            .run(&shell("sleep 30 & echo pronto", Duration::from_millis(500)))
            .unwrap_err();
        assert!(matches!(err, RunError::Timeout(_)), "{err:?}");
        assert!(started.elapsed() < Duration::from_secs(10));
    }

    #[test]
    fn programa_que_nao_existe_nao_sobe() {
        let mut command = shell("", Duration::from_secs(1));
        command.line = vec!["egeon-programa-que-nao-existe".into()];
        assert!(matches!(
            SystemRunner.run(&command),
            Err(RunError::Spawn(_))
        ));
        command.line.clear();
        assert!(matches!(SystemRunner.run(&command), Err(RunError::Empty)));
    }
}
