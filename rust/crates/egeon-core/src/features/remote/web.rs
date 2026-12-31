//! A página do computador na prévia do celular (decisão 165): cada conexão que
//! o navegador dele abre vira um fluxo numerado no mesmo canal cifrado da
//! conversa. O quadro começa pelo byte 0, que nenhuma linha de JSON tem.
//!
//! `0 | tipo | fluxo (u32) | corpo`, tudo em big-endian. Só há fluxo com um
//! [`Pass`] no plano, só para `localhost`, e cada porta vai ao registro antes da
//! primeira conexão.

use std::collections::{HashMap, HashSet};
use std::io::Write;
use std::net::{Ipv4Addr, Ipv6Addr};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, PoisonError};

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use tokio::sync::{Semaphore, mpsc, watch};
use tokio::task::JoinSet;

use super::host::{HostEvent, Plan};

pub const MARK: u8 = 0;
/// A porta, em u16.
pub const OPEN: u8 = 1;
/// 0 conectou; 1, não há quem atenda.
pub const OPENED: u8 = 2;
pub const DATA: u8 = 3;
/// Como [`DATA`], em deflate cru.
pub const PACKED: u8 = 4;
pub const CLOSE: u8 = 5;
/// Quantos bytes a outra ponta já consumiu, em u32; no fluxo 0, os do canal
/// inteiro.
pub const CREDIT: u8 = 6;

const HEAD: usize = 6;
const CHUNK: usize = 48 << 10;
/// O que um fluxo pode ter a caminho sem o navegador ler.
const STREAM_WINDOW: usize = 1 << 20;
/// O que todos juntos podem ter a caminho: é a fila que a conversa espera.
const TOTAL_WINDOW: usize = 384 << 10;
/// O que o celular pode mandar a um servidor que não lê; o app para antes.
const UP_LIMIT: usize = 1 << 20;
const MAX_STREAMS: usize = 256;

/// O que um aparelho alcança enquanto mostra uma página do computador.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Pass {
    /// Muda a cada página aberta: o registro recomeça com ela.
    pub term: u64,
    /// As portas do próprio Egeon, fora a da página à vista.
    pub blocked: HashSet<u16>,
}

struct Stream {
    window: Arc<Semaphore>,
    up: mpsc::UnboundedSender<Vec<u8>>,
    waiting: Arc<AtomicUsize>,
}

/// As conexões do navegador de um celular. Largado, derruba todas.
pub struct Streams {
    device: String,
    plan: watch::Receiver<Arc<Plan>>,
    events: mpsc::Sender<HostEvent>,
    out: mpsc::Sender<Vec<u8>>,
    total: Arc<Semaphore>,
    told: Arc<Mutex<(u64, HashSet<u16>)>>,
    open: HashMap<u32, Stream>,
    tasks: JoinSet<u32>,
}

pub fn frame(kind: u8, id: u32, body: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(HEAD + body.len());
    out.extend_from_slice(&[MARK, kind]);
    out.extend_from_slice(&id.to_be_bytes());
    out.extend_from_slice(body);
    out
}

impl Streams {
    pub fn new(
        device: &str,
        plan: watch::Receiver<Arc<Plan>>,
        events: mpsc::Sender<HostEvent>,
        out: mpsc::Sender<Vec<u8>>,
    ) -> Self {
        Self {
            device: device.to_owned(),
            plan,
            events,
            out,
            total: Arc::new(Semaphore::new(TOTAL_WINDOW)),
            told: Arc::default(),
            open: HashMap::new(),
            tasks: JoinSet::new(),
        }
    }

    pub fn receive(&mut self, frame: &[u8]) {
        while let Some(done) = self.tasks.try_join_next() {
            if let Ok(id) = done {
                self.open.remove(&id);
            }
        }
        let Some((head, body)) = frame.split_at_checked(HEAD) else {
            return;
        };
        let id = u32::from_be_bytes([head[2], head[3], head[4], head[5]]);
        match (head[1], body) {
            (OPEN, &[high, low]) => self.start(id, u16::from_be_bytes([high, low])),
            (DATA, _) => {
                if let Some(stream) = self.open.get(&id) {
                    let waiting = stream.waiting.fetch_add(body.len(), Ordering::Relaxed);
                    if waiting > UP_LIMIT || stream.up.send(body.to_vec()).is_err() {
                        self.open.remove(&id);
                    }
                }
            }
            (CLOSE, _) => {
                self.open.remove(&id);
            }
            (CREDIT, &[a, b, c, d]) => {
                let read = u32::from_be_bytes([a, b, c, d]) as usize;
                if id == 0 {
                    refill(&self.total, read, TOTAL_WINDOW);
                } else if let Some(stream) = self.open.get(&id) {
                    refill(&stream.window, read, STREAM_WINDOW);
                }
            }
            _ => {}
        }
    }

    fn start(&mut self, id: u32, port: u16) {
        if id == 0 || self.open.len() >= MAX_STREAMS || self.open.contains_key(&id) {
            return;
        }
        let window = Arc::new(Semaphore::new(STREAM_WINDOW));
        let waiting = Arc::new(AtomicUsize::new(0));
        let (up, from_phone) = mpsc::unbounded_channel();
        let line = Line {
            id,
            port,
            device: self.device.clone(),
            plan: self.plan.clone(),
            events: self.events.clone(),
            out: self.out.clone(),
            total: self.total.clone(),
            told: self.told.clone(),
            window: window.clone(),
            waiting: waiting.clone(),
        };
        self.open.insert(
            id,
            Stream {
                window,
                up,
                waiting,
            },
        );
        self.tasks.spawn(line.run(from_phone));
    }
}

