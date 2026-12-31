//! Pergunta aberta a você: a fila do terminal espera a resposta, senão a
//! primeira mensagem digitada vira a resposta da pergunta.

use super::*;

/// O que saiu para o pty de `address` nos tiques de `from` a `to`, de 250 em
/// 250 ms.
fn ticks(d: &mut Dispatcher, w: &World, address: &str, from: u64, to: u64) -> String {
    (from..to)
        .step_by(250)
        .flat_map(|ms| writes(&d.tick(at(ms), w), address))
        .collect()
}

fn turn_starts(d: &mut Dispatcher, w: &World, address: &str, ms: u64) {
    hook(
        d,
        address,
        HookEvent::Prompt,
        None,
        StopReport::default(),
        None,
        at(ms),
        w,
    );
}

fn linked() -> World {
    World {
        edges: both("a", "b", None),
        ..World::default()
    }
}

/// O AskUserQuestion no meio do turno: o `egeon send` do vizinho fica na
/// fila, nem tecla nem Enter seus soltam (pode ser a segunda pergunta), e a
/// resposta pelo chat drena.
#[test]
fn open_dialog_holds_the_peer_until_you_answer() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    turn_starts(&mut d, &w, "deck/b", 5_000);
    d.dialog_opened("deck/b", true);
    hook(
        &mut d,
        "deck/b",
        HookEvent::Ask,
        None,
        StopReport::default(),
        None,
        at(5_500),
        &w,
    );
    let ok = d
        .dispatch(&to("deck/b", "revisei"), Some("deck/a"), &w)
        .unwrap();
    assert_eq!(
        ok,
        "enfileirado para deck/b; 1 na fila; envio 1/∞; esperando a pergunta aberta"
    );

    assert_eq!(ticks(&mut d, &w, "deck/b", 6_000, 12_000), "");
    let b = d.target("deck/b").unwrap();
    assert!(b.question_open());
    assert_eq!(
        *b.activity(),
        Activity::Asking,
        "a fila não vira trabalhando"
    );

    d.user_typed("deck/b", Keystroke::Typing, at(12_100));
    d.user_typed("deck/b", Keystroke::Submit, at(12_200));
    assert_eq!(ticks(&mut d, &w, "deck/b", 12_300, 15_000), "");

    d.permission_answered("deck/b", at(15_100));
    let sent = ticks(&mut d, &w, "deck/b", 15_250, 18_000);
    assert!(sent.contains("revisei"), "{sent}");
}

/// O `[[ED:ask]]` no fim do turno, com o prompt livre: o vizinho espera
/// mesmo assim — você precisa responder primeiro. O que você manda pelo chat
/// passa na frente, e o `prompt` dele solta a fila.
#[test]
fn closing_ask_holds_the_peer_and_your_chat_goes_first() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    turn_starts(&mut d, &w, "deck/b", 5_000);
    hook(
        &mut d,
        "deck/b",
        HookEvent::Stop,
        None,
        stop_with("qual das duas?\n[[ED:ask]]"),
        None,
        at(5_500),
        &w,
    );
    d.dispatch(&to("deck/b", "do vizinho"), Some("deck/a"), &w)
        .unwrap();
    assert_eq!(ticks(&mut d, &w, "deck/b", 6_000, 9_000), "");

    d.dispatch(&to("deck/b", "a segunda"), None, &w).unwrap();
    let sent = ticks(&mut d, &w, "deck/b", 9_000, 12_000);
    assert!(sent.contains("a segunda"), "{sent}");
    assert!(!sent.contains("do vizinho"), "{sent}");

    turn_starts(&mut d, &w, "deck/b", 12_100);
    let sent = ticks(&mut d, &w, "deck/b", 12_250, 15_000);
    assert!(sent.contains("do vizinho"), "{sent}");
}

/// Na bancada de um Duo, o `[[ED:ask]]` pergunta a ele: o recado dele é a
/// resposta. Diante do diálogo do CLI ele espera, senão o texto escolheria uma
/// opção.
#[test]
fn the_duo_answers_the_written_ask_and_waits_for_the_dialog() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/b");
    turn_starts(&mut d, &w, "deck/b", 5_000);
    hook(
        &mut d,
        "deck/b",
        HookEvent::Stop,
        None,
        stop_with("posso começar?\n[[ED:ask]]"),
        None,
        at(5_500),
        &w,
    );
    assert!(d.target("deck/b").unwrap().question_open());
    d.enqueue("deck/b", "aviso do app".into());
    assert!(d.enqueue_from_duo("deck/b", "Lista aprovada".into()));
    let sent = ticks(&mut d, &w, "deck/b", 6_000, 9_000);
    assert!(sent.contains("Lista aprovada"), "{sent}");
    assert!(!sent.contains("aviso do app"), "{sent}");

    turn_starts(&mut d, &w, "deck/b", 9_100);
    d.dialog_opened("deck/b", false);
    assert!(d.enqueue_from_duo("deck/b", "Mais rápido".into()));
    let sent = ticks(&mut d, &w, "deck/b", 9_250, 12_000);
    assert!(!sent.contains("Mais rápido"), "{sent}");
}

