//! O celular que perde a rede no meio de um envio não sabe se o comando chegou
//! e manda de novo com a mesma chave. Aqui o segundo ganha a resposta do
//! primeiro, sem rodar outra vez.

use std::collections::{HashMap, VecDeque};

use crate::protocol::message::Reply;

/// Respostas lembradas, somando todos os aparelhos.
const KEEP: usize = 512;

type Key = (String, String);
/// O cliente da conexão e o `id` do comando nela.
type Ask = (u64, u64);

struct Slot {
    ask: Ask,
    reply: Option<Reply>,
}

#[derive(Default)]
pub struct Ledger {
    slots: HashMap<Key, Slot>,
    order: VecDeque<Key>,
    waiting: HashMap<Ask, Key>,
}

pub enum Seen {
    /// Nunca visto: pode rodar.
    New,
    /// Já rodou; a resposta, com o `re` de agora.
    Done(Reply),
    /// Ainda roda: a resposta vai para quem perguntou por último.
    Running,
}

impl Ledger {
    pub fn check(&mut self, device: &str, key: &str, ask: Ask) -> Seen {
        let key = (device.to_owned(), key.to_owned());
        if let Some(slot) = self.slots.get_mut(&key) {
            if let Some(reply) = &slot.reply {
                return Seen::Done(Reply {
                    re: ask.1,
                    ..reply.clone()
                });
            }
            slot.ask = ask;
            return Seen::Running;
        }
        if self.order.len() >= KEEP
            && let Some(old) = self.order.pop_front()
        {
            self.slots.remove(&old);
            self.waiting.retain(|_, k| *k != old);
        }
        self.order.push_back(key.clone());
        self.waiting.insert(ask, key.clone());
        self.slots.insert(key, Slot { ask, reply: None });
        Seen::New
    }

    /// A resposta de um comando saiu. Devolve para quem mais ela tem de ir: a
    /// conexão nova do mesmo aparelho.
    pub fn answered(&mut self, client: u64, reply: &Reply) -> Option<(u64, Reply)> {
        let key = self.waiting.remove(&(client, reply.re))?;
        let slot = self.slots.get_mut(&key)?;
        slot.reply = Some(reply.clone());
        let (now, re) = slot.ask;
        (now != client).then(|| {
            let reply = Reply {
                re,
                ..reply.clone()
            };
            (now, reply)
        })
    }
}
