//! "Está bom" fecha (D40), e o caminho até a principal do servidor (D39).

use serde_json::json;

use super::bench::{MAESTRO, REVIEWER};
use super::git::{Settled, Undelivered};
use super::model::Role;
use super::office::{Lane, Move, Order, Report, Work};
use super::tests_office::{Desk, MINUTE, bench, id, seen};
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoCardKind, DuoItemState, DuoMood, DuoTaskState};

const BENCH: &str = "w-chat-rapido";

fn behind() -> Undelivered {
    Undelivered::Behind {
        base: "main".into(),
        tip: "origin/main".into(),
        path: "/w".into(),
    }
}

impl Desk {
    /// Você diz que está bom, e o git mostra isto. Volta se ela foi parada no
    /// meio do trabalho.
    fn done(&mut self, seen: Result<Settled, Undelivered>) -> bool {
        self.ask(
            "Está bom, pode fechar",
            json!([{"do": "done", "task": "Chat rápido"}]),
        );
        let asked = |o: &Order| matches!(o, Order::Settle { .. });
        let found = self.orders.iter().position(asked).expect("não olhou o git");
        let Order::Settle { work, midway } = self.orders.remove(found) else {
            unreachable!()
        };
        self.office.settled(&work.duo, &work.task, seen, self.now);
        self.collect();
        self.wait(1000);
        midway
    }

    fn card(&self) -> Option<DuoCardKind> {
        let lines = self.duo().lines;
        lines.last().unwrap().card.as_ref().map(|c| c.kind)
    }

    /// O pedido de olhar o git que o relógio ou a volta de um recado fez.
    fn compare(&mut self) -> Option<(Work, bool)> {
        let asked = |o: &Order| matches!(o, Order::Compare { .. });
        let found = self.orders.iter().position(asked)?;
        let Order::Compare { work, fetch } = self.orders.remove(found) else {
            unreachable!()
        };
        Some((work, fetch))
    }

    fn compared(&mut self, entered: bool) {
        let (work, _) = self.compare().expect("não olhou o git");
        let (duo, task) = (work.duo, work.task);
        self.office.compared(&duo, &task, entered, self.now);
        self.collect();
        self.wait(1000);
    }

    /// Pronta, com o seu sim, indo para a principal do servidor.
    fn landing() -> Self {
        let mut desk = Desk::ready();
        desk.stage(Activity::Ready);
        desk.wait(1000);
        desk.compare();
        desk.office
            .land(&id("egeon"), &id("chat-rapido"), desk.now)
            .unwrap();
        desk.wait(1000);
        desk
    }

    fn stage(&mut self, activity: Activity) {
        let mut bench = bench(BENCH, "Chat rápido", activity);
        bench.agents[0].node = MAESTRO.into();
        self.scene(vec![bench]);
    }
}

#[test]
fn d40_na_pronta_esta_bom_mostra_o_botao_ou_fecha_se_ja_entrou() {
    let mut desk = Desk::ready();
    assert!(!desk.done(Ok(Settled::Clean(seen("abc")))));
    assert_eq!(desk.task().state, DuoTaskState::Ready);
    assert_eq!(desk.card(), Some(DuoCardKind::Delivery));

    desk.done(Ok(Settled::Entered));
    assert_eq!(desk.task().state, DuoTaskState::Merged);
    assert!(desk.last_line().contains("está na main. Tarefa concluída."));
    // Fechada, não há o que fechar de novo.
    desk.ask("Fecha", json!([{"do": "done", "task": "chat-rapido"}]));
    assert!(desk.last_line().contains("já está concluída"));
}