/// Quem trabalha para outro agente e fecha com `[[ED:ask]]` pergunta a ELE
/// (decisão 61): a volta dele é a resposta, e não espera.
#[test]
fn ask_while_working_for_a_peer_takes_the_peer_reply() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    d.dispatch(&to("deck/b", "revisa"), Some("deck/a"), &w)
        .unwrap();
    assert!(ticks(&mut d, &w, "deck/b", 5_000, 8_000).contains("revisa"));
    turn_starts(&mut d, &w, "deck/b", 8_100);
    hook(
        &mut d,
        "deck/b",
        HookEvent::Stop,
        None,
        stop_with("qual arquivo?\n[[ED:ask]]"),
        None,
        at(8_500),
        &w,
    );
    assert_eq!(*d.target("deck/b").unwrap().activity(), Activity::Asking);
    assert!(!d.target("deck/b").unwrap().question_open());

    d.dispatch(&to("deck/b", "o target.rs"), Some("deck/a"), &w)
        .unwrap();
    assert!(ticks(&mut d, &w, "deck/b", 9_000, 12_000).contains("o target.rs"));
}

/// A `ask_question` do agy (`asked` no Stop) é sua, como o AskUserQuestion:
/// segura a fila mesmo com ele trabalhando para outro agente.
#[test]
fn agy_question_holds_even_while_working_for_a_peer() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    d.dispatch(&to("deck/b", "revisa"), Some("deck/a"), &w)
        .unwrap();
    assert!(ticks(&mut d, &w, "deck/b", 5_000, 8_000).contains("revisa"));
    turn_starts(&mut d, &w, "deck/b", 8_100);
    hook(
        &mut d,
        "deck/b",
        HookEvent::Stop,
        None,
        StopReport {
            asked: true,
            ..StopReport::default()
        },
        None,
        at(8_500),
        &w,
    );
    assert!(d.target("deck/b").unwrap().question_open());
    d.dispatch(&to("deck/b", "e aí?"), Some("deck/a"), &w)
        .unwrap();
    assert_eq!(ticks(&mut d, &w, "deck/b", 9_000, 12_000), "");

    // O agy caiu com a pergunta aberta: ela some junto com o pedido.
    d.session_ended("deck/b");
    assert!(!d.target("deck/b").unwrap().question_open());
}

/// O diálogo de permissão (`PermissionRequest`) prende até quem trabalha
/// para outro agente — o que se digita cai nele —, e o item da fila de
/// prompts espera como o de agente: foi anotado antes, não é a resposta.
#[test]
fn permission_dialog_holds_the_prompt_queue_too() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    d.dispatch(&to("deck/b", "revisa"), Some("deck/a"), &w)
        .unwrap();
    assert!(ticks(&mut d, &w, "deck/b", 5_000, 8_000).contains("revisa"));
    turn_starts(&mut d, &w, "deck/b", 8_100);
    d.dialog_opened("deck/b", false);

    d.dispatch_queued(&to("deck/b", "próximo da fila"), &w)
        .unwrap();
    d.dispatch(&to("deck/b", "mais um"), Some("deck/a"), &w)
        .unwrap();
    assert_eq!(ticks(&mut d, &w, "deck/b", 8_500, 12_000), "");

    d.permission_answered("deck/b", at(12_100));
    let sent = ticks(&mut d, &w, "deck/b", 12_250, 15_000);
    assert!(sent.contains("próximo da fila"), "{sent}");
}

/// Sem gancho, a pergunta nova na tela prende e o seu Enter solta. O
/// `[[ED:ask]]` que a conversa retomada redesenha no arranque não prende: o
/// papel do terminal entra.
#[test]
fn without_hooks_a_new_ask_holds_and_your_enter_releases() {
    let mut d = Dispatcher::new();
    d.register("deck/x", agent(), false, t0());
    // Olhando o terminal: o foco pula a leitura da tela do aviso, não a da
    // pergunta.
    let mut w = World {
        focused: Some("deck/x".into()),
        ..World::default()
    };
    w.screens
        .insert("deck/x".into(), vec!["velho".into(), "[[ED:ask]]".into()]);
    d.output("deck/x", at(100), &w);
    d.tick(at(5_000), &w);
    assert!(!d.target("deck/x").unwrap().question_open());
    d.enqueue("deck/x", "papel".into());
    assert!(ticks(&mut d, &w, "deck/x", 5_250, 8_000).contains("papel"));

    for ms in (8_000..10_000).step_by(100) {
        d.output("deck/x", at(ms), &w);
    }
    w.screens
        .insert("deck/x".into(), vec!["qual?".into(), "[[ED:ask]]".into()]);
    d.tick(at(12_000), &w);
    assert!(d.target("deck/x").unwrap().question_open());

    d.enqueue("deck/x", "aviso do app".into());
    assert_eq!(ticks(&mut d, &w, "deck/x", 12_250, 15_000), "");
    d.user_typed("deck/x", Keystroke::Submit, at(15_100));
    assert!(ticks(&mut d, &w, "deck/x", 15_250, 18_000).contains("aviso do app"));
}

