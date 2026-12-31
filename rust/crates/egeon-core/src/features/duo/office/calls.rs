//! As chamadas ao modelo em curso, e a que cada uma responde.

use std::collections::BTreeMap;

use super::super::model::{DuoId, Wake};

#[derive(Debug, Clone, PartialEq, Eq)]
pub(super) enum What {
    Talk {
        /// As fotos que ele viu, na ordem dos números.
        photos: Vec<String>,
    },
    Work {
        task: DuoId,
        step: String,
        wake: Wake,
    },
    Errand {
        errand: u32,
        /// A primeira chamada falhou: outra falha, e a resposta vai como veio.
        retried: bool,
    },
    Routine {
        key: String,
        since: u64,
    },
}

#[derive(Debug, Default)]
pub(super) struct Calls {
    open: BTreeMap<u64, (DuoId, What)>,
    last: u64,
}

impl Calls {
    pub fn start(&mut self, duo: &DuoId, what: What) -> u64 {
        self.last += 1;
        self.open.insert(self.last, (duo.clone(), what));
        self.last
    }

    /// Nada, se ela foi esquecida nesse meio-tempo.
    pub fn finish(&mut self, call: u64) -> Option<(DuoId, What)> {
        self.open.remove(&call)
    }

    fn of(&self, duo: &DuoId) -> impl Iterator<Item = &What> {
        let mine = self.open.values().filter(move |(d, _)| d == duo);
        mine.map(|(_, what)| what)
    }

    pub fn is_talking(&self, duo: &DuoId) -> bool {
        self.of(duo).any(|w| matches!(w, What::Talk { .. }))
    }

    /// As decisões de bancada em curso.
    pub fn deciding(&self, duo: &DuoId) -> usize {
        let work = |w: &&What| matches!(w, What::Work { .. } | What::Errand { .. });
        self.of(duo).filter(work).count()
    }

    pub fn has_step(&self, duo: &DuoId, wanted: &DuoId, id: &str) -> bool {
        self.of(duo)
            .any(|w| matches!(w, What::Work { task, step, .. } if task == wanted && step == id))
    }

    pub fn has_errand(&self, duo: &DuoId, wanted: u32) -> bool {
        self.of(duo)
            .any(|w| matches!(w, What::Errand { errand, .. } if *errand == wanted))
    }

    /// Tira as respostas a você em curso e devolve quais eram.
    pub fn drop_talk(&mut self, duo: &DuoId) -> Vec<u64> {
        let talks = |(d, what): &(DuoId, What)| d == duo && matches!(what, What::Talk { .. });
        let open = self.open.iter().filter(|(_, c)| talks(c));
        let dropped: Vec<u64> = open.map(|(call, _)| *call).collect();
        self.open.retain(|call, _| !dropped.contains(call));
        dropped
    }

    pub fn forget_routine(&mut self, duo: &DuoId, routine: &str) {
        self.open.retain(|_, (d, what)| {
            d != duo || !matches!(what, What::Routine { key, .. } if key == routine)
        });
    }

    pub fn forget(&mut self, duo: &DuoId) {
        self.open.retain(|_, (d, _)| d != duo);
    }
}
