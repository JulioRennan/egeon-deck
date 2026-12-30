use std::time::{Duration, SystemTime};

use crate::features::agent::model::AgentProfile;
use crate::features::dispatch::failure::ApiFailure;
use crate::features::dispatch::marker::HookEvent;
use crate::features::dispatch::unfinished::Unfinished;
use crate::features::dispatch::{Hook, Keystroke};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::WorkbenchConfig;
use crate::ports::pty::PtyExit;
use crate::runtime::actor::processes_commands::support::Rig;
use crate::runtime::org::screen_id;

/// A bancada "deck" com o agente `a`, que guarda conversa, de pé.
fn deck() -> (Rig, String) {
    let mut rig = Rig::new();
    let mut a = NodeConfig::new(NodeKind::Agent, "a");
    a.agent = Some("fake".into());
    a.conversation_id = Some("c1".into());
    let bench = WorkbenchConfig::new("deck", rig.dir.path().to_string_lossy(), vec![a]);
    let id = bench.id.clone();
    rig.actor.org.state.workbenches.push(bench);
    let mut profile = AgentProfile::new("Fake", &["/bin/sh"]);
    let line = || Some(vec!["-c".into(), "sleep 30 # {sessionId}".into()]);
    profile.resume = line();
    profile.new_session = line();
    rig.actor.org.profiles.insert("fake".into(), profile);
    rig.actor.open_terminals(&id);
    tick(&mut rig);
    (rig, id)
}

fn tick(rig: &mut Rig) {
    rig.actor.dispatch_tick(SystemTime::now());
    rig.actor.track_unfinished();
}

fn hook(rig: &mut Rig, event: HookEvent) {
    rig.actor.dispatch_hook("deck/a", Hook::new(event));
    rig.actor.track_unfinished();
}

fn open(rig: &mut Rig, id: &str) -> Option<Unfinished> {
    // Do disco, como quem abre o app.
    rig.actor.unfinished = None;
    rig.actor.unfinished().get(id, "a").map(|w| w.kind)
}

/// O app fecha com tudo o que estava na memória e abre de novo, com a bancada
/// fora da tela.
fn reopen(rig: &mut Rig, id: &str, now: SystemTime) {
    rig.actor.flush_clocks();
    let _ = rig.actor.close(&screen_id(id, "a").unwrap());
    rig.actor.org.live.remove(id);
    rig.actor.dispatch = Default::default();
    rig.actor.node.clocks = None;
    rig.actor.unfinished = None;
    rig.actor.open_interrupted(now);
    tick(rig);
}

fn pending(rig: &Rig) -> usize {
    rig.actor
        .dispatch
        .coordination
        .dispatcher
        .target("deck/a")
        .map_or(0, |t| t.pending())
}

/// A bancada trabalhou agora há pouco: é o que a deixa retomar.
fn worked(rig: &mut Rig, id: &str) {
    rig.actor.bench_moved(id);
}

#[tokio::test]
async fn turno_aberto_continua_quando_o_app_volta() {
    let (mut rig, id) = deck();
    assert_eq!(open(&mut rig, &id), None);
    hook(&mut rig, HookEvent::Prompt);
    assert_eq!(open(&mut rig, &id), Some(Unfinished::Turn));
    worked(&mut rig, &id);

    reopen(&mut rig, &id, SystemTime::now());
    assert!(
        rig.actor.org.live.contains(&id),
        "a bancada de trás abriu sozinha"
    );
    assert_eq!(pending(&rig), 1, "a ordem de continuar está na fila");
    assert_eq!(
        open(&mut rig, &id),
        Some(Unfinished::Turn),
        "cair de novo conta"
    );

    hook(&mut rig, HookEvent::Prompt);
    hook(&mut rig, HookEvent::Stop);
    tick(&mut rig);
    assert_eq!(open(&mut rig, &id), None, "fechou o turno");
}

#[tokio::test]
async fn quem_terminou_nao_e_chamado_nem_abre_bancada() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    hook(&mut rig, HookEvent::Stop);
    worked(&mut rig, &id);
    reopen(&mut rig, &id, SystemTime::now());
    assert!(!rig.actor.org.live.contains(&id));
    rig.actor.open_terminals(&id);
    tick(&mut rig);
    assert_eq!(pending(&rig), 0);
}

#[tokio::test]
async fn o_que_voce_parou_com_esc_nao_volta() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    let terminal = screen_id(&id, "a").unwrap();
    rig.actor.dispatch_user_typed(&terminal, Keystroke::Cancel);
    tick(&mut rig);
    assert_eq!(open(&mut rig, &id), None);
}

