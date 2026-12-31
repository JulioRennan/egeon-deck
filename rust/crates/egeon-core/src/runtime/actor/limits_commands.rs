//! As contas do Claude no ator: a rota `/limits`, o tópico `limits` e a leitura
//! do gasto das que não têm limite (decisões 132 e 135).

use std::path::PathBuf;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use super::{Actor, Replier};
use crate::commons::clock::local_date;
use crate::features::usage::limits::{self, LimitsStore};
use crate::features::usage::spend::{self, SpendAccount, SpendStore};
use crate::protocol::handler::{RouteReply, RouteRequest};
use crate::protocol::limits::{DismissLimitAlert, LimitsReport, LimitsState};
use crate::protocol::message::{Event, EventBody, Reply, Topic};
use crate::protocol::route_replies::Done;
use crate::protocol::routes::FeatureRoute;

/// De quanto em quanto se procura o que foi gasto fora do Egeon.
const READ_EVERY: Duration = Duration::from_secs(300);
/// Depois de uma resposta aqui dentro, o respiro antes de ler: a linha de
/// status fala várias vezes por turno.
const READ_SOON: Duration = Duration::from_secs(5);
/// Com modelo sem preço: logo que o app abre, a tabela do Claude Code ainda não
/// chegou.
const READ_UNPRICED: Duration = Duration::from_secs(30);

/// O que o ator guarda das contas, aberto no primeiro uso.
#[derive(Default)]
pub(super) struct Accounts {
    limits: Option<LimitsStore>,
    spend: Option<SpendStore>,
    /// Uma leitura do gasto está em andamento.
    reading: bool,
    /// Quando ler de novo; `None`, já.
    read_at: Option<SystemTime>,
    /// O dia que a tela mostra como hoje.
    day: String,
}

fn seconds(at: SystemTime) -> u64 {
    at.duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

impl Actor {
    fn limits(&mut self) -> &mut LimitsStore {
        let path = self.config.paths.config(limits::FILE);
        self.accounts
            .limits
            .get_or_insert_with(|| LimitsStore::open(path))
    }

    fn spend(&mut self) -> &mut SpendStore {
        let path = self.config.paths.config(spend::FILE);
        self.accounts
            .spend
            .get_or_insert_with(|| SpendStore::open(path))
    }

    fn accounts_view(&mut self) -> LimitsState {
        let now = SystemTime::now();
        self.limits().expire(seconds(now));
        self.spend();
        match (&self.accounts.limits, &self.accounts.spend) {
            (Some(limits), Some(spend)) => limits.view(spend, now),
            _ => LimitsState::default(),
        }
    }

    pub(super) fn limits_event(&mut self) -> Event {
        Event {
            topic: Topic::Limits,
            body: EventBody::Limits(self.accounts_view()),
        }
    }

    fn publish_limits(&mut self) {
        let event = self.limits_event();
        self.publish(&event);
    }

    pub(super) fn limits_tick(&mut self, now: SystemTime) {
        let today = local_date(now);
        let turned = !self.spend().accounts().is_empty() && self.accounts.day != today;
        self.accounts.day = today;
        if self.limits().expire(seconds(now)) || turned {
            self.publish_limits();
        }
        if self.accounts.read_at.is_none_or(|at| now >= at) {
            self.read_spend(now);
        }
    }

    /// Lê, fora do ator, o que as contas sem limite gastaram.
    fn read_spend(&mut self, now: SystemTime) {
        if self.accounts.reading || self.spend().accounts().is_empty() {
            return;
        }
        self.accounts.reading = true;
        self.accounts.read_at = Some(now + READ_EVERY);
        let mut accounts = self.spend().accounts().clone();
        let prices = self.price_table();
        self.blocking(
            move || {
                for account in accounts.values_mut() {
                    account.scan(&prices, now);
                }
                accounts
            },
            Box::new(move |actor, read| {
                actor.accounts.reading = false;
                let stored = match read {
                    Ok(read) => actor.spend().store(read).map_err(|e| e.to_string()),
                    Err(error) => Err(error),
                };
                if let Err(error) = stored {
                    crate::log!("gasto das contas: {error}");
                }
                let mut read = actor.spend().accounts().values();
                if read.any(SpendAccount::has_unpriced) {
                    let soon = now + READ_UNPRICED;
                    actor.accounts.read_at = actor.accounts.read_at.map(|at| at.min(soon));
                }
                actor.publish_limits();
            }),
        );
    }

    pub(super) fn limits_route(
        &mut self,
        route: FeatureRoute,
        request: &RouteRequest,
        reply: Replier,
    ) {
        let answer = if route == FeatureRoute::Limits {
            RouteReply::ok(self.accounts_view())
        } else {
            self.limits_report(request)
        };
        let _ = reply.send(answer);
    }

    fn limits_report(&mut self, request: &RouteRequest) -> RouteReply {
        let report: LimitsReport = match serde_json::from_slice(&request.body) {
            Ok(report) => report,
            Err(error) => return RouteReply::err(400, format!("JSON inválido: {error}")),
        };
        let now = SystemTime::now();
        let done = match &report.unlimited_dir {
            Some(dir) => self.unlimited_account(&report.account, PathBuf::from(dir), now),
            None if report.subscription => self.expected_account(&report.account, now),
            None => self.limited_account(&report, now),
        };
        match done {
            Ok(()) => RouteReply::ok(Done { ok: true }),
            Err(error) => {
                crate::log!("limites: não gravei — {error}");
                RouteReply::err(500, error)
            }
        }
    }

    fn limited_account(&mut self, report: &LimitsReport, now: SystemTime) -> Result<(), String> {
        let changed = self
            .limits()
            .record(report, seconds(now))
            .map_err(|e| e.to_string())?;
        let was_spend = (report.five_hour.is_some() || report.seven_day.is_some())
            && self
                .spend()
                .forget(&report.account)
                .map_err(|e| e.to_string())?;
        if changed || was_spend {
            self.publish_limits();
        }
        Ok(())
    }

    /// Assinatura sem número: a que já se lia como sem limite deixa de ser.
    fn expected_account(&mut self, account: &str, now: SystemTime) -> Result<(), String> {
        let new = self
            .limits()
            .expect(account, seconds(now))
            .map_err(|e| e.to_string())?;
        let was_spend = self.spend().forget(account).map_err(|e| e.to_string())?;
        if new || was_spend {
            self.publish_limits();
        }
        Ok(())
    }

    fn unlimited_account(
        &mut self,
        account: &str,
        dir: PathBuf,
        now: SystemTime,
    ) -> Result<(), String> {
        let unlimited = self
            .limits()
            .unlimited(account, seconds(now))
            .map_err(|e| e.to_string())?;
        if unlimited && dir.is_absolute() {
            self.spend().watch(account, dir);
            let soon = now + READ_SOON;
            let due = self.accounts.read_at.map_or(soon, |at| at.min(soon));
            self.accounts.read_at = Some(due);
        }
        Ok(())
    }

    pub(super) fn dismiss_limit_alert(&mut self, re: u64, d: &DismissLimitAlert) -> Reply {
        if let Err(error) = self.limits().dismiss(&d.account) {
            return Reply::err(re, format!("não gravei: {error}"));
        }
        self.publish_limits();
        Reply::ok(re)
    }

    pub(super) fn set_limit_alerts(&mut self, re: u64, on: bool) -> Reply {
        if let Err(error) = self.limits().set_alerts(on) {
            return Reply::err(re, format!("não gravei: {error}"));
        }
        self.publish_limits();
        Reply::ok(re)
    }
}

#[cfg(test)]
#[path = "limits_tests.rs"]
mod tests;
