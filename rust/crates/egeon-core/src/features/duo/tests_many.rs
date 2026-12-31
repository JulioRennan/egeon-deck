//! Várias bancadas ao mesmo tempo: a fila (D31), a junção (D32) e o rosto (D33).

use serde_json::json;

use super::bench::{MAESTRO, REVIEWER};
use super::decider::ProjectLine;
use super::git::Refused;
use super::model::{Profile, Role};
use super::office::{Lane, Move, Order, Report};
use super::tests_office::{Desk, id, seen};
use super::view;
use crate::protocol::duo::{DuoMood, DuoTask, DuoTaskState, DuoTone, DuoWaitReason};

impl Desk {
    fn named(&self, task: &str) -> DuoTask {
        let tasks = self.duo().tasks;
        tasks.into_iter().find(|t| t.id == task).unwrap()
    }

    fn opens(&self) -> usize {
        let open = |o: &&Order| matches!(o, Order::Open { .. });
        self.orders.iter().filter(open).count()
    }

    fn letter_of(&mut self, task: &str, to: Role) -> String {
        let bench = self.named(task).workbench.unwrap();
        let to = self.office.cast(&bench).node(to).to_owned();
        let found = self.orders.iter().position(
            |o| matches!(o, Order::Send { node, workbench, .. } if *node == to && *workbench == bench),
        );
        let found = found.unwrap_or_else(|| panic!("nenhum recado para {task}"));
        let Order::Send { text, .. } = self.orders.remove(found) else {
            unreachable!()
        };
        self.office.read(&bench, &to, &[]);
        self.collect();
        text
    }

    fn report_of(&mut self, task: &str, node: &str, report: Report) {
        let bench = self.named(task).workbench.unwrap();
        self.office.report(&bench, node, report, self.now).unwrap();
        self.collect();
        self.wait(1000);
    }

    fn act_on(&mut self, task: &str, what: Move) {
        let task = id(task);
        self.office
            .act(&id("egeon"), &task, what, self.now)
            .unwrap();
        self.collect();
        self.wait(1000);
    }

    fn open_after(&mut self, title: &str, after: &[&str]) {
        self.say(&format!("Quero {title}"));
        self.answer(
            Lane::Talk,
            "Vou abrir.",
            json!([{"do": "open_task", "title": title, "project": "p1",
                    "items": ["Funciona"], "after": after}]),
        );
    }

    /// Da bancada aberta até a lista aprovada.
    fn starts(&mut self, task: &str) {
        self.bench();
        self.letter_of(task, Role::Maestro);
        self.report_of(task, MAESTRO, Report::Items(vec![]));
        self.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
        self.wait(1000);
        self.letter_of(task, Role::Maestro);
        let (item, how) = ("1".into(), None);
        self.report_of(task, MAESTRO, Report::Done { item, how });
    }

    fn delivers(&mut self, task: &str, commit: &str) {
        let (seen, summary) = (seen(commit), None);
        self.report_of(
            task,
            MAESTRO,
            Report::Deliver {
                seen,
                summary,
                show: None,
            },
        );
        self.letter_of(task, Role::Reviewer);
    }

    fn passes(&mut self, task: &str) {
        self.report_of(task, REVIEWER, Report::Review("1 ok passou".into()));
        self.answer(Lane::Work, "Pronta.", json!([{"do": "accept"}]));
    }

    fn finishes(&mut self, task: &str, commit: &str) {
        self.delivers(task, commit);
        self.passes(task);
    }
}

#[test]
fn d31_pedidos_que_nao_dependem_andam_juntos_ate_o_limite() {
    let mut desk = Desk::new();
    for title in ["Um", "Dois", "Tres", "Quatro"] {
        desk.open_after(title, &[]);
    }
    desk.wait(5000);
    assert_eq!(desk.opens(), 1, "uma abre por vez");
    // As da frente já contam: a que não cabe não diz que está abrindo.
    let why = desk.named("quatro").waits.map(|w| w.why);
    assert_eq!(why, Some(DuoWaitReason::Full));
    assert!(desk.named("tres").waits.is_none());
    desk.starts("um");
    desk.starts("dois");
    desk.starts("tres");
    desk.wait(5000);
    assert_eq!(desk.opens(), 0, "as três vagas estão ocupadas");
    let duo = desk.duo();
    assert_eq!(duo.queued, 1);
    assert_eq!(
        duo.tasks[3].waits.as_ref().unwrap().why,
        DuoWaitReason::Full
    );
    // A pronta espera você, e a vaga dela é de outra.
    desk.finishes("um", "c1");
    desk.wait(1000);
    assert_eq!(desk.opens(), 1);
    assert_eq!(desk.named("quatro").state, DuoTaskState::Opening);

    let mut desk = Desk::new();
    desk.limit(0);
    for title in ["Um", "Dois", "Tres", "Quatro"] {
        desk.open_after(title, &[]);
    }
    for task in ["um", "dois", "tres", "quatro"] {
        desk.starts(task);
    }
    assert_eq!(desk.duo().queued, 0);
}

