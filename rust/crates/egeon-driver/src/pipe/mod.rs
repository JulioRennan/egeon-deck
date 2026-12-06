//! Processo com canos: implementa `ports::pipe::PipeDriver`.
//!
//! Os canos são os do `std::process`, iguais nos dois sistemas; o que muda por
//! plataforma é só o grupo do filho e como se encerra a árvore dele. Quatro
//! threads por filho: escrita, leitura do stdout, leitura do stderr e a que
//! espera o filho acabar e manda `Exited`.

use std::io::{Read, Write};
use std::process::{Child, ChildStdin, Command, ExitStatus, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self as std_mpsc, TrySendError};
use std::sync::{Arc, Mutex, PoisonError};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use egeon_core::ports::pipe::{
    PipeChild, PipeDriver, PipeError, PipeEvent, PipeExit, PipeProcess, PipeSpec,
};
use egeon_core::ports::procs::ProcessSignal;
use tokio::sync::mpsc;

#[cfg(unix)]
mod unix;
#[cfg(unix)]
use unix as platform;
#[cfg(windows)]
mod windows;
#[cfg(windows)]
use windows as platform;

/// Pedaços em voo entre as leituras e o runtime: com o canal cheio a leitura
/// para, o cano enche e o filho é quem espera.
const EVENT_CAPACITY: usize = 64;
const READ_CHUNK: usize = 16 * 1024;
/// Entradas enfileiradas para o filho antes de `write` recusar.
const WRITE_QUEUE: usize = 256;
/// De quanto em quanto a espera confere se o filho acabou.
const REAP_EVERY: Duration = Duration::from_millis(50);
/// Quanto o `Exited` espera o fim do stdout e do stderr depois que o filho sai.
/// Um neto que herdou um cano o seguraria aberto para sempre; passado o prazo,
/// o que ele escrever depois é descartado, e o `Exited` continua sendo o último
/// evento.
const DRAIN_WAIT: Duration = Duration::from_secs(1);

/// O driver de processos com canos do sistema em que o app roda.
#[derive(Debug, Default, Clone, Copy)]
pub struct SystemPipes;

impl PipeDriver for SystemPipes {
    fn spawn(&self, spec: PipeSpec) -> Result<PipeChild, PipeError> {
        spawn(spec)
    }
}

fn spawn(spec: PipeSpec) -> Result<PipeChild, PipeError> {
    let program = spec.program.display().to_string();
    let spawn_error = |reason: String| PipeError::Spawn {
        program: program.clone(),
        reason,
    };

    let mut command = Command::new(&spec.program);
    command
        .args(&spec.args)
        .env_clear()
        .envs(spec.env.iter().map(|(k, v)| (k, v)))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    if let Some(cwd) = &spec.cwd {
        command.current_dir(cwd);
    }
    platform::own_group(&mut command);
    let mut child = command.spawn().map_err(|e| spawn_error(e.to_string()))?;
    let (Some(stdin), Some(stdout), Some(stderr)) =
        (child.stdin.take(), child.stdout.take(), child.stderr.take())
    else {
        let _ = child.kill();
        let _ = child.wait();
        return Err(spawn_error("os canos não abriram".into()));
    };

    let pid = child.id();
    let state = Arc::new(Mutex::new(ChildState {
        child: Some(child),
        exit: None,
    }));
    let (events_tx, events) = mpsc::channel(EVENT_CAPACITY);
    let outlet: Outlet = Arc::new(Mutex::new(Some(events_tx)));
    let (writer_tx, writer_rx) = std_mpsc::sync_channel(WRITE_QUEUE);
    let closing = Arc::new(AtomicBool::new(false));
    let input_closed = Arc::new(AtomicBool::new(false));

    let started = (|| {
        thread::Builder::new().name("cano-escrita".into()).spawn({
            let closing = closing.clone();
            move || writer_loop(stdin, writer_rx, closing)
        })?;
        let stdout_reader = thread::Builder::new().name("cano-stdout".into()).spawn({
            let outlet = outlet.clone();
            move || reader_loop(stdout, outlet, PipeEvent::Stdout)
        })?;
        // O stderr também é esperado: o que sai perto do fim é justo a causa
        // de uma queda do agente.
        let stderr_reader = thread::Builder::new().name("cano-stderr".into()).spawn({
            let outlet = outlet.clone();
            move || reader_loop(stderr, outlet, PipeEvent::Stderr)
        })?;
        thread::Builder::new().name("cano-espera".into()).spawn({
            let (state, outlet) = (state.clone(), outlet.clone());
            move || waiter_loop(state, [stdout_reader, stderr_reader], outlet)
        })
    })();
    if let Err(error) = started {
        // Sem as threads ninguém colheria o filho nem leria os canos dele.
        let _ = platform::signal(&state, ProcessSignal::Kill);
        return Err(PipeError::Io(error.to_string()));
    }

    Ok(PipeChild {
        process: Box::new(Process {
            pid,
            state,
            writer: writer_tx,
            closing,
            input_closed,
        }),
        events,
    })
}

/// A ponta do canal de eventos, que a espera fecha ao mandar o `Exited`:
/// depois dele nenhuma leitura manda mais nada, mesmo a de um neto que ainda
/// segura o cano.
type Outlet = Arc<Mutex<Option<mpsc::Sender<PipeEvent>>>>;

