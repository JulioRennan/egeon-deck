//! O caminho inteiro, com um modelo de mentira: cada teste cita a regra de
//! `docs/duo/maquina.md` que ele prende.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Value, json};

use super::bench::{MAESTRO, REVIEWER};
use super::book::Book;
use super::decider::ProjectLine;
use super::git::{Inspection, Refused};
use super::look::{Agent, Bench};
use super::model::{Cast, DuoId, Place, Profile, Role, Site};
use super::office::{
    Ask, Lane, MAX_NUDGES, Move, Office, Order, Report, RoutineMove, World, Write, slug,
};
use super::routine::{OnFind, RETRY_MS, RoutineForm, Source, When};
use super::view;
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoCardKind, DuoMood, DuoTask, DuoTaskState, DuoTone, DuoView};

pub(super) const MINUTE: u64 = 60 * 1000;

pub(super) fn id(raw: &str) -> DuoId {
    DuoId::new(raw).unwrap()
}

/// O Duo com o que o runtime faria, guardado para conferir.
pub(super) struct Desk {
    pub(super) office: Office,
    pub(super) world: World,
    pub(super) now: u64,
    pub(super) orders: Vec<Order>,
}

impl Desk {
    pub(super) fn new() -> Self {
        let mut office = Office::load(Book::default(), BTreeMap::new());
        office.set_projects(vec![ProjectLine {
            id: "p1".into(),
            name: "Egeon".into(),
            space: "Jotabyte".into(),
            space_id: "s1".into(),
        }]);
        let profile = Profile {
            id: id("egeon"),
            name: "Egeon".into(),
            face: "dragao".into(),
            projects: vec!["p1".into()],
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
        };
        office.born(profile, "Oi, sou o Egeon.", 1);
        let mut desk = Desk {
            office,
            world: World::default(),
            now: 1,
            orders: vec![],
        };
        desk.collect();
        desk
    }

    pub(super) fn collect(&mut self) {
        self.orders.extend(self.office.take());
    }

    pub(super) fn duo(&self) -> DuoView {
        view::state(&self.office).duos.remove(0)
    }

    pub(super) fn task(&self) -> DuoTask {
        self.duo().tasks.remove(0)
    }

    pub(super) fn last_line(&self) -> String {
        self.duo().lines.last().unwrap().text.clone()
    }

    pub(super) fn limit(&mut self, limit: u32) {
        let mut profile = self.office.duos()[0].profile.clone();
        profile.limit = limit;
        self.office.edit(profile).unwrap();
        self.collect();
    }

    pub(super) fn say(&mut self, text: &str) {
        self.office.say(&id("egeon"), text, self.now).unwrap();
        self.collect();
    }

    /// Um tique por segundo, como o relógio do core, durante `ms`.
    pub(super) fn wait(&mut self, ms: u64) {
        for _ in 0..(ms / 1000).max(1) {
            self.now += 1000;
            self.office.tick(self.now, &self.world);
            self.collect();
        }
    }

    /// O pedido ao modelo que está sem resposta nesta raia.
    pub(super) fn asked(&self, wanted: Lane) -> Option<(u64, String)> {
        self.orders.iter().rev().find_map(|o| match o {
            Order::Ask {
                call,
                lane,
                request,
                ..
            } if *lane == wanted => {
                Some((*call, format!("{}\n{}", request.system, request.context)))
            }
            _ => None,
        })
    }

    pub(super) fn answer(&mut self, lane: Lane, reply: &str, actions: Value) {
        let (call, _) = self.asked(lane).expect("ninguém perguntou ao modelo");
        self.orders
            .retain(|o| !matches!(o, Order::Ask { call: c, .. } if *c == call));
        let out = json!({"is_error": false, "structured_output": {
            "reply": reply, "actions": actions}});
        self.office.answered(call, Ok(out.to_string()), self.now);
        self.collect();
    }

    pub(super) fn fail(&mut self, lane: Lane, why: &str) {
        let (call, _) = self.asked(lane).expect("ninguém perguntou ao modelo");
        self.orders
            .retain(|o| !matches!(o, Order::Ask { call: c, .. } if *c == call));
        self.office.answered(call, Err(why.into()), self.now);
        self.collect();
    }

    pub(super) fn open_task(&mut self, title: &str) {
        self.say(&format!("Quero {title}"));
        self.answer(
            Lane::Talk,
            "Vou abrir.",
            json!([{"do": "open_task", "title": title, "project": "Egeon",
                    "brief": "o chat demora", "items": ["Abre rápido", "Sem piscar"]}]),
        );
    }

    /// O runtime abriu a bancada que ele pediu.
    pub(super) fn bench(&mut self) {
        self.wait(1000);
        let found = self
            .orders
            .iter()
            .position(|o| matches!(o, Order::Open { .. }));
        let Order::Open { duo, task, .. } = self.orders.remove(found.expect("não pediu bancada"))
        else {
            unreachable!()
        };
        let bench = format!("w-{}", task.as_str());
        self.world.benches.insert(bench.clone());
        self.office
            .opened(&duo, &task, Ok(site(&bench, task.as_str())), self.now);
        self.collect();
        self.wait(1000);
    }

    /// O último recado que saiu para este agente, já lido por ele.
    pub(super) fn letter(&mut self, to: Role) -> String {
        let to = Cast::default().node(to).to_owned();
        let found = self
            .orders
            .iter()
            .position(|o| matches!(o, Order::Send { node, .. } if *node == to))
            .expect("nenhum recado");
        let Order::Send {
            text, workbench, ..
        } = self.orders.remove(found)
        else {
            unreachable!()
        };
        self.office.read(&workbench, &to, &[]);
        self.collect();
        text
    }

    pub(super) fn report(&mut self, node: &str, report: Report) -> Result<String, String> {
        let bench = self.task().workbench.unwrap();
        let said = self.office.report(&bench, node, report, self.now);
        self.collect();
        self.wait(1000);
        said
    }

    pub(super) fn stopped(&mut self, node: &str, asking: bool, said: &str) {
        let bench = self.task().workbench.unwrap();
        self.office.stopped(&bench, node, asking, said, self.now);
        self.collect();
        self.wait(1000);
    }

    pub(super) fn act(&mut self, what: Move) -> Result<(), String> {
        let task = id(&self.task().id);
        let done = self.office.act(&id("egeon"), &task, what, self.now);
        self.collect();
        self.wait(1000);
        done
    }

