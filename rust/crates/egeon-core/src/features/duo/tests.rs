//! Cada teste cita a regra de `docs/duo/maquina.md` que ele prende.

use super::book::{Book, Duo, Owner};
use super::error::DuoError;
use super::model::{
    Author, Delivery, DuoId, Item, Outcome, Profile, Proof, Review, Step, StepState, Task,
};
use super::step::{Effect, Event, STALL_MS};
use super::store::{DuoStore, LogEntry};
use super::task::{Progress, Status};
use crate::protocol::duo::DuoTone;

fn id(raw: &str) -> DuoId {
    DuoId::new(raw).unwrap()
}

fn step(name: &str, after: &[&str]) -> Step {
    Step::new(name, name, after, vec![Item::new("a", "A", Author::Duo)], 0)
}

fn task(steps: Vec<Step>) -> Task {
    Task::new(id("t-1"), "Título", "Pedido", steps, 0).unwrap()
}

fn profile(name: &str) -> Profile {
    Profile {
        id: id(name),
        name: name.to_owned(),
        face: String::new(),
        projects: vec![],
        workspaces: None,
        config: None,
        model: None,
        effort: None,
        voice: None,
        held: false,
        limit: 3,
        routine_model: None,
        maestro_model: None,
        tone: DuoTone::Direct,
    }
}

fn claim(item: &str) -> Event {
    Event::Claim {
        item: item.into(),
        how: None,
    }
}

fn verify(item: &str, commit: &str) -> Event {
    let proof = Proof {
        what: "teste".into(),
        commit: commit.into(),
    };
    Event::Verify {
        item: item.into(),
        proof,
    }
}

fn deliver(commit: &str) -> Event {
    Event::Deliver {
        delivery: Delivery {
            commit: commit.into(),
            authors: vec!["back".into()],
            touches_code: true,
            alters: false,
            files: 1,
            summary: None,
        },
        show: None,
    }
}

fn reviewed(by: &str, commit: &str) -> Event {
    Event::Reviewed(Review {
        by: by.into(),
        commit: commit.into(),
        approved: true,
        note: None,
    })
}

fn run(task: &mut Task, step: &str, events: Vec<Event>) -> Vec<Effect> {
    events
        .into_iter()
        .flat_map(|e| task.apply(step, e, 0).unwrap())
        .collect()
}

fn accept(task: &mut Task, step: &str) -> Vec<Effect> {
    task.start(step, &format!("bench-{step}"), 0).unwrap();
    run(
        task,
        step,
        vec![
            Event::ApproveList,
            claim("a"),
            deliver("c1"),
            verify("a", "c1"),
            reviewed("revisora", "c1"),
            Event::Accept,
        ],
    )
}

/// Uma tarefa de uma etapa, já em conferência no commit `c1`.
fn checking() -> Task {
    let mut t = task(vec![step("s", &[])]);
    t.start("s", "b", 0).unwrap();
    run(
        &mut t,
        "s",
        vec![Event::ApproveList, claim("a"), deliver("c1")],
    );
    t
}

fn state(task: &Task, name: &str) -> StepState {
    task.step(name).unwrap().state
}

#[test]
fn from_request_to_merge() {
    let mut t = task(vec![step("s", &[]), step("m", &["s"])]);
    assert_eq!(t.status(), Status::Listing);
    assert_eq!(accept(&mut t, "s"), {
        vec![
            Effect::StartWork { step: "s".into() },
            Effect::Check { step: "s".into() },
            Effect::Join { step: "s".into() },
        ]
    });
    assert_eq!(t.progress(), Progress { done: 1, total: 2 });
    assert_eq!(t.merged(5), Err(DuoError::NotReady));
    assert_eq!(accept(&mut t, "m").last(), Some(&Effect::AskMerge));
    assert_eq!(t.status(), Status::Ready);
    assert_eq!(t.ended_at(), None);
    t.merged(5).unwrap();
    assert_eq!(t.status(), Status::Closed(Outcome::Merged));
    assert_eq!(t.ended_at(), Some(5));
    assert_eq!(t.apply("s", Event::Retry, 0), Err(DuoError::Closed));
}