#[test]
fn d31_a_que_depende_de_outra_espera_ela_entrar() {
    let mut desk = Desk::new();
    desk.say("Quero o motor e depois a tela");
    desk.answer(
        Lane::Talk,
        "Abri as duas.",
        json!([{"do": "open_task", "title": "Motor", "project": "p1", "items": ["Anda"]},
               {"do": "open_task", "title": "Tela", "project": "p1", "items": ["Mostra"],
                "after": ["Motor"]}]),
    );
    desk.starts("motor");
    let waits = desk.named("tela").waits.unwrap();
    assert_eq!(
        (waits.why, waits.tasks),
        (DuoWaitReason::After, vec!["motor".to_owned()])
    );
    desk.finishes("motor", "c1");
    desk.wait(5000);
    assert_eq!(desk.opens(), 0, "pronta ainda não é dentro da principal");
    desk.say("Como está?");
    let (_, asked) = desk.asked(Lane::Talk).unwrap();
    assert!(
        asked.contains("na fila, espera entrar na principal: motor"),
        "{asked}"
    );
    desk.act_on("motor", Move::Merged);
    assert_eq!(desk.opens(), 1);
}

#[test]
fn d31_a_dependencia_encerrada_avisa_e_tentar_de_novo_comeca() {
    let mut desk = Desk::new();
    desk.open_after("Motor", &[]);
    desk.starts("motor");
    desk.open_after("Tela", &["motor"]);
    desk.act_on("motor", Move::Drop);
    let task = desk.named("tela");
    assert_eq!(task.state, DuoTaskState::Blocked);
    assert!(task.notice.unwrap().contains("\"Motor\""));
    desk.act_on("tela", Move::Retry);
    assert_eq!(desk.opens(), 1);

    // Nome que não existe não abre nada fora de ordem.
    desk.open_after("Outra", &["fantasma"]);
    assert!(desk.last_line().contains("não achei a tarefa \"fantasma\""));
    assert_eq!(desk.duo().tasks.len(), 2);
}

#[test]
fn d2_duas_bancadas_recebem_decisao_ao_mesmo_tempo() {
    let mut desk = Desk::new();
    desk.open_after("Um", &[]);
    desk.open_after("Dois", &[]);
    for task in ["um", "dois"] {
        desk.bench();
        desk.letter_of(task, Role::Maestro);
        desk.report_of(task, MAESTRO, Report::Items(vec![]));
    }
    let work = |o: &&Order| {
        matches!(
            o,
            Order::Ask {
                lane: Lane::Work,
                ..
            }
        )
    };
    assert_eq!(desk.orders.iter().filter(work).count(), 2);

    // Com duas andando, o recado tem de dizer para qual.
    desk.say("Manda mais rápido");
    desk.answer(Lane::Talk, "", json!([{"do": "tell", "text": "Rápido"}]));
    assert!(desk.last_line().contains("faltou dizer qual"));
}

#[test]
fn d32_a_que_ficou_traz_o_que_entrou_e_pede_outro_sim() {
    let mut desk = Desk::new();
    for (title, task) in [("Um", "um"), ("Dois", "dois")] {
        desk.open_after(title, &[]);
        desk.starts(task);
        desk.finishes(task, "c1");
    }
    assert_eq!(desk.duo().waiting, 2);
    desk.act_on("um", Move::Merged);
    assert!(desk.duo().lines.iter().any(|l| l.text.contains("\"Dois\"")));
    let task = desk.named("dois");
    assert_eq!((task.state, task.updating), (DuoTaskState::Fixing, true));
    assert!(desk.letter_of("dois", Role::Maestro).contains("merge main"));
    assert!(desk.office.mergeable(&id("egeon"), &id("dois")).is_err());
    desk.delivers("dois", "c2");
    let task = desk.named("dois");
    assert_eq!((task.state, task.updating), (DuoTaskState::Checking, true));
    desk.passes("dois");
    let task = desk.named("dois");
    assert_eq!((task.state, task.updating), (DuoTaskState::Ready, false));
    let (_, commit, _) = desk.office.mergeable(&id("egeon"), &id("dois")).unwrap();
    assert_eq!(commit, "c2");
}

/// O que a revisora leu não tem o que entrou: aceitar não basta.
#[test]
fn d32_o_que_entra_durante_a_conferencia_tambem_volta() {
    let mut desk = Desk::new();
    for (title, task) in [("Um", "um"), ("Dois", "dois")] {
        desk.open_after(title, &[]);
        desk.starts(task);
    }
    desk.finishes("um", "c1");
    desk.delivers("dois", "c1");
    desk.act_on("um", Move::Merged);
    assert_eq!(desk.named("dois").state, DuoTaskState::Checking);
    desk.passes("dois");
    desk.wait(1000);
    let task = desk.named("dois");
    assert_eq!((task.state, task.updating), (DuoTaskState::Fixing, true));
    assert!(desk.letter_of("dois", Role::Maestro).contains("merge main"));
}

