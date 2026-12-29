//! O que o catálogo marca como interno só a janela do app usa (decisão 131).

use serde_json::{Value, json};
use tokio::sync::{mpsc, oneshot};

use super::ClientId;
use super::processes_commands::support::Rig;
use super::{Msg, WireLine};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::WorkbenchConfig;

struct Client {
    id: ClientId,
    lines: mpsc::Receiver<WireLine>,
    _hung_up: oneshot::Receiver<()>,
}

fn connect(rig: &mut Rig, window: bool, caller: Vec<u32>) -> Client {
    let (queue, lines) = mpsc::channel(64);
    let (alive, hung_up) = oneshot::channel();
    let (reply, mut id) = oneshot::channel();
    rig.actor.handle(Msg::UiOpen {
        window,
        caller,
        queue,
        alive,
        reply,
    });
    Client {
        id: id.try_recv().unwrap(),
        lines,
        _hung_up: hung_up,
    }
}

fn ask(rig: &mut Rig, client: &mut Client, command: Value) -> Value {
    let id = command["id"].clone();
    rig.actor.handle(Msg::UiCommand {
        client: client.id,
        command: serde_json::from_value(command).unwrap(),
    });
    while let Ok(line) = client.lines.try_recv() {
        let line: Value = serde_json::from_slice(&line).unwrap();
        if line["re"] == id {
            return line;
        }
    }
    panic!("sem resposta");
}

/// Se o interno passa: um comando e um tópico.
fn internal(rig: &mut Rig, client: &mut Client) -> (bool, bool) {
    let focus =
        json!({"id": 1, "cmd": "voice_release", "workbench": "b", "to": "a", "private": true});
    let refused = |v: Value| v["error"].as_str().is_some_and(|e| e.contains("é interno"));
    let command = !refused(ask(rig, client, focus));
    let topic = json!({"id": 2, "cmd": "subscribe", "topic": "app"});
    (command, !refused(ask(rig, client, topic)))
}

#[tokio::test]
async fn quem_nao_e_a_janela_fica_com_o_publico() {
    let mut rig = Rig::new();
    let mut duo = connect(&mut rig, false, Vec::new());
    assert_eq!(internal(&mut rig, &mut duo), (false, false));
    let list = json!({"id": 3, "cmd": "list_terminals"});
    assert_eq!(ask(&mut rig, &mut duo, list)["ok"], true);
    let topic = json!({"id": 4, "cmd": "subscribe", "topic": "workspaces"});
    assert_eq!(ask(&mut rig, &mut duo, topic)["ok"], true);
}

#[tokio::test]
async fn a_janela_usa_tudo() {
    let mut rig = Rig::new();
    let mut window = connect(&mut rig, true, vec![77, 1]);
    assert_eq!(internal(&mut rig, &mut window), (true, true));
}

#[tokio::test]
async fn agente_nao_passa_pela_janela() {
    let mut rig = Rig::new();
    let a = NodeConfig::new(NodeKind::Shell, "a");
    let bench = WorkbenchConfig::new("deck", rig.dir.path().to_string_lossy(), vec![a]);
    let id = bench.id.clone();
    rig.actor.org.state.workbenches.push(bench);
    rig.actor.open_terminals(&id);
    let shell = rig
        .actor
        .nodes
        .values()
        .find_map(|n| n.session.as_ref().map(|s| s.pid()))
        .unwrap();
    let mut agent = connect(&mut rig, true, vec![5001, shell]);
    assert_eq!(internal(&mut rig, &mut agent), (false, false));
}
