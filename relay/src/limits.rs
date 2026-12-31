//! Os limites do relay e a conta de tráfego. O relay público sai do bolso de
//! uma pessoa: eles valem desde o primeiro dia.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::{Duration, Instant};

pub const MEGABYTE: u64 = 1_000_000;

#[derive(Debug, Clone)]
pub struct Limits {
    /// Aparelhos conectados ao mesmo tempo num computador.
    pub devices_per_host: usize,
    pub bytes_per_second: u64,
    /// O que pode passar de uma vez, além do ritmo.
    pub burst: u64,
    pub bytes_per_day: u64,
    pub pairings_per_hour: usize,
    /// Conexões abertas no relay inteiro.
    pub connections: usize,
    pub bytes_per_month: u64,
    /// Para o aperto de mão, a prova e o computador atender a visita.
    pub patience: Duration,
    pub ping: Duration,
    /// Sem um sinal de vida por este tempo, a conexão cai.
    pub silence: Duration,
    /// Exigida do computador; o celular já entra pela lista dele.
    pub access_key: Option<String>,
    /// Há um proxy na frente: o endereço de quem chama vem do
    /// `X-Forwarded-For`. Sem proxy, qualquer um o forjaria.
    pub behind_proxy: bool,
}

impl Default for Limits {
    fn default() -> Self {
        Self {
            devices_per_host: 5,
            bytes_per_second: MEGABYTE,
            burst: 4 * MEGABYTE,
            bytes_per_day: 2_000 * MEGABYTE,
            pairings_per_hour: 10,
            connections: 2_000,
            bytes_per_month: 1_000_000 * MEGABYTE,
            patience: Duration::from_secs(10),
            ping: Duration::from_secs(25),
            silence: Duration::from_secs(90),
            access_key: None,
            behind_proxy: false,
        }
    }
}

#[derive(Debug, thiserror::Error)]
#[error("{name} não é um número: {value:?}")]
pub struct BadSetting {
    name: &'static str,
    value: String,
}

impl Limits {
    pub fn from_env(env: impl Fn(&str) -> Option<String>) -> Result<Self, BadSetting> {
        let number = |name: &'static str, default: u64| match env(name).filter(|v| !v.is_empty()) {
            None => Ok(default),
            Some(value) => value.parse().map_err(|_| BadSetting { name, value }),
        };
        let megabytes = |name, default: u64| {
            number(name, default / MEGABYTE).map(|n| n.saturating_mul(MEGABYTE))
        };
        let count = |name, default: usize| {
            number(name, default as u64).map(|n| usize::try_from(n).unwrap_or(usize::MAX))
        };
        let base = Self::default();
        let rate = megabytes("EGEON_RELAY_MB_PER_SECOND", base.bytes_per_second)?.max(1);
        Ok(Self {
            devices_per_host: count("EGEON_RELAY_DEVICES", base.devices_per_host)?,
            bytes_per_second: rate,
            burst: rate.saturating_mul(4),
            bytes_per_day: megabytes("EGEON_RELAY_MB_PER_DAY", base.bytes_per_day)?,
            pairings_per_hour: count("EGEON_RELAY_PAIRINGS_PER_HOUR", base.pairings_per_hour)?,
            // O teto do semáforo do tokio.
            connections: count("EGEON_RELAY_CONNECTIONS", base.connections)?.min(1 << 20),
            bytes_per_month: megabytes("EGEON_RELAY_MB_PER_MONTH", base.bytes_per_month)?,
            access_key: env("EGEON_RELAY_KEY").filter(|k| !k.is_empty()),
            behind_proxy: env("EGEON_RELAY_BEHIND_PROXY").is_some_and(|v| v == "1"),
            ..base
        })
    }
}

/// O que aconteceu desde que o relay subiu. Só somas: nada aqui aponta para
/// uma pessoa.
#[derive(Debug, Default)]
pub struct Totals {
    pub connections: AtomicU64,
    pub hosts: AtomicU64,
    pub visits: AtomicU64,
    pub refusals: AtomicU64,
    pub bytes: AtomicU64,
    month: Mutex<(i32, u64)>,
}

/// O mês corrido em UTC, como ano*12+mês.
fn month_now() -> i32 {
    let now = jiff::Timestamp::now().to_zoned(jiff::tz::TimeZone::UTC);
    i32::from(now.year()) * 12 + i32::from(now.month())
}

impl Totals {
    fn spend_month(&self, bytes: u64, limit: u64) -> bool {
        let mut month = self.month.lock().unwrap_or_else(PoisonError::into_inner);
        let now = month_now();
        if month.0 != now {
            *month = (now, 0);
        }
        month.1 = month.1.saturating_add(bytes);
        month.1 <= limit
    }

    pub fn month_spent(&self, limit: u64) -> bool {
        !self.spend_month(0, limit)
    }

    /// No formato de texto do Prometheus.
    pub fn render(&self) -> String {
        let month = self.month.lock().unwrap_or_else(PoisonError::into_inner).1;
        let read = |n: &AtomicU64| n.load(Ordering::Relaxed);
        format!(
            "egeon_relay_connections {}\negeon_relay_hosts {}\negeon_relay_visits_total {}\n\
             egeon_relay_refusals_total {}\negeon_relay_bytes_total {}\negeon_relay_month_bytes {month}\n",
            read(&self.connections),
            read(&self.hosts),
            read(&self.visits),
            read(&self.refusals),
            read(&self.bytes),
        )
    }
}

