use std::time::{Duration, SystemTime};

use snow::Builder;

use super::ledger::{Ledger, Seen};
use super::model::{Keys, Pairing, Settings, check_relay, clean_name, qr_rows};
use super::noise::{self, PAIR, Peer, SESSION, prologue, responder, split};
use crate::protocol::message::Reply;

const DESK: [u8; 32] = [1; 32];
const PHONE: [u8; 32] = [2; 32];

#[test]
fn o_pareamento_so_fecha_com_o_segredo_do_qr() {
    let desk_public = noise::public_of(&DESK).unwrap();
    let pair = |secret: [u8; 32]| {
        let prologue = prologue("sala", "aparelho");
        let mut desk = responder(&DESK, &Peer::Pairing { secret: &[7; 32] }, &prologue).unwrap();
        let mut phone = Builder::new(PAIR.parse().unwrap())
            .local_private_key(&PHONE)
            .unwrap()
            .remote_public_key(&desk_public)
            .unwrap()
            .prologue(&prologue)
            .unwrap()
            .psk(2, &secret)
            .unwrap()
            .build_initiator()
            .unwrap();
        let (mut wire, mut plain) = ([0u8; 512], [0u8; 512]);
        let size = phone.write_message(&[], &mut wire).unwrap();
        desk.read_message(&wire[..size], &mut plain).unwrap();
        let size = desk.write_message(&[], &mut wire).unwrap();
        phone.read_message(&wire[..size], &mut plain).is_ok()
    };
    assert!(pair([7; 32]));
    assert!(!pair([8; 32]));
}

#[test]
fn a_sessao_nao_abre_mensagem_repetida_nem_com_outra_sala() {
    let desk_public = noise::public_of(&DESK).unwrap();
    let phone_public = noise::public_of(&PHONE).unwrap();
    let phone = |room: &str| {
        Builder::new(SESSION.parse().unwrap())
            .local_private_key(&PHONE)
            .unwrap()
            .remote_public_key(&desk_public)
            .unwrap()
            .prologue(&prologue(room, "aparelho"))
            .unwrap()
            .build_initiator()
            .unwrap()
    };
    let known = || Peer::Known {
        noise: &phone_public,
    };
    let desk = || responder(&DESK, &known(), &prologue("sala", "aparelho")).unwrap();
    let (mut wire, mut plain) = ([0u8; 512], [0u8; 512]);

    let (mut one, mut two) = (phone("sala"), desk());
    let size = one.write_message(&[], &mut wire).unwrap();
    two.read_message(&wire[..size], &mut plain).unwrap();
    let size = two.write_message(&[], &mut wire).unwrap();
    one.read_message(&wire[..size], &mut plain).unwrap();
    let ((mut seal, _), (_, mut open)) = (split(one).unwrap(), split(two).unwrap());
    let first = seal.seal(b"oi").unwrap();
    assert_eq!(open.open(&first).unwrap(), b"oi");
    assert!(open.open(&first).is_err());

    let size = phone("outra").write_message(&[], &mut wire).unwrap();
    assert!(desk().read_message(&wire[..size], &mut plain).is_err());
}

#[test]
fn o_reenvio_ganha_a_resposta_do_primeiro() {
    let mut ledger = Ledger::default();
    assert!(matches!(ledger.check("a", "k", (1, 5)), Seen::New));
    // A rede caiu antes da resposta; o aparelho voltou noutra conexão.
    assert!(matches!(ledger.check("a", "k", (2, 9)), Seen::Running));
    let (client, reply) = ledger.answered(1, &Reply::ok(5)).unwrap();
    assert_eq!((client, reply.re), (2, 9));
    let Seen::Done(reply) = ledger.check("a", "k", (3, 1)) else {
        panic!("já tinha rodado");
    };
    assert_eq!(reply.re, 1);
    // A mesma chave noutro aparelho é outro comando.
    assert!(matches!(ledger.check("b", "k", (4, 1)), Seen::New));
}

#[test]
fn endereco_do_relay_so_sem_tls_nesta_maquina() {
    assert_eq!(check_relay(" wss://r.dev/ ").unwrap(), "wss://r.dev");
    assert!(check_relay("ws://127.0.0.1:8787").is_ok());
    for bad in [
        "ws://r.dev",
        "ws://127.0.0.1.mau.dev",
        "https://r.dev",
        "wss://",
        "",
    ] {
        assert!(check_relay(bad).is_err(), "{bad}");
    }
}

