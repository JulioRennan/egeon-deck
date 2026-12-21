//! A aba "Recentes" da barra lateral (ADR-082, decisões 69 e 106): as
//! bancadas cuja conversa andou nos últimos 7 dias, de pé ou não, e as de pé,
//! da que conversou por último para a mais antiga, separadas em quem conversou
//! nas últimas 24 horas e o resto. Conversar é a sua mensagem ou o fim de
//! turno endereçado a você; trabalhar ou esperar não mexe na ordem.

use std::cmp::Ordering;
use std::collections::HashMap;
use std::time::{Duration, SystemTime};

/// A janela das "últimas 24 horas".
pub const WINDOW: Duration = Duration::from_secs(24 * 3600);

/// Até quando uma bancada fechada continua na lista: fechar não é esquecer.
pub const KEEP: Duration = Duration::from_secs(7 * 24 * 3600);

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct ActiveWorkbenches {
    pub recent: Vec<usize>,
    pub stale: Vec<usize>,
}

impl ActiveWorkbenches {
    /// `last_active` é o `lastEvent` do cronômetro de cada bancada, de pé ou
    /// não. Bancada de pé que nunca rodou (a
    /// recém-criada) é atual, no fim delas — não está parada há 24 horas, só
    /// não há o que ordenar nela. Empate pela posição na lista, para a ordem não
    /// pular entre um quadro e outro. `now` é parâmetro para o teste andar o
    /// relógio.
    pub fn new(live: &[usize], last_active: &HashMap<usize, SystemTime>, now: SystemTime) -> Self {
        let within = |date: &SystemTime, window: Duration| {
            // Instante no futuro (relógio mexido) conta como agora.
            now.duration_since(*date)
                .map_or(true, |elapsed| elapsed < window)
        };
        let mut sorted: Vec<usize> = live.to_vec();
        sorted.extend(
            last_active
                .iter()
                .filter(|(_, date)| within(date, KEEP))
                .map(|(index, _)| *index),
        );
        sorted.sort_unstable();
        sorted.dedup();
        sorted.sort_by(|a, b| match (last_active.get(a), last_active.get(b)) {
            (Some(x), Some(y)) if x != y => y.cmp(x),
            (Some(_), None) => Ordering::Less,
            (None, Some(_)) => Ordering::Greater,
            _ => a.cmp(b),
        });
        let mut out = ActiveWorkbenches::default();
        for index in sorted {
            let recent = last_active
                .get(&index)
                .is_none_or(|date| within(date, WINDOW));
            if recent {
                out.recent.push(index);
            } else {
                out.stale.push(index);
            }
        }
        out
    }

    pub fn is_empty(&self) -> bool {
        self.recent.is_empty() && self.stale.is_empty()
    }
}
