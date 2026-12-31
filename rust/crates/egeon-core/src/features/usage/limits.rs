//! Os limites de uso de cada conta do Claude (decisão 132). O Claude Code só os
//! conta à linha de status de cada terminal, e cada terminal só sabe o da
//! última resposta DELE: aqui os relatos viram um número por conta.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::SystemTime;

use serde::{Deserialize, Serialize};

use super::spend::SpendStore;
use crate::features::json_file::{PersistError, parse, read_bytes, write_pretty};
use crate::protocol::limits::{AccountLimits, LimitWindow, LimitsReport, LimitsState};

pub const FILE: &str = "claude-limits.json";

/// Dois relatos com o fim da janela a menos disto são da mesma janela.
const SAME_WINDOW_SECS: u64 = 120;

/// A partir daqui a semana vira aviso.
const WEEK_ALERT: f64 = 80.0;

/// Uma conta com limite também fica sem janelas entre a renovação e o próximo
/// uso. Só depois de uma semana inteira sem número ela pode ter virado conta
/// sem limite.
const FORGET_AFTER_SECS: u64 = 8 * 86_400;

#[derive(Debug, Default, Serialize, Deserialize)]
#[serde(default)]
struct Saved {
    accounts: Vec<AccountLimits>,
    /// Por conta, o fim da semana cujo aviso você fechou.
    dismissed: BTreeMap<String, u64>,
    /// O aviso da semana está desligado, em todas as contas.
    alerts_off: bool,
}

#[derive(Debug)]
pub struct LimitsStore {
    path: PathBuf,
    saved: Saved,
}

impl LimitsStore {
    pub fn open(path: PathBuf) -> Self {
        let saved = read_bytes(&path)
            .and_then(|bytes| parse(&bytes).ok())
            .unwrap_or_default();
        Self { path, saved }
    }

    /// Todas as contas em ordem de nome, para a tela não trocar uma pela outra
    /// a cada resposta.
    pub fn view(&self, spend: &SpendStore, now: SystemTime) -> LimitsState {
        let mut accounts = self.saved.accounts.clone();
        for account in &mut accounts {
            let closed = self.saved.dismissed.get(&account.account);
            account.seven_day_alert = !self.saved.alerts_off
                && account.seven_day.is_some_and(|w| {
                    w.used_percentage >= WEEK_ALERT
                        && closed.is_none_or(|end| w.resets_at.abs_diff(*end) > SAME_WINDOW_SECS)
                });
        }
        accounts.extend(spend.accounts().iter().filter_map(|(name, account)| {
            Some(AccountLimits {
                account: name.clone(),
                five_hour: None,
                seven_day: None,
                changed_at: account.scanned_at,
                seven_day_alert: false,
                waiting: false,
                spend: Some(account.view(now)?),
            })
        }));
        accounts.sort_by(|a, b| a.account.cmp(&b.account));
        LimitsState {
            accounts,
            week_alerts: !self.saved.alerts_off,
        }
    }

    /// Soma um relato; `true` se algum número mudou.
    pub fn record(&mut self, report: &LimitsReport, now: u64) -> Result<bool, PersistError> {
        let known = self
            .saved
            .accounts
            .iter()
            .position(|a| a.account == report.account);
        let before = known.map(|at| &self.saved.accounts[at]);
        let five_hour = newer(before.and_then(|a| a.five_hour), report.five_hour, now);
        let seven_day = newer(before.and_then(|a| a.seven_day), report.seven_day, now);
        let same = before.map_or(five_hour.is_none() && seven_day.is_none(), |a| {
            a.five_hour == five_hour && a.seven_day == seven_day
        });
        if same {
            return Ok(false);
        }
        let account = AccountLimits {
            account: report.account.clone(),
            five_hour,
            seven_day,
            changed_at: now,
            seven_day_alert: false,
            waiting: false,
            spend: None,
        };
        match known {
            Some(at) => self.saved.accounts[at] = account,
            None => self.saved.accounts.push(account),
        }
        write_pretty(&self.path, &self.saved)?;
        Ok(true)
    }

