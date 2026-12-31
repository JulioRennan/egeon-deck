//! As mensagens na hora (D48) e o item em andamento (D49).

use std::collections::BTreeMap;

use serde_json::json;

use super::bench::{MAESTRO, REVIEWER};
use super::book::{Book, Duo};
use super::look::{Agent, Bench};
use super::office::{Lane, Move, Office, Order, Report, Room};
use super::tests_office::{Desk, id};
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoItemState, DuoPause, DuoTaskState};

const OPEN_CHAT: &str = r#"{"is_error": false, "structured_output": {"reply": "Vou abrir.",
    "actions": [{"do": "open_task", "title": "Chat", "project": "p1", "items": ["x"]}]}}"#;

#[test]
fn d48_a_fala_no_meio_da_resposta_a_substitui() {
    let mut desk = Desk::new();
    desk.say("Arruma o chat");
    let (old, _) = desk.asked(Lane::Talk).unwrap();
    desk.say("e o menu também");
    desk.say("na verdade só o menu");
    let cut = |o: &&Order| matches!(o, Order::Cancel { .. });
    assert_eq!(desk.orders.iter().filter(cut).count(), 2);
    let (new, sent) = desk.asked(Lane::Talk).expect("uma resposta só");
    assert_ne!(old, new);
    let place = |text: &str| sent.find(text).expect("lê todas");
    assert!(place("Arruma o chat") < place("e o menu também"));
    assert!(place("e o menu também") < place("na verdade só o menu"));

    // A antiga ainda responde, ou falha: ninguém a ouve, e ela não faz nada.
    let lines = desk.duo().lines.len();
    desk.office.answered(old, Ok(OPEN_CHAT.into()), desk.now);
    desk.office.answered(old, Err("caiu".into()), desk.now);
    desk.collect();
    assert!(desk.duo().tasks.is_empty());
    assert_eq!(desk.duo().lines.len(), lines);
    assert!(desk.duo().thinking);

    desk.answer(
        Lane::Talk,
        "Vou abrir a do menu.",
        json!([{"do": "open_task", "title": "Menu", "project": "p1", "items": ["Abre"]}]),
    );
    assert_eq!(desk.duo().tasks.len(), 1);
    assert!(!desk.duo().thinking, "nada mais a responder");
    // O que já foi pedido continua, e ele o vê na mensagem seguinte.
    desk.say("tudo certo?");
    let (_, sent) = desk.asked(Lane::Talk).unwrap();
    assert!(sent.contains("Menu"));
    assert_eq!(desk.duo().tasks.len(), 1);
}

#[test]
fn d48_para_tudo_descarta_a_resposta_em_curso() {
    let mut desk = Desk::new();
    desk.say("Abre uma tarefa do chat");
    let (old, _) = desk.asked(Lane::Talk).unwrap();
    desk.say("para tudo");
    desk.office.answered(old, Ok(OPEN_CHAT.into()), desk.now);
    desk.collect();
    let duo = desk.duo();
    assert!(duo.tasks.is_empty() && duo.held && !duo.thinking);
}

#[test]
fn d48_a_fala_no_meio_de_uma_olhada_espera_so_a_leitura() {
    let mut desk = Desk::new();
    desk.office
        .set_benches(vec![bench("w-1", Activity::Working)]);
    desk.say("Como está a loja?");
    desk.answer(Lane::Talk, "", json!([{"do": "look", "bench": "w-1"}]));
    assert!(desk.asked(Lane::Talk).is_none(), "está lendo a bancada");
    desk.say("e me diz a branch");
    assert!(desk.asked(Lane::Talk).is_none());
    desk.office
        .inspected(&id("egeon"), "a branch é a nova", desk.now);
    desk.collect();
    let (_, sent) = desk.asked(Lane::Talk).expect("responde às duas");
    assert!(sent.contains("a branch é a nova") && sent.contains("e me diz a branch"));
}

#[test]
fn d48_reaberto_responde_a_todas_as_que_ficaram() {
    let mut desk = Desk::new();
    desk.say("Arruma o chat");
    desk.say("e o menu");
    let lines = desk.office.room(&id("egeon")).unwrap().lines.clone();
    let duos: Vec<Duo> = desk.office.duos().to_vec();
    let rooms = BTreeMap::from([(id("egeon"), Room::remembering(lines, vec![]))]);
    desk.office = Office::load(Book { duos }, rooms);
    desk.orders.clear();
    desk.wait(1000);
    let (_, sent) = desk.asked(Lane::Talk).expect("responde ao reabrir");
    assert!(sent.contains("Arruma o chat") && sent.contains("e o menu"));
}

