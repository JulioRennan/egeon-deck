//! Design, plano, pesquisa e protótipo se concluem fora da principal, sem pedir
//! o seu sim, e o que fizeram continua abrindo (D50).

use serde_json::{Value, json};

use super::bench::{MAESTRO, REVIEWER};
use super::git::{Inspection, Settled};
use super::model::Role;
use super::office::{Lane, Move, Order, Report};
use super::tests_office::{Desk, bench, id, seen, site};
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoCardKind, DuoMood, DuoShowState, DuoTaskState};

const BENCH: &str = "w-plano-do-site";
const DOC: &str = "preview:plano.md";

impl Desk {
    fn plan(apart: bool) -> Self {
        let mut desk = Desk::new();
        desk.ask(
            "Quero um plano do site",
            json!([{"do": "open_task", "title": "Plano do site", "project": "Egeon",
                    "items": ["Diz o que fazer"], "apart": apart}]),
        );
        desk.bench();
        desk
    }

    fn list(&mut self) {
        self.letter(Role::Maestro);
        self.report(MAESTRO, Report::Items(vec![])).unwrap();
        self.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
        self.wait(1000);
        self.letter(Role::Maestro);
    }

    fn accept(&mut self, seen: Inspection) {
        let (item, how) = ("1".to_owned(), None);
        self.report(MAESTRO, Report::Done { item, how }).unwrap();
        let report = Report::Deliver {
            seen,
            summary: Some("O plano está em plano.md".into()),
            show: Some(DOC.into()),
        };
        self.report(MAESTRO, report).unwrap();
        self.letter(Role::Reviewer);
        self.report(REVIEWER, Report::Review("1 ok x".into()))
            .unwrap();
        self.answer(Lane::Work, "", json!([{"do": "accept"}]));
        self.wait(1000);
    }

    fn concluded() -> Self {
        let mut desk = Desk::plan(true);
        desk.scene(vec![bench(BENCH, "Plano do site", Activity::Ready)]);
        desk.list();
        desk.accept(seen("abc"));
        desk
    }

    fn cards(&self) -> Vec<DuoCardKind> {
        let lines = self.duo().lines;
        lines
            .iter()
            .filter_map(|l| Some(l.card.as_ref()?.kind))
            .collect()
    }

    fn open_plan(&mut self) -> Result<(), String> {
        let task = id("plano-do-site");
        let done = self.office.show(&id("egeon"), Some(&task), self.now);
        self.collect();
        done
    }

    fn reopened(&mut self) {
        let asked = |o: &Order| matches!(o, Order::Open { .. });
        let found = self.orders.iter().position(asked).expect("não reabriu");
        let Order::Open {
            duo,
            task,
            branch,
            again,
            ..
        } = self.orders.remove(found)
        else {
            unreachable!()
        };
        assert_eq!((branch.as_str(), again), ("duo/plano-do-site", true));
        self.scene(vec![bench("w-nova", "Plano do site", Activity::Ready)]);
        self.office
            .opened(&duo, &task, Ok(site("w-nova", "plano-do-site")), self.now);
        self.collect();
        self.wait(1000);
    }
}

fn altering(commit: &str) -> Inspection {
    Inspection {
        alters: true,
        ..seen(commit)
    }
}

fn by_you(what: &str) -> Value {
    json!([{"do": what, "task": "Plano do site"}])
}

#[test]
fn d50_o_plano_conferido_se_conclui_sem_pedir_o_sim() {
    let mut desk = Desk::plan(true);
    desk.notices();
    let brief = desk.letter(Role::Maestro);
    assert!(brief.contains("não vai para a principal"), "{brief}");
    desk.report(MAESTRO, Report::Items(vec![])).unwrap();
    desk.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
    desk.wait(1000);
    let start = desk.letter(Role::Maestro);
    assert!(start.contains("não vai para a principal"), "{start}");
    desk.accept(seen("abc"));

    let task = desk.task();
    assert_eq!(task.state, DuoTaskState::Done);
    assert!(task.closed_at.is_some());
    assert_eq!((desk.duo().waiting, desk.duo().mood), (0, DuoMood::Idle));
    assert!(!desk.cards().contains(&DuoCardKind::Delivery));
    assert!(desk.last_line().contains("está concluída"));
    let notices = desk.notices();
    assert!(notices.iter().all(|(_, _, waits)| !waits), "{notices:?}");
    let said: Vec<String> = desk.duo().lines.into_iter().map(|l| l.text).collect();
    assert!(
        !said
            .iter()
            .any(|t| t.contains("seu sim") || t.contains("merge"))
    );
    // A bancada e a branch ficam, e ninguém olha se ela entrou na principal.
    assert!(!desk.has(|o| matches!(o, Order::Clear { .. })));
    desk.wait(20 * 60 * 1000);
    assert!(!desk.has(|o| matches!(o, Order::Compare { .. })));
    assert!(desk.act(Move::Merged).is_err());
    desk.act(Move::Hide(true)).unwrap();
}