#[test]
fn d40_quem_decide_que_esta_bom_e_voce_mesmo_sem_conferir() {
    let mut desk = Desk::working();
    assert!(desk.done(Ok(Settled::Clean(seen("abc")))));
    let task = desk.task();
    assert_eq!(
        (task.state, task.done, task.total),
        (DuoTaskState::Ready, 3, 3)
    );
    assert!(task.items.iter().all(|i| i.state == DuoItemState::Waived));
    assert_eq!(desk.card(), Some(DuoCardKind::Delivery));
    assert!(desk.has(|o| matches!(o, Order::Interrupt { node: None, .. })));
    let mergeable = desk.office.mergeable(&id("egeon"), &id("chat-rapido"));
    assert_eq!(mergeable.unwrap().1, "abc");
    // D19: o que ele lê também não chama de conferido o que você aceitou.
    desk.say("Como está?");
    let (_, asked) = desk.asked(Lane::Talk).unwrap();
    let wanted = "0 de 3 itens conferidos, 3 aceitos pela pessoa sem conferir";
    assert!(asked.contains(wanted), "{asked}");

    // Já estava tudo na principal: fecha direto, e quem trabalhava para.
    let mut desk = Desk::working();
    desk.orders.clear();
    desk.done(Ok(Settled::Entered));
    assert_eq!(desk.task().state, DuoTaskState::Merged);
    assert!(desk.has(|o| matches!(o, Order::Interrupt { node: None, .. })));
    assert!(!desk.last_line().contains("sem eu conferir"));
}

#[test]
fn d40_o_que_falta_em_commit_a_bancada_guarda_e_entra_sem_outra_revisao() {
    let mut desk = Desk::working();
    desk.done(Err(Undelivered::Loose("/w".into())));
    assert_eq!(desk.task().state, DuoTaskState::Fixing);
    assert!(desk.letter(Role::Maestro).contains("não mude mais nada"));
    desk.stopped(MAESTRO, false, "Pronto");
    assert!(desk.letter(Role::Maestro).contains("não mude mais nada"));
    let (seen, summary) = (seen("abc"), None);
    let said = desk.report(
        MAESTRO,
        Report::Deliver {
            seen,
            summary,
            show: None,
        },
    );
    assert!(said.unwrap().contains("O usuário já a aceitou"));
    assert_eq!(desk.task().state, DuoTaskState::Ready);
    assert!(!desk.has(|o| matches!(o, Order::Send { node, .. } if node == REVIEWER)));
}

/// D32 vale também aqui: o que entrou junto ninguém viu.
#[test]
fn d40_se_a_principal_andou_o_que_entrou_e_conferido() {
    let review = |desk: &mut Desk| {
        assert!(
            desk.letter(Role::Maestro)
                .contains("git -C '/w' merge main")
        );
        assert!(desk.task().updating);
        let (seen, summary) = (seen("def"), None);
        desk.report(
            MAESTRO,
            Report::Deliver {
                seen,
                summary,
                show: None,
            },
        )
        .unwrap();
        let check = desk.letter(Role::Reviewer);
        assert!(check.contains("[aceito pelo usuário como está]"), "{check}");
        assert!(check.contains("\"geral falta"), "{check}");
        let nothing = desk.report(REVIEWER, Report::Review(String::new()));
        assert!(nothing.unwrap_err().contains("geral"));
        desk.report(REVIEWER, Report::Review("geral ok rodei os testes".into()))
            .unwrap();
        desk.answer(Lane::Work, "Pronta.", json!([{"do": "accept"}]));
        let task = desk.task();
        assert_eq!((task.state, task.done), (DuoTaskState::Ready, 3));
    };
    let mut desk = Desk::working();
    desk.done(Err(behind()));
    review(&mut desk);

    // Andou depois de você aceitar, antes do commit.
    let mut desk = Desk::working();
    desk.done(Err(Undelivered::Loose("/w".into())));
    desk.letter(Role::Maestro);
    let (duo, task) = (id("egeon"), id("chat-rapido"));
    desk.office.undelivered(&duo, &task, &behind());
    assert!(desk.task().updating);
}

#[test]
fn d40_sem_o_que_fechar_ele_diz_por_que() {
    let mut desk = Desk::working();
    desk.done(Err(Undelivered::Empty));
    assert!(desk.last_line().contains("ainda não tem nada feito"));
    assert_eq!(desk.task().state, DuoTaskState::Working);

    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.ask("Fecha", json!([{"do": "done", "task": "Chat rápido"}]));
    assert!(desk.last_line().contains("ainda nem começou"));
    desk.ask("Fecha", json!([{"do": "done", "task": "Outra"}]));
    assert!(desk.last_line().contains("não achei a tarefa"));
}

