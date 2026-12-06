//! Processo com canos de verdade: programas reais, sem terminal. Nada aqui toca
//! `~/.egeon`.

#![cfg(unix)]
// Auxiliares de teste: falhar no spawn ou na espera reprova o teste.
#![allow(clippy::unwrap_used, clippy::expect_used)]

use std::path::PathBuf;
use std::time::Duration;

use egeon_core::ports::pipe::{PipeDriver, PipeError, PipeEvent, PipeExit, PipeSpec};
use egeon_core::ports::procs::ProcessSignal;
use egeon_driver::SystemPipes;
use tokio::sync::mpsc::Receiver;
use tokio::time::timeout;

const LIMIT: Duration = Duration::from_secs(10);

fn sh(script: &str) -> PipeSpec {
    PipeSpec {
        program: PathBuf::from("/bin/sh"),
        args: vec!["-c".into(), script.into()],
        env: vec![("PATH".into(), "/usr/bin:/bin".into())],
        cwd: None,
    }
}

/// Tudo até o `Exited`: stdout, stderr e como acabou.
async fn drain(events: &mut Receiver<PipeEvent>) -> (String, String, PipeExit) {
    let (mut out, mut err) = (Vec::new(), Vec::new());
    loop {
        let event = timeout(LIMIT, events.recv())
            .await
            .expect("o filho não acabou no prazo")
            .expect("o canal fechou sem Exited");
        match event {
            PipeEvent::Stdout(bytes) => out.extend(bytes),
            PipeEvent::Stderr(bytes) => err.extend(bytes),
            PipeEvent::Exited(exit) => {
                assert!(events.recv().await.is_none(), "Exited é o último evento");
                return (
                    String::from_utf8_lossy(&out).into_owned(),
                    String::from_utf8_lossy(&err).into_owned(),
                    exit,
                );
            }
        }
    }
}

#[tokio::test]
async fn linha_vai_pelo_stdin_e_volta_pelo_stdout_sem_eco_nem_crlf() {
    let mut child = SystemPipes.spawn(sh("cat")).unwrap();
    child
        .process
        .write(b"{\"jsonrpc\":\"2.0\",\"id\":1}\n")
        .unwrap();
    child.process.close_input();
    let (out, err, exit) = drain(&mut child.events).await;
    assert_eq!(out, "{\"jsonrpc\":\"2.0\",\"id\":1}\n");
    assert_eq!(err, "");
    assert_eq!(exit, PipeExit::Code(0));
}

#[tokio::test]
async fn stderr_chega_separado_e_o_codigo_de_saida_tambem() {
    let mut child = SystemPipes
        .spawn(sh("echo log >&2; echo resposta; exit 3"))
        .unwrap();
    let (out, err, exit) = drain(&mut child.events).await;
    assert_eq!(out, "resposta\n");
    assert_eq!(err, "log\n");
    assert_eq!(exit, PipeExit::Code(3));
}

/// Depois do fim da entrada, escrever é erro, e não um dado que some calado.
#[tokio::test]
async fn escrever_depois_de_fechar_a_entrada_e_gone() {
    let mut child = SystemPipes.spawn(sh("cat")).unwrap();
    child.process.write(b"antes\n").unwrap();
    child.process.close_input();
    assert!(matches!(
        child.process.write(b"depois\n"),
        Err(PipeError::Gone)
    ));
    let (out, _, exit) = drain(&mut child.events).await;
    assert_eq!(out, "antes\n");
    assert_eq!(exit, PipeExit::Code(0));
}

#[tokio::test]
async fn largar_o_processo_fecha_o_stdin_e_quem_le_ate_o_fim_sai() {
    let child = SystemPipes.spawn(sh("cat >/dev/null; echo fim")).unwrap();
    let mut events = child.events;
    drop(child.process);
    let (out, _, exit) = drain(&mut events).await;
    assert_eq!(out, "fim\n");
    assert_eq!(exit, PipeExit::Code(0));
}

/// O filho e o que ele lançou (o comando que o agente rodou) morrem juntos:
/// o sinal vai ao grupo. O neto segura o stdout; o `Exited` sai mesmo assim.
#[tokio::test]
async fn sinal_leva_a_arvore_e_o_exited_sai_mesmo_com_o_neto_segurando_o_cano() {
    let mut child = SystemPipes.spawn(sh("sleep 30 & echo $!; wait")).unwrap();
    let grandchild = match timeout(LIMIT, child.events.recv()).await.unwrap() {
        Some(PipeEvent::Stdout(bytes)) => String::from_utf8_lossy(&bytes).trim().to_owned(),
        other => panic!("esperava o pid do neto, veio {other:?}"),
    };
    let grandchild: i32 = grandchild.parse().unwrap();
    child.process.signal(ProcessSignal::Terminate).unwrap();
    let (_, _, exit) = drain(&mut child.events).await;
    assert_eq!(exit, PipeExit::Signal(libc::SIGTERM));
    let mut alive = true;
    for _ in 0..100 {
        // SAFETY: `kill` com sinal 0 só pergunta se o pid existe.
        alive = unsafe { libc::kill(grandchild, 0) } == 0;
        if !alive {
            break;
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    assert!(!alive, "o neto {grandchild} sobreviveu ao sinal do grupo");
    assert!(matches!(
        child.process.signal(ProcessSignal::Kill),
        Err(PipeError::Gone)
    ));
}

#[tokio::test]
async fn programa_que_nao_existe_falha_no_spawn() {
    let spec = PipeSpec {
        program: PathBuf::from("/nao/existe/agy"),
        args: Vec::new(),
        env: Vec::new(),
        cwd: None,
    };
    assert!(matches!(
        SystemPipes.spawn(spec),
        Err(PipeError::Spawn { .. })
    ));
}