/// O crédito vem do celular: nunca passa da janela.
fn refill(window: &Semaphore, read: usize, full: usize) {
    window.add_permits(read.min(full.saturating_sub(window.available_permits())));
}

struct Line {
    id: u32,
    port: u16,
    device: String,
    plan: watch::Receiver<Arc<Plan>>,
    events: mpsc::Sender<HostEvent>,
    out: mpsc::Sender<Vec<u8>>,
    total: Arc<Semaphore>,
    told: Arc<Mutex<(u64, HashSet<u16>)>>,
    window: Arc<Semaphore>,
    waiting: Arc<AtomicUsize>,
}

impl Line {
    async fn run(self, from_phone: mpsc::UnboundedReceiver<Vec<u8>>) -> u32 {
        let mut plan = self.plan.clone();
        // A página fechou, ou a porta virou do Egeon: a conexão cai no meio.
        let barred = async {
            while allowed(&plan.borrow_and_update(), &self.device, self.port).is_some() {
                if plan.changed().await.is_err() {
                    return;
                }
            }
        };
        tokio::select! {
            // Primeiro ela: a porta barrada ganha a recusa, e não só o fim.
            biased;
            () = self.carry(from_phone) => {}
            () = barred => {}
        }
        let _ = self.out.send(frame(CLOSE, self.id, &[])).await;
        self.id
    }

    async fn carry(&self, mut from_phone: mpsc::UnboundedReceiver<Vec<u8>>) {
        let tcp = match self.told().await {
            true => connect(self.port).await,
            false => None,
        };
        let refused = [u8::from(tcp.is_none())];
        if self
            .out
            .send(frame(OPENED, self.id, &refused))
            .await
            .is_err()
        {
            return;
        }
        let Some(tcp) = tcp else { return };
        let (mut read, mut write) = tcp.into_split();
        let down = async {
            let mut raw = vec![0u8; CHUNK];
            while let Ok(size @ 1..) = read.read(&mut raw).await {
                if self.send(&raw[..size]).await.is_none() {
                    return;
                }
            }
        };
        let up = async {
            while let Some(bytes) = from_phone.recv().await {
                if write.write_all(&bytes).await.is_err() {
                    return;
                }
                self.waiting.fetch_sub(bytes.len(), Ordering::Relaxed);
                let read = u32::try_from(bytes.len()).unwrap_or(u32::MAX);
                let credit = frame(CREDIT, self.id, &read.to_be_bytes());
                if self.out.send(credit).await.is_err() {
                    return;
                }
            }
        };
        tokio::select! {
            () = down => {}
            () = up => {}
        }
    }

    async fn send(&self, raw: &[u8]) -> Option<()> {
        spend(&self.window, raw.len()).await?;
        let packed = pack(raw);
        let (kind, body) = match &packed {
            Some(packed) => (PACKED, packed.as_slice()),
            None => (DATA, raw),
        };
        spend(&self.total, body.len()).await?;
        self.out.send(frame(kind, self.id, body)).await.ok()
    }

    /// Registra a porta, uma vez por página. Falso se já não pode passar.
    async fn told(&self) -> bool {
        let Some(term) = allowed(&self.plan.borrow(), &self.device, self.port) else {
            return false;
        };
        let new = {
            let mut told = self.told.lock().unwrap_or_else(PoisonError::into_inner);
            if told.0 != term {
                *told = (term, HashSet::new());
            }
            told.1.insert(self.port)
        };
        if !new {
            return true;
        }
        let reached = HostEvent::Reached {
            device: self.device.clone(),
            port: self.port,
        };
        self.events.send(reached).await.is_ok()
    }
}

/// O `term` do passe que deixa `device` alcançar `port`.
fn allowed(plan: &Plan, device: &str, port: u16) -> Option<u64> {
    let pass = plan.passes.get(device)?;
    (!pass.blocked.contains(&port)).then_some(pass.term)
}

async fn spend(window: &Semaphore, size: usize) -> Option<()> {
    let size = u32::try_from(size).ok()?;
    window.acquire_many(size).await.ok()?.forget();
    Some(())
}

/// O Vite escuta só em `::1`; outros, só em `127.0.0.1`.
async fn connect(port: u16) -> Option<TcpStream> {
    let tcp = match TcpStream::connect((Ipv6Addr::LOCALHOST, port)).await {
        Ok(tcp) => tcp,
        Err(_) => TcpStream::connect((Ipv4Addr::LOCALHOST, port)).await.ok()?,
    };
    let _ = tcp.set_nodelay(true);
    Some(tcp)
}

/// `None` quando comprimir não compensa (imagem, fonte).
fn pack(raw: &[u8]) -> Option<Vec<u8>> {
    if raw.len() < 256 {
        return None;
    }
    let out = Vec::with_capacity(raw.len() / 2);
    let mut deflate = flate2::write::DeflateEncoder::new(out, flate2::Compression::new(3));
    deflate.write_all(raw).ok()?;
    let out = deflate.finish().ok()?;
    (out.len() * 10 < raw.len() * 9).then_some(out)
}