const DAY: Duration = Duration::from_secs(24 * 60 * 60);

struct Account {
    tokens: f64,
    refilled: Instant,
    day: Instant,
    today: u64,
}

/// O tráfego de um computador, repartido por todos os aparelhos dele. É um
/// `Mutex` e não um canal porque cada quadro passa por aqui, e a conta é curta.
pub struct Meter {
    account: Mutex<Account>,
    limits: Limits,
    totals: Arc<Totals>,
}

#[derive(Debug, PartialEq, Eq)]
pub enum Spend {
    /// Pode mandar depois desta espera.
    After(Duration),
    DayOver,
    MonthOver,
}

impl Meter {
    pub fn new(limits: Limits, totals: Arc<Totals>, now: Instant) -> Self {
        #[allow(clippy::cast_precision_loss)]
        let tokens = limits.burst as f64;
        Self {
            account: Mutex::new(Account {
                tokens,
                refilled: now,
                day: now,
                today: 0,
            }),
            limits,
            totals,
        }
    }

    #[allow(clippy::cast_precision_loss)]
    pub fn spend(&self, bytes: usize, now: Instant) -> Spend {
        let mut account = self.account.lock().unwrap_or_else(PoisonError::into_inner);
        if now.duration_since(account.day) >= DAY {
            account.day = now;
            account.today = 0;
        }
        let bytes = bytes as u64;
        if account.today.saturating_add(bytes) > self.limits.bytes_per_day {
            return Spend::DayOver;
        }
        if !self.totals.spend_month(bytes, self.limits.bytes_per_month) {
            return Spend::MonthOver;
        }
        account.today += bytes;
        self.totals.bytes.fetch_add(bytes, Ordering::Relaxed);
        let rate = self.limits.bytes_per_second as f64;
        let earned = now.duration_since(account.refilled).as_secs_f64() * rate;
        account.refilled = now;
        // Negativo é dívida: quem passa do ritmo espera, e o próximo também.
        account.tokens = (account.tokens + earned).min(self.limits.burst as f64) - bytes as f64;
        Spend::After(Duration::from_secs_f64((-account.tokens / rate).max(0.0)))
    }

    /// Dá para esquecer sem perdoar nada: o dia virou ou nada passou.
    pub fn is_idle(&self, now: Instant) -> bool {
        let account = self.account.lock().unwrap_or_else(PoisonError::into_inner);
        account.today == 0 || now.duration_since(account.day) >= DAY
    }
}

#[cfg(test)]
#[allow(clippy::unwrap_used)]
mod tests {
    use super::*;

    fn meter(now: Instant) -> Meter {
        let limits = Limits {
            bytes_per_second: 1_000,
            burst: 2_000,
            bytes_per_day: 10_000,
            ..Limits::default()
        };
        Meter::new(limits, Arc::default(), now)
    }

    #[test]
    fn a_rajada_passa_e_depois_o_ritmo_segura() {
        let now = Instant::now();
        let meter = meter(now);
        assert_eq!(meter.spend(2_000, now), Spend::After(Duration::ZERO));
        assert_eq!(
            meter.spend(500, now),
            Spend::After(Duration::from_millis(500))
        );
        let later = now + Duration::from_secs(2);
        assert_eq!(meter.spend(1_000, later), Spend::After(Duration::ZERO));
    }

    #[test]
    fn o_dia_acaba_e_volta_no_seguinte() {
        let now = Instant::now();
        let meter = meter(now);
        meter.spend(10_000, now);
        assert_eq!(meter.spend(1, now), Spend::DayOver);
        assert!(!meter.is_idle(now));
        let tomorrow = now + DAY;
        assert!(meter.is_idle(tomorrow));
        assert_eq!(meter.spend(1, tomorrow), Spend::After(Duration::ZERO));
    }

    #[test]
    fn o_mes_vale_para_todos() {
        let limits = Limits {
            bytes_per_month: 100,
            ..Limits::default()
        };
        let totals = Arc::new(Totals::default());
        let now = Instant::now();
        let one = Meter::new(limits.clone(), totals.clone(), now);
        let two = Meter::new(limits, totals, now);
        assert_eq!(one.spend(100, now), Spend::After(Duration::ZERO));
        assert_eq!(two.spend(1, now), Spend::MonthOver);
    }

    #[test]
    fn o_ambiente_muda_os_limites_e_erro_de_digitacao_nao_passa() {
        let env = |name: &str| match name {
            "EGEON_RELAY_DEVICES" => Some("2".to_owned()),
            "EGEON_RELAY_KEY" => Some("abre".to_owned()),
            _ => None,
        };
        let limits = Limits::from_env(env).unwrap();
        assert_eq!(limits.devices_per_host, 2);
        assert_eq!(limits.access_key.as_deref(), Some("abre"));
        assert_eq!(limits.bytes_per_day, 2_000 * MEGABYTE);
        assert!(Limits::from_env(|_| Some("dois".to_owned())).is_err());
    }
}