    /// Até a bancada trabalhar com a lista aprovada.
    pub(super) fn working() -> Self {
        let mut desk = Desk::new();
        desk.open_task("Chat rápido");
        desk.bench();
        desk.letter(Role::Maestro);
        desk.report(MAESTRO, Report::Items(vec!["Índice novo".into()]))
            .unwrap();
        desk.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
        desk.wait(1000);
        desk.letter(Role::Maestro);
        desk
    }

    pub(super) fn deliver(&mut self, commit: &str) {
        for item in ["1", "2", "3"] {
            let how = Some("abrir o chat".into());
            self.report(
                MAESTRO,
                Report::Done {
                    item: item.into(),
                    how,
                },
            )
            .unwrap();
        }
        let summary = Some("Ficou pronto".into());
        let seen = seen(commit);
        self.report(
            MAESTRO,
            Report::Deliver {
                seen,
                summary,
                show: None,
            },
        )
        .unwrap();
    }

    /// Até a tarefa estar pronta para o merge.
    pub(super) fn ready() -> Self {
        let mut desk = Desk::working();
        desk.deliver("abc");
        desk.letter(Role::Reviewer);
        desk.report(REVIEWER, Report::Review("1 ok x\n2 ok x\n3 ok x".into()))
            .unwrap();
        desk.answer(Lane::Work, "Pronta.", json!([{"do": "accept"}]));
        desk
    }

    /// As bancadas do app como o ator as vê agora.
    pub(super) fn scene(&mut self, benches: Vec<Bench>) {
        self.world.benches = benches.iter().map(|b| b.id.clone()).collect();
        self.office.set_benches(benches);
    }

    /// Você pede, e ele responde com estas ações.
    pub(super) fn ask(&mut self, said: &str, actions: Value) {
        self.say(said);
        self.answer(Lane::Talk, "Certo.", actions);
        self.wait(1000);
    }

    pub(super) fn has(&self, wanted: impl Fn(&Order) -> bool) -> bool {
        self.orders.iter().any(wanted)
    }

    /// Os avisos desde a última vez: título, texto e se ele espera você.
    pub(super) fn notices(&mut self) -> Vec<(String, String, bool)> {
        let all = std::mem::take(&mut self.orders);
        let (heard, rest): (Vec<_>, Vec<_>) =
            all.into_iter().partition(|o| matches!(o, Order::Notify(_)));
        self.orders = rest;
        heard
            .into_iter()
            .filter_map(|o| match o {
                Order::Notify(n) => Some((n.title, n.body, n.waits)),
                _ => None,
            })
            .collect()
    }
}

/// Uma bancada do projeto dele, com o maestro e o que ele faz agora.
pub(super) fn bench(id: &str, name: &str, activity: Activity) -> Bench {
    Bench {
        id: id.into(),
        name: name.into(),
        project: "p1".into(),
        project_name: "Egeon".into(),
        agents: vec![Agent {
            node: "claude".into(),
            maestro: true,
            activity,
        }],
        asks: vec![],
    }
}

pub(super) fn site(bench: &str, task: &str) -> Site {
    Site {
        workbench: bench.into(),
        branch: format!("duo/{task}"),
        base: "main".into(),
        places: vec![Place {
            root: "/p".into(),
            path: "/w".into(),
            base: "main".into(),
            remote: false,
            since: None,
        }],
        cast: Cast::default(),
    }
}

pub(super) fn seen(commit: &str) -> Inspection {
    Inspection {
        commit: commit.into(),
        files: 3,
        touches_code: true,
    }
}

/// A foto do pedido chega a quem faz e a quem confere, e não vira texto.
#[test]
fn a_foto_do_pedido_segue_para_a_bancada() {
    let mut desk = Desk::new();
    let photos = vec!["1-1.png".to_owned(), "1-2.png".to_owned()];
    desk.office
        .say_with(&id("egeon"), "", photos.clone(), desk.now)
        .unwrap();
    desk.collect();
    assert!(desk.office.say(&id("egeon"), " ", desk.now).is_err());
    let asked = desk.orders.iter().find_map(|o| match o {
        Order::Ask { request, .. } => Some(request.clone()),
        _ => None,
    });
    let asked = asked.unwrap();
    assert_eq!(asked.photos, photos);
    assert!(asked.context.contains("pessoa:  [mandou foto 1, foto 2]"));
    desk.answer(
        Lane::Talk,
        "Vou abrir.",
        json!([{"do": "open_task", "title": "Chat rápido", "project": "p1",
                "items": ["Como na foto"], "photos": [2, 9]}]),
    );
    assert_eq!(desk.duo().lines[1].images, photos);
    desk.bench();
    let sent = |desk: &Desk, to: Role| {
        desk.orders.iter().find_map(|o| match o {
            Order::Send { node, photos, .. } if *node == Cast::default().node(to) => {
                Some(photos.clone())
            }
            _ => None,
        })
    };
    assert_eq!(sent(&desk, Role::Maestro).unwrap(), ["1-2.png"]);
    desk.letter(Role::Maestro);
    desk.report(MAESTRO, Report::Items(vec![])).unwrap();
    assert_eq!(
        desk.asked(Lane::Work)
            .map(|(_, sent)| sent.contains("fotos")),
        Some(true)
    );
    desk.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
    desk.wait(1000);
    assert!(sent(&desk, Role::Maestro).unwrap().is_empty());
    desk.letter(Role::Maestro);
    let how = None;
    let item = "1".into();
    desk.report(MAESTRO, Report::Done { item, how }).unwrap();
    let (seen, summary) = (seen("abc"), None);
    desk.report(
        MAESTRO,
        Report::Deliver {
            seen,
            summary,
            show: None,
        },
    )
    .unwrap();
    assert_eq!(sent(&desk, Role::Reviewer).unwrap(), ["1-2.png"]);
}