#[test]
fn plan_with_cycle_or_unknown_dependency_is_refused() {
    let plan = |steps| Task::new(id("t"), "", "", steps, 0).unwrap_err();
    assert_eq!(plan(vec![]), DuoError::NoSteps);
    assert_eq!(
        plan(vec![step("x", &[]), step("a", &["b"]), step("b", &["a"])]),
        DuoError::Cycle(vec!["a".into(), "b".into()])
    );
    assert!(matches!(
        plan(vec![step("a", &["z"])]),
        DuoError::UnknownDependency { .. }
    ));
}

#[test]
fn d1_every_active_state_ends_without_anyone_answering() {
    let mut listing = task(vec![step("s", &[])]);
    listing.start("s", "b", 0).unwrap();
    let mut working = listing.clone();
    run(&mut working, "s", vec![Event::ApproveList]);
    let mut fixing = checking();
    run(&mut fixing, "s", vec![Event::SendBack { why: "x".into() }]);
    for mut t in [listing, working, checking(), fixing] {
        assert!(state(&t, "s").is_active());
        let mut now = 0;
        for _ in 0..4 {
            now += STALL_MS;
            t.tick(now, 0);
        }
        assert_eq!(state(&t, "s"), StepState::Blocked);
        assert_eq!(t.status(), Status::Blocked);
    }
}

#[test]
fn d3_blocked_step_holds_only_its_dependents() {
    let mut t = task(vec![
        step("a", &[]),
        step("depende", &["a"]),
        step("solta", &[]),
    ]);
    t.start("a", "b", 0).unwrap();
    run(&mut t, "a", vec![Event::Block { why: "x".into() }]);
    let effects = t.tick(1, 0);
    assert!(effects.contains(&Effect::Ready {
        step: "solta".into()
    }));
    assert!(!effects.contains(&Effect::Ready {
        step: "depende".into()
    }));
    assert!(effects.contains(&Effect::Replan { step: "a".into() }));
    // O plano se refaz uma vez só.
    assert!(
        !t.tick(2, 0)
            .iter()
            .any(|e| matches!(e, Effect::Replan { .. }))
    );
}

#[test]
fn d4_interrupts_then_restarts_twice_then_blocks() {
    let mut t = task(vec![step("s", &[])]);
    t.start("s", "b", 0).unwrap();
    assert_eq!(t.tick(STALL_MS - 1, 0), vec![]);
    let s = || "s".to_owned();
    assert_eq!(t.tick(STALL_MS, 0), vec![Effect::Interrupt { step: s() }]);
    assert_eq!(t.tick(STALL_MS + 1, 0), vec![]);
    assert_eq!(t.tick(2 * STALL_MS, 0), vec![Effect::Restart { step: s() }]);
    assert_eq!(t.tick(3 * STALL_MS, 0), vec![Effect::Restart { step: s() }]);
    assert!(matches!(
        t.tick(4 * STALL_MS, 0).first(),
        Some(Effect::TellYou { .. })
    ));
}

#[test]
fn d6_time_asleep_or_out_of_plan_does_not_count() {
    let mut t = task(vec![step("s", &[])]);
    t.start("s", "b", 0).unwrap();
    assert_eq!(t.tick(10 * STALL_MS, 10 * STALL_MS), vec![]);
    assert_eq!(t.tick(11 * STALL_MS, 0).len(), 1);
}

#[test]
fn d7_a_long_step_that_advances_never_expires() {
    let mut t = task(vec![step("s", &[])]);
    t.start("s", "b", 0).unwrap();
    for n in 1..200 {
        let now = n * (STALL_MS - 1);
        assert_eq!(t.tick(now, 0), vec![]);
        t.apply("s", Event::Progress, now).unwrap();
    }
}

