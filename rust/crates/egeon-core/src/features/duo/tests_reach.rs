//! O que ele faz fora de tarefa: recado (D37), e olhar e agir em qualquer
//! bancada dos projetos dele (D38).

use serde_json::json;

use super::bench;
use super::decider::{ProjectLine, SpokenAgent};
use super::errand::{ErrandState, MAX_TURNS};
use super::office::{Ask, Change, Lane, Order, Write};
use super::tests_office::{Desk, MINUTE, bench as open, id};
use crate::features::activity::model::Activity;
use crate::protocol::duo::DuoCardKind;

const TEXT: &str = "Em que pé está o menu?";

fn permission(id: &str, node: &str) -> Ask {
    Ask {
        id: id.into(),
        workbench: "w1".into(),
        node: node.into(),
        what: "Bash: git push".into(),
        ours: false,
        question: None,
        opened_at: 1,
    }
}

impl Desk {
    fn yours(activity: Activity) -> Self {
        let mut desk = Desk::new();
        desk.scene(vec![open("w1", "Site", activity)]);
        desk
    }

    fn sent() -> Self {
        let mut desk = Desk::yours(Activity::Ready);
        desk.ask(
            "Pergunta do menu",
            json!([{"do": "tell", "bench": "Site", "text": TEXT}]),
        );
        desk
    }

    fn state(&self) -> ErrandState {
        self.duo().errands[0].state
    }

    fn turn(&mut self, queued: &[String]) {
        self.office.read("w1", "claude", queued);
        self.collect();
    }

    fn says(&mut self, said: &str) {
        self.office.stopped("w1", "claude", false, said, self.now);
        self.collect();
        self.wait(1000);
    }

    fn change(&self) -> Option<Change> {
        self.orders.iter().rev().find_map(|o| match o {
            Order::Change { what, .. } => Some(what.clone()),
            _ => None,
        })
    }
}

/// O workspace que você deu inteiro inclui o projeto que entrar depois.
#[test]
fn d38_o_workspace_inteiro_vale_para_o_projeto_que_entrar_depois() {
    let line = |id: &str, space: &str| ProjectLine {
        id: id.into(),
        name: id.into(),
        space: space.into(),
        space_id: space.into(),
    };
    let projects = |desk: &Desk| desk.duo().profile.projects;
    // A ficha antiga só guardava projetos: este era o único do workspace.
    let mut desk = Desk::yours(Activity::Ready);
    desk.office.set_projects(vec![line("p1", "s1")]);
    desk.collect();
    assert!(desk.has(|o| matches!(o, Order::Write(Write::Profile(p))
        if p.workspaces == Some(vec!["s1".into()]))));
    let mut other = open("w2", "Loja", Activity::Ready);
    other.project = "p2".into();
    desk.scene(vec![other]);
    assert!(desk.office.reach(&id("egeon")).is_empty());
    desk.office
        .set_projects(vec![line("p1", "s1"), line("p2", "s1"), line("p9", "s2")]);
    assert_eq!(projects(&desk), ["p1", "p2"]);
    assert_eq!(desk.office.reach(&id("egeon")).len(), 1);

    // Com só uma parte marcada, o novo não entra sozinho.
    let mut desk = Desk::yours(Activity::Ready);
    desk.office
        .set_projects(vec![line("p1", "s1"), line("p2", "s1")]);
    desk.office
        .set_projects(vec![line("p1", "s1"), line("p2", "s1"), line("p3", "s1")]);
    assert_eq!(projects(&desk), ["p1"]);
}

#[test]
fn d38_ele_ve_todas_as_bancadas_dos_projetos_dele() {
    let mut desk = Desk::working();
    let mut site = open("w1", "Site", Activity::Asking);
    site.asks.push(permission("a1", "claude"));
    let mut other = open("w9", "De outro projeto", Activity::Ready);
    other.project = "p9".into();
    let mine = open("w-chat-rapido", "Chat rápido", Activity::Working);
    desk.scene(vec![site, other, mine]);
    desk.say("O que está rolando?");
    let (_, asked) = desk.asked(Lane::Talk).unwrap();
    for part in [
        "- Site (bench w1), em Egeon: é da pessoa. Agentes: claude: parou com uma pergunta",
        "claude pede permissão para Bash: git push",
        "- Chat rápido (bench w-chat-rapido), em Egeon: está com você, na tarefa chat-rapido",
    ] {
        assert!(asked.contains(part), "faltou {part:?}");
    }
    assert!(!asked.contains("De outro projeto"));
    desk.answer(
        Lane::Talk,
        "Tem duas.",
        json!([{"do": "show", "benches": ["w1", "Chat rápido"]}]),
    );
    let card = desk.duo().lines.last().unwrap().card.clone().unwrap();
    assert_eq!(card.kind, DuoCardKind::Benches);
    assert_eq!(card.benches, ["w1", "w-chat-rapido"]);
}

