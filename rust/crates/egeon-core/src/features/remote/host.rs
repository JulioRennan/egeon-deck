//! O plantão no relay: quem recebe os chamados e uma tarefa por celular, sobre a
//! interface de [`crate::ports::relay`]. Não toca no estado do app: lê o [`Plan`] que o ator publica e conta
//! o que acontece por [`HostEvent`].

use std::collections::HashMap;
use std::sync::Arc;
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream};
use tokio::sync::{mpsc, oneshot, watch};
use tokio::task::JoinSet;
use tokio::time::timeout;

use super::model::{Device, Keys, clean_name, clean_unit, decode, encode};
use super::noise::{self, Cipher, MAX_PLAIN, Peer};
use super::web::{self, Pass, Streams};
use crate::ports::relay::{Guests, Relay, RelayAccount, RelayError, RelayLine, Visit};

/// A versão da conversa entre as pontas, dita no `hello`.
pub const VERSION: u32 = 1;

const PATIENCE: Duration = Duration::from_secs(15);
const FIRST_RETRY: Duration = Duration::from_secs(1);
const LAST_RETRY: Duration = Duration::from_secs(30);
/// Ligado por este tempo, a próxima queda recomeça a espera do zero.
const STEADY: Duration = Duration::from_secs(60);

/// O que o plantão precisa saber agora.
#[derive(Clone)]
pub struct Plan {
    pub relay: String,
    pub computer: String,
    pub keys: Arc<Keys>,
    pub devices: Vec<Device>,
    /// O segredo do QR na tela, enquanto ninguém o usou.
    pub pairing: Option<[u8; 32]>,
    /// Quantas vezes cada aparelho foi desconectado à mão.
    pub kicks: HashMap<String, u64>,
    /// Os aparelhos com uma página do computador à vista.
    pub passes: HashMap<String, Pass>,
}

impl Plan {
    fn guests(&self) -> Guests {
        Guests {
            devices: self.devices.iter().map(|d| d.id.clone()).collect(),
            pairing: self.pairing,
        }
    }

    fn account(&self) -> RelayAccount {
        self.keys.account(&self.relay)
    }

    fn kicks(&self, device: &str) -> u64 {
        self.kicks.get(device).copied().unwrap_or_default()
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Link {
    Connecting,
    Online,
    /// Sem conexão, com o motivo; tenta de novo sozinho.
    Lost(String),
    /// O relay não deixa entrar com esta chave: não se tenta de novo.
    Locked(String),
}

pub enum HostEvent {
    Link(Link),
    /// Um aparelho usou o código: a pessoa aceita?
    Asking {
        device: Device,
        answer: oneshot::Sender<bool>,
    },
    /// O aparelho desistiu, ou a rede caiu, antes da resposta.
    AskGone {
        device: String,
    },
    Opened {
        device: String,
        /// O identificador fixo do celular, se ele o disse.
        unit: Option<String>,
        stream: DuplexStream,
    },
    Closed {
        device: String,
    },
    /// A página à vista no aparelho alcançou uma porta deste computador.
    Reached {
        device: String,
        port: u16,
    },
}

/// A primeira mensagem cifrada de cada lado.
#[derive(Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Hello {
    pub version: u32,
    pub name: String,
    /// O identificador fixo do celular; o computador não manda nenhum.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub unit: Option<String>,
}

/// O fim da conversa, dito dentro do canal: só o computador pode dizê-lo, e o
/// celular não precisa acreditar no relay.
#[derive(Debug, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Verdict {
    Paired,
    Refused(String),
    /// Desconectado à mão: não volte sozinho.
    Bye,
}

pub async fn run(
    relay: Arc<dyn Relay>,
    plan: watch::Receiver<Arc<Plan>>,
    events: mpsc::Sender<HostEvent>,
) {
    let mut wait = FIRST_RETRY;
    loop {
        if events
            .send(HostEvent::Link(Link::Connecting))
            .await
            .is_err()
        {
            return;
        }
        let started = Instant::now();
        let mut online = false;
        let reason = match attend(&relay, plan.clone(), &events, &mut online).await {
            RelayError::Failed(reason) => reason,
            RelayError::Locked(reason) => {
                let _ = events.send(HostEvent::Link(Link::Locked(reason))).await;
                return;
            }
        };
        if online && started.elapsed() > STEADY {
            wait = FIRST_RETRY;
        }
        if events
            .send(HostEvent::Link(Link::Lost(reason)))
            .await
            .is_err()
        {
            return;
        }
        tokio::time::sleep(jitter(wait)).await;
        wait = (wait * 2).min(LAST_RETRY);
    }
}

