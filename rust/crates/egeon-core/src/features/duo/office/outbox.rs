//! O que sai do Duo para o runtime, na ordem em que foi pedido.

use super::super::notice::{self, Said};
use super::{Order, Write};

#[derive(Debug, Default)]
pub(super) struct Outbox {
    orders: Vec<Order>,
    /// O que ele falou desde a última entrega.
    said: Vec<Said>,
    /// Mudou algo que se vê.
    changed: bool,
}

impl Outbox {
    pub fn push(&mut self, order: Order) {
        self.orders.push(order);
    }

    pub fn extend(&mut self, orders: Vec<Order>) {
        self.orders.extend(orders);
    }

    /// A resposta desta chamada já não serve. O pedido pode nem ter saído
    /// ainda, se as duas falas vieram juntas.
    pub fn cancel(&mut self, call: u64) {
        self.orders
            .retain(|o| !matches!(o, Order::Ask { call: c, .. } if *c == call));
        self.push(Order::Cancel { call });
    }

    pub fn write(&mut self, write: Write) {
        self.push(Order::Write(write));
    }

    pub fn announce(&mut self, said: Said) {
        self.said.push(said);
    }

    /// A tela tem de se refazer.
    pub fn touch(&mut self) {
        self.changed = true;
    }

    /// Os avisos do que ele disse de uma vez vão juntos, no fim.
    pub fn take(&mut self) -> Vec<Order> {
        let notices = notice::gather(std::mem::take(&mut self.said));
        self.orders.extend(notices.into_iter().map(Order::Notify));
        std::mem::take(&mut self.orders)
    }

    pub fn take_changed(&mut self) -> bool {
        std::mem::take(&mut self.changed)
    }
}
