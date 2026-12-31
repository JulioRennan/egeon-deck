//! O cliente contra o relay de verdade, nesta máquina. O celular é só o
//! contrato: sem Noise, que o relay não vê.
#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

use std::sync::Arc;
use std::time::Duration;

use ed25519_dalek::SigningKey;
use egeon_core::ports::relay::{Guests, Relay, RelayAccount, RelayDuty, RelayError, Visit};
use egeon_relay::{Limits, serve};
use egeon_relay_client::WebSocketRelay;
use egeon_relay_protocol::{Challenge, Proof, Role, prove, public_of, ticket_of};
use futures_util::{SinkExt, StreamExt};
use tokio::net::{TcpListener, TcpStream};
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::{MaybeTlsStream, WebSocketStream, connect_async};

type Phone = WebSocketStream<MaybeTlsStream<TcpStream>>;

const SECRET: [u8; 32] = [7; 32];

async fn account(limits: Limits) -> RelayAccount {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = format!("ws://{}", listener.local_addr().unwrap());
    tokio::spawn(serve(listener, limits, Arc::default()));
    RelayAccount {
        address,
        access: None,
        identity: [1; 32],
    }
}

fn key(seed: u8) -> SigningKey {
    SigningKey::from_bytes(&[seed; 32])
}

fn guests(devices: &[u8], pairing: bool) -> Guests {
    Guests {
        devices: devices.iter().map(|d| public_of(&key(*d))).collect(),
        pairing: pairing.then_some(SECRET),
    }
}

async fn phone(account: &RelayAccount, seed: u8, pairing: bool) -> Phone {
    let room = public_of(&SigningKey::from_bytes(&account.identity));
    let url = format!("{}/v1/visit/{room}", account.address);
    let (mut ws, _) = connect_async(url).await.unwrap();
    let Message::Text(asked) = ws.next().await.unwrap().unwrap() else {
        panic!("o relay não desafiou");
    };
    let asked: Challenge = serde_json::from_str(&asked).unwrap();
    let proof = Proof {
        device: Some(public_of(&key(seed))),
        signature: prove(&key(seed), Role::Visit, &room, &asked.challenge),
        ticket: pairing.then(|| ticket_of(&SECRET)),
    };
    let proof = serde_json::to_string(&proof).unwrap();
    ws.send(Message::Text(proof.into())).await.unwrap();
    ws
}

/// A próxima mensagem do celular; `None` quando a conexão acabou.
async fn heard(phone: &mut Phone) -> Option<Vec<u8>> {
    loop {
        match soon(phone.next()).await?.ok()? {
            Message::Binary(bytes) => return Some(bytes.to_vec()),
            Message::Ping(_) => {}
            _ => return None,
        }
    }
}

async fn soon<T>(what: impl Future<Output = T>) -> T {
    tokio::time::timeout(Duration::from_secs(5), what)
        .await
        .expect("esperei demais")
}

async fn visit(duty: &mut Box<dyn RelayDuty>) -> Visit {
    soon(duty.visit()).await.unwrap()
}

#[tokio::test]
async fn atende_quem_esta_na_lista_e_troca_bytes_nos_dois_sentidos() {
    let account = account(Limits::default()).await;
    let relay = WebSocketRelay;
    let mut duty = relay.attend(&account, guests(&[9], false)).await.unwrap();
    let mut phone = phone(&account, 9, false).await;
    let came = visit(&mut duty).await;
    assert_eq!((came.device, came.pairing), (public_of(&key(9)), false));
    let mut line = relay.answer(&account, &came.id).await.unwrap();

    let big = vec![5u8; 65_535];
    phone
        .send(Message::Binary(big.clone().into()))
        .await
        .unwrap();
    assert_eq!(soon(line.receiver.next()).await.unwrap(), big);
    line.sender.send(big.clone()).await.unwrap();
    assert_eq!(heard(&mut phone).await.unwrap(), big);
    line.sender.close().await;
    assert!(heard(&mut phone).await.is_none());
}

#[tokio::test]
async fn o_codigo_abre_a_porta_e_sair_da_lista_derruba() {
    let account = account(Limits::default()).await;
    let relay = WebSocketRelay;
    let mut duty = relay.attend(&account, guests(&[], true)).await.unwrap();
    let _pairing = phone(&account, 9, true).await;
    assert!(visit(&mut duty).await.pairing);

    duty.admit(guests(&[9], false)).await.unwrap();
    let mut phone = phone(&account, 9, false).await;
    let came = visit(&mut duty).await;
    let mut line = relay.answer(&account, &came.id).await.unwrap();
    duty.admit(guests(&[], false)).await.unwrap();
    assert!(soon(line.receiver.next()).await.is_none());
    assert!(heard(&mut phone).await.is_none());
}

#[tokio::test]
async fn o_teste_diz_o_que_ha_no_endereco() {
    let limits = Limits {
        access_key: Some("chave".to_owned()),
        ..Limits::default()
    };
    let mut account = account(limits).await;
    let relay = WebSocketRelay;
    let missing = relay.test(&account).await.unwrap_err();
    assert!(matches!(&missing, RelayError::Locked(_)), "{missing}");
    account.access = Some("outra".to_owned());
    let wrong = relay.test(&account).await.unwrap_err();
    assert!(matches!(&wrong, RelayError::Locked(_)), "{wrong}");
    assert_ne!(missing, wrong);
    account.access = Some("chave".to_owned());
    relay.test(&account).await.unwrap();
    account.address = "ws://127.0.0.1:1".to_owned();
    assert!(relay.test(&account).await.is_err());
}

#[tokio::test]
async fn a_queda_do_relay_encerra_o_plantao_e_as_conversas() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let account = RelayAccount {
        address: format!("ws://{}", listener.local_addr().unwrap()),
        access: None,
        identity: [1; 32],
    };
    let host = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(1)
        .enable_all()
        .build()
        .unwrap();
    host.spawn(async move {
        let listener = TcpListener::from_std(listener.into_std().unwrap()).unwrap();
        serve(listener, Limits::default(), Arc::default()).await;
    });
    let relay = WebSocketRelay;
    let mut duty = relay.attend(&account, guests(&[9], false)).await.unwrap();
    let _phone = phone(&account, 9, false).await;
    let came = visit(&mut duty).await;
    let mut line = relay.answer(&account, &came.id).await.unwrap();
    // Largar o runtime mata o relay com todas as conexões dele.
    host.shutdown_background();
    assert!(soon(duty.visit()).await.is_err());
    assert!(soon(line.receiver.next()).await.is_none());
}