#[test]
fn d38_ele_olha_de_perto_antes_de_responder() {
    let mut desk = Desk::yours(Activity::Ready);
    let lines = desk.duo().lines.len();
    desk.ask(
        "Como está o site?",
        json!([{"do": "look", "bench": "Site"}]),
    );
    let look = desk.orders.iter().find_map(|o| match o {
        Order::Inspect { benches, .. } => Some(benches.clone()),
        _ => None,
    });
    assert_eq!(look.unwrap(), [("w1".to_owned(), None)]);
    let duo = desk.duo();
    assert!(duo.thinking, "ainda vai responder");
    assert_eq!(duo.lines.len(), lines + 1, "só a sua fala");
    for round in 1..=3 {
        desk.office
            .inspected(&id("egeon"), "Falta só o rodapé.", desk.now);
        desk.collect();
        let (_, asked) = desk.asked(Lane::Talk).unwrap();
        assert!(asked.contains("O que você foi olhar agora"));
        assert!(asked.contains("Falta só o rodapé."));
        // Olhar para sempre não responde ninguém.
        assert_eq!(asked.contains("- look:"), round < 3, "volta {round}");
        if round < 3 {
            desk.answer(Lane::Talk, "", json!([{"do": "look", "bench": "w1"}]));
        }
    }
    desk.answer(Lane::Talk, "Falta só o rodapé.", json!([]));
    assert!(!desk.duo().thinking);
    desk.say("E agora?");
    let (_, asked) = desk.asked(Lane::Talk).unwrap();
    assert!(
        !asked.contains("O que você foi olhar agora"),
        "já envelheceu"
    );
}

#[test]
fn d37_o_recado_vai_volta_e_ele_conta() {
    let mut desk = Desk::sent();
    let duo = desk.duo();
    let card = duo.lines.last().unwrap().card.clone().unwrap();
    assert_eq!((card.kind, card.errand), (DuoCardKind::Errand, Some(1)));
    assert_eq!(duo.errands[0].text, TEXT);
    let text = bench::aside(TEXT);
    assert!(desk.has(|o| matches!(o, Order::Send { text: t, node, .. }
        if *t == text && node == "claude")));
    assert!(!desk.office.is_answering(&id("egeon")));

    // Outra coisa estava na frente: o turno não é dele.
    desk.turn(&[format!("[ED] mensagem de Egeon (Duo)\n\n{text}")]);
    desk.says("Terminei o que você pediu antes.");
    assert_eq!(desk.state(), ErrandState::Waiting);
    desk.turn(&[]);
    assert_eq!(desk.state(), ErrandState::Working);
    desk.says("Falta só o rodapé.");
    let (_, asked) = desk.asked(Lane::Work).unwrap();
    for part in [TEXT, "Falta só o rodapé.", "Pergunta do menu"] {
        assert!(asked.contains(part), "faltou {part:?}");
    }
    desk.answer(Lane::Work, "O menu só espera o rodapé.", json!([]));
    assert_eq!(desk.last_line(), "O menu só espera o rodapé.");
    let errand = desk.duo().errands.remove(0);
    assert_eq!(errand.state, ErrandState::Back);
    assert_eq!(errand.back.as_deref(), Some("Falta só o rodapé."));
}

#[test]
fn d37_nenhum_recado_some_sem_ele_contar() {
    // Leu, e parou sem o app ver a resposta.
    let mut desk = Desk::sent();
    desk.turn(&[]);
    desk.wait(MINUTE);
    assert_eq!(desk.state(), ErrandState::Working);
    desk.wait(2 * MINUTE);
    assert_eq!(desk.state(), ErrandState::Lost);
    assert!(desk.last_line().contains("parou sem responder"));

    let mut desk = Desk::sent();
    desk.scene(vec![]);
    desk.wait(1000);
    assert!(desk.last_line().contains("foi removida"));

    // O modelo falhou duas vezes: vai como veio.
    let mut desk = Desk::sent();
    desk.turn(&[]);
    desk.says("Falta só o rodapé.");
    desk.fail(Lane::Work, "sem rede");
    desk.fail(Lane::Work, "sem rede");
    assert!(desk.last_line().contains("Falta só o rodapé."));
    assert!(desk.asked(Lane::Work).is_none());

    let mut desk = Desk::sent();
    desk.say("Para tudo");
    assert!(desk.has(|o| matches!(o, Order::Withdraw { .. })));
    assert_eq!(desk.state(), ErrandState::Lost);
}

#[test]
fn d37_a_conversa_entre_eles_tem_fim() {
    let mut desk = Desk::sent();
    for turn in 1..=MAX_TURNS {
        desk.turn(&[]);
        desk.says("Qual das duas cores?");
        let (_, asked) = desk.asked(Lane::Work).unwrap();
        assert_eq!(asked.contains("- tell"), turn < MAX_TURNS, "volta {turn}");
        if turn < MAX_TURNS {
            desk.answer(Lane::Work, "", json!([{"do": "tell", "text": "A azul"}]));
            desk.wait(1000);
        }
    }
    desk.answer(Lane::Work, "Ele quer saber a cor.", json!([]));
    assert!(desk.asked(Lane::Work).is_none());
}