#[test]
fn d50_o_que_ela_fez_abre_depois_de_concluida() {
    let mut desk = Desk::concluded();
    assert_eq!(desk.task().result.unwrap().tab, DOC);
    desk.open_plan().unwrap();
    let showing = desk.duo().showing.unwrap();
    assert_eq!(showing.state, DuoShowState::Open);
    desk.wait(1000);
    assert!(desk.duo().showing.is_some(), "não fecha sozinho");
    assert!(!desk.has(|o| matches!(o, Order::Open { .. })));
}

#[test]
fn d50_bancada_removida_volta_da_branch_para_mostrar() {
    let mut desk = Desk::concluded();
    desk.scene(vec![]);
    desk.wait(1000);
    desk.open_plan().unwrap();
    assert_eq!(desk.duo().showing.unwrap().state, DuoShowState::Rising);
    desk.reopened();
    assert_eq!(desk.duo().showing.unwrap().state, DuoShowState::Open);
    let task = desk.task();
    assert_eq!(task.workbench.as_deref(), Some("w-nova"));
    assert_eq!(task.state, DuoTaskState::Done);
}

#[test]
fn d50_a_branch_que_sumiu_diz_por_que_nao_abre() {
    let mut desk = Desk::concluded();
    desk.scene(vec![]);
    desk.open_plan().unwrap();
    let why = Err("não há essa branch".to_owned());
    desk.office
        .opened(&id("egeon"), &id("plano-do-site"), why, desk.now);
    assert_eq!(desk.duo().showing.unwrap().state, DuoShowState::Failed);
    assert!(desk.last_line().contains("não há essa branch"));
}

/// D9: o que muda o app pede o sim, também quando ele achou que era um plano.
#[test]
fn d50_mudou_o_app_volta_a_pedir_o_sim() {
    let mut desk = Desk::plan(true);
    desk.list();
    desk.accept(altering("abc"));
    let task = desk.task();
    assert_eq!((task.state, task.apart), (DuoTaskState::Ready, false));
    assert!(desk.cards().contains(&DuoCardKind::Delivery));
    let said: Vec<String> = desk.duo().lines.into_iter().map(|l| l.text).collect();
    assert!(said.iter().any(|t| t.contains("mudou código")), "{said:?}");
}

#[test]
fn d50_sem_a_marca_o_sim_continua_como_antes() {
    let mut desk = Desk::plan(false);
    desk.list();
    desk.accept(seen("abc"));
    assert_eq!(desk.task().state, DuoTaskState::Ready);
    assert!(desk.cards().contains(&DuoCardKind::Delivery));
    assert_eq!(desk.duo().waiting, 1);
}

#[test]
fn d50_voce_tira_da_principal_a_que_ja_pedia_o_sim() {
    let mut desk = Desk::plan(false);
    desk.list();
    desk.accept(altering("abc"));
    desk.ask("Essa não precisa ir para a main", by_you("skip_merge"));
    assert_eq!(desk.task().state, DuoTaskState::Done);
    desk.ask("Essa não precisa ir para a main", by_you("skip_merge"));
    assert!(desk.last_line().contains("já terminou"));
}

#[test]
fn d50_voce_pede_o_merge_da_que_ficou_de_fora() {
    let mut desk = Desk::concluded();
    desk.ask("Leva o plano para a main", by_you("bring_merge"));
    let task = desk.task();
    assert_eq!((task.state, task.closed_at), (DuoTaskState::Ready, None));
    assert!(desk.cards().contains(&DuoCardKind::Delivery));
    let duo = id("egeon");
    let ready = desk.office.mergeable(&duo, &id("plano-do-site"));
    assert_eq!(ready.unwrap().1, "abc", "o merge continua no seu clique");
}