#[test]
fn d15_a_workbench_has_one_owner() {
    let duo = |name: &str| Duo {
        profile: profile(name),
        tasks: vec![task(vec![step("s", &[])])],
        routines: vec![],
        errands: vec![],
    };
    let mut book = Book {
        duos: vec![duo("egeon"), duo("agro")],
    };
    assert_eq!(book.owner("b"), Owner::You);
    book.start(&id("egeon"), &id("t-1"), "s", "b", 0).unwrap();
    assert_eq!(book.owner("b"), Owner::Duo(id("egeon")));
    let taken = Err(DuoError::WorkbenchTaken("s".into()));
    assert_eq!(book.start(&id("agro"), &id("t-1"), "s", "b", 0), taken);

    let t = &mut book.duos[0].tasks[0];
    let effects = t.apply("s", Event::TakeOver, 0).unwrap();
    assert_eq!(effects, vec![Effect::StopWriting { step: "s".into() }]);
    assert_eq!(t.status(), Status::WithYou);
    assert_eq!(t.tick(100 * STALL_MS, 0), vec![]);
    assert_eq!(book.owner("b"), Owner::You);
    assert_eq!(book.duos[0].working(), 0);
    // Assumida, ela ainda pode voltar: outro Duo não a pega.
    assert_eq!(book.start(&id("agro"), &id("t-1"), "s", "b", 0), taken);

    let t = &mut book.duos[0].tasks[0];
    t.apply("s", Event::HandBack, 0).unwrap();
    assert_eq!(state(t, "s"), StepState::Listing);
    assert_eq!(book.owner("b"), Owner::Duo(id("egeon")));
}

#[test]
fn finished_by_hand_goes_to_checking() {
    let mut t = task(vec![step("s", &[])]);
    t.start("s", "b", 0).unwrap();
    run(
        &mut t,
        "s",
        vec![Event::ApproveList, Event::TakeOver, Event::HandBackDone],
    );
    assert_eq!(state(&t, "s"), StepState::Checking);
    assert_eq!(t.apply("s", Event::Accept, 0), Err(DuoError::NoDelivery));
    run(
        &mut t,
        "s",
        vec![
            deliver("c9"),
            verify("a", "c9"),
            reviewed("revisora", "c9"),
            Event::Accept,
        ],
    );
    assert_eq!(state(&t, "s"), StepState::Accepted);
}

#[test]
fn d18_nothing_is_done_before_the_list_is_approved() {
    let mut t = task(vec![Step::new("s", "s", &[], vec![], 0)]);
    t.start("s", "b", 0).unwrap();
    let wrong = Err(DuoError::WrongState {
        from: StepState::Listing,
    });
    assert_eq!(t.apply("s", deliver("c"), 0), wrong);
    assert_eq!(
        t.apply("s", Event::ApproveList, 0),
        Err(DuoError::EmptyList)
    );
}

#[test]
fn d19_only_verified_items_count() {
    let mut t = checking();
    assert_eq!(t.progress(), Progress { done: 0, total: 1 });
    run(&mut t, "s", vec![verify("a", "c1")]);
    assert_eq!(t.progress(), Progress { done: 1, total: 1 });
}

#[test]
fn proof_of_an_old_commit_does_not_accept_the_new_delivery() {
    let mut t = checking();
    run(
        &mut t,
        "s",
        vec![
            verify("a", "c1"),
            reviewed("revisora", "c1"),
            Event::SendBack { why: "x".into() },
            deliver("c2"),
        ],
    );
    let unproven = Err(DuoError::Unproven(vec!["a".into()]));
    assert_eq!(t.apply("s", Event::Accept, 0), unproven);
    run(&mut t, "s", vec![verify("a", "c2")]);
    assert_eq!(t.apply("s", Event::Accept, 0), Err(DuoError::NotReviewed));
}

#[test]
fn d20_and_d21_maestro_adds_but_does_not_remove_what_the_duo_wrote() {
    let mut t = task(vec![step("s", &[])]);
    t.start("s", "b", 0).unwrap();
    let propose = |id: &str| Event::Propose {
        items: vec![(id.into(), "Migrar".into())],
        by: Author::Maestro,
        note: Some("entrou na revisão".into()),
    };
    let remove = |item: &str| Event::Remove {
        item: item.into(),
        by: Author::Maestro,
        why: "não precisa".into(),
    };
    run(&mut t, "s", vec![propose("m")]);
    assert_eq!(
        t.apply("s", propose("a"), 0),
        Err(DuoError::DuplicateItem("a".into()))
    );
    assert_eq!(t.apply("s", remove("a"), 0), Err(DuoError::NotYourItem));
    assert_eq!(t.progress().total, 2);
    run(&mut t, "s", vec![remove("m")]);
    assert_eq!(t.progress().total, 1);
    let item = &t.step("s").unwrap().items[1];
    assert_eq!(item.note.as_deref(), Some("não precisa"));
}

