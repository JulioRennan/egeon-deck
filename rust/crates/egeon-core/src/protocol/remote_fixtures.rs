//! Exemplos do acesso remoto, para a UI e o catálogo.

use super::message::{Command, CommandKind, Event, EventBody, Topic};
use super::remote::{
    RemoteConfirm, RemoteDevice, RemoteDeviceRef, RemoteLink, RemotePair, RemotePairing,
    RemoteRename, RemoteSet, RemoteState, RemoteTest,
};

pub fn commands() -> Vec<(&'static str, Command)> {
    let device = || RemoteDeviceRef {
        device: "Zk3v".to_owned(),
    };
    [
        (
            "remote_set",
            CommandKind::RemoteSet(RemoteSet {
                enabled: Some(true),
                relay: Some("wss://relay.exemplo.dev".to_owned()),
                access_key: None,
                keep_awake: Some(true),
            }),
        ),
        (
            "remote_test",
            CommandKind::RemoteTest(RemoteTest {
                relay: "wss://relay.exemplo.dev".to_owned(),
                access_key: None,
            }),
        ),
        (
            "remote_pair",
            CommandKind::RemotePair(RemotePair { on: true }),
        ),
        (
            "remote_confirm",
            CommandKind::RemoteConfirm(RemoteConfirm { accept: true }),
        ),
        ("remote_revoke", CommandKind::RemoteRevoke(device())),
        ("remote_disconnect", CommandKind::RemoteDisconnect(device())),
        (
            "remote_rename",
            CommandKind::RemoteRename(RemoteRename {
                device: "Zk3v".to_owned(),
                name: "Meu iPhone".to_owned(),
            }),
        ),
    ]
    .into_iter()
    .zip(420..)
    .map(|((name, kind), id)| (name, Command { id, kind }))
    .collect()
}

pub fn events() -> Vec<(&'static str, Event)> {
    let state = RemoteState {
        enabled: true,
        link: RemoteLink::Online,
        problem: None,
        relay: "wss://relay.exemplo.dev".to_owned(),
        default_relay: "wss://relay.exemplo.dev".to_owned(),
        keep_awake: true,
        devices: vec![RemoteDevice {
            id: "Zk3v".to_owned(),
            name: "iPhone".to_owned(),
            paired_at: 1_798_180_000,
            last_seen: Some(1_798_190_000),
            online: true,
        }],
        pairing: None,
    };
    let pairing = RemotePairing {
        qr: vec!["101".to_owned(), "010".to_owned(), "101".to_owned()],
        link: "egeon://pair?v=1".to_owned(),
        expires_at: 1_798_190_120,
        asking: None,
        replaces: None,
    };
    let asking = RemotePairing {
        qr: Vec::new(),
        link: String::new(),
        asking: Some("iPhone".to_owned()),
        replaces: Some("Meu iPhone".to_owned()),
        ..pairing.clone()
    };
    let event = |pairing| Event {
        topic: Topic::Remote,
        body: EventBody::Remote(RemoteState {
            pairing,
            ..state.clone()
        }),
    };
    vec![
        ("remote", event(None)),
        ("remote_pairing", event(Some(pairing))),
        ("remote_asking", event(Some(asking))),
    ]
}