/// O filho e o que se sabe dele, atrás de um cadeado só: colher e sinalizar não
/// podem se cruzar, ou o sinal mira um pid que o sistema já deu a outro
/// processo.
struct ChildState {
    /// `None` depois de colhido.
    child: Option<Child>,
    exit: Option<PipeExit>,
}

/// Colhe o filho se ele já terminou. Devolve como acabou.
fn reap(state: &Mutex<ChildState>) -> Option<PipeExit> {
    let mut state = state.lock().unwrap_or_else(PoisonError::into_inner);
    if state.exit.is_some() {
        return state.exit;
    }
    let exit = match state.child.as_mut()?.try_wait() {
        Ok(None) => return None,
        Ok(Some(status)) => exit_of(status),
        Err(_) => PipeExit::Code(-1),
    };
    state.child = None;
    state.exit = Some(exit);
    Some(exit)
}

fn exit_of(status: ExitStatus) -> PipeExit {
    if let Some(code) = status.code() {
        return PipeExit::Code(code);
    }
    match platform::signal_of(status) {
        Some(signal) => PipeExit::Signal(signal),
        None => PipeExit::Code(-1),
    }
}

enum Input {
    Data(Vec<u8>),
    Close,
}

struct Process {
    pid: u32,
    state: Arc<Mutex<ChildState>>,
    writer: std_mpsc::SyncSender<Input>,
    /// A escrita fecha depois do pedaço em curso: o `Close` não coube na fila.
    closing: Arc<AtomicBool>,
    /// O `close_input` já foi chamado: o que vier depois não chegaria ao filho.
    input_closed: Arc<AtomicBool>,
}

impl PipeProcess for Process {
    fn pid(&self) -> u32 {
        self.pid
    }

    fn write(&self, data: &[u8]) -> Result<(), PipeError> {
        if data.is_empty() {
            return Ok(());
        }
        if self.input_closed.load(Ordering::Relaxed) {
            return Err(PipeError::Gone);
        }
        self.writer
            .try_send(Input::Data(data.to_vec()))
            .map_err(|e| match e {
                TrySendError::Full(_) => PipeError::WriteQueueFull,
                TrySendError::Disconnected(_) => PipeError::Gone,
            })
    }

    fn close_input(&self) {
        self.input_closed.store(true, Ordering::Relaxed);
        // Com a fila cheia o `Close` não entra; a marca faz a escrita fechar
        // depois do pedaço em curso.
        if self.writer.try_send(Input::Close).is_err() {
            self.closing.store(true, Ordering::Relaxed);
        }
    }

    fn signal(&self, signal: ProcessSignal) -> Result<(), PipeError> {
        platform::signal(&self.state, signal)
    }
}

impl Drop for Process {
    fn drop(&mut self) {
        self.close_input();
    }
}

fn writer_loop(mut stdin: ChildStdin, queue: std_mpsc::Receiver<Input>, closing: Arc<AtomicBool>) {
    while let Ok(Input::Data(chunk)) = queue.recv() {
        if stdin
            .write_all(&chunk)
            .and_then(|()| stdin.flush())
            .is_err()
        {
            break;
        }
        if closing.load(Ordering::Relaxed) {
            break;
        }
    }
    // Sair do laço larga o `stdin`: o filho lê o fim da entrada.
}

/// Lê um cano e entrega ao runtime. Se o runtime largou o canal, segue lendo e
/// descartando: parar de ler encheria o cano e o filho travaria escrevendo.
fn reader_loop(mut pipe: impl Read, outlet: Outlet, wrap: fn(Vec<u8>) -> PipeEvent) {
    let mut buffer = vec![0u8; READ_CHUNK];
    loop {
        match pipe.read(&mut buffer) {
            Ok(0) => break,
            Ok(n) => deliver(&outlet, wrap(buffer[..n].to_vec())),
            Err(e) if e.kind() == std::io::ErrorKind::Interrupted => {}
            Err(_) => break,
        }
    }
}

fn deliver(outlet: &Outlet, event: PipeEvent) {
    let mut guard = outlet.lock().unwrap_or_else(PoisonError::into_inner);
    let gone = guard
        .as_ref()
        .is_some_and(|sender| sender.blocking_send(event).is_err());
    if gone {
        *guard = None;
    }
}

/// Espera o filho acabar, dá aos dois canos o tempo de chegar ao fim e manda o
/// `Exited`, fechando o canal.
fn waiter_loop(state: Arc<Mutex<ChildState>>, readers: [JoinHandle<()>; 2], outlet: Outlet) {
    let exit = loop {
        if let Some(exit) = reap(&state) {
            break exit;
        }
        thread::sleep(REAP_EVERY);
    };
    let deadline = Instant::now() + DRAIN_WAIT;
    while !readers.iter().all(JoinHandle::is_finished) && Instant::now() < deadline {
        thread::sleep(Duration::from_millis(10));
    }
    let sender = outlet.lock().unwrap_or_else(PoisonError::into_inner).take();
    if let Some(sender) = sender {
        let _ = sender.blocking_send(PipeEvent::Exited(exit));
    }
}
