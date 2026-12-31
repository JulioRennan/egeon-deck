//! `ports::relay::Relay` sobre WebSocket: é quem fala com o `egeon-relay`
//! (decisão 138). O contrato entre os dois é o `egeon-relay-protocol`.

#![forbid(unsafe_code)]

use std::time::Duration;

use ed25519_dalek::SigningKey;
use egeon_core::ports::relay::{
    BoxFuture, Guests, LineReceiver, LineSender, Relay, RelayAccount, RelayDuty, RelayError,
    RelayLine, Visit,
};
use egeon_relay_protocol::{
    ACCESS_HEADER, Challenge, Notice, Proof, Role, Roster, prove, public_of, ticket_of,
};
use futures_util::stream::{SplitSink, SplitStream};
use futures_util::{SinkExt, StreamExt};
use serde::Serialize;
use tokio::net::TcpStream;
use tokio::time::timeout;
use tokio_tungstenite::tungstenite::client::IntoClientRequest;
use tokio_tungstenite::tungstenite::http::{HeaderValue, StatusCode};
use tokio_tungstenite::tungstenite::{Error as WsError, Message};
use tokio_tungstenite::{MaybeTlsStream, WebSocketStream, connect_async};

type Socket = WebSocketStream<MaybeTlsStream<TcpStream>>;

const PATIENCE: Duration = Duration::from_secs(15);
/// O relay manda ping a cada 25 s: três sem nenhum é conexão morta.
const SILENCE: Duration = Duration::from_secs(80);

fn failed(why: impl ToString) -> RelayError {
    RelayError::Failed(why.to_string())
}

fn stranger<E>(_: E) -> RelayError {
    failed("quem respondeu não é um relay do Egeon")
}

pub struct WebSocketRelay;

impl Relay for WebSocketRelay {
    /// Chega até o desafio, sem tomar a sala.
    fn test<'a>(&'a self, account: &'a RelayAccount) -> BoxFuture<'a, Result<(), RelayError>> {
        Box::pin(async move { knock(account).await.map(|_| ()) })
    }

    fn attend<'a>(
        &'a self,
        account: &'a RelayAccount,
        guests: Guests,
    ) -> BoxFuture<'a, Result<Box<dyn RelayDuty>, RelayError>> {
        Box::pin(async move {
            let (mut socket, asked) = knock(account).await?;
            let key = SigningKey::from_bytes(&account.identity);
            let proof = Proof {
                device: None,
                signature: prove(&key, Role::Host, &public_of(&key), &asked.challenge),
                ticket: None,
            };
            say(&mut socket, &proof).await?;
            next_text(&mut socket).await?;
            let mut duty = Duty(socket);
            duty.admit(guests).await?;
            Ok(Box::new(duty) as Box<dyn RelayDuty>)
        })
    }

    fn answer<'a>(
        &'a self,
        account: &'a RelayAccount,
        visit: &'a str,
    ) -> BoxFuture<'a, Result<RelayLine, RelayError>> {
        Box::pin(async move {
            let (sender, receiver) = dial(account, &format!("answer/{visit}")).await?.split();
            Ok(RelayLine {
                sender: Box::new(Sender(sender)),
                receiver: Box::new(Receiver(receiver)),
            })
        })
    }
}

async fn dial(account: &RelayAccount, path: &str) -> Result<Socket, RelayError> {
    let mut request = format!("{}/v1/{path}", account.address)
        .into_client_request()
        .map_err(|e| failed(format!("endereço do relay inválido: {e}")))?;
    if let Some(key) = &account.access {
        let value = HeaderValue::from_str(key).map_err(|_| failed("chave de acesso inválida"))?;
        request.headers_mut().insert(ACCESS_HEADER, value);
    }
    match timeout(PATIENCE, connect_async(request)).await {
        Ok(Ok((socket, _))) => Ok(socket),
        Ok(Err(WsError::Http(answer))) if answer.status() == StatusCode::UNAUTHORIZED => {
            Err(RelayError::Locked(
                match account.access {
                    Some(_) => "o relay não aceitou esta chave de acesso; confira e ponha de novo",
                    None => "este relay pede uma chave de acesso; ponha a chave abaixo",
                }
                .to_owned(),
            ))
        }
        Ok(Err(WsError::Http(answer))) => {
            Err(failed(format!("o relay respondeu {}", answer.status())))
        }
        Ok(Err(error)) => Err(failed(error)),
        Err(_) => Err(failed("o relay não respondeu")),
    }
}