#[tokio::test]
async fn erro_da_api_esperando_a_hora_tambem_volta() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    let mut failure = Hook::new(HookEvent::Failure);
    failure.failure = Some(ApiFailure::new("rate_limit"));
    rig.actor.dispatch_hook("deck/a", failure);
    rig.actor.track_unfinished();
    assert_eq!(open(&mut rig, &id), Some(Unfinished::Retry));
    worked(&mut rig, &id);
    reopen(&mut rig, &id, SystemTime::now());
    assert_eq!(pending(&rig), 1);
}

#[tokio::test]
async fn conversa_limpa_nao_retoma() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    worked(&mut rig, &id);
    rig.actor.org.state.workbenches[0].nodes[0].conversation_id = Some("c2".into());
    reopen(&mut rig, &id, SystemTime::now());
    assert!(!rig.actor.org.live.contains(&id));
    assert_eq!(open(&mut rig, &id), None);
}

#[tokio::test]
async fn trabalho_de_dias_atras_nao_retoma() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    worked(&mut rig, &id);
    let later = SystemTime::now() + Duration::from_secs(3 * 24 * 60 * 60);
    reopen(&mut rig, &id, later);
    assert!(!rig.actor.org.live.contains(&id));
    assert_eq!(open(&mut rig, &id), None);
}

#[tokio::test]
async fn retomada_que_sempre_cai_desiste() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    worked(&mut rig, &id);
    for _ in 0..3 {
        reopen(&mut rig, &id, SystemTime::now());
        assert_eq!(pending(&rig), 1);
        hook(&mut rig, HookEvent::Prompt);
    }
    reopen(&mut rig, &id, SystemTime::now());
    assert_eq!(pending(&rig), 0);
    assert_eq!(open(&mut rig, &id), None);
}

fn up(rig: &Rig, id: &str) -> bool {
    let terminal = screen_id(id, "a").unwrap();
    rig.actor.nodes[&terminal].session.is_some()
}

/// O processo do agente sai com o app aberto.
fn leave(rig: &mut Rig, id: &str, exit: PtyExit) {
    let terminal = screen_id(id, "a").unwrap();
    let generation = rig.actor.nodes[&terminal].generation;
    rig.actor.exited(terminal, generation, exit);
}

fn after(rig: &mut Rig, seconds: u64) {
    tick(rig);
    rig.actor
        .revive_due(SystemTime::now() + Duration::from_secs(seconds));
    tick(rig);
}

#[tokio::test]
async fn quem_cai_trabalhando_sobe_e_continua() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    leave(&mut rig, &id, PtyExit::Signal(11));
    after(&mut rig, 0);
    assert!(!up(&rig, &id), "espera um pouco antes");
    after(&mut rig, 3);
    assert!(up(&rig, &id));
    assert_eq!(pending(&rig), 1, "a ordem de continuar está na fila");
}

#[tokio::test]
async fn quem_cai_parado_ou_sai_limpo_fica_como_esta() {
    let (mut rig, id) = deck();
    leave(&mut rig, &id, PtyExit::Code(1));
    after(&mut rig, 60);
    assert!(!up(&rig, &id), "não havia trabalho aberto");

    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    leave(&mut rig, &id, PtyExit::Code(0));
    after(&mut rig, 60);
    assert!(!up(&rig, &id), "saída limpa é você fechando o CLI");
}

#[tokio::test]
async fn o_que_voce_encerrou_nao_sobe() {
    for first in [true, false] {
        let (mut rig, id) = deck();
        hook(&mut rig, HookEvent::Prompt);
        let ended = |rig: &mut Rig| {
            rig.actor
                .ended_by_you(vec!["deck/a".into()], SystemTime::now());
        };
        if first {
            ended(&mut rig);
        }
        leave(&mut rig, &id, PtyExit::Signal(15));
        if !first {
            ended(&mut rig);
        }
        after(&mut rig, 3);
        after(&mut rig, 60);
        assert!(!up(&rig, &id));
    }
}

#[tokio::test]
async fn queda_em_laco_espera_mais_e_desiste() {
    let (mut rig, id) = deck();
    hook(&mut rig, HookEvent::Prompt);
    for wait in [3, 9, 33] {
        leave(&mut rig, &id, PtyExit::Code(1));
        after(&mut rig, wait - 2);
        assert!(!up(&rig, &id), "ainda não passaram {wait}s");
        after(&mut rig, wait);
        assert!(up(&rig, &id));
        hook(&mut rig, HookEvent::Prompt);
    }
    leave(&mut rig, &id, PtyExit::Code(1));
    after(&mut rig, 600);
    assert!(!up(&rig, &id));
}
