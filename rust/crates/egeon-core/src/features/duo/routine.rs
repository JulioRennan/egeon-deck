//! As rotinas: o relógio de cada uma, sem saber o que ela olha. Têm vaga
//! própria, então nunca esperam uma tarefa nem fazem uma esperar (D2).

use jiff::civil::{Time, Weekday};
use jiff::tz::TimeZone;
use jiff::{Timestamp, ToSpan, Zoned};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use super::error::DuoError;

const MINUTE_MS: u64 = 60 * 1000;
/// Rodada que passa disto é encerrada e conta como falha.
pub const RUN_LIMIT_MS: u64 = 10 * MINUTE_MS;
pub const RETRY_MS: u64 = 5 * MINUTE_MS;
/// Com o plano no limite, a rodada só adia.
pub const POSTPONE_MS: u64 = 30 * MINUTE_MS;
/// Falhas seguidas até a rotina se pausar (D29).
pub const MAX_FAILURES: u32 = 3;
/// Atraso que não é hora perdida: o relógio pode chegar logo depois da
/// meia-noite numa rotina das 23:59.
const GRACE_MS: u64 = 60 * MINUTE_MS;

/// Hora do dia, "08:00": a hora local, e não um instante, para o horário de
/// verão e a viagem não a deslocarem.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(try_from = "String", into = "String")]
#[schemars(with = "String")]
pub struct TimeOfDay(Time);

impl TryFrom<String> for TimeOfDay {
    type Error = DuoError;

    fn try_from(raw: String) -> Result<Self, DuoError> {
        raw.split_once(':')
            .and_then(|(h, m)| Time::new(h.parse().ok()?, m.parse().ok()?, 0, 0).ok())
            .map(TimeOfDay)
            .ok_or(DuoError::BadTime(raw))
    }
}