#[test]
fn d39_com_servidor_a_bancada_leva_e_o_git_diz_quando_entrou() {
    let mut desk = Desk::landing();
    let duo = desk.duo();
    assert_eq!(duo.tasks[0].state, DuoTaskState::Landing);
    assert_eq!((duo.mood, duo.waiting), (DuoMood::Following, 0));
    let text = desk.letter(Role::Maestro);
    assert!(text.contains("para a main do servidor"), "{text}");
    assert!(text.contains("não force o push"), "{text}");
    let again = desk.office.mergeable(&id("egeon"), &id("chat-rapido"));
    assert!(again.unwrap_err().contains("já está levando"));
    // Os pedidos de permissão dela chegam a você, e não ficam com o Duo.
    assert!(!desk.office.quiet_benches().contains(BENCH));

    desk.stopped(MAESTRO, false, "Entrou pelo #7.");
    assert!(desk.asked(Lane::Work).is_none(), "primeiro o git");
    desk.compared(true);
    assert_eq!(desk.task().state, DuoTaskState::Merged);
    assert!(desk.asked(Lane::Work).is_none(), "o core já contou");
}

#[test]
fn d39_o_que_falta_outra_pessoa_aprovar_fecha_sozinho_quando_entra() {
    let mut desk = Desk::landing();
    desk.letter(Role::Maestro);
    let said = "Falta a Ana aprovar: https://github.com/a/b/pull/7.";
    desk.stopped(MAESTRO, false, said);
    desk.compared(false);
    let (_, asked) = desk.asked(Lane::Work).expect("ele conta a você");
    assert!(asked.contains("Falta a Ana aprovar"));
    desk.answer(Lane::Work, "Falta a Ana aprovar.", json!([]));
    let duo = desk.duo();
    let link = duo.tasks[0].link.as_deref();
    assert_eq!(link, Some("https://github.com/a/b/pull/7"));
    assert_eq!(duo.tasks[0].state, DuoTaskState::Landing);
    assert_eq!(duo.mood, DuoMood::Idle, "ninguém está fazendo nada");

    desk.wait(11 * MINUTE);
    let (_, fetch) = desk.compare().expect("olha de novo");
    assert!(fetch, "quem sabe é o servidor");
    desk.wait(11 * MINUTE);
    desk.compared(true);
    assert_eq!(desk.task().state, DuoTaskState::Merged);
}

#[test]
fn d39_se_nao_deu_a_tarefa_volta_a_esperar_o_seu_sim() {
    let mut desk = Desk::landing();
    desk.letter(Role::Maestro);
    desk.stopped(MAESTRO, false, "Não tenho permissão de push.");
    desk.compared(false);
    let task = desk.task();
    assert_eq!(task.state, DuoTaskState::Ready);
    assert!(task.notice.unwrap().contains("parou antes"));

    // "Para tudo" vale também para o que estava indo.
    let mut desk = Desk::landing();
    desk.say("Para tudo");
    assert!(desk.has(|o| matches!(o, Order::Withdraw { .. })));
    assert_eq!(desk.task().state, DuoTaskState::Ready);
    let mut desk = Desk::landing();
    desk.scene(vec![]);
    desk.wait(1000);
    let task = desk.task();
    assert_eq!(task.state, DuoTaskState::Ready);
    assert!(task.notice.unwrap().contains("foi removida"));
}

/// Você junta por fora, e ele percebe sem ninguém contar.
#[test]
fn d39_a_pronta_que_ja_esta_na_principal_fecha_sozinha() {
    let mut desk = Desk::ready();
    desk.wait(1000);
    let (work, fetch) = desk.compare().expect("olha o que já está aqui");
    assert_eq!(work.accepted.as_deref(), Some("abc"));
    assert!(!fetch, "sem ir ao servidor");
    desk.wait(5 * MINUTE);
    assert!(desk.compare().is_none(), "de dez em dez minutos");
    desk.wait(6 * MINUTE);
    desk.compared(true);
    assert_eq!(desk.task().state, DuoTaskState::Merged);
}

#[test]
fn d39_mais_um_pedido_no_caminho_pede_outro_sim() {
    let mut desk = Desk::landing();
    desk.ask(
        "Muda também a cor",
        json!([{"do": "open_task", "bench": BENCH, "title": "Cor", "project": "p1",
                "items": ["Muda a cor"]}]),
    );
    let task = desk.task();
    assert_eq!((task.state, task.total), (DuoTaskState::Fixing, 4));
    assert!(desk.act(Move::Merged).is_err());
}
