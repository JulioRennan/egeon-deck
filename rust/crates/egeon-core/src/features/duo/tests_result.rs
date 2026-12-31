//! Ver o resultado ao lado da conversa (D41) e o que dá para conferir antes do
//! sim (D42).

use serde_json::json;

use super::bench::{MAESTRO, REVIEWER};
use super::model::Role;
use super::office::{Lane, Move, Order, Report};
use super::tests_office::{Desk, bench, id, seen};
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoShowState, DuoShowing, DuoTaskState};

const SITE: &str = "http://localhost:5173/contato";

impl Desk {
    /// Pronta, com o que abrir e estes pontos a conferir.
    fn with_result(show: &str, points: &[&str]) -> Self {
        let mut desk = Desk::working();
        for item in ["1", "2", "3"] {
            let (item, how) = (item.to_owned(), None);
            desk.report(MAESTRO, Report::Done { item, how }).unwrap();
        }
        let report = Report::Deliver {
            seen: seen("abc"),
            summary: None,
            show: Some(show.into()),
        };
        desk.report(MAESTRO, report).unwrap();
        assert!(desk.letter(Role::Reviewer).contains("O resultado abre em "));
        desk.report(REVIEWER, Report::Review("1 ok x\n2 ok x\n3 ok x".into()))
            .unwrap();
        desk.answer(
            Lane::Work,
            "Pronta.",
            json!([{"do": "accept", "check": points}]),
        );
        desk
    }

    fn open(&mut self) {
        let task = id("chat-rapido");
        self.office
            .show(&id("egeon"), Some(&task), self.now)
            .unwrap();
        self.collect();
    }

    /// Alguém bateu na porta do site, como o runtime faria.
    fn knock(&mut self, up: bool) -> bool {
        let asked = |o: &Order| matches!(o, Order::Knock { .. });
        let Some(found) = self.orders.iter().position(asked) else {
            return false;
        };
        let Order::Knock { duo, task, url } = self.orders.remove(found) else {
            unreachable!()
        };
        assert_eq!(url, SITE);
        self.office.knocked(&duo, &task, up, self.now);
        self.collect();
        true
    }

    fn showing(&self) -> DuoShowing {
        self.duo().showing.expect("nada aberto")
    }
}

#[test]
fn d41_o_site_no_ar_abre_na_hora_e_nunca_sozinho() {
    let mut desk = Desk::with_result(SITE, &[]);
    let result = desk.task().result.unwrap();
    assert_eq!((result.tab.as_str(), result.web), (SITE, true));
    assert_eq!(desk.duo().showing, None, "pronta não rouba a tela");
    assert!(!desk.has(|o| matches!(o, Order::Knock { .. })));
    desk.open();
    assert_eq!(desk.showing().state, DuoShowState::Rising);
    assert!(desk.knock(true));
    assert_eq!(desk.showing().state, DuoShowState::Open);
    assert!(!desk.has(|o| matches!(o, Order::Rouse { .. })));
    desk.office.show(&id("egeon"), None, desk.now).unwrap();
    assert_eq!(desk.duo().showing, None);
}

#[test]
fn d41_me_mostra_abre_pela_conversa_e_o_documento_nao_espera_ninguem() {
    let mut desk = Desk::with_result("preview:docs/plano.md", &[]);
    assert!(!desk.task().result.unwrap().web);
    desk.ask("me mostra", json!([{"do": "open_result"}]));
    let showing = desk.showing();
    assert_eq!(
        (showing.task.as_str(), showing.state),
        ("chat-rapido", DuoShowState::Open)
    );
    // Aprovada, o que estava aberto sai junto com ela.
    desk.act(Move::Merged).unwrap();
    assert_eq!(desk.duo().showing, None);
    assert_eq!(desk.task().result, None);
}

#[test]
fn d41_site_parado_a_bancada_sobe_antes_e_o_prazo_conta_o_motivo() {
    let mut desk = Desk::with_result(SITE, &[]);
    let mut own = bench("w-chat-rapido", "Chat rápido", Activity::Ready);
    own.agents[0].node = MAESTRO.into();
    desk.scene(vec![own]);
    desk.open();
    desk.knock(false);
    let roused =
        |o: &Order| matches!(o, Order::Rouse { workbench, .. } if workbench == "w-chat-rapido");
    assert!(desk.has(roused));
    // De pé, e o site não voltou: quem sobe é o maestro.
    desk.office.already_up(&id("egeon"), desk.now);
    desk.wait(2000);
    let asked =
        |o: &Order| matches!(o, Order::Send { text, .. } if text.contains("localhost:5173"));
    assert!(desk.has(asked));
    for _ in 0..200 {
        desk.wait(1000);
        desk.knock(false);
    }
    let showing = desk.showing();
    assert_eq!(showing.state, DuoShowState::Failed);
    assert!(showing.why.is_some());
    assert!(
        desk.duo()
            .lines
            .iter()
            .any(|l| l.text.starts_with("Não consegui abrir")),
        "{}",
        desk.last_line()
    );
    // Pedir de novo recomeça, e desta vez ele atende.
    desk.open();
    desk.knock(true);
    assert_eq!(desk.showing().state, DuoShowState::Open);
}

#[test]
fn d42_os_pontos_sao_opcionais_e_so_valem_enquanto_ela_espera_voce() {
    let long = "x".repeat(400);
    let points = [
        "- Abra o chat",
        " ",
        "dois",
        "três",
        "quatro",
        &long,
        "seis",
    ];
    let mut desk = Desk::with_result(SITE, &points);
    let task = desk.task();
    assert_eq!(task.state, DuoTaskState::Ready);
    assert_eq!((task.done, task.total), (3, 3));
    let texts: Vec<_> = task.checks.iter().map(|c| c.text.chars().count()).collect();
    assert_eq!(texts, [11, 4, 4, 6, 160]);
    assert_eq!(task.checks[0].text, "Abra o chat");

    let (duo, chat) = (id("egeon"), id("chat-rapido"));
    desk.office.check(&duo, &chat, 0, true).unwrap();
    assert!(desk.office.check(&duo, &chat, 9, true).is_err());
    let task = desk.task();
    assert!(task.checks[0].seen && !task.checks[1].seen);
    assert_eq!((task.state, task.done), (DuoTaskState::Ready, 3));

    desk.act(Move::Merged).unwrap();
    assert!(desk.task().checks.is_empty());
    assert!(desk.office.check(&duo, &chat, 0, false).is_err());
}