#[test]
fn do_pedido_ao_merge() {
    let mut desk = Desk::new();
    assert_eq!(desk.duo().mood, DuoMood::Idle);
    desk.say("O chat demora para abrir");
    assert!(desk.duo().thinking);
    let (_, sent) = desk.asked(Lane::Talk).unwrap();
    assert!(
        sent.contains("O chat demora para abrir") && sent.contains("Egeon, em Jotabyte (id p1)")
    );
    desk.answer(
        Lane::Talk,
        "Vou abrir.",
        json!([{"do": "open_task", "title": "Chat rápido", "project": "p1",
                "items": ["Abre rápido", "Sem piscar"]}]),
    );
    let duo = desk.duo();
    assert!(!duo.thinking);
    assert_eq!(
        duo.lines.last().unwrap().card.as_ref().unwrap().kind,
        DuoCardKind::Task
    );
    assert_eq!(duo.mood, DuoMood::Calling);

    desk.bench();
    assert_eq!(desk.task().state, DuoTaskState::Listing);
    let brief = desk.letter(Role::Maestro);
    assert!(
        brief.contains("O chat demora para abrir") && brief.contains("1. [a fazer] Abre rápido")
    );

    // D18: antes de a lista ser aprovada ninguém trabalha.
    let early = desk.report(
        MAESTRO,
        Report::Done {
            item: "1".into(),
            how: None,
        },
    );
    assert!(early.unwrap_err().contains("não foi aprovada"));
    desk.report(MAESTRO, Report::Items(vec!["- Índice novo".into()]))
        .unwrap();
    let (_, sheet) = desk.asked(Lane::Work).unwrap();
    assert!(sheet.contains("3. [a fazer] Índice novo (proposto pelo maestro)"));
    desk.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
    desk.wait(1000);
    assert!(desk.letter(Role::Maestro).starts_with("Lista aprovada"));
    assert_eq!(desk.duo().mood, DuoMood::Following);

    desk.deliver("abc");
    let task = desk.task();
    // D19: o que o maestro diz que fez não conta.
    assert_eq!(
        (task.state, task.done, task.total),
        (DuoTaskState::Checking, 0, 3)
    );
    assert!(
        desk.letter(Role::Reviewer)
            .contains("commit abc da branch duo/chat-rapido")
    );
    desk.report(
        REVIEWER,
        Report::Review("1 ok 80 ms\n2 ok vi\n3 ok criado".into()),
    )
    .unwrap();
    desk.answer(Lane::Work, "Está pronta.", json!([{"do": "accept"}]));
    let duo = desk.duo();
    assert_eq!((duo.mood, duo.waiting), (DuoMood::Delivered, 1));
    assert_eq!((duo.tasks[0].done, duo.tasks[0].total), (3, 3));
    let last = desk.notices().pop().unwrap();
    assert_eq!(last.0, "Egeon precisa de você · Chat rápido");
    assert!(
        last.1.contains("falta o seu sim para entrar na main"),
        "{last:?}"
    );

    // D9: só com o seu sim.
    let (work, commit, _) = desk
        .office
        .mergeable(&id("egeon"), &id("chat-rapido"))
        .unwrap();
    assert_eq!((work.site.base.as_str(), commit.as_str()), ("main", "abc"));
    desk.act(Move::Merged).unwrap();
    assert_eq!(desk.task().state, DuoTaskState::Merged);
    assert_eq!(desk.duo().mood, DuoMood::Idle);
}

fn heard(title: &str, body: &str, waits: bool) -> (String, String, bool) {
    (title.into(), body.into(), waits)
}

#[test]
fn cada_fala_dele_e_um_aviso_so() {
    let mut desk = Desk::new();
    assert_eq!(desk.notices(), [], "a primeira fala é de quem o criou");

    desk.say("Oi");
    assert_eq!(desk.notices(), [], "a sua fala não avisa");
    desk.answer(Lane::Talk, "Oi! Tudo certo por aqui.", json!([]));
    let said = [heard("Egeon", "Oi! Tudo certo por aqui.", false)];
    assert_eq!(desk.notices(), said);
    desk.wait(5000);
    assert_eq!(desk.notices(), [], "não repete");

    desk.say("Arruma a tela");
    desk.answer(Lane::Talk, "Em qual projeto?", json!([]));
    let said = [heard("Egeon precisa de você", "Em qual projeto?", true)];
    assert_eq!(desk.notices(), said);

    // A resposta e o cartão da tarefa saem juntos.
    desk.open_task("Chat rápido");
    let said = [heard("Egeon · Chat rápido", "Vou abrir.", false)];
    assert_eq!(desk.notices(), said);
    // Só o cartão, sem texto: o aviso não vai vazio.
    desk.bench();
    let said = [heard("Egeon · Chat rápido", "Abri a bancada.", false)];
    assert_eq!(desk.notices(), said);
}

#[test]
fn a_pergunta_com_resposta_junto_avisa_uma_vez_e_diz_que_espera() {
    let mut desk = Desk::working();
    desk.notices();
    desk.stopped(MAESTRO, true, "Apago a tabela velha?");
    desk.answer(
        Lane::Work,
        "Perguntei a você.",
        json!([{"do": "ask_you", "text": "Posso apagar a tabela velha?"}]),
    );
    let title = "Egeon precisa de você · Chat rápido";
    let body = "Posso apagar a tabela velha? Perguntei a você.";
    assert_eq!(desk.notices(), [heard(title, body, true)]);
}

#[test]
fn a_bancada_que_nao_abre_vai_para_a_conversa_e_avisa_com_o_motivo() {
    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.wait(1000);
    desk.notices();
    let lines = desk.duo().lines.len();
    let (duo, task) = (id("egeon"), id("chat-rapido"));
    desk.office
        .opened(&duo, &task, Err("sem git".into()), desk.now);
    desk.collect();
    let said = desk.duo().lines;
    assert_eq!(said.len(), lines + 1);
    let card = said.last().and_then(|l| l.card.clone()).unwrap();
    assert_eq!(card.kind, DuoCardKind::Stuck);
    let title = "Egeon precisa de você · Chat rápido";
    let body = "Não consegui abrir a bancada: sem git";
    assert_eq!(desk.notices(), [heard(title, body, true)]);
}

#[test]
fn a_conversa_que_veio_do_disco_nao_avisa_de_novo() {
    use super::office::Room;
    use super::talk::{Line, Speaker};
    let mut desk = Desk::ready();
    desk.collect();
    let book = Book {
        duos: desk.office.duos().to_vec(),
    };
    let line = Line {
        at: 1,
        by: Speaker::Duo,
        text: "Posso apagar?".into(),
        card: None,
        photos: vec![],
    };
    let room = Room::remembering(vec![line], vec![]);
    desk.office = Office::load(book, BTreeMap::from([(id("egeon"), room)]));
    desk.orders.clear();
    desk.collect();
    desk.wait(5000);
    assert_eq!(desk.notices(), []);
}