#[test]
fn d38_o_recado_responde_a_pergunta_que_esta_na_tela() {
    let mut site = open("w1", "Site", Activity::Asking);
    site.asks.push(Ask {
        question: Some(("Qual cor?".into(), vec!["Azul".into(), "Verde".into()])),
        ..permission("q1", "claude")
    });
    let mut desk = Desk::new();
    desk.scene(vec![site]);
    desk.ask(
        "Diz que é azul",
        json!([{"do": "tell", "bench": "w1", "text": "azul"}]),
    );
    assert!(desk.has(|o| matches!(o, Order::Choose { ask, choice }
        if ask == "q1" && choice == "Azul")));
    assert!(desk.duo().errands.is_empty());
}

#[test]
fn d38_liberar_e_negar_so_o_que_esta_aberto_e_sem_adivinhar_qual() {
    let mut site = open("w1", "Site", Activity::Working);
    let mut second = site.agents[0].clone();
    (second.node, second.maestro) = ("back".into(), false);
    site.agents.push(second);
    site.asks = vec![permission("a1", "claude"), permission("a2", "back")];
    let mut desk = Desk::new();
    desk.scene(vec![site]);
    desk.ask("Libera", json!([{"do": "allow", "bench": "Site"}]));
    assert!(desk.last_line().contains("faltou dizer de qual agente"));
    assert!(!desk.has(|o| matches!(o, Order::Allow { .. })));
    desk.ask(
        "O do back sim, o outro não",
        json!([{"do": "allow", "bench": "Site", "agent": "back"},
               {"do": "deny", "bench": "Site", "agent": "claude", "why": "Não é a hora"}]),
    );
    assert!(desk.has(|o| matches!(o, Order::Allow { ask } if ask == "a2")));
    assert!(desk.has(|o| matches!(o, Order::Refuse { ask, why }
        if ask == "a1" && why == "Não é a hora")));

    let mut desk = Desk::yours(Activity::Ready);
    desk.ask("Libera", json!([{"do": "allow", "bench": "Site"}]));
    assert!(
        desk.last_line()
            .contains("não tem pedido de permissão aberto")
    );
}

#[test]
fn d38_ele_para_reinicia_e_muda_o_time_mas_quem_apaga_e_voce() {
    let mut desk = Desk::yours(Activity::Working);
    desk.ask("Para o site", json!([{"do": "stop", "bench": "Site"}]));
    assert!(
        desk.has(|o| matches!(o, Order::Interrupt { workbench, node: None }
        if workbench == "w1"))
    );
    desk.ask("Reinicia", json!([{"do": "restart", "bench": "Site"}]));
    assert!(desk.has(|o| matches!(o, Order::Restart { node, .. } if node == "claude")));

    desk.ask(
        "Põe um revisor em opus",
        json!([{"do": "agents", "bench": "Site",
                "agents": [{"name": "revisor", "model": "opus"}]}]),
    );
    let reviewer = SpokenAgent {
        name: "revisor".into(),
        role: None,
        cli: None,
        model: Some("opus".into()),
        effort: None,
    };
    assert_eq!(desk.change(), Some(Change::Team(vec![reviewer])));
    desk.ask(
        "Chama de Loja",
        json!([{"do": "rename_bench", "bench": "Site", "title": " Loja "}]),
    );
    assert_eq!(desk.change(), Some(Change::Rename("Loja".into())));
    desk.ask("Fecha", json!([{"do": "close_bench", "bench": "Site"}]));
    assert_eq!(desk.change(), Some(Change::Close));

    let before = desk.orders.len();
    desk.ask(
        "Apaga o site",
        json!([{"do": "remove_bench", "bench": "Site"}]),
    );
    let card = desk.duo().lines.last().unwrap().card.clone().unwrap();
    assert_eq!(card.kind, DuoCardKind::Remove);
    assert_eq!(
        (card.benches, card.name),
        (vec!["w1".into()], Some("Site".into()))
    );
    let after = &desk.orders[before..];
    let only_told = |o: &Order| matches!(o, Order::Write(_) | Order::Notify(_));
    assert!(
        after.iter().all(only_told),
        "nada acontece sem o seu clique: {after:?}"
    );
}

/// Só interromper faria o prazo da tarefa mandar seguir de novo.
#[test]
fn d38_parar_a_bancada_de_uma_tarefa_dele_a_passa_para_voce() {
    let mut desk = Desk::working();
    desk.scene(vec![open(
        "w-chat-rapido",
        "Chat rápido",
        Activity::Working,
    )]);
    desk.ask(
        "Para essa",
        json!([{"do": "stop", "bench": "w-chat-rapido"}]),
    );
    assert_eq!(
        desk.task().state,
        crate::protocol::duo::DuoTaskState::WithYou
    );
}

#[test]
fn d38_o_que_nao_deu_certo_ele_conta() {
    let mut desk = Desk::yours(Activity::Ready);
    desk.ask("Olha o app", json!([{"do": "stop", "bench": "App"}]));
    assert!(desk.last_line().contains("não achei a bancada \"App\""));
    desk.office
        .refused(&id("egeon"), "o CLI \"gpt\" não existe", desk.now);
    assert!(desk.last_line().contains("Isto eu não consegui fazer"));
}