#[test]
fn d22_who_wrote_does_not_review() {
    let mut t = checking();
    run(&mut t, "s", vec![verify("a", "c1")]);
    assert_eq!(t.apply("s", Event::Accept, 0), Err(DuoError::NotReviewed));
    assert_eq!(
        t.apply("s", reviewed("back", "c1"), 0),
        Err(DuoError::ReviewerIsAuthor("back".into()))
    );
}

#[test]
fn three_rounds_the_last_with_another_agent_then_blocked() {
    let mut t = checking();
    for round in 1..=3 {
        let effects = run(&mut t, "s", vec![Event::SendBack { why: "x".into() }]);
        assert_eq!(
            effects,
            vec![Effect::Correct {
                step: "s".into(),
                why: "x".into(),
                other_agent: round == 3,
            }]
        );
        run(&mut t, "s", vec![deliver("c")]);
    }
    run(&mut t, "s", vec![Event::SendBack { why: "x".into() }]);
    assert_eq!(state(&t, "s"), StepState::Blocked);
    run(&mut t, "s", vec![Event::Retry]);
    assert_eq!(t.tick(1, 0)[0], Effect::Ready { step: "s".into() });
}

#[test]
fn a_task_waiting_for_you_lets_the_next_one_run() {
    let mut first = checking();
    run(&mut first, "s", vec![Event::Block { why: "x".into() }]);
    let mut second = task(vec![step("s", &[])]);
    second.id = id("t-2");
    let mut duo = Duo {
        profile: profile("egeon"),
        tasks: vec![first, second],
        routines: vec![],
        errands: vec![],
    };
    duo.profile.limit = 1;
    assert_eq!(duo.wait_of(&duo.tasks[1]), None);
}

#[test]
fn d5_everything_comes_back_from_disk() {
    let dir = tempfile::tempdir().unwrap();
    let store = DuoStore::new(dir.path());
    let duo = Duo {
        profile: profile("egeon"),
        tasks: vec![checking()],
        routines: vec![],
        errands: vec![],
    };
    store.save_profile(&duo.profile).unwrap();
    store.save_task(&duo.profile.id, &duo.tasks[0]).unwrap();
    let loaded = store.load();
    assert_eq!(loaded.book.duos, vec![duo]);
    assert!(loaded.broken.is_empty());
}

#[test]
fn a_broken_file_is_set_aside_with_what_it_had() {
    let dir = tempfile::tempdir().unwrap();
    let store = DuoStore::new(dir.path());
    store.save_profile(&profile("egeon")).unwrap();
    store.save_task(&id("egeon"), &checking()).unwrap();
    let file = dir.path().join("duos/egeon/trabalhos/t-9.json");
    std::fs::write(&file, "{ cortado").unwrap();
    let loaded = store.load();
    assert_eq!(loaded.book.duos[0].tasks.len(), 1);
    let aside = file.with_extension("json.quebrado");
    assert_eq!(loaded.broken, vec![aside.clone()]);
    assert_eq!(std::fs::read_to_string(aside).unwrap(), "{ cortado");
    assert!(!file.exists());
}

#[test]
fn the_log_survives_a_line_cut_by_a_crash() {
    let dir = tempfile::tempdir().unwrap();
    let store = DuoStore::new(dir.path());
    let entry = |at| LogEntry {
        at,
        text: "algo".into(),
        task: None,
        step: None,
    };
    let duo = id("egeon");
    store.log(&duo, &entry(1)).unwrap();
    let file = dir.path().join("duos/egeon/registro.jsonl");
    let mut text = std::fs::read_to_string(&file).unwrap();
    text.push_str("{\"at\":2,\"te");
    std::fs::write(&file, text).unwrap();
    store.log(&duo, &entry(3)).unwrap();
    assert_eq!(store.recent_log(&duo, 10), vec![entry(1), entry(3)]);
    assert_eq!(store.recent_log(&duo, 1), vec![entry(3)]);
}

#[test]
fn ids_never_leave_the_folder() {
    for raw in ["", "../x", "a/b", "A", "-a", "a b"] {
        assert!(DuoId::new(raw).is_err(), "{raw:?}");
    }
    assert!(serde_json::from_str::<DuoId>("\"../x\"").is_err());
}