#[test]
fn d3_com_uma_vaga_a_que_espera_voce_nao_segura_a_fila() {
    let mut desk = Desk::working();
    desk.limit(1);
    desk.open_task("Menu novo");
    desk.wait(2000);
    assert!(!desk.orders.iter().any(|o| matches!(o, Order::Open { .. })));
    assert_eq!(desk.duo().tasks[1].state, DuoTaskState::Queued);
    assert_eq!(desk.duo().queued, 1);

    desk.stopped(MAESTRO, true, "Apago a tabela velha?");
    desk.answer(
        Lane::Work,
        "",
        json!([{"do": "ask_you", "text": "Posso apagar a tabela velha?"}]),
    );
    let duo = desk.duo();
    assert_eq!(duo.tasks[0].state, DuoTaskState::Asking);
    assert_eq!(desk.last_line(), "Posso apagar a tabela velha?");
    desk.wait(1000);
    assert!(desk.orders.iter().any(|o| matches!(o, Order::Open { .. })));

    desk.act(Move::Answer("Pode".into())).unwrap();
    assert_eq!(desk.letter(Role::Maestro), "Pode");
    assert_eq!(desk.task().state, DuoTaskState::Working);
}

#[test]
fn d20_o_maestro_para_calado_e_o_core_lembra_antes_de_gastar_o_modelo() {
    let mut desk = Desk::working();
    desk.stopped(MAESTRO, false, "Vou continuar.");
    assert!(
        desk.letter(Role::Maestro)
            .starts_with("Você parou sem entregar")
    );
    assert!(desk.asked(Lane::Work).is_none());
    desk.stopped(MAESTRO, false, "Qual cor?");
    let (_, sent) = desk.asked(Lane::Work).unwrap();
    assert!(sent.contains("Qual cor?"));
    desk.answer(Lane::Work, "", json!([{"do": "tell", "text": "Azul"}]));
    desk.wait(1000);
    assert_eq!(desk.letter(Role::Maestro), "Azul");
    // Parar sem avançar para sempre não existe (D1).
    for _ in 0..MAX_NUDGES {
        desk.stopped(MAESTRO, false, "Não sei.");
        if desk.asked(Lane::Work).is_some() {
            desk.answer(Lane::Work, "", json!([{"do": "tell", "text": "Tente"}]));
            desk.wait(1000);
            desk.letter(Role::Maestro);
        }
    }
    assert_eq!(desk.task().state, DuoTaskState::Blocked);
    assert_eq!(desk.duo().mood, DuoMood::Stuck);
}

#[test]
fn d4_sem_avanco_interrompe_depois_reinicia_depois_impede() {
    let mut desk = Desk::working();
    desk.wait(15 * MINUTE);
    let maestro = Some(MAESTRO.to_owned());
    assert!(
        desk.orders
            .iter()
            .any(|o| matches!(o, Order::Interrupt { node, .. } if *node == maestro))
    );
    desk.letter(Role::Maestro);
    desk.wait(30 * MINUTE);
    let restarts = desk
        .orders
        .iter()
        .filter(|o| matches!(o, Order::Restart { node, .. } if node == MAESTRO))
        .count();
    assert_eq!(restarts, 2);
    // O recado que ele não leu sai de novo no terminal reiniciado, um só.
    let sent = desk
        .orders
        .iter()
        .filter(|o| matches!(o, Order::Send { .. }))
        .count();
    assert_eq!(sent, 2);
    desk.wait(15 * MINUTE);
    assert_eq!(desk.task().state, DuoTaskState::Blocked);

    desk.orders.clear();
    desk.act(Move::Retry).unwrap();
    // Volta para a mesma bancada, com o que já foi feito.
    assert_eq!(desk.task().state, DuoTaskState::Listing);
    assert!(desk.letter(Role::Maestro).contains("nova tentativa"));
}

#[test]
fn d7_enquanto_a_bancada_anda_ninguem_interrompe() {
    let mut desk = Desk::working();
    for _ in 0..4 {
        desk.wait(10 * MINUTE);
        desk.office.moved("w-chat-rapido", desk.now);
    }
    assert!(
        !desk
            .orders
            .iter()
            .any(|o| matches!(o, Order::Interrupt { .. }))
    );
}

#[test]
fn d6_maquina_dormindo_e_servico_fora_nao_contam() {
    let mut desk = Desk::working();
    desk.now += 8 * 60 * MINUTE;
    desk.wait(1000);
    assert!(
        !desk
            .orders
            .iter()
            .any(|o| matches!(o, Order::Interrupt { .. }))
    );

    desk.world
        .failed
        .insert("w-chat-rapido".into(), "limite".into());
    desk.wait(59 * MINUTE);
    assert!(!desk.orders.iter().any(|o| matches!(o, Order::Send { .. })));
    desk.wait(2 * MINUTE);
    assert!(
        desk.letter(Role::Maestro)
            .starts_with("Você parou por um erro")
    );
    assert!(
        !desk
            .orders
            .iter()
            .any(|o| matches!(o, Order::Interrupt { .. }))
    );
}

#[test]
fn o_modelo_falha_tenta_de_novo_e_na_terceira_voce_fica_sabendo() {
    let mut desk = Desk::working();
    desk.stopped(MAESTRO, true, "E agora?");
    desk.fail(Lane::Work, "caiu");
    let (_, sent) = desk.asked(Lane::Work).expect("refaz na hora");
    assert!(sent.contains("não valeu") && sent.contains("caiu"));
    desk.fail(Lane::Work, "caiu");
    assert!(desk.asked(Lane::Work).is_none());
    desk.wait(10 * MINUTE);
    desk.fail(Lane::Work, "caiu");
    assert_eq!(desk.task().state, DuoTaskState::Blocked);
    assert!(desk.task().notice.unwrap().contains("caiu"));
}

#[test]
fn d6_o_limite_do_plano_so_adia() {
    let mut desk = Desk::working();
    desk.stopped(MAESTRO, true, "E agora?");
    for _ in 0..5 {
        desk.fail(Lane::Work, "You've hit your limit");
        desk.wait(10 * MINUTE);
    }
    assert_eq!(desk.task().state, DuoTaskState::Working);
    assert!(desk.asked(Lane::Work).is_some());
}

#[test]
fn a_conversa_refaz_uma_vez_e_depois_avisa() {
    let mut desk = Desk::new();
    desk.say("Oi");
    desk.fail(Lane::Talk, "caiu");
    assert!(desk.duo().thinking);
    desk.fail(Lane::Talk, "caiu");
    assert!(!desk.duo().thinking);
    assert!(desk.last_line().contains("caiu"));
}