/// Bate na porta da sala deste computador e traz o desafio do relay.
async fn knock(account: &RelayAccount) -> Result<(Socket, Challenge), RelayError> {
    let room = public_of(&SigningKey::from_bytes(&account.identity));
    let mut socket = dial(account, &format!("host/{room}")).await?;
    let text = next_text(&mut socket).await?;
    let asked = serde_json::from_str(&text).map_err(stranger)?;
    Ok((socket, asked))
}

/// O próximo texto, ou por que a conexão acabou.
async fn next_text(socket: &mut Socket) -> Result<String, RelayError> {
    loop {
        match timeout(SILENCE, socket.next()).await {
            Ok(Some(Ok(Message::Text(text)))) => return Ok(text.as_str().to_owned()),
            Ok(Some(Ok(Message::Close(frame)))) => {
                let reason = frame.map(|f| f.reason.as_str().to_owned());
                return Err(failed(
                    reason
                        .filter(|r| !r.is_empty())
                        .unwrap_or_else(|| "o relay fechou a conexão".to_owned()),
                ));
            }
            Ok(Some(Ok(_))) => {}
            Ok(Some(Err(error))) => return Err(failed(error)),
            Ok(None) => return Err(failed("a conexão com o relay caiu")),
            Err(_) => return Err(failed("o relay ficou mudo")),
        }
    }
}

async fn say<T: Serialize>(socket: &mut Socket, value: &T) -> Result<(), RelayError> {
    let text = serde_json::to_string(value).map_err(failed)?;
    socket
        .send(Message::Text(text.into()))
        .await
        .map_err(failed)
}

struct Duty(Socket);

impl RelayDuty for Duty {
    fn visit(&mut self) -> BoxFuture<'_, Result<Visit, RelayError>> {
        Box::pin(async move {
            loop {
                let text = next_text(&mut self.0).await?;
                // Aviso que esta versão não conhece não derruba o plantão.
                if let Ok(Notice::Visit {
                    id,
                    device,
                    pairing,
                }) = serde_json::from_str(&text)
                {
                    return Ok(Visit {
                        id,
                        device,
                        pairing,
                    });
                }
            }
        })
    }

    fn admit(&mut self, guests: Guests) -> BoxFuture<'_, Result<(), RelayError>> {
        let roster = Roster {
            devices: guests.devices,
            ticket: guests.pairing.map(|secret| ticket_of(&secret)),
        };
        Box::pin(async move { say(&mut self.0, &roster).await })
    }
}

struct Sender(SplitSink<Socket, Message>);

impl LineSender for Sender {
    fn send(&mut self, message: Vec<u8>) -> BoxFuture<'_, Result<(), RelayError>> {
        Box::pin(async move {
            let sent = self.0.send(Message::Binary(message.into()));
            match timeout(SILENCE, sent).await {
                Ok(sent) => sent.map_err(failed),
                Err(_) => Err(failed("o relay não aceita mais dados")),
            }
        })
    }

    fn close(&mut self) -> BoxFuture<'_, ()> {
        Box::pin(async move {
            let _ = self.0.close().await;
        })
    }
}

struct Receiver(SplitStream<Socket>);

impl LineReceiver for Receiver {
    fn next(&mut self) -> BoxFuture<'_, Option<Vec<u8>>> {
        Box::pin(async move {
            loop {
                // O ping do relay também é sinal de vida.
                match timeout(SILENCE, self.0.next()).await.ok()?? {
                    Ok(Message::Binary(bytes)) => return Some(bytes.to_vec()),
                    Ok(Message::Close(_)) | Err(_) => return None,
                    Ok(_) => {}
                }
            }
        })
    }
}
