//! A bancada que já existe: deixá-la com ele (D35), em espera (D34), direto na
//! pasta do projeto (D36).

use serde_json::json;

use super::model::{Place, Role, Site};
use super::office::{Lane, Move, Order, Report};
use super::tests_office::{Desk, bench, id, seen, site};
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoCardKind, DuoTask, DuoTaskState};

/// Direto na pasta do projeto, com a branch em que ela estiver.
fn folder(bench: &str) -> Site {
    let place = Place {
        root: "/p".into(),
        path: "/p".into(),
        base: "main".into(),
        remote: false,
        since: None,
    };
    Site {
        branch: "main".into(),
        places: vec![place],
        ..site(bench, "x")
    }
}

impl Desk {
    fn with(activity: Activity) -> Self {
        let mut desk = Desk::new();
        desk.scene(vec![bench("w1", "Site", activity)]);
        desk
    }

    fn adopted() -> Self {
        let mut desk = Desk::with(Activity::Ready);
        desk.office
            .adopt_here(&id("egeon"), "w1", desk.now)
            .unwrap();
        desk.collect();
        desk
    }

    fn request(&mut self, title: &str) {
        self.ask(
            &format!("Quero {title}"),
            json!([{"do": "open_task", "bench": "Site", "title": title, "project": "p1",
                    "brief": "na página inicial", "items": ["Aparece", "Funciona"]}]),
        );
    }

    /// O git da bancada foi olhado: ela trabalha aqui.
    fn surveyed(&mut self, place: fn(&str) -> Site) {
        let asked = |o: &Order| matches!(o, Order::Survey { .. });
        let found = self
            .orders
            .iter()
            .position(asked)
            .expect("não olhou a pasta");
        let Order::Survey {
            duo, task, site, ..
        } = self.orders.remove(found)
        else {
            unreachable!()
        };
        let cast = site.cast.clone();
        let site = Site {
            cast,
            ..place(&site.workbench)
        };
        self.office.opened(&duo, &task, Ok(site), self.now);
        self.collect();
        self.wait(1000);
    }

    fn at(&self, title: &str) -> DuoTask {
        let tasks = self.duo().tasks;
        let found = tasks.into_iter().rev().find(|t| t.title == title);
        found.unwrap_or_else(|| panic!("sem a tarefa {title}"))
    }

    /// O último recado para o maestro da bancada que era sua.
    fn told(&mut self) -> String {
        let sent = |o: &Order| matches!(o, Order::Send { node, .. } if node == "claude");
        let found = self.orders.iter().position(sent).expect("nenhum recado");
        let Order::Send { text, .. } = self.orders.remove(found) else {
            unreachable!()
        };
        self.office.read("w1", "claude", &[]);
        self.collect();
        text
    }

    fn reports(&mut self, node: &str, report: Report) {
        self.office.report("w1", node, report, self.now).unwrap();
        self.collect();
        self.wait(1000);
    }

    fn move_on(&mut self, title: &str, what: Move) {
        let task = id(&self.at(title).id);
        self.office
            .act(&id("egeon"), &task, what, self.now)
            .unwrap();
        self.collect();
        self.wait(1000);
    }

    /// O pedido inteiro, da lista até a pronta.
    fn gets_ready(&mut self, files: u32) {
        self.told();
        self.reports("claude", Report::Items(vec![]));
        self.answer(Lane::Work, "", json!([{"do": "approve_list"}]));
        self.wait(1000);
        self.told();
        for item in ["1", "2"] {
            let (item, how) = (item.to_owned(), None);
            self.reports("claude", Report::Done { item, how });
        }
        let mut seen = seen("abc");
        seen.files = files;
        seen.touches_code = files > 0;
        let summary = None;
        self.reports(
            "claude",
            Report::Deliver {
                seen,
                summary,
                show: None,
            },
        );
        let reviewer = self.office.cast("w1").node(Role::Reviewer).to_owned();
        self.office.read("w1", &reviewer, &[]);
        self.reports(&reviewer, Report::Review("1 ok vi\n2 ok vi".into()));
        self.answer(Lane::Work, "Pronta.", json!([{"do": "accept"}]));
    }
}