/// Entre metade e o valor inteiro: sem isto, um relay que reinicia recebe
/// todos os computadores no mesmo instante.
fn jitter(wait: Duration) -> Duration {
    let mut byte = [0u8; 1];
    let _ = getrandom::fill(&mut byte);
    wait.mul_f64(0.5 + f64::from(byte[0]) / 510.0)
}

/// Fica de plantão até a conexão cair; devolve o motivo.
async fn attend(
    relay: &Arc<dyn Relay>,
    mut plan: watch::Receiver<Arc<Plan>>,
    events: &mpsc::Sender<HostEvent>,
    online: &mut bool,
) -> RelayError {
    let now = plan.borrow_and_update().clone();
    let mut sent = now.guests();
    let attending = relay.attend(&now.account(), sent.clone()).await;
    let mut duty = match attending {
        Ok(duty) => duty,
        Err(reason) => return reason,
    };
    *online = true;
    let _ = events.send(HostEvent::Link(Link::Online)).await;
    // Largado, derruba as conversas: sem o plantão, revogar um aparelho não
    // chegaria ao relay.
    let mut visits = JoinSet::new();
    loop {
        tokio::select! {
            came = duty.visit() => match came {
                Ok(came) => {
                    visits.spawn(visit(relay.clone(), plan.clone(), events.clone(), came));
                }
                Err(reason) => return reason,
            },
            changed = plan.changed() => {
                if changed.is_err() {
                    return RelayError::Failed("o acesso remoto foi desligado".to_owned());
                }
                let guests = plan.borrow_and_update().guests();
                if guests != sent {
                    if let Err(reason) = duty.admit(guests.clone()).await {
                        return reason;
                    }
                    sent = guests;
                }
            }
            Some(_) = visits.join_next() => {}
        }
    }
}

/// O canal cifrado de um celular.
struct Tunnel {
    line: RelayLine,
    seal: Cipher,
    open: Cipher,
}

impl Tunnel {
    async fn say<T: Serialize>(&mut self, value: &T) -> Option<()> {
        let plain = serde_json::to_vec(value).ok()?;
        let sealed = self.seal.seal(&plain).ok()?;
        self.line.sender.send(sealed).await.ok()
    }

    async fn hear<T: serde::de::DeserializeOwned>(&mut self) -> Option<T> {
        let sealed = self.line.receiver.next().await?;
        serde_json::from_slice(&self.open.open(&sealed).ok()?).ok()
    }
}

async fn visit(
    relay: Arc<dyn Relay>,
    plan: watch::Receiver<Arc<Plan>>,
    events: mpsc::Sender<HostEvent>,
    came: Visit,
) {
    let Visit {
        id,
        device,
        pairing,
    } = came;
    let now = plan.borrow().clone();
    // O relay diz quem é; quem confere é a chave guardada aqui.
    let known = now.devices.iter().find(|d| d.id == device).cloned();
    let known_noise = known.as_ref().and_then(|d| decode(&d.noise));
    let secret = now.pairing;
    let peer = match (pairing, &secret, &known_noise) {
        (true, Some(secret), _) => Peer::Pairing { secret },
        (false, _, Some(noise)) => Peer::Known { noise },
        _ => return,
    };
    let greeting = greet(&*relay, &now, &id, &device, &peer);
    let Ok(Some((mut tunnel, hello, noise))) = timeout(PATIENCE, greeting).await else {
        return;
    };
    if hello.version != VERSION {
        let why = "as versões do app e do computador não conversam; atualize os dois";
        tunnel.say(&Verdict::Refused(why.to_owned())).await;
        return;
    }
    match known {
        Some(known) if !pairing => {
            session(tunnel, plan, events, &known.id, clean_unit(hello.unit)).await
        }
        _ => {
            let candidate = Device {
                id: device,
                noise: encode(&noise),
                name: clean_name(&hello.name),
                label: None,
                unit: clean_unit(hello.unit),
                paired_at: 0,
                last_seen: None,
            };
            pair(tunnel, events, candidate).await;
        }
    }
}

/// O aperto de mão e a troca de `hello`. Só depois do `hello` do celular se
/// sabe que ele está ali: as mensagens do aperto podem ser repetidas.
async fn greet(
    relay: &dyn Relay,
    plan: &Plan,
    id: &str,
    device: &str,
    peer: &Peer<'_>,
) -> Option<(Tunnel, Hello, Vec<u8>)> {
    let mut line = relay.answer(&plan.account(), id).await.ok()?;
    let prologue = noise::prologue(&plan.keys.room(), device);
    let mut handshake = noise::responder(&plan.keys.noise, peer, &prologue).ok()?;
    let mut buffer = vec![0u8; noise::MAX_MESSAGE];
    let first = line.receiver.next().await?;
    handshake.read_message(&first, &mut buffer).ok()?;
    let size = handshake.write_message(&[], &mut buffer).ok()?;
    let answer = buffer[..size].to_vec();
    line.sender.send(answer).await.ok()?;
    let noise = handshake.get_remote_static()?.to_vec();
    let (seal, open) = noise::split(handshake).ok()?;
    let mut tunnel = Tunnel { line, seal, open };
    let hello: Hello = tunnel.hear().await?;
    let ours = Hello {
        version: VERSION,
        name: plan.computer.clone(),
        unit: None,
    };
    tunnel.say(&ours).await?;
    Some((tunnel, hello, noise))
}