#[test]
fn chaves_e_codigo_voltam_inteiros() {
    let keys = Keys::generate().unwrap();
    let again = Keys::from_bytes(&keys.to_bytes()).unwrap();
    assert_eq!(again.room(), keys.room());
    assert_eq!(again.noise, keys.noise);

    let pairing = Pairing::new(SystemTime::UNIX_EPOCH).unwrap();
    assert_eq!(
        pairing.expires,
        SystemTime::UNIX_EPOCH + Duration::from_secs(120)
    );
    let link = pairing.link("wss://r.dev", &keys, &[3; 32], "Mesa do Zé");
    assert!(link.contains("r=wss%3A%2F%2Fr.dev") && link.ends_with("n=Mesa%20do%20Z%C3%A9"));
    let rows = qr_rows(&link);
    assert!(rows.len() > 20 && rows.iter().all(|r| r.len() == rows.len()));
    assert_eq!(clean_name("  a\u{1b}b\n "), "ab");
    assert_eq!(clean_name(""), "Celular");
    assert_eq!(
        serde_json::from_str::<Settings>("{}").unwrap(),
        Settings::default()
    );
}

/// O app do celular tem o Noise em Dart: estes bytes são a prova de que os
/// dois falam a mesma língua. Regrava com `EGEON_UPDATE_FIXTURES=1`.
#[test]
fn os_vetores_do_celular_batem() {
    use super::model::encode;
    let public_of = |seed: u8| {
        let key = ed25519_dalek::SigningKey::from_bytes(&[seed; 32]);
        encode(key.verifying_key().as_bytes())
    };
    let ephemerals = ([3u8; 32], [4u8; 32]);
    let secret = [7u8; 32];
    let room = public_of(8);
    let device = public_of(9);
    let prologue = prologue(&room, &device);
    let desk_public = noise::public_of(&DESK).unwrap();
    let phone_public = noise::public_of(&PHONE).unwrap();
    let run = |name: &str| {
        let side =
            |private: &'static [u8; 32], remote: Vec<u8>, ephemeral: [u8; 32], start: bool| {
                let mut builder = Builder::new(name.parse().unwrap())
                    .local_private_key(private)
                    .unwrap()
                    .prologue(&prologue)
                    .unwrap()
                    .fixed_ephemeral_key_for_testing_only(&ephemeral);
                if !remote.is_empty() {
                    builder = builder.remote_public_key(&remote).unwrap();
                }
                if name == PAIR {
                    builder = builder.psk(2, &secret).unwrap();
                }
                if start {
                    builder.build_initiator().unwrap()
                } else {
                    builder.build_responder().unwrap()
                }
            };
        // No pareamento o computador ainda não conhece o celular.
        let known = if name == PAIR {
            vec![]
        } else {
            phone_public.to_vec()
        };
        let mut phone = side(&PHONE, desk_public.to_vec(), ephemerals.0, true);
        let mut desk = side(&DESK, known, ephemerals.1, false);
        let (mut wire, mut plain) = ([0u8; 512], [0u8; 512]);
        let size = phone.write_message(&[], &mut wire).unwrap();
        let first = encode(&wire[..size]);
        desk.read_message(&wire[..size], &mut plain).unwrap();
        let size = desk.write_message(&[], &mut wire).unwrap();
        let second = encode(&wire[..size]);
        phone.read_message(&wire[..size], &mut plain).unwrap();
        let (mut up, _) = split(phone).unwrap();
        let (mut down, _) = split(desk).unwrap();
        serde_json::json!({
            "first": first,
            "second": second,
            "up": [encode(&up.seal(b"sobe").unwrap()), encode(&up.seal(b"de novo").unwrap())],
            "down": encode(&down.seal(b"desce").unwrap()),
        })
    };
    let vectors = serde_json::json!({
        "phone": encode(&PHONE),
        "desk_public": encode(&desk_public),
        "phone_ephemeral": encode(&ephemerals.0),
        "secret": encode(&secret),
        "room": room,
        "device": device,
        "pair": run(PAIR),
        "session": run(SESSION),
    });
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/fixtures/remote/noise.json");
    let text = serde_json::to_string_pretty(&vectors).unwrap() + "\n";
    if std::env::var_os("EGEON_UPDATE_FIXTURES").is_some() {
        std::fs::create_dir_all(concat!(env!("CARGO_MANIFEST_DIR"), "/fixtures/remote")).unwrap();
        std::fs::write(path, &text).unwrap();
    }
    assert_eq!(std::fs::read_to_string(path).unwrap(), text);
}