/// Com gancho, o Esc fecha o diálogo e o Claude interrompe o turno sem `Stop`
/// nem `prompt`: a fila não pode esperar o próximo prompt seu. O Enter fecha
/// a permissão de um passo.
#[test]
fn with_hooks_escape_and_the_one_step_enter_release() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    turn_starts(&mut d, &w, "deck/b", 5_000);
    d.dialog_opened("deck/b", true);
    d.dispatch(&to("deck/b", "primeira"), Some("deck/a"), &w)
        .unwrap();
    d.user_typed("deck/b", Keystroke::Cancel, at(5_500));
    assert!(ticks(&mut d, &w, "deck/b", 6_000, 9_000).contains("primeira"));

    turn_starts(&mut d, &w, "deck/b", 9_100);
    d.dialog_opened("deck/b", false);
    d.dispatch(&to("deck/b", "segunda"), Some("deck/a"), &w)
        .unwrap();
    assert_eq!(ticks(&mut d, &w, "deck/b", 9_250, 11_000), "");
    d.user_typed("deck/b", Keystroke::Submit, at(11_100));
    assert!(ticks(&mut d, &w, "deck/b", 11_250, 14_000).contains("segunda"));

    // O menu de permissão escolhe pelo número, sem Enter: o "3. No" responde.
    turn_starts(&mut d, &w, "deck/b", 14_100);
    d.dialog_opened("deck/b", false);
    d.dispatch(&to("deck/b", "terceira"), Some("deck/a"), &w)
        .unwrap();
    d.user_typed("deck/b", Keystroke::of_text("x"), at(14_200));
    assert_eq!(ticks(&mut d, &w, "deck/b", 14_250, 16_000), "");
    d.user_typed("deck/b", Keystroke::of_text("3"), at(16_100));
    assert!(ticks(&mut d, &w, "deck/b", 16_250, 19_000).contains("terceira"));
}

/// No AskUserQuestion o número só marca a opção: pode haver outra pergunta.
#[test]
fn digit_does_not_close_the_ask_user_question() {
    let mut d = bench(&["a", "b"]);
    let w = linked();
    boot(&mut d, &w, "deck/a");
    boot(&mut d, &w, "deck/b");
    turn_starts(&mut d, &w, "deck/b", 5_000);
    d.dialog_opened("deck/b", true);
    d.user_typed("deck/b", Keystroke::of_text("1"), at(5_100));
    assert!(d.target("deck/b").unwrap().question_open());
}

/// Sem gancho e com você olhando o terminal: a pergunta abre mesmo assim —
/// a mensagem do vizinho cairia no diálogo na sua frente —, e o diálogo que
/// continua na tela depois do seu Enter (a segunda pergunta) segue prendendo:
/// só sair da tela solta.
#[test]
fn without_hooks_the_focused_dialog_holds_and_reopens() {
    let mut profile = TargetProfile::new("Codex");
    profile.attention.marker = None;
    profile.attention.patterns = vec!["allow command\\?".into()];
    let mut d = Dispatcher::new();
    d.register("deck/x", Some(profile), false, t0());
    let mut w = World {
        focused: Some("deck/x".into()),
        ..World::default()
    };
    d.output("deck/x", at(100), &w);
    d.tick(at(5_000), &w);
    for ms in (5_000..7_000).step_by(100) {
        d.output("deck/x", at(ms), &w);
    }
    w.screens.insert(
        "deck/x".into(),
        vec!["Allow command?".into(), "> Yes".into()],
    );
    d.tick(at(9_000), &w);
    assert!(d.target("deck/x").unwrap().question_open());

    d.enqueue("deck/x", "aviso do app".into());
    assert_eq!(ticks(&mut d, &w, "deck/x", 9_250, 12_000), "");
    d.user_typed("deck/x", Keystroke::Submit, at(12_100));
    assert_eq!(
        ticks(&mut d, &w, "deck/x", 12_250, 15_000),
        "",
        "o diálogo seguiu na tela: a segunda pergunta"
    );
    // A tela só muda com byte novo do pty.
    w.screens.insert("deck/x".into(), vec!["rodando…".into()]);
    d.output("deck/x", at(15_000), &w);
    assert!(ticks(&mut d, &w, "deck/x", 15_250, 18_000).contains("aviso do app"));
}