async fn pair(mut tunnel: Tunnel, events: mpsc::Sender<HostEvent>, device: Device) {
    let id = device.id.clone();
    let (answer, asked) = oneshot::channel();
    if events
        .send(HostEvent::Asking { device, answer })
        .await
        .is_err()
    {
        return;
    }
    let accepted = tokio::select! {
        accepted = asked => accepted.unwrap_or(false),
        // Ele não tem nada a dizer aqui: só se lê o fim da conexão.
        _ = tunnel.line.receiver.next() => {
            let _ = events.send(HostEvent::AskGone { device: id }).await;
            return;
        }
    };
    let verdict = if accepted {
        Verdict::Paired
    } else {
        Verdict::Refused("o computador não aceitou este aparelho".to_owned())
    };
    tunnel.say(&verdict).await;
    let _ = timeout(Duration::from_secs(1), tunnel.line.sender.close()).await;
}

/// O canal ao vivo do core, cifrado: o que o core escreve vai ao celular e o
/// que o celular manda vira linha de comando.
async fn session(
    tunnel: Tunnel,
    mut plan: watch::Receiver<Arc<Plan>>,
    events: mpsc::Sender<HostEvent>,
    device: &str,
    unit: Option<String>,
) {
    let kicks = plan.borrow().kicks(device);
    let (ours, theirs) = tokio::io::duplex(MAX_PLAIN);
    let opened = HostEvent::Opened {
        device: device.to_owned(),
        unit,
        stream: theirs,
    };
    if events.send(opened).await.is_err() {
        return;
    }
    let Tunnel {
        line: RelayLine {
            mut sender,
            mut receiver,
        },
        mut seal,
        mut open,
    } = tunnel;
    let (mut from_core, mut to_core) = tokio::io::split(ours);
    let (web_out, mut from_web) = mpsc::channel::<Vec<u8>>(4);
    let mut web = Streams::new(device, plan.clone(), events.clone(), web_out);
    let sending = async {
        let mut plain = vec![0u8; MAX_PLAIN];
        loop {
            // A conversa passa na frente da página.
            let sealed = tokio::select! {
                biased;
                read = from_core.read(&mut plain) => match read {
                    Ok(0) | Err(_) => return,
                    Ok(size) => seal.seal(&plain[..size]),
                },
                Some(frame) = from_web.recv() => seal.seal(&frame),
            };
            let Ok(sealed) = sealed else {
                return;
            };
            if sender.send(sealed).await.is_err() {
                return;
            }
        }
    };
    let receiving = async {
        while let Some(sealed) = receiver.next().await {
            let Ok(plain) = open.open(&sealed) else {
                return;
            };
            if plain.first() == Some(&web::MARK) {
                web.receive(&plain);
                continue;
            }
            if to_core.write_all(&plain).await.is_err() {
                return;
            }
        }
    };
    let dismissed = async {
        loop {
            {
                let now = plan.borrow_and_update();
                if !now.devices.iter().any(|d| d.id == device) {
                    return Verdict::Refused("o acesso deste aparelho foi revogado".to_owned());
                }
                if now.kicks(device) != kicks {
                    return Verdict::Bye;
                }
            }
            if plan.changed().await.is_err() {
                return Verdict::Bye;
            }
        }
    };
    let verdict = tokio::select! {
        () = sending => None,
        () = receiving => None,
        verdict = dismissed => Some(verdict),
    };
    if let Some(verdict) = verdict
        && let Ok(mut plain) = serde_json::to_vec(&serde_json::json!({ "verdict": verdict }))
    {
        // Pode cair no meio de uma linha do core: a quebra antes a separa.
        plain.insert(0, b'\n');
        plain.push(b'\n');
        if let Ok(sealed) = seal.seal(&plain) {
            let goodbye = sender.send(sealed);
            let _ = timeout(Duration::from_secs(1), goodbye).await;
        }
    }
    let _ = timeout(Duration::from_secs(1), sender.close()).await;
    let _ = events
        .send(HostEvent::Closed {
            device: device.to_owned(),
        })
        .await;
}