fn bench(id: &str, activity: Activity) -> Bench {
    Bench {
        id: id.into(),
        name: "Loja".into(),
        project: "p1".into(),
        project_name: "Egeon".into(),
        agents: vec![Agent {
            node: MAESTRO.into(),
            maestro: true,
            activity,
        }],
        asks: vec![],
    }
}

fn states(desk: &Desk) -> Vec<DuoItemState> {
    desk.task().items.iter().map(|i| i.state).collect()
}

fn start(items: &[&str], only: bool) -> Report {
    Report::Start {
        items: items.iter().map(|i| (*i).to_owned()).collect(),
        only,
    }
}

#[test]
fn d49_em_andamento_e_o_que_a_bancada_diz() {
    use DuoItemState::{Doing, Pending, Verified};
    let mut listing = Desk::new();
    listing.open_task("Chat rápido");
    listing.bench();
    assert!(listing.report(MAESTRO, start(&["1"], false)).is_err());

    let mut desk = Desk::working();
    assert_eq!(states(&desk), [Pending; 3], "nada é inventado");
    assert!(desk.report(REVIEWER, start(&["1"], false)).is_err());
    assert!(desk.report(MAESTRO, start(&[], false)).is_err());
    let said = desk.report(MAESTRO, start(&["1", "2"], false)).unwrap();
    assert_eq!(said, "Em andamento agora: 1, 2.");
    assert_eq!(states(&desk), [Doing, Doing, Pending]);
    // Errou um número: nada muda pela metade.
    assert!(desk.report(MAESTRO, start(&["3", "9"], true)).is_err());
    assert_eq!(states(&desk), [Doing, Doing, Pending]);
    desk.report(MAESTRO, start(&["3"], true)).unwrap();
    assert_eq!(states(&desk), [Pending, Pending, Doing]);

    desk.deliver("abc");
    assert!(desk.report(MAESTRO, start(&["1"], false)).is_err());
    let verdict = "1 ok abriu\n2 falta pisca\n3 ok li";
    desk.report(REVIEWER, Report::Review(verdict.into()))
        .unwrap();
    desk.answer(
        Lane::Work,
        "",
        json!([{"do": "send_back", "why": "ainda pisca"}]),
    );
    assert_eq!(desk.task().state, DuoTaskState::Fixing);
    let why = desk.report(MAESTRO, start(&["1"], false)).unwrap_err();
    assert!(why.contains("já está conferido"), "{why}");
    // O reprovado espera a bancada retomar, com o motivo à vista.
    assert_eq!(states(&desk), [Verified, Pending, Verified]);
    assert_eq!(desk.task().items[1].note.as_deref(), Some("pisca"));
    desk.report(MAESTRO, start(&["2"], false)).unwrap();
    assert_eq!(states(&desk), [Verified, Doing, Verified]);
}

#[test]
fn d49_bancada_parada_nao_tem_item_em_andamento() {
    use DuoItemState::{Doing, Pending};
    let mut desk = Desk::working();
    let place = desk.task().workbench.unwrap();
    desk.report(MAESTRO, start(&["2"], false)).unwrap();
    let see = |desk: &mut Desk, activity: Activity, ms: u64| {
        desk.office.set_benches(vec![bench(&place, activity)]);
        desk.wait(ms);
        (desk.task().pause, states(desk)[1])
    };
    let at_work = (None, Doing);
    assert_eq!(see(&mut desk, Activity::Working, 1000), at_work);
    // Entre um turno e outro ela não está parada.
    assert_eq!(see(&mut desk, Activity::Waiting, 3000), at_work);
    let stopped = (Some(DuoPause::Stopped), Pending);
    assert_eq!(see(&mut desk, Activity::Waiting, 5000), stopped);
    assert_eq!(
        see(&mut desk, Activity::Working, 1000),
        at_work,
        "volta sozinho"
    );
    let peers = Activity::Awaiting(vec!["b".into()]);
    assert_eq!(see(&mut desk, peers, 9000), at_work);
    let asking = (Some(DuoPause::Asking), Pending);
    assert_eq!(see(&mut desk, Activity::Asking, 9000), asking);
    let failed = (Some(DuoPause::Failed), Pending);
    assert_eq!(
        see(&mut desk, Activity::Failed("caiu".into()), 9000),
        failed
    );
    see(&mut desk, Activity::Working, 1000);
    desk.stopped(MAESTRO, true, "qual das duas?");
    let deciding = (Some(DuoPause::Deciding), Pending);
    assert_eq!(see(&mut desk, Activity::Asking, 9000), deciding);
    desk.act(Move::TakeOver).unwrap();
    assert_eq!((desk.task().pause, states(&desk)[1]), (None, Pending));
}