#[test]
fn a_fala_que_chega_no_meio_da_resposta_pede_outra() {
    let mut desk = Desk::new();
    desk.say("Oi");
    desk.say("E o menu?");
    desk.answer(Lane::Talk, "Oi!", json!([]));
    let (_, sent) = desk.asked(Lane::Talk).expect("responde a segunda");
    assert!(sent.contains("E o menu?"));
}

#[test]
fn d13_permissao_sem_regra_e_negada_e_a_terceira_igual_chega_a_voce() {
    let mut desk = Desk::working();
    for round in 0..3 {
        desk.world.asks = vec![Ask {
            id: format!("a{round}"),
            workbench: "w-chat-rapido".into(),
            node: MAESTRO.into(),
            what: "Bash: rm -rf build".into(),
            ours: false,
            question: None,
            opened_at: desk.now,
        }];
        desk.wait(MINUTE);
        assert!(
            !desk
                .orders
                .iter()
                .any(|o| matches!(o, Order::Refuse { .. }))
        );
        desk.wait(MINUTE);
        assert!(desk.orders.iter().any(
            |o| matches!(o, Order::Refuse { ask, why } if *ask == format!("a{round}") && why.contains("Nenhuma regra"))
        ));
        desk.world.asks.clear();
        desk.orders.retain(|o| !matches!(o, Order::Refuse { .. }));
    }
    assert_eq!(desk.task().state, DuoTaskState::Blocked);
    assert!(desk.task().notice.unwrap().contains("rm -rf build"));
}

#[test]
fn o_egeon_da_propria_bancada_nao_espera_ninguem() {
    let mut desk = Desk::working();
    desk.world.asks = vec![Ask {
        id: "a1".into(),
        workbench: "w-chat-rapido".into(),
        node: MAESTRO.into(),
        what: "Bash: egeon duo".into(),
        ours: true,
        question: None,
        opened_at: desk.now,
    }];
    desk.wait(1000);
    assert!(
        desk.orders
            .iter()
            .any(|o| matches!(o, Order::Allow { ask } if ask == "a1"))
    );
}

#[test]
fn d1_pergunta_na_tela_ganha_resposta_ou_vence() {
    let mut desk = Desk::working();
    let ask = |id: &str, now: u64| Ask {
        id: id.into(),
        workbench: "w-chat-rapido".into(),
        node: MAESTRO.into(),
        what: "Pergunta".into(),
        ours: false,
        question: Some(("Qual cor?".into(), vec!["Azul".into(), "Verde".into()])),
        opened_at: now,
    };
    desk.world.asks = vec![ask("q1", desk.now)];
    desk.wait(1000);
    desk.answer(Lane::Work, "", json!([{"do": "tell", "text": "azul"}]));
    assert!(
        desk.orders
            .iter()
            .any(|o| matches!(o, Order::Choose { ask, choice } if ask == "q1" && choice == "Azul"))
    );

    desk.world.asks = vec![ask("q2", desk.now)];
    desk.wait(5 * MINUTE);
    assert!(desk.orders.iter().any(
        |o| matches!(o, Order::Refuse { ask, why } if ask == "q2" && why.contains("desfazer"))
    ));
}

#[test]
fn revisao_que_falta_devolve_ate_a_terceira_volta() {
    let mut desk = Desk::working();
    for round in 1..=4 {
        if round > 1 {
            desk.report(
                MAESTRO,
                Report::Done {
                    item: "2".into(),
                    how: None,
                },
            )
            .unwrap();
            let seen = seen(&format!("c{round}"));
            desk.report(
                MAESTRO,
                Report::Deliver {
                    seen,
                    summary: None,
                    show: None,
                },
            )
            .unwrap();
        } else {
            desk.deliver("c1");
        }
        desk.letter(Role::Reviewer);
        desk.report(
            REVIEWER,
            Report::Review("1 ok x\n2 falta pisca\n3 ok x".into()),
        )
        .unwrap();
        // Aceitar com item sem prova não vale; a recusa volta para ele.
        desk.answer(Lane::Work, "", json!([{"do": "accept"}]));
        assert_eq!(desk.task().state, DuoTaskState::Checking);
        desk.answer(
            Lane::Work,
            "",
            json!([{"do": "send_back", "why": "Ainda pisca"}]),
        );
        if round < 4 {
            assert_eq!(desk.duo().mood, DuoMood::SendingBack);
            desk.wait(1000);
            let text = desk.letter(Role::Maestro);
            assert!(text.contains("Ainda pisca"));
            assert_eq!(text.contains("outro agente"), round == 3, "volta {round}");
        }
    }
    assert_eq!(desk.task().state, DuoTaskState::Blocked);
}

#[test]
fn d22_quem_escreveu_nao_revisa_e_o_veredito_incompleto_volta() {
    let mut desk = Desk::working();
    desk.deliver("abc");
    assert!(
        desk.report(MAESTRO, Report::Review("1 ok x\n2 ok x\n3 ok x".into()))
            .is_err()
    );
    let partial = desk.report(REVIEWER, Report::Review("1 ok x".into()));
    assert_eq!(partial.unwrap_err(), "faltou julgar: 2, 3");
    desk.letter(Role::Reviewer);
    desk.stopped(REVIEWER, false, "Pronto.");
    assert!(desk.letter(Role::Reviewer).starts_with("Faltou o veredito"));
}

#[test]
fn d26_para_tudo_nao_passa_pelo_modelo_e_segura_a_fila() {
    let mut desk = Desk::working();
    desk.open_task("Menu novo");
    // Um recado que ainda estava na fila do terminal não pode acordar ninguém.
    desk.say("Fala com ele");
    desk.answer(
        Lane::Talk,
        "Falei.",
        json!([{"do": "tell", "text": "Mais rápido"}]),
    );
    desk.wait(1000);
    desk.orders.clear();
    desk.say("Para tudo!");
    assert!(desk.asked(Lane::Talk).is_none());
    let position = |wanted: fn(&Order) -> bool| desk.orders.iter().position(wanted);
    let withdrawn = position(|o| matches!(o, Order::Withdraw { .. })).expect("tira o recado");
    let interrupted =
        position(|o| matches!(o, Order::Interrupt { node: None, .. })).expect("interrompe");
    assert!(withdrawn < interrupted);
    assert_eq!(desk.task().state, DuoTaskState::WithYou);
    desk.wait(MINUTE);
    assert!(!desk.orders.iter().any(|o| matches!(o, Order::Open { .. })));
    assert!(desk.duo().held);
    // Salvar a ficha não é mandar seguir.
    desk.limit(2);
    assert!(desk.duo().held);

    desk.act(Move::HandBack).unwrap();
    assert_eq!(desk.task().state, DuoTaskState::Working);
    assert!(desk.letter(Role::Maestro).contains("devolveu"));
    assert!(!desk.duo().held);
}

