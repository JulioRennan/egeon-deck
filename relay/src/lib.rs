//! O relay do acesso remoto (decisão 138): apresenta o celular ao computador e
//! repassa bytes cifrados entre os dois. Não guarda nada em disco, não tem
//! conta e não tem como ler o que passa.
//!
//! O TLS fica com o proxy na frente (o Caddy do exemplo); aqui é HTTP puro.

#![forbid(unsafe_code)]

pub mod limits;
mod rooms;

use std::net::IpAddr;
use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::{Duration, Instant};

use futures_util::stream::{SplitSink, SplitStream};
use futures_util::{SinkExt, StreamExt};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{Semaphore, mpsc, oneshot};
use tokio::time::{interval, timeout};
use tokio_tungstenite::WebSocketStream;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::handshake::server::{ErrorResponse, Request, Response};
use tokio_tungstenite::tungstenite::http::StatusCode;
use tokio_tungstenite::tungstenite::protocol::{CloseFrame, WebSocketConfig};

use egeon_relay_protocol as protocol;
use egeon_relay_protocol::{
    ACCESS_HEADER, Challenge, MAX_MESSAGE, MAX_ROSTER, Notice, Proof, Role, Roster, close,
};
pub use limits::{Limits, Totals};
use limits::{Meter, Spend};
use rooms::{Ask, Refusal, Rooms, Visitor};

pub type Socket = WebSocketStream<TcpStream>;

enum Path {
    Host(String),
    Visit(String),
    Answer(String),
}

impl Path {
    fn parse(path: &str) -> Option<Self> {
        let (kind, id) = path.strip_prefix("/v1/")?.split_once('/')?;
        match kind {
            "host" if protocol::is_public_key(id) => Some(Self::Host(id.to_owned())),
            "visit" if protocol::is_public_key(id) => Some(Self::Visit(id.to_owned())),
            "answer" if id.len() == 22 => Some(Self::Answer(id.to_owned())),
            _ => None,
        }
    }
}

#[derive(Clone)]
struct Relay {
    rooms: mpsc::Sender<Ask>,
    limits: Arc<Limits>,
    totals: Arc<Totals>,
}

/// Atende até a tarefa ser largada.
pub async fn serve(listener: TcpListener, limits: Limits, totals: Arc<Totals>) {
    let (rooms, inbox) = mpsc::channel(1024);
    tokio::spawn(Rooms::new(limits.clone(), totals.clone()).run(inbox));
    let slots = Arc::new(Semaphore::new(limits.connections));
    let relay = Relay {
        rooms,
        limits: Arc::new(limits),
        totals,
    };
    loop {
        let Ok((stream, peer)) = listener.accept().await else {
            // Sem descritor livre o accept falha na hora; sem a pausa, o laço
            // giraria a CPU inteira.
            tokio::time::sleep(Duration::from_millis(50)).await;
            continue;
        };
        let Ok(slot) = slots.clone().try_acquire_owned() else {
            continue;
        };
        let relay = relay.clone();
        tokio::spawn(async move {
            relay.totals.connections.fetch_add(1, Ordering::Relaxed);
            relay.connection(stream, peer.ip()).await;
            relay.totals.connections.fetch_sub(1, Ordering::Relaxed);
            drop(slot);
        });
    }
}