#[test]
fn d32_a_base_que_andou_por_fora_volta_no_seu_sim() {
    let mut desk = Desk::ready();
    let behind = Refused::Behind {
        base: "main".into(),
        conflicts: Some("a.rs".into()),
    };
    desk.office
        .merge_failed(&id("egeon"), &id("chat-rapido"), behind, desk.now);
    desk.collect();
    assert!(desk.last_line().contains("main andou") && desk.last_line().contains("a.rs"));
    assert!(desk.task().updating);
}

#[test]
fn d33_o_rosto_mostra_a_que_mais_precisa_de_voce() {
    let mut desk = Desk::new();
    for (title, task) in [("Um", "um"), ("Dois", "dois"), ("Tres", "tres")] {
        desk.open_after(title, &[]);
        desk.starts(task);
    }
    assert_eq!(desk.duo().mood, DuoMood::Following);
    desk.finishes("um", "c1");
    let duo = desk.duo();
    assert_eq!(
        (duo.mood, duo.about.as_deref()),
        (DuoMood::Delivered, Some("um"))
    );
    let bench = desk.named("dois").workbench.unwrap();
    desk.world.benches.remove(&bench);
    desk.wait(1000);
    let duo = desk.duo();
    assert_eq!(
        (duo.mood, duo.about.as_deref()),
        (DuoMood::Stuck, Some("dois"))
    );
}

/// Dois Duos na mesma mesa: cada um com os projetos, a fila e as tarefas dele.
#[test]
fn d45_dois_duos_nao_dividem_projeto_nem_vaga() {
    let mut desk = Desk::new();
    let line = |id: &str, space: &str| ProjectLine {
        id: id.into(),
        name: id.into(),
        space: space.into(),
        space_id: space.into(),
    };
    let duos = |desk: &Desk| view::state(&desk.office).duos;
    desk.office
        .set_projects(vec![line("p1", "s1"), line("p2", "s1"), line("p9", "s2")]);
    let mut clarinha = Profile {
        id: id("clarinha"),
        name: "Clarinha".into(),
        face: "unicornio".into(),
        projects: vec!["p1".into(), "p2".into()],
        workspaces: Some(vec![]),
        config: None,
        model: None,
        effort: None,
        voice: None,
        held: false,
        limit: 1,
        routine_model: None,
        maestro_model: None,
        tone: DuoTone::Direct,
    };
    let taken = desk.office.taken_by_other(&clarinha).unwrap();
    assert_eq!(
        (taken.0.id.as_str(), taken.1.name.as_str()),
        ("p1", "Egeon")
    );
    clarinha.projects = vec!["p2".into()];
    assert!(desk.office.taken_by_other(&clarinha).is_none());
    desk.office.born(clarinha, "Oi.", 1);

    // O primeiro fica com o resto do workspace, e com o que entrar depois.
    let mut egeon = desk.office.duos()[0].profile.clone();
    egeon.workspaces = Some(vec!["s1".into()]);
    desk.office.edit(egeon).unwrap();
    desk.office.set_projects(vec![
        line("p1", "s1"),
        line("p2", "s1"),
        line("p3", "s1"),
        line("p9", "s2"),
    ]);
    assert_eq!(duos(&desk)[0].profile.projects, ["p1", "p3"]);
    assert_eq!(duos(&desk)[1].profile.projects, ["p2"]);

    // A mesma tarefa nos dois tem nomes diferentes: a branch sai do nome.
    let task = |desk: &mut Desk, duo: &str, project: &str| {
        desk.office.say(&id(duo), "Quero busca", desk.now).unwrap();
        desk.collect();
        desk.answer(
            Lane::Talk,
            "Vou abrir.",
            json!([{"do": "open_task", "title": "Busca", "project": project, "items": ["Acha"]}]),
        );
    };
    task(&mut desk, "egeon", "p1");
    task(&mut desk, "clarinha", "p2");
    desk.wait(5000);
    let names: Vec<String> = duos(&desk).iter().map(|d| d.tasks[0].id.clone()).collect();
    assert_eq!(names, ["busca", "busca-2"]);
    assert!(duos(&desk).iter().all(|d| d.tasks[0].waits.is_none()));

    // Sai um, e os projetos dele voltam para quem tem o workspace.
    desk.office.remove(&id("clarinha"), desk.now).unwrap();
    assert_eq!(duos(&desk)[0].profile.projects, ["p1", "p2", "p3"]);
}