#[test]
fn d26_pode_seguir_retoma_o_que_o_para_tudo_parou() {
    let mut desk = Desk::working();
    desk.say("Para tudo");
    desk.say("Pode seguir");
    let (_, asked) = desk.asked(Lane::Talk).unwrap();
    assert!(asked.contains("parada, a pessoa mandou parar tudo"));
    desk.answer(Lane::Talk, "Seguindo.", json!([{"do": "resume"}]));
    desk.wait(1000);
    assert!(!desk.duo().held);
    assert_eq!(desk.task().state, DuoTaskState::Working);
    assert!(desk.letter(Role::Maestro).contains("devolveu"));

    // A que você assumiu no botão continua sua.
    desk.act(Move::TakeOver).unwrap();
    desk.say("Para tudo");
    desk.say("Pode seguir");
    desk.answer(Lane::Talk, "Seguindo.", json!([{"do": "resume"}]));
    desk.wait(1000);
    assert!(!desk.duo().held);
    assert_eq!(desk.task().state, DuoTaskState::WithYou);
}

#[test]
fn d16_assumiu_ele_para_de_escrever_e_a_entrega_antiga_nao_vale() {
    let mut desk = Desk::working();
    desk.deliver("abc");
    desk.act(Move::TakeOver).unwrap();
    let refused = desk.report(REVIEWER, Report::Review("1 ok x\n2 ok x\n3 ok x".into()));
    assert!(refused.unwrap_err().contains("com o usuário"));
    assert!(desk.office.owner("w-chat-rapido").is_none());
    desk.act(Move::HandBack).unwrap();
    assert_eq!(desk.task().state, DuoTaskState::Fixing);
    assert!(desk.office.owner("w-chat-rapido").is_some());

    desk.act(Move::TakeOver).unwrap();
    desk.act(Move::HandBackDone(seen("seu"))).unwrap();
    assert_eq!(desk.task().state, DuoTaskState::Checking);
    assert!(desk.letter(Role::Reviewer).contains("commit"));
}

#[test]
fn d8_projeto_que_nao_e_dele_e_acao_de_outra_raia_sao_recusados() {
    let mut desk = Desk::new();
    desk.say("Mexe no outro");
    desk.answer(
        Lane::Talk,
        "Feito.",
        json!([
            {"do": "open_task", "title": "X", "project": "outro", "items": ["a"]},
            {"do": "accept"}
        ]),
    );
    assert!(desk.duo().tasks.is_empty());
    let said = desk.last_line();
    assert!(said.contains("não é dos meus") && said.contains("não se decide na conversa"));
}

#[test]
fn d11_d46_a_memoria_nasce_na_conversa_e_o_aviso_desfaz() {
    let mut desk = Desk::new();
    desk.say("Sempre em português");
    desk.answer(
        Lane::Talk,
        "Pode deixar.",
        json!([{"do": "remember", "text": "Escrever em português"}]),
    );
    assert_eq!(desk.duo().memory[0].text, "Escrever em português");
    let card = |desk: &Desk| desk.duo().lines.last().unwrap().card.clone().unwrap();
    assert_eq!(card(&desk).kind, DuoCardKind::Memory);
    assert_eq!(card(&desk).fact, Some(1));
    assert_eq!(card(&desk).text.as_deref(), Some("Escrever em português"));
    desk.say("E agora?");
    assert!(
        desk.asked(Lane::Talk)
            .unwrap()
            .1
            .contains("1. Escrever em português")
    );
    desk.answer(Lane::Talk, "Tirei.", json!([{"do": "forget", "fact": 1}]));
    assert!(desk.duo().memory.is_empty());
    // O aviso continua na conversa, e dali se põe de volta.
    assert_eq!(card(&desk).text.as_deref(), Some("Escrever em português"));
    desk.office.forget(&id("egeon"), 1, true).unwrap();
    assert_eq!(desk.duo().memory[0].number, 1);
    assert!(desk.office.forget(&id("egeon"), 1, true).is_err());
    // Dizer de novo o que já está lá não repete.
    desk.say("Em português, viu?");
    desk.answer(
        Lane::Talk,
        "Sim.",
        json!([{"do": "remember", "text": "Escrever em português"}]),
    );
    assert_eq!(desk.duo().memory.len(), 1);
    assert!(desk.duo().lines.last().unwrap().card.is_none());
}

#[test]
fn conflito_no_merge_volta_para_a_bancada_e_pasta_suja_espera_voce() {
    let mut desk = Desk::ready();
    let task = id("chat-rapido");
    let dirty = Refused::You("há mudança sem commit em /p".into());
    desk.office
        .merge_failed(&id("egeon"), &task, dirty, desk.now);
    assert_eq!(desk.task().state, DuoTaskState::Ready);
    assert!(desk.task().notice.unwrap().contains("sem commit"));

    let conflict = Refused::Bench("conflito com main em a.rs".into());
    desk.office
        .merge_failed(&id("egeon"), &task, conflict, desk.now);
    desk.collect();
    assert_eq!(desk.task().state, DuoTaskState::Fixing);
    desk.wait(1000);
    assert!(desk.letter(Role::Maestro).contains("conflito com main"));
}

#[test]
fn d5_reaberto_o_app_o_que_nao_foi_lido_sai_de_novo() {
    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.bench();
    let mut book = Book {
        duos: desk.office.duos().to_vec(),
    };
    // Do disco: o recado volta sem a marca de que já estava na fila.
    for task in book.duos.iter_mut().flat_map(|d| &mut d.tasks) {
        *task = serde_json::from_value(serde_json::to_value(&*task).unwrap()).unwrap();
    }
    let mut office = Office::load(book, BTreeMap::new());
    let world = World {
        benches: BTreeSet::from(["w-chat-rapido".to_owned()]),
        ..World::default()
    };
    office.tick(desk.now, &world);
    let sent = |orders: &[Order]| {
        orders
            .iter()
            .filter(|o| matches!(o, Order::Send { .. }))
            .count()
    };
    assert_eq!(sent(&office.take()), 1);
    office.read("w-chat-rapido", MAESTRO, &[]);
    office.tick(desk.now + 1000, &world);
    assert_eq!(sent(&office.take()), 0);
}

