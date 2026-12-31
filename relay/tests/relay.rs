#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

use std::sync::Arc;
use std::time::Duration;

use ed25519_dalek::SigningKey;
use egeon_relay::{Limits, Totals, serve, serve_metrics};
use egeon_relay_protocol::{
    ACCESS_HEADER, Challenge, Notice, Proof, Role, Roster, close, prove, public_of, ticket_of,
};
use futures_util::{SinkExt, StreamExt};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::client::IntoClientRequest;
use tokio_tungstenite::{MaybeTlsStream, WebSocketStream, connect_async};

type Ws = WebSocketStream<MaybeTlsStream<TcpStream>>;

async fn relay(limits: Limits) -> String {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = listener.local_addr().unwrap();
    tokio::spawn(serve(listener, limits, Arc::default()));
    format!("ws://{address}")
}

fn key(seed: u8) -> SigningKey {
    SigningKey::from_bytes(&[seed; 32])
}

async fn next(ws: &mut Ws) -> Message {
    loop {
        let message = tokio::time::timeout(Duration::from_secs(5), ws.next());
        match message.await.unwrap().unwrap().unwrap() {
            Message::Ping(_) | Message::Pong(_) => {}
            other => return other,
        }
    }
}

async fn text<T: serde::de::DeserializeOwned>(ws: &mut Ws) -> T {
    match next(ws).await {
        Message::Text(t) => serde_json::from_str(&t).unwrap(),
        other => panic!("veio {other:?}"),
    }
}

async fn binary(ws: &mut Ws) -> Vec<u8> {
    match next(ws).await {
        Message::Binary(b) => b.to_vec(),
        other => panic!("veio {other:?}"),
    }
}

async fn close_code(ws: &mut Ws) -> u16 {
    match next(ws).await {
        Message::Close(frame) => frame.unwrap().code.into(),
        other => panic!("veio {other:?}"),
    }
}

async fn say<T: serde::Serialize>(ws: &mut Ws, value: &T) {
    let text = serde_json::to_string(value).unwrap();
    ws.send(Message::Text(text.into())).await.unwrap();
}

async fn dial(
    url: &str,
    role: Role,
    room: &str,
    signer: &SigningKey,
    ticket: Option<String>,
) -> Ws {
    let kind = if role == Role::Host { "host" } else { "visit" };
    let (mut ws, _) = connect_async(format!("{url}/v1/{kind}/{room}"))
        .await
        .unwrap();
    let asked: Challenge = text(&mut ws).await;
    let proof = Proof {
        device: (role == Role::Visit).then(|| public_of(signer)),
        signature: prove(signer, role, room, &asked.challenge),
        ticket,
    };
    say(&mut ws, &proof).await;
    ws
}

/// O computador 1 de plantão, com o aparelho 9 na lista.
async fn desk(url: &str, roster: Roster) -> (Ws, String) {
    let room = public_of(&key(1));
    let mut ws = dial(url, Role::Host, &room, &key(1), None).await;
    assert_eq!(text::<Notice>(&mut ws).await, Notice::Ready);
    say(&mut ws, &roster).await;
    tokio::time::sleep(Duration::from_millis(50)).await;
    (ws, room)
}

fn knows(devices: &[u8]) -> Roster {
    Roster {
        devices: devices.iter().map(|d| public_of(&key(*d))).collect(),
        ticket: None,
    }
}

async fn answer(url: &str, desk: &mut Ws) -> Ws {
    let Notice::Visit { id, .. } = text(desk).await else {
        panic!("esperava a visita");
    };
    connect_async(format!("{url}/v1/answer/{id}"))
        .await
        .unwrap()
        .0
}

#[tokio::test]
async fn emenda_o_aparelho_autorizado_ao_computador() {
    let url = relay(Limits::default()).await;
    let (mut host, room) = desk(&url, knows(&[9])).await;
    let mut phone = dial(&url, Role::Visit, &room, &key(9), None).await;
    phone
        .send(Message::Binary(vec![1, 2].into()))
        .await
        .unwrap();
    let mut peer = answer(&url, &mut host).await;
    assert_eq!(binary(&mut peer).await, [1, 2]);
    peer.send(Message::Binary(vec![3; 65_535].into()))
        .await
        .unwrap();
    assert_eq!(binary(&mut phone).await.len(), 65_535);
}

#[tokio::test]
async fn sem_a_chave_nao_se_toma_a_sala_nem_o_lugar_de_um_aparelho() {
    let url = relay(Limits::default()).await;
    let (_host, room) = desk(&url, knows(&[9])).await;
    let mut thief = dial(&url, Role::Host, &room, &key(2), None).await;
    assert_eq!(close_code(&mut thief).await, close::REFUSED);
    let mut stranger = dial(&url, Role::Visit, &room, &key(8), None).await;
    assert_eq!(close_code(&mut stranger).await, close::REFUSED);

    // Diz ser o aparelho 9, mas assina com outra chave.
    let (mut liar, _) = connect_async(format!("{url}/v1/visit/{room}"))
        .await
        .unwrap();
    let asked: Challenge = text(&mut liar).await;
    let proof = Proof {
        device: Some(public_of(&key(9))),
        signature: prove(&key(8), Role::Visit, &room, &asked.challenge),
        ticket: None,
    };
    say(&mut liar, &proof).await;
    assert_eq!(close_code(&mut liar).await, close::REFUSED);
}