#[test]
fn d35_assumir_a_parada_nao_diz_nada_a_ela() {
    let mut desk = Desk::adopted();
    let line = desk.duo().lines.last().cloned().unwrap();
    assert!(line.text.contains("Ela fica em espera"));
    assert_eq!(line.card.unwrap().kind, DuoCardKind::Bench);
    let task = desk.at("Site");
    assert_eq!((task.state, task.stays), (DuoTaskState::Standby, true));
    desk.wait(20 * 60 * 1000);
    let touched = |o: &Order| {
        matches!(
            o,
            Order::Send { .. } | Order::Interrupt { .. } | Order::Restart { .. }
        )
    };
    assert!(!desk.has(touched), "ninguém mexe nela");
    assert_eq!(desk.duo().waiting, 0);
    let again = desk.office.adopt_here(&id("egeon"), "w1", desk.now);
    assert!(again.unwrap_err().contains("já está com um Duo"));
}

#[test]
fn d35_assumir_a_que_trabalha_nao_a_para_e_conta_no_que_deu() {
    let mut desk = Desk::with(Activity::Working);
    desk.ask("Cuida do site", json!([{"do": "adopt", "bench": "site"}]));
    assert_eq!(desk.at("Site").state, DuoTaskState::Standby);
    assert!(!desk.has(|o| matches!(o, Order::Send { .. } | Order::Interrupt { .. })));
    assert!(desk.office.attends("w1"));
    desk.office
        .stopped("w1", "claude", false, "Terminei o rodapé.", desk.now);
    desk.collect();
    let (_, asked) = desk.asked(Lane::Work).expect("ele lê o que ela fez");
    assert!(asked.contains("enquanto ela trabalhava"));
    assert!(asked.contains("Terminei o rodapé."));
    desk.answer(Lane::Work, "O rodapé ficou pronto.", json!([]));
    assert_eq!(desk.last_line(), "O rodapé ficou pronto.");
}

#[test]
fn d34_a_bancada_em_espera_nao_ocupa_vaga_e_comeca_com_um_pedido() {
    let mut desk = Desk::new();
    desk.limit(1);
    desk.ask(
        "Abre uma bancada para o site",
        json!([{"do": "open_bench", "title": "Site", "project": "p1"}]),
    );
    desk.bench();
    let task = desk.at("Site");
    assert_eq!((task.state, task.total), (DuoTaskState::Standby, 0));
    assert!(!desk.has(|o| matches!(o, Order::Send { .. })), "sem pedido");
    desk.open_task("Chat rápido");
    desk.bench();
    assert_eq!(desk.at("Chat rápido").state, DuoTaskState::Listing);

    let mut desk = Desk::adopted();
    desk.request("Menu novo");
    desk.surveyed(|b| site(b, "menu"));
    let task = desk.at("Menu novo");
    assert_eq!((task.state, task.total), (DuoTaskState::Listing, 2));
    let brief = desk.told();
    assert!(brief.contains("O usuário deixou esta bancada comigo"));
    assert!(brief.contains("na página inicial"));
}

/// O que ele fez fica, e a bancada continua com ele.
#[test]
fn d34_depois_do_pedido_ela_volta_a_esperar() {
    let mut desk = Desk::adopted();
    desk.request("Menu novo");
    desk.surveyed(|b| site(b, "menu"));
    desk.gets_ready(3);
    assert_eq!(desk.at("Menu novo").state, DuoTaskState::Ready);
    desk.move_on("Menu novo", Move::Merged);
    assert_eq!(desk.at("Menu novo").state, DuoTaskState::Merged);
    assert_eq!(desk.at("Site").state, DuoTaskState::Standby);
    assert!(desk.last_line().contains("volta a esperar um pedido"));

    // Desistir do pedido não a tira dele; encerrar a que espera, sim.
    desk.request("Outro menu");
    desk.surveyed(|b| site(b, "menu"));
    desk.move_on("Outro menu", Move::Drop);
    assert_eq!(desk.at("Site").state, DuoTaskState::Standby);
    desk.move_on("Site", Move::Drop);
    let open = |t: &DuoTask| t.state == DuoTaskState::Standby;
    assert!(!desk.duo().tasks.iter().any(open));
}