#[test]
fn d50_o_merge_da_que_perdeu_a_bancada_a_traz_de_volta_antes() {
    let mut desk = Desk::concluded();
    desk.scene(vec![]);
    desk.wait(1000);
    desk.ask("Leva o plano para a main", by_you("bring_merge"));
    assert_eq!(desk.task().state, DuoTaskState::Done);
    desk.reopened();
    assert_eq!(desk.task().state, DuoTaskState::Ready);
}

#[test]
fn d50_esta_bom_conclui_no_meio_sem_o_sim_da_principal() {
    let mut desk = Desk::plan(true);
    desk.list();
    desk.ask("Está bom, pode fechar", by_you("done"));
    let asked = |o: &Order| matches!(o, Order::Settle { .. });
    let found = desk.orders.iter().position(asked).unwrap();
    let Order::Settle { work, .. } = desk.orders.remove(found) else {
        unreachable!()
    };
    assert!(
        work.apart,
        "o git não cobra o que falta trazer da principal"
    );
    let clean = Ok(Settled::Clean(seen("abc")));
    desk.office.settled(&work.duo, &work.task, clean, desk.now);
    desk.collect();
    desk.wait(1000);
    assert_eq!(desk.task().state, DuoTaskState::Done);
}

/// D31: a que depende do plano começa, e a bancada sabe onde ele está.
#[test]
fn d50_quem_depende_dela_comeca_sabendo_onde_esta() {
    let mut desk = Desk::plan(true);
    desk.ask(
        "Depois faz o site",
        json!([{"do": "open_task", "title": "Site", "project": "Egeon",
                "items": ["Abre"], "after": ["Plano do site"]}]),
    );
    assert_eq!(desk.duo().tasks[1].state, DuoTaskState::Queued);
    desk.list();
    desk.accept(seen("abc"));
    desk.bench();
    let brief = desk.letter(Role::Maestro);
    assert!(brief.contains("branch duo/plano-do-site"), "{brief}");
    assert!(brief.contains("plano.md"), "{brief}");
}

/// D34: a bancada que você deixou com ele volta a esperar, e devolve o lugar se
/// você quiser o merge.
#[test]
fn d50_na_bancada_que_fica_com_ele_a_conclusao_a_deixa_em_espera() {
    let mut desk = Desk::new();
    desk.scene(vec![bench("w1", "Site", Activity::Ready)]);
    desk.ask(
        "Faz o plano na Site",
        json!([{"do": "open_task", "title": "Plano do site", "project": "Egeon",
                "bench": "w1", "items": ["Diz o que fazer"], "apart": true}]),
    );
    assert!(desk.task().apart);
    let survey = |o: &Order| matches!(o, Order::Survey { .. });
    let found = desk.orders.iter().position(survey).unwrap();
    let Order::Survey {
        duo, task, site, ..
    } = desk.orders.remove(found)
    else {
        unreachable!()
    };
    let mut there = super::tests_office::site("w1", "site");
    there.cast = site.cast;
    desk.office.opened(&duo, &task, Ok(there), desk.now);
    desk.collect();
    desk.wait(1000);
    let send = |o: &Order| matches!(o, Order::Send { .. });
    assert!(desk.has(send));
    desk.office.read("w1", "claude", &[]);
    desk.office
        .report("w1", "claude", Report::Items(vec![]), desk.now)
        .unwrap();
    desk.wait(1000);
    desk.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
    desk.ask("Não precisa ir para a main", by_you("skip_merge"));
    desk.ask("Está bom", by_you("done"));
    let clean = Ok(Settled::Clean(seen("abc")));
    desk.office.settled(&duo, &task, clean, desk.now);
    desk.collect();
    let states: Vec<_> = desk.duo().tasks.iter().map(|t| t.state).collect();
    assert_eq!(states, [DuoTaskState::Done, DuoTaskState::Standby]);

    desk.office
        .act(&duo, &task, Move::Drop, desk.now)
        .unwrap_err();
    let wanted = desk.duo().tasks[0].id.clone();
    desk.ask(
        "Leva para a main",
        json!([{"do": "bring_merge", "task": wanted}]),
    );
    let states: Vec<_> = desk.duo().tasks.iter().map(|t| t.state).collect();
    assert_eq!(states, [DuoTaskState::Ready]);
}