    /// A conta tem assinatura e o número dela ainda não veio; `true` se era
    /// desconhecida.
    pub fn expect(&mut self, account: &str, now: u64) -> Result<bool, PersistError> {
        if self.saved.accounts.iter().any(|a| a.account == account) {
            return Ok(false);
        }
        self.saved.accounts.push(AccountLimits {
            account: account.to_owned(),
            five_hour: None,
            seven_day: None,
            changed_at: now,
            seven_day_alert: false,
            waiting: true,
            spend: None,
        });
        write_pretty(&self.path, &self.saved)?;
        Ok(true)
    }

    /// A conta respondeu sem informar limite: `true` se ela não tem mesmo.
    pub fn unlimited(&mut self, account: &str, now: u64) -> Result<bool, PersistError> {
        let Some(at) = self
            .saved
            .accounts
            .iter()
            .position(|a| a.account == account)
        else {
            return Ok(true);
        };
        let known = &self.saved.accounts[at];
        if !known.waiting && known.changed_at + FORGET_AFTER_SECS > now {
            return Ok(false);
        }
        self.saved.accounts.remove(at);
        write_pretty(&self.path, &self.saved)?;
        Ok(true)
    }

    /// Fecha o aviso da semana corrente da conta.
    pub fn dismiss(&mut self, account: &str) -> Result<(), PersistError> {
        let week = self
            .saved
            .accounts
            .iter()
            .find(|a| a.account == account)
            .and_then(|a| a.seven_day);
        if let Some(week) = week {
            self.saved
                .dismissed
                .insert(account.to_owned(), week.resets_at);
            write_pretty(&self.path, &self.saved)?;
        }
        Ok(())
    }

    pub fn set_alerts(&mut self, on: bool) -> Result<(), PersistError> {
        self.saved.alerts_off = !on;
        write_pretty(&self.path, &self.saved)
    }

    /// Tira as janelas que já renovaram; `true` se tirou alguma.
    pub fn expire(&mut self, now: u64) -> bool {
        let mut changed = false;
        for account in &mut self.saved.accounts {
            for window in [&mut account.five_hour, &mut account.seven_day] {
                if window.is_some_and(|w| w.resets_at <= now) {
                    *window = None;
                    changed = true;
                }
            }
        }
        changed
    }
}