/// `/metrics`, numa escuta à parte: atrás do proxy todo pedido parece local, e
/// só uma porta que o proxy não publica fica mesmo na máquina.
pub async fn serve_metrics(listener: TcpListener, totals: Arc<Totals>) {
    loop {
        if let Ok((mut stream, _)) = listener.accept().await {
            let body = totals.render();
            let answer = async {
                let _ = stream.read(&mut [0u8; 2048]).await;
                respond(&mut stream, &body).await;
            };
            let _ = timeout(Duration::from_secs(2), answer).await;
        } else {
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    }
}

async fn respond(stream: &mut TcpStream, body: &str) {
    let length = body.len();
    let head = format!(
        "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {length}\r\nConnection: close\r\n\r\n"
    );
    let _ = stream.write_all(head.as_bytes()).await;
    let _ = stream.write_all(body.as_bytes()).await;
}

struct Opened {
    path: Path,
    ip: IpAddr,
    socket: Socket,
}

impl Relay {
    async fn connection(&self, mut stream: TcpStream, peer: IpAddr) {
        let _ = stream.set_nodelay(true);
        let opening = async {
            if is_health(&stream).await {
                let _ = stream.read(&mut [0u8; 2048]).await;
                respond(&mut stream, "ok\n").await;
                return None;
            }
            self.open(stream, peer).await
        };
        let Ok(Some(Opened { path, ip, socket })) = timeout(self.limits.patience, opening).await
        else {
            return;
        };
        match path {
            Path::Host(room) => self.host(socket, room).await,
            Path::Visit(room) => self.visit(socket, room, ip).await,
            Path::Answer(id) => {
                let socket = Box::new(socket);
                let _ = self.rooms.send(Ask::Answer { id, socket }).await;
            }
        }
    }

    async fn open(&self, stream: TcpStream, peer: IpAddr) -> Option<Opened> {
        let mut path = None;
        let mut ip = peer;
        #[allow(clippy::result_large_err)]
        let read = |request: &Request, response: Response| {
            let header = |name| request.headers().get(name).and_then(|v| v.to_str().ok());
            if self.limits.behind_proxy
                && let Some(client) = header("x-forwarded-for")
                    // O último é o que o nosso proxy viu; os da frente, quem
                    // chama escreve o que quiser.
                    .and_then(|v| v.rsplit(',').next())
                    .and_then(|v| v.trim().parse().ok())
            {
                ip = client;
            }
            let refuse = |status| {
                let mut refused = ErrorResponse::new(None);
                *refused.status_mut() = status;
                Err(refused)
            };
            path = Path::parse(request.uri().path());
            match &path {
                None => refuse(StatusCode::NOT_FOUND),
                Some(Path::Host(_))
                    if self.limits.access_key.as_deref().is_some_and(|key| {
                        !same(key, header(ACCESS_HEADER).unwrap_or_default())
                    }) =>
                {
                    refuse(StatusCode::UNAUTHORIZED)
                }
                Some(_) => Ok(response),
            }
        };
        let config = WebSocketConfig::default()
            .max_message_size(Some(MAX_MESSAGE))
            .max_frame_size(Some(MAX_MESSAGE));
        let socket = tokio_tungstenite::accept_hdr_async_with_config(stream, read, Some(config))
            .await
            .ok()?;
        Some(Opened {
            path: path?,
            ip,
            socket,
        })
    }

    /// Desafia quem chegou e devolve a prova, já conferida.
    async fn prove(&self, socket: &mut Socket, role: Role, room: &str) -> Option<Proof> {
        let mut nonce = [0u8; 32];
        getrandom::fill(&mut nonce).ok()?;
        let challenge = protocol::encode(&nonce);
        let asked = Challenge {
            challenge: challenge.clone(),
        };
        let exchange = async {
            say(socket, &asked).await.then_some(())?;
            match socket.next().await {
                Some(Ok(Message::Text(text))) => serde_json::from_str::<Proof>(&text).ok(),
                _ => None,
            }
        };
        let proof = timeout(self.limits.patience, exchange).await.ok().flatten();
        let proof = proof.filter(|proof| {
            let signer = match role {
                Role::Host => Some(room),
                Role::Visit => proof.device.as_deref(),
            };
            signer.is_some_and(|s| protocol::proves(s, role, room, &challenge, &proof.signature))
        });
        if proof.is_none() {
            self.totals.refusals.fetch_add(1, Ordering::Relaxed);
            shut(socket, (close::REFUSED, "a prova da chave não confere")).await;
        }
        proof
    }

    async fn host(&self, mut socket: Socket, room: String) {
        if self.prove(&mut socket, Role::Host, &room).await.is_none() {
            return;
        }
        let (notices, mut outbox) = mpsc::channel::<Notice>(16);
        let (reply, opened) = oneshot::channel();
        let ask = Ask::Host {
            room: room.clone(),
            notices,
            reply,
        };
        if self.rooms.send(ask).await.is_err() {
            return;
        }
        let Ok(term) = opened.await else { return };
        if say(&mut socket, &Notice::Ready).await {
            let mut ping = interval(self.limits.ping);
            let mut heard = Instant::now();
            loop {
                tokio::select! {
                    notice = outbox.recv() => match notice {
                        Some(notice) => if !say(&mut socket, &notice).await { break },
                        // Outra conexão do mesmo computador tomou a sala.
                        None => break,
                    },
                    message = socket.next() => {
                        heard = Instant::now();
                        match message {
                            Some(Ok(Message::Text(text))) => {
                                let Some(roster) = roster(&text) else { break };
                                let ask = Ask::Roster { room: room.clone(), term, roster };
                                if self.rooms.send(ask).await.is_err() { break }
                            }
                            Some(Ok(Message::Ping(_) | Message::Pong(_))) => {}
                            _ => break,
                        }
                    }
                    _ = ping.tick() => {
                        if heard.elapsed() > self.limits.silence
                            || socket.send(Message::Ping(Vec::new().into())).await.is_err() {
                            break;
                        }
                    }
                }
            }
        }
        let _ = self.rooms.send(Ask::HostGone { room, term }).await;
    }

    async fn visit(&self, mut socket: Socket, room: String, ip: IpAddr) {
        let Some(proof) = self.prove(&mut socket, Role::Visit, &room).await else {
            return;
        };
        let (reply, answer) = oneshot::channel();
        let visitor = Visitor {
            room,
            device: proof.device.unwrap_or_default(),
            ticket: proof.ticket,
            ip,
        };
        if self
            .rooms
            .send(Ask::Visit { visitor, reply })
            .await
            .is_err()
        {
            return;
        }
        let visit = match answer.await {
            Ok(Ok(visit)) => visit,
            Ok(Err(refusal)) => return shut(&mut socket, refusal).await,
            Err(_) => return,
        };
        match timeout(self.limits.patience, visit.peer).await {
            Ok(Ok(peer)) => self.pipe(socket, peer, &visit.meter, visit.expelled).await,
            _ => shut(&mut socket, (close::HOST_AWAY, "o computador não atendeu")).await,
        }
        let _ = self.rooms.send(Ask::VisitOver { id: visit.id }).await;
    }

    /// Emenda as duas pontas. O `send` espera a ponta lenta, e a leitura da
    /// outra para junto: é o que impede o relay de acumular memória.
    async fn pipe(
        &self,
        phone: Socket,
        host: Socket,
        meter: &Meter,
        expelled: oneshot::Receiver<()>,
    ) {
        let (mut phone_out, mut phone_in) = phone.split();
        let (mut host_out, mut host_in) = host.split();
        let ended = tokio::select! {
            ended = self.forward(&mut phone_in, &mut host_out, meter) => ended,
            ended = self.forward(&mut host_in, &mut phone_out, meter) => ended,
            _ = expelled => Some((close::REFUSED, "o acesso deste aparelho acabou")),
        };
        let frame = ended.map(|(code, reason)| CloseFrame {
            code: code.into(),
            reason: reason.into(),
        });
        let goodbye = async {
            let _ = phone_out.send(Message::Close(frame.clone())).await;
            let _ = host_out.send(Message::Close(frame)).await;
        };
        let _ = timeout(Duration::from_secs(1), goodbye).await;
    }

    async fn forward(
        &self,
        from: &mut SplitStream<Socket>,
        to: &mut SplitSink<Socket, Message>,
        meter: &Meter,
    ) -> Option<Refusal> {
        let silence = self.limits.silence;
        let mut ping = interval(self.limits.ping);
        let mut heard = Instant::now();
        loop {
            tokio::select! {
                message = from.next() => match message {
                    Some(Ok(Message::Binary(bytes))) => {
                        match meter.spend(bytes.len(), Instant::now()) {
                            Spend::After(wait) => tokio::time::sleep(wait).await,
                            Spend::DayOver => return Some((
                                close::DAILY_TRAFFIC,
                                "o tráfego de hoje deste computador acabou",
                            )),
                            Spend::MonthOver => {
                                return Some((close::RELAY_FULL, "o relay chegou ao teto do mês"));
                            }
                        }
                        match timeout(silence, to.send(Message::Binary(bytes))).await {
                            Ok(Ok(())) => heard = Instant::now(),
                            _ => return None,
                        }
                    }
                    Some(Ok(Message::Ping(_) | Message::Pong(_))) => heard = Instant::now(),
                    _ => return None,
                },
                _ = ping.tick() => {
                    let alive = timeout(silence, to.send(Message::Ping(Vec::new().into()))).await;
                    if heard.elapsed() > silence || !matches!(alive, Ok(Ok(()))) {
                        return None;
                    }
                }
            }
        }
    }
}

fn roster(text: &str) -> Option<Roster> {
    serde_json::from_str::<Roster>(text)
        .ok()
        .filter(|r| r.devices.len() <= MAX_ROSTER)
}

/// Compara sem parar no primeiro byte diferente.
fn same(a: &str, b: &str) -> bool {
    a.len() == b.len()
        && a.bytes()
            .zip(b.bytes())
            .fold(0, |acc, (x, y)| acc | (x ^ y))
            == 0
}

/// O teste de vida não é WebSocket: olha sem consumir.
async fn is_health(stream: &TcpStream) -> bool {
    const PROBE: &[u8] = b"GET /health";
    let mut head = [0u8; PROBE.len()];
    loop {
        match stream.peek(&mut head).await {
            Ok(n) if n == PROBE.len() => return head == PROBE,
            Ok(n) if n > 0 && head[..n] == PROBE[..n] => {
                tokio::time::sleep(Duration::from_millis(5)).await;
            }
            _ => return false,
        }
    }
}

async fn say<T: serde::Serialize>(socket: &mut Socket, value: &T) -> bool {
    match serde_json::to_string(value) {
        Ok(text) => socket.send(Message::Text(text.into())).await.is_ok(),
        Err(_) => false,
    }
}

async fn shut(socket: &mut Socket, (code, reason): Refusal) {
    let frame = CloseFrame {
        code: code.into(),
        reason: reason.into(),
    };
    let _ = timeout(Duration::from_secs(1), socket.close(Some(frame))).await;
}