#[tokio::test]
async fn revogar_derruba_na_hora() {
    let url = relay(Limits::default()).await;
    let (mut host, room) = desk(&url, knows(&[9])).await;
    let mut phone = dial(&url, Role::Visit, &room, &key(9), None).await;
    let _peer = answer(&url, &mut host).await;
    say(&mut host, &knows(&[])).await;
    assert_eq!(close_code(&mut phone).await, close::REFUSED);
}

#[tokio::test]
async fn o_tiquete_libera_so_enquanto_vale_e_as_tentativas_acabam() {
    let limits = Limits {
        pairings_per_hour: 2,
        ..Limits::default()
    };
    let url = relay(limits).await;
    let ticket = ticket_of(b"segredo");
    let roster = Roster {
        ticket: Some(ticket.clone()),
        ..knows(&[])
    };
    let (mut host, room) = desk(&url, roster).await;
    let _phone = dial(&url, Role::Visit, &room, &key(7), Some(ticket.clone())).await;
    let visit: Notice = text(&mut host).await;
    assert!(matches!(visit, Notice::Visit { pairing: true, .. }));
    say(&mut host, &knows(&[])).await;
    tokio::time::sleep(Duration::from_millis(50)).await;
    let mut late = dial(&url, Role::Visit, &room, &key(6), Some(ticket.clone())).await;
    assert_eq!(close_code(&mut late).await, close::REFUSED);
    let mut third = dial(&url, Role::Visit, &room, &key(6), Some(ticket)).await;
    assert_eq!(close_code(&mut third).await, close::TOO_MANY_PAIRINGS);
}

#[tokio::test]
async fn quem_volta_toma_a_sala_e_a_queda_da_antiga_nao_a_fecha() {
    let url = relay(Limits::default()).await;
    let (mut old, room) = desk(&url, knows(&[9])).await;
    let (mut new, _) = desk(&url, knows(&[9])).await;
    while let Some(Ok(_)) = old.next().await {}
    tokio::time::sleep(Duration::from_millis(50)).await;
    let _phone = dial(&url, Role::Visit, &room, &key(9), None).await;
    assert!(matches!(text(&mut new).await, Notice::Visit { .. }));
}

#[tokio::test]
async fn os_tetos_valem_e_dizem_o_motivo() {
    let limits = Limits {
        devices_per_host: 1,
        bytes_per_day: 100,
        patience: Duration::from_millis(400),
        ..Limits::default()
    };
    let url = relay(limits).await;
    let (mut host, room) = desk(&url, knows(&[8, 9])).await;
    let mut phone = dial(&url, Role::Visit, &room, &key(9), None).await;
    let _peer = answer(&url, &mut host).await;
    let mut second = dial(&url, Role::Visit, &room, &key(8), None).await;
    assert_eq!(close_code(&mut second).await, close::TOO_MANY_DEVICES);
    phone
        .send(Message::Binary(vec![0; 101].into()))
        .await
        .unwrap();
    assert_eq!(close_code(&mut phone).await, close::DAILY_TRAFFIC);
    tokio::time::sleep(Duration::from_millis(50)).await;
    let mut unanswered = dial(&url, Role::Visit, &room, &key(8), None).await;
    assert_eq!(close_code(&mut unanswered).await, close::HOST_AWAY);
}

#[tokio::test]
async fn o_relay_fechado_so_aceita_computador_com_a_chave() {
    let limits = Limits {
        access_key: Some("abre".to_owned()),
        ..Limits::default()
    };
    let url = relay(limits).await;
    let path = format!("{url}/v1/host/{}", public_of(&key(1)));
    assert!(connect_async(&path).await.is_err());
    let mut request = path.into_client_request().unwrap();
    request
        .headers_mut()
        .insert(ACCESS_HEADER, "abre".parse().unwrap());
    assert!(connect_async(request).await.is_ok());
}

async fn get(address: &str, path: &str) -> String {
    let mut tcp = TcpStream::connect(address).await.unwrap();
    let request = format!("GET {path} HTTP/1.1\r\nHost: x\r\n\r\n");
    tcp.write_all(request.as_bytes()).await.unwrap();
    let mut answer = String::new();
    tcp.read_to_string(&mut answer).await.unwrap();
    answer
}

#[tokio::test]
async fn health_e_publico_e_metrics_so_na_porta_local() {
    let url = relay(Limits::default()).await;
    let address = url.trim_start_matches("ws://");
    assert!(get(address, "/health").await.starts_with("HTTP/1.1 200"));
    assert!(!get(address, "/metrics").await.contains("egeon_relay"));
    assert!(
        connect_async(format!("{url}/v1/visit/curta"))
            .await
            .is_err()
    );

    let local = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = local.local_addr().unwrap().to_string();
    tokio::spawn(serve_metrics(local, Arc::new(Totals::default())));
    assert!(
        get(&address, "/metrics")
            .await
            .contains("egeon_relay_hosts 0")
    );
}