impl From<TimeOfDay> for String {
    fn from(time: TimeOfDay) -> String {
        format!("{:02}:{:02}", time.0.hour(), time.0.minute())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case", tag = "kind")]
#[schemars(rename = "DuoRoutineWhen")]
pub enum When {
    Daily { at: TimeOfDay },
    Weekdays { at: TimeOfDay },
    Mondays { at: TimeOfDay },
    Every { minutes: u32 },
}

/// Menos que isto é vigiar, e não uma rotina.
const SHORTEST_MIN: u32 = 5;

impl When {
    /// Como o modelo a diz: o tipo, e a hora ou o intervalo.
    pub fn spoken(kind: &str, at: Option<&str>, minutes: Option<u32>) -> Result<Self, String> {
        if kind == "every" {
            let minutes = minutes.ok_or("faltou de quanto em quanto tempo")?;
            return Ok(When::Every { minutes });
        }
        let at = at.ok_or("faltou a hora")?.to_owned();
        let at = TimeOfDay::try_from(at).map_err(|e| e.to_string())?;
        match kind {
            "daily" => Ok(When::Daily { at }),
            "weekdays" => Ok(When::Weekdays { at }),
            "mondays" => Ok(When::Mondays { at }),
            other => Err(format!("não sei repetir \"{other}\"")),
        }
    }
}

/// O que a rotina pode ler. Quem lê é o core, e ela só recebe o resultado (D8).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
#[schemars(rename = "DuoRoutineSource")]
pub enum Source {
    Workbenches,
    /// Texto de estranhos (D12).
    IssuesAndPrs,
}

/// O que fazer quando a rotina acha algo.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
#[schemars(rename = "DuoRoutineOnFind")]
pub enum OnFind {
    Tell,
    Suggest,
    /// Só onde você escolheu; a tarefa entra na fila como qualquer outra (D30).
    OpenTask,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
#[schemars(rename = "DuoRoutineResult")]
pub enum RunResult {
    Quiet,
    Found,
    Failed,
    /// A hora passou com o app fechado, ou a rodada anterior ainda corria.
    Skipped,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[schemars(rename = "DuoRoutineRun")]
pub struct Run {
    /// quando acabou, em ms
    pub at: u64,
    pub result: RunResult,
}

/// O que você preenche: a rotina sem o relógio dela.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RoutineForm {
    pub name: String,
    pub request: String,
    pub when: When,
    pub looks_at: Vec<Source>,
    pub on_find: OnFind,
    pub always_tell: bool,
}

impl RoutineForm {
    pub fn checked(mut self) -> Result<Self, String> {
        self.name = self.name.trim().chars().take(60).collect();
        self.request = self.request.trim().to_owned();
        self.looks_at.dedup();
        if self.request.is_empty() {
            return Err("diga o que ela faz".to_owned());
        }
        if self.name.is_empty() {
            self.name = self.request.chars().take(40).collect();
        }
        if self.looks_at.is_empty() {
            return Err("escolha o que ela pode olhar".to_owned());
        }
        if matches!(self.when, When::Every { minutes } if minutes < SHORTEST_MIN) {
            return Err(format!("o intervalo é de no mínimo {SHORTEST_MIN} minutos"));
        }
        Ok(self)
    }
}

/// Quantas rodadas a tela mostra; as antigas estão no registro.
const HISTORY: usize = 7;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Routine {
    pub id: String,
    pub name: String,
    /// O pedido, nas suas palavras.
    pub request: String,
    pub when: When,
    #[serde(default)]
    pub looks_at: Vec<Source>,
    pub on_find: OnFind,
    /// Sem novidade, avisa mesmo assim.
    #[serde(default)]
    pub always_tell: bool,
    pub next_at: u64,
    #[serde(default)]
    pub paused: bool,
    /// Falhas seguidas.
    #[serde(default)]
    pub failures: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub retry_at: Option<u64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub running_since: Option<u64>,
    #[serde(default)]
    pub history: Vec<Run>,
    /// O que a última rodada disse.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RoutineEffect {
    /// Gravar a rotina antes de rodar: a próxima hora já está nela, e uma queda
    /// no meio não repete a rodada.
    Run {
        routine: String,
    },
    Stop {
        routine: String,
    },
    TellPaused {
        routine: String,
    },
}

impl Routine {
    pub fn new(id: &str, form: RoutineForm, now: u64, zone: &TimeZone) -> Result<Self, DuoError> {
        Ok(Routine {
            id: id.to_owned(),
            next_at: form.when.next_after(now, zone)?,
            name: form.name,
            request: form.request,
            when: form.when,
            looks_at: form.looks_at,
            on_find: form.on_find,
            always_tell: form.always_tell,
            paused: false,
            failures: 0,
            retry_at: None,
            running_since: None,
            history: vec![],
            last: None,
        })
    }

    /// Muda o que ela faz. A rodada em curso segue, e o histórico fica.
    pub fn edit(&mut self, form: RoutineForm, now: u64, zone: &TimeZone) -> Result<(), DuoError> {
        if form.when != self.when {
            self.next_at = form.when.next_after(now, zone)?;
        }
        self.name = form.name;
        self.request = form.request;
        self.when = form.when;
        self.looks_at = form.looks_at;
        self.on_find = form.on_find;
        self.always_tell = form.always_tell;
        Ok(())
    }

    /// Roda fora de hora. `false` se já está rodando (D27).
    pub fn start(&mut self, now: u64) -> bool {
        if self.running_since.is_some() {
            return false;
        }
        self.retry_at = None;
        self.running_since = Some(now);
        true
    }

    pub fn pause(&mut self) {
        self.paused = true;
        self.retry_at = None;
        self.running_since = None;
    }

    /// O limite do plano não é falha dela (D6).
    pub fn postponed(&mut self, now: u64) {
        self.running_since = None;
        self.retry_at = Some(now + POSTPONE_MS);
    }

    /// `held`: você mandou parar tudo, e nada novo começa (D26).
    pub fn tick(
        &mut self,
        now: u64,
        zone: &TimeZone,
        held: bool,
    ) -> Result<Vec<RoutineEffect>, DuoError> {
        if self.paused {
            return Ok(vec![]);
        }
        let mut effects = vec![];
        if let Some(since) = self.running_since
            && now.saturating_sub(since) >= RUN_LIMIT_MS
        {
            effects.push(RoutineEffect::Stop {
                routine: self.id.clone(),
            });
            effects.extend(self.finish(RunResult::Failed, now));
            return Ok(effects);
        }
        let due = now >= self.next_at;
        let retry = self.retry_at.is_some_and(|at| now >= at);
        if !due && !retry {
            return Ok(effects);
        }
        if due {
            let missed = self.missed(now, zone)?;
            self.next_at = self.when.next_after(now, zone)?;
            if self.running_since.is_some() || held || missed && !retry {
                self.record(RunResult::Skipped, now);
                return Ok(effects);
            }
        }
        if held {
            return Ok(effects);
        }
        self.retry_at = None;
        self.running_since = Some(now);
        effects.push(RoutineEffect::Run {
            routine: self.id.clone(),
        });
        Ok(effects)
    }

    /// A rodada acabou. Falha tenta de novo; na terceira seguida, pausa só esta.
    pub fn finish(&mut self, result: RunResult, now: u64) -> Option<RoutineEffect> {
        self.running_since = None;
        self.record(result, now);
        if result != RunResult::Failed {
            self.failures = 0;
            return None;
        }
        self.failures += 1;
        if self.failures < MAX_FAILURES {
            self.retry_at = Some(now + RETRY_MS);
            return None;
        }
        self.paused = true;
        Some(RoutineEffect::TellPaused {
            routine: self.id.clone(),
        })
    }

    /// O que ela pode mesmo fazer com o achado: quem leu texto de estranhos só
    /// sugere, ainda que esteja marcada para abrir a tarefa (D12).
    pub fn allowed(&self) -> OnFind {
        if self.on_find == OnFind::OpenTask && self.looks_at.contains(&Source::IssuesAndPrs) {
            OnFind::Suggest
        } else {
            self.on_find
        }
    }

    pub fn resume(&mut self, now: u64, zone: &TimeZone) -> Result<(), DuoError> {
        self.next_at = self.when.next_after(now, zone)?;
        self.paused = false;
        self.failures = 0;
        self.retry_at = None;
        Ok(())
    }

    /// O app fechou no meio da rodada: ninguém vai chamar `finish`.
    pub fn interrupted(&mut self, now: u64) -> Option<RoutineEffect> {
        self.running_since?;
        self.finish(RunResult::Failed, now)
    }

    /// Hora marcada de outro dia não se recupera; a que se repete, sim, uma vez.
    fn missed(&self, now: u64, zone: &TimeZone) -> Result<bool, DuoError> {
        if matches!(self.when, When::Every { .. }) || now - self.next_at <= GRACE_MS {
            return Ok(false);
        }
        Ok(local(now, zone)?.date() != local(self.next_at, zone)?.date())
    }

    fn record(&mut self, result: RunResult, at: u64) {
        self.history.push(Run { at, result });
        let extra = self.history.len().saturating_sub(HISTORY);
        self.history.drain(..extra);
    }
}

impl When {
    pub fn next_after(self, now: u64, zone: &TimeZone) -> Result<u64, DuoError> {
        let (at, wanted): (TimeOfDay, fn(Weekday) -> bool) = match self {
            When::Every { minutes: 0 } => return Err(DuoError::BadTime("0 minutos".to_owned())),
            When::Every { minutes } => return Ok(now + u64::from(minutes) * MINUTE_MS),
            When::Daily { at } => (at, |_| true),
            When::Weekdays { at } => (at, |d| !matches!(d, Weekday::Saturday | Weekday::Sunday)),
            When::Mondays { at } => (at, |d| d == Weekday::Monday),
        };
        let bad = |_| DuoError::BadTime(now.to_string());
        let today = local(now, zone)?.date();
        // Oito dias: a segunda de hoje pode já ter passado da hora.
        for ahead in 0..=7 {
            let date = today.checked_add(ahead.days()).map_err(bad)?;
            let moment = date
                .to_datetime(at.0)
                .to_zoned(zone.clone())
                .map_err(bad)?
                .timestamp()
                .as_millisecond();
            let moment = u64::try_from(moment).unwrap_or(0);
            if wanted(date.weekday()) && moment > now {
                return Ok(moment);
            }
        }
        Err(DuoError::BadTime(String::from(at)))
    }
}

fn local(at: u64, zone: &TimeZone) -> Result<Zoned, DuoError> {
    i64::try_from(at)
        .ok()
        .and_then(|ms| Timestamp::from_millisecond(ms).ok())
        .map(|t| t.to_zoned(zone.clone()))
        .ok_or_else(|| DuoError::BadTime(at.to_string()))
}
