//! Depois do merge: a bancada que nasceu com a tarefa sai (D43), e o registro
//! fica até você o tirar (D44).

use super::office::{Move, Order, Work};
use super::tests_office::{Desk, bench, id};
use crate::features::activity::model::Activity;
use crate::protocol::duo::{DuoCardKind, DuoTaskState};

impl Desk {
    fn merged(activity: Activity) -> Self {
        let mut desk = Desk::ready();
        desk.scene(vec![bench("w-chat-rapido", "Chat rápido", activity)]);
        desk.act(Move::Merged).unwrap();
        desk
    }

    fn clears(&mut self) -> Option<(Work, bool)> {
        let asked = |o: &Order| matches!(o, Order::Clear { .. });
        let found = self.orders.iter().position(asked)?;
        match self.orders.remove(found) {
            Order::Clear { work, force } => Some((work, force)),
            _ => None,
        }
    }

    fn cleared(&mut self, done: Result<(), &str>) {
        let task = id("chat-rapido");
        let done = done.map_err(str::to_owned);
        self.office.cleared(&id("egeon"), &task, done, self.now);
        self.collect();
        self.wait(1000);
    }
}

#[test]
fn d43_entrou_e_a_bancada_sai_uma_vez_so() {
    let mut desk = Desk::merged(Activity::Ready);
    let (work, force) = desk.clears().expect("a bancada fica à toa");
    assert_eq!(
        (work.site.workbench.as_str(), force),
        ("w-chat-rapido", false)
    );
    desk.wait(5000);
    assert!(desk.clears().is_none(), "já está saindo");
    desk.cleared(Ok(()));
    let task = desk.task();
    assert_eq!(task.state, DuoTaskState::Merged);
    assert_eq!((task.workbench, task.kept), (None, None));
    assert!(task.closed_at.is_some());
    desk.wait(5000);
    assert!(desk.clears().is_none());
}

#[test]
fn d43_quem_ainda_trabalha_nela_termina_antes() {
    let mut desk = Desk::merged(Activity::Working);
    desk.wait(5000);
    assert!(desk.clears().is_none());
    desk.scene(vec![bench("w-chat-rapido", "Chat rápido", Activity::Ready)]);
    desk.wait(1000);
    assert!(desk.clears().is_some());
}

#[test]
fn d43_o_que_so_existe_nela_a_segura_ate_voce_dizer() {
    let mut desk = Desk::merged(Activity::Ready);
    assert!(desk.act(Move::Clear).is_err(), "ainda não ficou nada");
    desk.clears().unwrap();
    let why = "1 arquivo dela não está na main: notas.txt";
    desk.cleared(Err(why));
    assert_eq!(desk.task().kept.as_deref(), Some(why));
    let last = desk.duo().lines.pop().unwrap();
    assert!(last.text.contains("notas.txt"));
    assert_eq!(last.card.unwrap().kind, DuoCardKind::Kept);
    desk.wait(5000);
    assert!(desk.clears().is_none(), "não insiste sozinho");
    desk.act(Move::Clear).unwrap();
    assert!(desk.clears().unwrap().1, "agora é com o seu sim");
    desk.cleared(Ok(()));
    assert_eq!(desk.task().kept, None);
}

#[test]
fn d43_a_desistida_fica_como_hoje() {
    let mut desk = Desk::ready();
    desk.scene(vec![bench("w-chat-rapido", "Chat rápido", Activity::Ready)]);
    desk.act(Move::Drop).unwrap();
    desk.wait(5000);
    assert!(desk.clears().is_none());
}

#[test]
fn d44_so_a_que_terminou_sai_do_historico_e_da_para_voltar() {
    let mut desk = Desk::ready();
    assert!(desk.act(Move::Hide(true)).is_err());
    desk.act(Move::Merged).unwrap();
    let (duo, task) = (id("egeon"), id("chat-rapido"));
    let now = desk.now;
    desk.office.act(&duo, &task, Move::Hide(true), now).unwrap();
    assert!(desk.duo().tasks.is_empty());
    desk.office
        .act(&duo, &task, Move::Hide(false), now)
        .unwrap();
    assert_eq!(desk.duo().tasks.len(), 1);
}