#[test]
fn d34_o_pedido_soma_no_que_ja_anda_e_reabre_a_pronta() {
    let mut desk = Desk::adopted();
    desk.request("Menu novo");
    desk.surveyed(|b| site(b, "menu"));
    desk.told();
    desk.request("Rodapé");
    let task = desk.at("Menu novo");
    assert_eq!((task.state, task.total), (DuoTaskState::Listing, 4));
    assert_eq!(task.items[2].id, "3");
    assert!(desk.told().contains("Chegou mais um pedido"));

    let mut desk = Desk::adopted();
    desk.request("Menu novo");
    desk.surveyed(|b| site(b, "menu"));
    desk.gets_ready(3);
    desk.request("Rodapé");
    let task = desk.at("Menu novo");
    assert_eq!(
        (task.state, task.done, task.total),
        (DuoTaskState::Fixing, 2, 4)
    );
    assert!(task.delivery.is_none(), "a entrega não tinha isto");
}

#[test]
fn d36_direto_na_pasta_o_sim_manda_fazer_o_commit() {
    let mut desk = Desk::adopted();
    desk.request("Menu novo");
    desk.surveyed(folder);
    assert!(desk.at("Menu novo").in_place);
    desk.gets_ready(3);
    desk.move_on("Menu novo", Move::Merged);
    assert!(
        desk.last_line()
            .contains("fazer o commit na pasta do projeto")
    );
    assert!(desk.told().contains("Faça o commit nesta branch"));

    // Sem arquivo mexido não há commit a pedir.
    let mut desk = Desk::adopted();
    desk.request("Publicar");
    desk.surveyed(folder);
    desk.gets_ready(0);
    desk.move_on("Publicar", Move::Merged);
    assert!(desk.last_line().contains("Tarefa concluída"));
    let sent: Vec<&Order> = desk
        .orders
        .iter()
        .filter(|o| matches!(o, Order::Send { node, .. } if node == "claude"))
        .collect();
    assert!(sent.is_empty(), "{sent:?}");
}

#[test]
fn d34_a_que_voce_removeu_sai_calada_e_o_pedido_abre_outra() {
    let mut desk = Desk::adopted();
    let lines = desk.duo().lines.len();
    desk.scene(vec![]);
    desk.wait(1000);
    assert_eq!(desk.at("Site").state, DuoTaskState::Dropped);
    assert_eq!(desk.duo().lines.len(), lines);

    // Removida com o pedido na fila: a branch dela guarda o que já foi feito;
    // direto na pasta não havia branch, e a nova é da tarefa.
    for (place, same) in [
        (folder as fn(&str) -> Site, false),
        (|b| site(b, "menu"), true),
    ] {
        let mut desk = Desk::adopted();
        desk.request("Menu novo");
        desk.surveyed(place);
        desk.scene(vec![]);
        desk.wait(1000);
        assert_eq!(desk.at("Menu novo").state, DuoTaskState::Blocked);
        desk.move_on("Menu novo", Move::Retry);
        let opened = desk.orders.iter().find_map(|o| match o {
            Order::Open { branch, again, .. } => Some((branch.clone(), *again)),
            _ => None,
        });
        let (branch, again) = opened.expect("abre outra");
        assert_eq!(again, same);
        assert_eq!(branch == "duo/menu", same, "{branch}");
        assert!(!desk.at("Menu novo").stays);
    }
}

/// O pedido chega a quem você deixou no comando dela, e quem confere é outro.
#[test]
fn d35_o_maestro_dela_continua_sendo_o_maestro() {
    let mut found = bench("w1", "Site", Activity::Ready);
    let mut other = found.agents[0].clone();
    (other.node, other.maestro) = ("revisor".into(), false);
    found.agents.insert(0, other);
    let cast = found.cast().unwrap();
    assert_eq!(
        (cast.maestro.as_str(), cast.reviewer.as_str()),
        ("claude", "revisor")
    );
    found.agents.clear();
    let mut desk = Desk::new();
    desk.scene(vec![found]);
    desk.ask("Cuida do site", json!([{"do": "adopt", "bench": "w1"}]));
    assert!(desk.last_line().contains("não tem nenhum agente"));
}