/// Um terminal parado repete o número antigo dele: dentro da mesma janela o uso
/// só cresce, e vale o maior; entre janelas, a que termina depois.
fn newer(
    before: Option<LimitWindow>,
    report: Option<LimitWindow>,
    now: u64,
) -> Option<LimitWindow> {
    let live = |w: &LimitWindow| w.resets_at > now;
    match (before.filter(live), report.filter(live)) {
        (Some(old), Some(new)) if old.resets_at.abs_diff(new.resets_at) <= SAME_WINDOW_SECS => {
            Some(if new.used_percentage > old.used_percentage {
                new
            } else {
                old
            })
        }
        (Some(old), Some(new)) if old.resets_at > new.resets_at => Some(old),
        (old, new) => new.or(old),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn window(used_percentage: f64, resets_at: u64) -> Option<LimitWindow> {
        Some(LimitWindow {
            used_percentage,
            resets_at,
        })
    }

    fn report(account: &str, five_hour: Option<LimitWindow>) -> LimitsReport {
        LimitsReport {
            account: account.to_owned(),
            five_hour,
            seven_day: None,
            unlimited_dir: None,
            subscription: false,
        }
    }

    fn view(store: &LimitsStore) -> LimitsState {
        let none = SpendStore::open(PathBuf::from("/nao-existe"));
        store.view(&none, SystemTime::now())
    }

    fn used(store: &LimitsStore) -> Option<f64> {
        view(store).accounts[0].five_hour.map(|w| w.used_percentage)
    }

    #[test]
    fn terminal_parado_nao_faz_o_numero_voltar() {
        let dir = tempfile::tempdir().unwrap();
        let mut store = LimitsStore::open(dir.path().join(FILE));
        assert!(store.record(&report("a", window(40.0, 5000)), 100).unwrap());
        assert!(!store.record(&report("a", window(12.0, 5000)), 101).unwrap());
        assert_eq!(used(&store), Some(40.0));
        assert!(store.record(&report("a", window(41.5, 5001)), 102).unwrap());
        assert_eq!(used(&store), Some(41.5));
        // A janela seguinte começa de baixo.
        assert!(
            store
                .record(&report("a", window(2.0, 23000)), 5002)
                .unwrap()
        );
        assert_eq!(used(&store), Some(2.0));
    }

    #[test]
    fn a_janela_que_renovou_sai_e_a_conta_fica() {
        let dir = tempfile::tempdir().unwrap();
        let mut store = LimitsStore::open(dir.path().join(FILE));
        store.record(&report("a", window(90.0, 5000)), 100).unwrap();
        assert!(!store.expire(4999));
        assert!(store.expire(5000));
        assert_eq!(used(&store), None);
        assert_eq!(view(&store).accounts.len(), 1);
    }

    #[test]
    fn as_contas_ficam_em_ordem_de_nome_e_sobrevivem_ao_disco() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(FILE);
        let mut store = LimitsStore::open(path.clone());
        store.record(&report("b", window(2.0, 5000)), 100).unwrap();
        store.record(&report("a", window(1.0, 5000)), 101).unwrap();
        store.record(&report("b", window(3.0, 5000)), 102).unwrap();
        assert!(!store.record(&report("c", None), 103).unwrap());
        let names: Vec<String> = view(&LimitsStore::open(path))
            .accounts
            .into_iter()
            .map(|a| a.account)
            .collect();
        assert_eq!(names, ["a", "b"]);
    }

    #[test]
    fn o_aviso_da_semana_fechado_so_volta_na_seguinte() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(FILE);
        let mut store = LimitsStore::open(path.clone());
        let week = |store: &mut LimitsStore, used, end, now| {
            let mut report = report("a", None);
            report.seven_day = window(used, end);
            store.record(&report, now).unwrap();
            view(store).accounts[0].seven_day_alert
        };
        assert!(!week(&mut store, 79.0, 5000, 100));
        assert!(week(&mut store, 80.0, 5000, 101));
        store.dismiss("a").unwrap();
        let mut store = LimitsStore::open(path);
        assert!(!week(&mut store, 91.0, 5001, 102));
        assert!(!week(&mut store, 10.0, 900_000, 5002));
        assert!(week(&mut store, 85.0, 900_000, 5003));
    }

    #[test]
    fn desligado_o_aviso_da_semana_nao_aparece_em_conta_nenhuma() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(FILE);
        let mut store = LimitsStore::open(path.clone());
        let mut report = report("a", None);
        report.seven_day = window(85.0, 5000);
        store.record(&report, 100).unwrap();
        store.set_alerts(false).unwrap();
        let mut store = LimitsStore::open(path);
        assert!(!view(&store).week_alerts);
        assert!(!view(&store).accounts[0].seven_day_alert);
        store.set_alerts(true).unwrap();
        assert!(view(&store).accounts[0].seven_day_alert);
    }

    #[test]
    fn assinatura_sem_numero_espera_ate_ele_chegar() {
        let dir = tempfile::tempdir().unwrap();
        let mut store = LimitsStore::open(dir.path().join(FILE));
        assert!(store.expect("a", 100).unwrap());
        assert!(!store.expect("a", 101).unwrap());
        assert!(view(&store).accounts[0].waiting);
        store.record(&report("a", window(3.0, 5000)), 102).unwrap();
        assert!(!view(&store).accounts[0].waiting);
        assert!(!store.expect("a", 103).unwrap());
        assert_eq!(used(&store), Some(3.0), "o número que se tem fica");

        store.expect("b", 100).unwrap();
        assert!(store.unlimited("b", 101).unwrap(), "trocou por uma chave");
    }

    #[test]
    fn so_vira_sem_limite_quem_nunca_teve_ou_parou_de_ter() {
        let dir = tempfile::tempdir().unwrap();
        let mut store = LimitsStore::open(dir.path().join(FILE));
        assert!(store.unlimited("chave", 100).unwrap());
        store.record(&report("a", window(1.0, 5000)), 100).unwrap();
        store.expire(6000);
        assert!(!store.unlimited("a", 6000).unwrap());
        assert!(store.unlimited("a", 100 + FORGET_AFTER_SECS).unwrap());
        assert!(view(&store).accounts.is_empty());
    }
}