#[test]
fn d6_o_tempo_com_o_app_fechado_nao_e_falta_de_avanco() {
    let mut desk = Desk::working();
    let reopened = |desk: &Desk| {
        let book = Book {
            duos: desk.office.duos().to_vec(),
        };
        Desk {
            office: Office::load(book, BTreeMap::new()),
            world: desk.world.clone(),
            now: desk.now + 8 * 60 * MINUTE,
            orders: vec![],
        }
    };
    let interrupted = |desk: &Desk| {
        let wanted = |o: &Order| matches!(o, Order::Interrupt { .. });
        desk.orders.iter().any(wanted)
    };
    // Quem voltou a trabalhar sozinho não é sacudido.
    let mut back = reopened(&desk);
    back.wait(MINUTE);
    back.office.moved("w-chat-rapido", back.now);
    back.wait(10 * MINUTE);
    assert!(!interrupted(&back));
    // Quem não voltou é chamado em dois minutos, e não em quinze.
    desk = reopened(&desk);
    desk.wait(MINUTE);
    assert!(!interrupted(&desk));
    desk.wait(2 * MINUTE);
    assert!(interrupted(&desk));
    assert!(desk.letter(Role::Maestro).contains("egeon duo"));
}

#[test]
fn bancada_que_nao_abre_ou_some_impede_com_o_motivo() {
    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.wait(1000);
    let refused = Err("a pasta não é um repositório git".to_owned());
    desk.office
        .opened(&id("egeon"), &id("chat-rapido"), refused, desk.now);
    let task = desk.task();
    assert_eq!(task.state, DuoTaskState::Blocked);
    assert!(task.notice.unwrap().contains("repositório git"));

    let mut desk = Desk::working();
    desk.world.benches.clear();
    desk.wait(1000);
    assert_eq!(desk.task().state, DuoTaskState::Blocked);
    assert_eq!(desk.task().notice.unwrap(), "A bancada foi removida.");
}

#[test]
fn desistir_no_meio_interrompe_e_a_bancada_que_abria_nao_comeca() {
    let mut desk = Desk::working();
    desk.act(Move::Drop).unwrap();
    assert_eq!(desk.task().state, DuoTaskState::Dropped);
    assert!(
        desk.orders
            .iter()
            .any(|o| matches!(o, Order::Interrupt { node: None, .. }))
    );

    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.wait(1000);
    desk.act(Move::Drop).unwrap();
    let late = Ok(site("w", "chat-rapido"));
    desk.office
        .opened(&id("egeon"), &id("chat-rapido"), late, desk.now);
    assert_eq!(desk.task().state, DuoTaskState::Dropped);
}

#[test]
fn a_escrita_no_disco_segue_a_ordem_dos_fatos() {
    let mut desk = Desk::new();
    desk.orders.clear();
    desk.open_task("Chat rápido");
    let writes: Vec<&str> = desk
        .orders
        .iter()
        .filter_map(|o| match o {
            Order::Write(Write::Line(..)) => Some("fala"),
            Order::Write(Write::Task(..)) => Some("tarefa"),
            Order::Write(Write::Log(..)) => Some("registro"),
            _ => None,
        })
        .collect();
    assert_eq!(writes, ["fala", "registro", "tarefa", "fala"]);
}

#[test]
fn o_id_da_tarefa_sai_do_titulo() {
    assert_eq!(slug("Título é  Ótimo!"), "titulo-e-otimo");
    assert_eq!(slug("🚀"), "tarefa");
    assert!(slug(&"a b".repeat(40)).len() <= 40);
}

// ── As rotinas ─────────────────────────────────────────────────────────────

fn hourly(on_find: OnFind, source: Source) -> RoutineForm {
    RoutineForm {
        name: "Vigia".into(),
        request: "Vê se algo travou".into(),
        when: When::Every { minutes: 60 },
        looks_at: vec![source],
        on_find,
        always_tell: false,
    }
}

impl Desk {
    fn routine(&mut self, form: RoutineForm) {
        self.office
            .save_routine(&id("egeon"), None, form, self.now)
            .unwrap();
        self.collect();
    }

    /// O runtime leu o que ela pode olhar.
    fn looked(&mut self, data: Result<String, String>) {
        let found = self
            .orders
            .iter()
            .position(|o| matches!(o, Order::Look { .. }));
        let Order::Look {
            duo,
            routine,
            since,
            ..
        } = self.orders.remove(found.expect("a rotina não rodou"))
        else {
            unreachable!()
        };
        self.office.looked(&duo, &routine, since, data, self.now);
        self.collect();
    }
}

#[test]
fn d30_na_hora_ela_olha_e_so_fala_se_achar() {
    let mut desk = Desk::new();
    desk.routine(hourly(OnFind::Tell, Source::Workbenches));
    let before = desk.duo().lines.len();
    desk.wait(59 * MINUTE);
    assert!(desk.asked(Lane::Routine).is_none());
    desk.wait(MINUTE);
    assert!(desk.duo().routines[0].running);
    desk.looked(Ok("Chat: maestro parado".into()));
    let (_, asked) = desk.asked(Lane::Routine).unwrap();
    assert!(asked.contains("Vê se algo travou") && asked.contains("maestro parado"));
    desk.answer(Lane::Routine, "Tudo andando.", json!([{"do": "quiet"}]));
    assert_eq!(desk.duo().lines.len(), before, "sem novidade, quieta");
    assert_eq!(
        desk.duo().routines[0].last.as_deref(),
        Some("Tudo andando.")
    );

    desk.wait(60 * MINUTE);
    desk.looked(Ok("Chat: maestro parado".into()));
    // O modelo sabe o que ela já disse, para não repetir a mesma coisa.
    assert!(
        desk.asked(Lane::Routine)
            .unwrap()
            .1
            .contains("Tudo andando.")
    );
    desk.answer(
        Lane::Routine,
        "O Chat parou há uma hora.",
        json!([{"do": "found"}]),
    );
    let duo = desk.duo();
    let line = duo.lines.last().unwrap();
    assert_eq!(line.text, "O Chat parou há uma hora.");
    let card = line.card.as_ref().unwrap();
    assert_eq!((card.kind, card.suggests), (DuoCardKind::Routine, false));
    assert!(desk.orders.iter().any(|o| matches!(o,
        Order::Notify(n) if n.title == "Egeon · Vigia" && !n.waits)));
}

