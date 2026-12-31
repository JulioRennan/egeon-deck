//! O dono das salas: uma tarefa só, que recebe pedidos por canal.

use std::collections::HashMap;
use std::net::IpAddr;
use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::{Duration, Instant};

use tokio::sync::{mpsc, oneshot};

use crate::Socket;
use crate::limits::{Limits, Meter, Totals};
use egeon_relay_protocol::{self as protocol, Notice, Roster, close};

const HOUR: Duration = Duration::from_secs(60 * 60);
const SWEEP: Duration = Duration::from_secs(10 * 60);

/// O código do fechamento e o que dizer a quem foi recusado.
pub type Refusal = (u16, &'static str);

pub struct Visit {
    pub id: String,
    /// A ponta do computador, quando ele atende.
    pub peer: oneshot::Receiver<Socket>,
    pub meter: Arc<Meter>,
    /// Resolve quando o aparelho sai da lista ou a sala fecha.
    pub expelled: oneshot::Receiver<()>,
}

pub struct Visitor {
    pub room: String,
    pub device: String,
    pub ticket: Option<String>,
    pub ip: IpAddr,
}

pub enum Ask {
    Host {
        room: String,
        notices: mpsc::Sender<Notice>,
        reply: oneshot::Sender<u64>,
    },
    Roster {
        room: String,
        term: u64,
        roster: Roster,
    },
    HostGone {
        room: String,
        term: u64,
    },
    Visit {
        visitor: Visitor,
        reply: oneshot::Sender<Result<Visit, Refusal>>,
    },
    Answer {
        id: String,
        socket: Box<Socket>,
    },
    VisitOver {
        id: String,
    },
}

struct Room {
    /// Qual conexão do computador é a dona: a que caiu não fecha a sala da que
    /// voltou no lugar dela.
    term: u64,
    notices: mpsc::Sender<Notice>,
    roster: Roster,
}

struct Open {
    room: String,
    device: String,
    pairing: bool,
    peer: Option<oneshot::Sender<Socket>>,
    /// Largado, derruba a visita.
    _stay: oneshot::Sender<()>,
}

pub struct Rooms {
    limits: Limits,
    totals: Arc<Totals>,
    rooms: HashMap<String, Room>,
    visits: HashMap<String, Open>,
    /// Sobrevive à sala: desligar e ligar de novo não zera o dia.
    meters: HashMap<String, Arc<Meter>>,
    pairings: HashMap<IpAddr, Vec<Instant>>,
    terms: u64,
}

impl Rooms {
    pub fn new(limits: Limits, totals: Arc<Totals>) -> Self {
        Self {
            limits,
            totals,
            rooms: HashMap::new(),
            visits: HashMap::new(),
            meters: HashMap::new(),
            pairings: HashMap::new(),
            terms: 0,
        }
    }

    pub async fn run(mut self, mut inbox: mpsc::Receiver<Ask>) {
        let mut sweep = tokio::time::interval(SWEEP);
        loop {
            tokio::select! {
                ask = inbox.recv() => match ask {
                    Some(ask) => self.handle(ask, Instant::now()),
                    None => return,
                },
                _ = sweep.tick() => self.sweep(Instant::now()),
            }
            self.totals
                .hosts
                .store(self.rooms.len() as u64, Ordering::Relaxed);
        }
    }

    fn sweep(&mut self, now: Instant) {
        self.pairings
            .retain(|_, tries| tries.iter().any(|at| now.duration_since(*at) < HOUR));
        let rooms = &self.rooms;
        self.meters
            .retain(|room, meter| rooms.contains_key(room) || !meter.is_idle(now));
    }

    fn handle(&mut self, ask: Ask, now: Instant) {
        match ask {
            Ask::Host {
                room,
                notices,
                reply,
            } => {
                self.terms += 1;
                let fresh = Room {
                    term: self.terms,
                    notices,
                    roster: Roster::default(),
                };
                self.rooms.insert(room, fresh);
                let _ = reply.send(self.terms);
            }
            Ask::Roster { room, term, roster } => {
                let Some(open) = self.rooms.get_mut(&room).filter(|r| r.term == term) else {
                    return;
                };
                open.roster = roster;
                let devices = &open.roster.devices;
                // O pareamento em curso não está na lista ainda; quem o encerra
                // é o computador.
                self.visits
                    .retain(|_, v| v.room != room || v.pairing || devices.contains(&v.device));
            }
            Ask::HostGone { room, term } => {
                if self.rooms.get(&room).is_some_and(|r| r.term == term) {
                    self.rooms.remove(&room);
                }
            }
            Ask::Visit { visitor, reply } => {
                let answer = self.visit(visitor, now);
                let count = match answer {
                    Ok(_) => &self.totals.visits,
                    Err(_) => &self.totals.refusals,
                };
                count.fetch_add(1, Ordering::Relaxed);
                let _ = reply.send(answer);
            }
            Ask::Answer { id, socket } => {
                if let Some(peer) = self.visits.get_mut(&id).and_then(|v| v.peer.take()) {
                    let _ = peer.send(*socket);
                }
            }
            Ask::VisitOver { id } => {
                self.visits.remove(&id);
            }
        }
    }

    fn may_pair(&mut self, ip: IpAddr, now: Instant) -> bool {
        let tries = self.pairings.entry(ip).or_default();
        tries.retain(|at| now.duration_since(*at) < HOUR);
        if tries.len() >= self.limits.pairings_per_hour {
            return false;
        }
        tries.push(now);
        true
    }

    fn visit(&mut self, visitor: Visitor, now: Instant) -> Result<Visit, Refusal> {
        const FULL: Refusal = (close::RELAY_FULL, "o relay está cheio");
        let pairing = visitor.ticket.is_some();
        // Antes de tudo: a resposta não pode contar a quem tenta sem parar.
        if pairing && !self.may_pair(visitor.ip, now) {
            return Err((
                close::TOO_MANY_PAIRINGS,
                "tentativas de pareamento demais; tente em uma hora",
            ));
        }
        if self.totals.month_spent(self.limits.bytes_per_month) {
            return Err(FULL);
        }
        let host = self
            .rooms
            .get(&visitor.room)
            .ok_or((close::HOST_AWAY, "o computador não está ligado ao relay"))?;
        let allowed = match &visitor.ticket {
            Some(ticket) => host.roster.ticket.as_ref() == Some(ticket),
            None => host.roster.devices.contains(&visitor.device),
        };
        if !allowed {
            return Err((
                close::REFUSED,
                if pairing {
                    "o código venceu ou já foi usado"
                } else {
                    "este aparelho não está autorizado"
                },
            ));
        }
        // O aparelho que volta depois de trocar de rede toma o lugar da conexão
        // velha, que o relay ainda não viu cair.
        self.visits
            .retain(|_, v| v.room != visitor.room || v.device != visitor.device);
        let here = self.visits.values().filter(|v| v.room == visitor.room);
        if here.count() >= self.limits.devices_per_host {
            return Err((close::TOO_MANY_DEVICES, "aparelhos conectados demais"));
        }
        // O id é o que autoriza atender: 128 bits, dito só ao dono da sala.
        let mut id = [0u8; 16];
        getrandom::fill(&mut id).map_err(|_| FULL)?;
        let id = protocol::encode(&id);
        let notice = Notice::Visit {
            id: id.clone(),
            device: visitor.device.clone(),
            pairing,
        };
        host.notices.try_send(notice).map_err(|_| FULL)?;
        let (peer_tx, peer) = oneshot::channel();
        let (stay, expelled) = oneshot::channel();
        let meter = self
            .meters
            .entry(visitor.room.clone())
            .or_insert_with(|| Arc::new(Meter::new(self.limits.clone(), self.totals.clone(), now)))
            .clone();
        self.visits.insert(
            id.clone(),
            Open {
                room: visitor.room,
                device: visitor.device,
                pairing,
                peer: Some(peer_tx),
                _stay: stay,
            },
        );
        Ok(Visit {
            id,
            peer,
            meter,
            expelled,
        })
    }
}