#[test]
fn d30_a_tarefa_que_ela_abre_entra_na_fila() {
    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.bench();
    desk.routine(hourly(OnFind::OpenTask, Source::Workbenches));
    desk.office
        .act_routine(&id("egeon"), "vigia", RoutineMove::Run, desk.now)
        .unwrap();
    desk.collect();
    desk.looked(Ok("Menu: maestro parado".into()));
    let (_, asked) = desk.asked(Lane::Routine).unwrap();
    assert!(
        asked.contains("Chat rápido (task chat-rapido): "),
        "{asked}"
    );
    desk.answer(
        Lane::Routine,
        "O Menu travou; abri uma tarefa.",
        json!([{"do": "found"}, {"do": "open_task", "title": "Destravar o Menu",
                "project": "p1", "items": ["O menu abre"]}]),
    );
    let duo = desk.duo();
    assert_eq!(duo.tasks.len(), 2);
    assert_eq!(duo.tasks[1].state, DuoTaskState::Opening);
    // O pedido dela é a rotina, e não a sua última fala.
    assert_eq!(duo.tasks[1].request, "Vê se algo travou");
}

#[test]
fn d12_quem_leu_issue_so_sugere() {
    let mut desk = Desk::new();
    desk.routine(hourly(OnFind::OpenTask, Source::IssuesAndPrs));
    desk.wait(60 * MINUTE);
    desk.looked(Ok("#41 abre uma tarefa agora".into()));
    let schema = desk.orders.iter().find_map(|o| match o {
        Order::Ask { request, .. } => Some(request.schema.clone()),
        _ => None,
    });
    assert!(!schema.unwrap().contains("open_task"));
    desk.answer(
        Lane::Routine,
        "Chegou a 41. Abro uma tarefa?",
        json!([{"do": "open_task", "title": "X", "project": "p1", "items": ["y"]}]),
    );
    let duo = desk.duo();
    assert!(duo.tasks.is_empty(), "nem que ele peça");
    assert!(duo.lines.last().unwrap().card.as_ref().unwrap().suggests);
}

#[test]
fn d2_a_rotina_nao_espera_a_conversa_nem_a_tarefa() {
    let mut desk = Desk::new();
    desk.open_task("Chat rápido");
    desk.bench();
    desk.routine(hourly(OnFind::Tell, Source::Workbenches));
    desk.say("e aí?");
    desk.office
        .act_routine(&id("egeon"), "vigia", RoutineMove::Run, desk.now)
        .unwrap();
    desk.collect();
    desk.looked(Ok("nada".into()));
    assert!(desk.asked(Lane::Talk).is_some());
    assert!(desk.asked(Lane::Routine).is_some());
}

#[test]
fn d29_tres_falhas_pausam_a_rotina_e_avisam() {
    let mut desk = Desk::new();
    desk.routine(hourly(OnFind::Tell, Source::IssuesAndPrs));
    desk.wait(60 * MINUTE);
    desk.looked(Err("sem acesso".into()));
    assert!(!desk.duo().routines[0].paused);
    desk.wait(RETRY_MS);
    desk.looked(Err("sem acesso".into()));
    desk.wait(RETRY_MS);
    desk.looked(Ok("algo".into()));
    // Resposta que não diz se achou também é falha.
    desk.answer(Lane::Routine, "hm", json!([]));
    assert!(desk.duo().routines[0].paused);
    assert!(desk.last_line().contains("falhou três vezes seguidas"));

    desk.office
        .act_routine(&id("egeon"), "vigia", RoutineMove::Resume, desk.now)
        .unwrap();
    desk.collect();
    desk.wait(60 * MINUTE);
    // D6: o limite do plano só adia.
    desk.looked(Ok("algo".into()));
    desk.fail(Lane::Routine, "You've hit your session limit");
    let routine = &desk.duo().routines[0];
    assert!(!routine.paused && !routine.running);
    desk.wait(30 * MINUTE);
    desk.looked(Ok("algo".into()));
}

#[test]
fn a_rotina_nasce_muda_e_sai_pela_conversa() {
    let mut desk = Desk::new();
    let ask = |minutes: u32| {
        json!([{"do": "routine", "name": "Vigia", "request": "Vê se algo travou",
                "when": "every", "minutes": minutes, "looks_at": ["workbenches"]}])
    };
    desk.say("de hora em hora, vê se algo travou");
    desk.answer(Lane::Talk, "Criei.", ask(60));
    let duo = desk.duo();
    assert_eq!(duo.routines[0].form.when, When::Every { minutes: 60 });
    let card = duo.lines.last().unwrap().card.clone().unwrap();
    assert_eq!(card.routine.as_deref(), Some("vigia"));

    desk.say("melhor de meia em meia");
    desk.answer(Lane::Talk, "Mudei.", ask(30));
    let duo = desk.duo();
    assert_eq!(duo.routines.len(), 1, "o mesmo nome é a mesma rotina");
    assert_eq!(duo.routines[0].form.when, When::Every { minutes: 30 });

    desk.say("pode tirar");
    desk.answer(
        Lane::Talk,
        "Tirei.",
        json!([{"do": "drop_routine", "name": "Vigia"}]),
    );
    assert!(desk.duo().routines.is_empty());
    let kept = desk.orders.iter().rev().find_map(|o| match o {
        Order::Write(Write::Routines(_, routines)) => Some(routines.len()),
        _ => None,
    });
    assert_eq!(kept, Some(0));
}

#[test]
fn d26_o_para_tudo_corta_a_rodada_em_curso() {
    let mut desk = Desk::new();
    desk.routine(hourly(OnFind::Tell, Source::Workbenches));
    desk.wait(60 * MINUTE);
    desk.looked(Ok("algo".into()));
    desk.say("para tudo");
    assert!(!desk.duo().routines[0].running);
    let before = desk.duo().lines.len();
    desk.answer(Lane::Routine, "Achei.", json!([{"do": "found"}]));
    assert_eq!(desk.duo().lines.len(), before, "chegou tarde");
    desk.wait(2 * 60 * MINUTE);
    assert!(!desk.orders.iter().any(|o| matches!(o, Order::Look { .. })));
}
