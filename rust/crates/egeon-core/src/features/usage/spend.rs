//! O gasto das contas que não têm limite: as de chave de API ou atrás de um
//! gateway, em que o Claude Code não informa janela nenhuma (decisão 135). O
//! número sai das conversas gravadas na pasta da conta, com data em cada
//! resposta, e por isso conta também o que foi usado fora do Egeon.

use std::collections::{BTreeMap, HashSet};
use std::fs;
use std::io::{BufRead, BufReader, Seek, SeekFrom};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

use super::ledger::Cursor;
use super::model::TokenUsage;
use super::prices::PriceTable;
use crate::commons::clock::local_date;
use crate::features::agent::claude::usage::dated_entry;
use crate::features::json_file::{PersistError, parse, read_bytes, write_pretty};
use crate::protocol::limits::{AccountSpend, DaySpend};

pub const FILE: &str = "claude-spend.json";

const DAY: Duration = Duration::from_secs(86_400);
/// O período do total e do dia típico.
const PERIOD_DAYS: u32 = 30;
const WEEK_DAYS: u32 = 7;
/// Com menos dias de uso que isto não se diz o que é típico.
const USUAL_MIN_DAYS: usize = 3;
/// Retomar uma conversa copia as respostas antigas para um arquivo novo. O que
/// tem data anterior à última leitura já foi contado; a folga cobre a resposta
/// escrita durante ela.
const RESCAN_SLACK_SECS: u64 = 120;
/// `projects/<projeto>/<sessão>/subagents/…`
const MAX_DEPTH: usize = 6;

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct DayTotal {
    pub dollars: f64,
    /// O que se gastou em modelo ainda sem preço, por chave de tarifa: entra
    /// em `dollars` quando a tabela o trouxer. Até lá, o valor é um piso.
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub unpriced: BTreeMap<String, TokenUsage>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SpendAccount {
    pub dir: PathBuf,
    /// Por dia local, `2026-12-28`.
    pub days: BTreeMap<String, DayTotal>,
    pub cursors: BTreeMap<String, Cursor>,
    /// Quando começou a última leitura, em segundos desde 1970; 0, nunca.
    pub scanned_at: u64,
}

fn seconds(at: SystemTime) -> u64 {
    at.duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

/// Os últimos `count` dias locais, do mais antigo ao de `now`.
fn last_days(now: SystemTime, count: u32) -> Vec<String> {
    (0..count)
        .rev()
        .filter_map(|back| now.checked_sub(DAY * back))
        .map(local_date)
        .collect()
}

impl DayTotal {
    fn add(&mut self, key: String, usage: TokenUsage, prices: &PriceTable) {
        match prices.price(&key) {
            Some(price) => self.dollars += price.cost(&usage),
            None => *self.unpriced.entry(key).or_default() += usage,
        }
    }

    fn reprice(&mut self, prices: &PriceTable) {
        for (key, usage) in std::mem::take(&mut self.unpriced) {
            self.add(key, usage, prices);
        }
    }
}

impl SpendAccount {
    pub fn new(dir: PathBuf) -> Self {
        Self {
            dir,
            ..Self::default()
        }
    }

    /// Lê o que as conversas ganharam desde a última vez. Bloqueia: a primeira
    /// leitura passa por um mês de arquivos.
    pub fn scan(&mut self, prices: &PriceTable, now: SystemTime) {
        let oldest = now.checked_sub(DAY * PERIOD_DAYS).unwrap_or(UNIX_EPOCH);
        let since = match self.scanned_at {
            0 => seconds(oldest),
            at => at.saturating_sub(RESCAN_SLACK_SECS),
        };
        for day in self.days.values_mut() {
            day.reprice(prices);
        }
        let mut files = Vec::new();
        conversations(&self.dir.join("projects"), MAX_DEPTH, oldest, &mut files);
        files.sort();
        let mut seen = HashSet::new();
        for (path, size) in &files {
            self.read(path, *size, since, prices, &mut seen);
        }
        let live: HashSet<String> = files.iter().map(|(p, _)| key(p)).collect();
        self.cursors.retain(|path, _| live.contains(path));
        let first = local_date(oldest);
        self.days.retain(|day, _| *day >= first);
        self.scanned_at = seconds(now);
    }

    fn read(
        &mut self,
        path: &Path,
        size: u64,
        since: u64,
        prices: &PriceTable,
        seen: &mut HashSet<String>,
    ) {
        let mut cursor = self.cursors.get(&key(path)).cloned().unwrap_or_default();
        // Encolheu: foi reescrito, e o que há nele já foi contado.
        if size < cursor.offset {
            cursor.offset = size;
        }
        if size > cursor.offset {
            let Ok(mut file) = fs::File::open(path) else {
                return;
            };
            if file.seek(SeekFrom::Start(cursor.offset)).is_err() {
                return;
            }
            let mut reader = BufReader::with_capacity(1 << 20, file);
            let mut line = Vec::new();
            // A linha que o CLI ainda está escrevendo fica para a próxima.
            while reader.read_until(b'\n', &mut line).is_ok_and(|n| n > 0)
                && line.last() == Some(&b'\n')
            {
                cursor.offset += line.len() as u64;
                if let Some((entry, at)) = dated_entry(&line)
                    && seconds(at) >= since
                    && cursor.last_id.as_ref() != Some(&entry.id)
                    && seen.insert(entry.id.clone())
                {
                    let day = self.days.entry(local_date(at)).or_default();
                    day.add(prices.key(&entry), entry.usage, prices);
                    cursor.last_id = Some(entry.id);
                }
                line.clear();
            }
        }
        self.cursors.insert(key(path), cursor);
    }

    /// O que a tela mostra, no dia de `now`; `None` antes da primeira leitura.
    pub fn view(&self, now: SystemTime) -> Option<AccountSpend> {
        if self.scanned_at == 0 {
            return None;
        }
        let period = last_days(now, PERIOD_DAYS);
        let dollars = |day: &String| self.days.get(day).map_or(0.0, |d| d.dollars);
        let today = period.last().map_or(0.0, dollars);
        let mut others: Vec<f64> = period
            .iter()
            .rev()
            .skip(1)
            .map(dollars)
            .filter(|v| *v > 0.0)
            .collect();
        others.sort_by(f64::total_cmp);
        // A mediana: um dia de gasto fora do comum não muda o que é típico.
        let usual_day = (others.len() >= USUAL_MIN_DAYS).then(|| {
            let half = others.len() / 2;
            if others.len() % 2 == 1 {
                others[half]
            } else {
                f64::midpoint(others[half - 1], others[half])
            }
        });
        Some(AccountSpend {
            today,
            usual_day,
            month: period.iter().map(dollars).sum(),
            days: last_days(now, WEEK_DAYS)
                .into_iter()
                .map(|date| DaySpend {
                    dollars: dollars(&date),
                    date,
                })
                .collect(),
            unpriced: self.has_unpriced(),
        })
    }

    pub fn has_unpriced(&self) -> bool {
        self.days.values().any(|day| !day.unpriced.is_empty())
    }
}

fn key(path: &Path) -> String {
    path.to_string_lossy().into_owned()
}

/// As conversas mexidas depois de `oldest`, com o tamanho.
fn conversations(dir: &Path, depth: usize, oldest: SystemTime, out: &mut Vec<(PathBuf, u64)>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let Ok(meta) = entry.metadata() else { continue };
        let path = entry.path();
        if meta.is_dir() {
            if depth > 0 {
                conversations(&path, depth - 1, oldest, out);
            }
        } else if path.extension().is_some_and(|e| e == "jsonl")
            && meta.modified().is_ok_and(|at| at >= oldest)
        {
            out.push((path, meta.len()));
        }
    }
}

/// As contas sem limite, por nome da pasta.
#[derive(Debug)]
pub struct SpendStore {
    path: PathBuf,
    accounts: BTreeMap<String, SpendAccount>,
}

impl SpendStore {
    pub fn open(path: PathBuf) -> Self {
        let accounts = read_bytes(&path)
            .and_then(|bytes| parse(&bytes).ok())
            .unwrap_or_default();
        Self { path, accounts }
    }

    pub fn accounts(&self) -> &BTreeMap<String, SpendAccount> {
        &self.accounts
    }

    /// A conta se mostrou sem limite: passa a ser lida.
    pub fn watch(&mut self, account: &str, dir: PathBuf) {
        self.accounts
            .entry(account.to_owned())
            .or_insert_with(|| SpendAccount::new(dir));
    }

    /// A conta passou a ter limite; `true` se era lida.
    pub fn forget(&mut self, account: &str) -> Result<bool, PersistError> {
        if self.accounts.remove(account).is_none() {
            return Ok(false);
        }
        write_pretty(&self.path, &self.accounts)?;
        Ok(true)
    }

    /// Guarda o que uma leitura devolveu; a conta esquecida no meio dela não
    /// volta.
    pub fn store(&mut self, read: BTreeMap<String, SpendAccount>) -> Result<(), PersistError> {
        for (name, account) in read {
            if let Some(slot) = self.accounts.get_mut(&name) {
                *slot = account;
            }
        }
        write_pretty(&self.path, &self.accounts)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const NOW: u64 = 1_798_459_200;

    fn at(secs: u64) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(secs)
    }

    /// Uma resposta do Opus 5.5 com `output` tokens de saída (US$ 20 o milhão).
    fn answer(id: &str, when: u64, output: u64) -> String {
        let stamp = jiff::Timestamp::from_second(when.cast_signed()).unwrap();
        format!(
            r#"{{"type":"assistant","timestamp":"{stamp}","message":{{"id":"{id}","model":"claude-opus-5-5","usage":{{"input_tokens":0,"output_tokens":{output}}}}}}}"#
        ) + "\n"
    }

    fn write(path: &Path, text: &str) {
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        let before = fs::read_to_string(path).unwrap_or_default();
        fs::write(path, before + text).unwrap();
        let file = fs::File::options().write(true).open(path).unwrap();
        file.set_modified(at(NOW)).unwrap();
    }

    fn today(account: &SpendAccount) -> f64 {
        account.view(at(NOW)).unwrap().today
    }

    #[test]
    fn soma_uma_vez_cada_resposta_com_as_dos_subagentes() {
        let home = tempfile::tempdir().unwrap();
        let project = home.path().join("projects/p");
        let prices = PriceTable::from_built_in();
        let mut account = SpendAccount::new(home.path().to_path_buf());
        assert_eq!(account.view(at(NOW)), None);

        let line = answer("a", NOW - 60, 100_000);
        write(&project.join("s1.jsonl"), &(line.clone() + &line));
        write(
            &project.join("s1/subagents/x.jsonl"),
            &answer("b", NOW - 50, 50_000),
        );
        account.scan(&prices, at(NOW));
        assert!((today(&account) - 3.0).abs() < 1e-9);

        // Nada novo, nada somado; a linha pela metade espera.
        write(&project.join("s1.jsonl"), line.trim_end());
        account.scan(&prices, at(NOW + 1000));
        assert!((today(&account) - 3.0).abs() < 1e-9);
    }

    #[test]
    fn conversa_retomada_nao_conta_o_passado_de_novo() {
        let home = tempfile::tempdir().unwrap();
        let project = home.path().join("projects/p");
        let prices = PriceTable::from_built_in();
        let mut account = SpendAccount::new(home.path().to_path_buf());
        let old = answer("a", NOW - 3000, 100_000);
        write(&project.join("s1.jsonl"), &old);
        account.scan(&prices, at(NOW - 1000));
        write(
            &project.join("s2.jsonl"),
            &(old + &answer("b", NOW - 500, 50_000)),
        );
        account.scan(&prices, at(NOW));
        assert!((today(&account) - 3.0).abs() < 1e-9);
    }

    #[test]
    fn o_dia_tipico_e_a_mediana_e_ignora_hoje_e_os_dias_parados() {
        let days = [(1, 10.0), (2, 500.0), (3, 20.0), (6, 30.0), (40, 9.0)];
        let mut account = SpendAccount {
            scanned_at: NOW,
            ..SpendAccount::default()
        };
        let mut put = |back: u32, dollars: f64| {
            let total = DayTotal {
                dollars,
                ..DayTotal::default()
            };
            account.days.insert(local_date(at(NOW) - DAY * back), total);
        };
        put(0, 99.0);
        for (back, dollars) in days {
            put(back, dollars);
        }
        let view = account.view(at(NOW)).unwrap();
        assert_eq!(view.usual_day, Some(25.0));
        assert!((view.month - 659.0).abs() < 1e-9);
        let week: Vec<f64> = view.days.iter().map(|d| d.dollars).collect();
        assert_eq!(week, [30.0, 0.0, 0.0, 20.0, 500.0, 10.0, 99.0]);
    }

    #[test]
    fn modelo_sem_preco_e_piso_ate_o_preco_chegar() {
        let home = tempfile::tempdir().unwrap();
        let line = answer("a", NOW - 60, 100_000).replace("claude-opus-5-5", "modelo-novo");
        write(&home.path().join("projects/p/s.jsonl"), &line);
        let mut account = SpendAccount::new(home.path().to_path_buf());
        account.scan(&PriceTable::from_built_in(), at(NOW));
        let view = account.view(at(NOW)).unwrap();
        assert!(view.unpriced);
        assert_eq!(view.usual_day, None);

        // A tabela do Claude Code chega depois da primeira leitura.
        let mut prices = PriceTable::from_built_in();
        let price = prices.models["claude-opus-5-5"].clone();
        prices.models.insert("modelo-novo".into(), price);
        account.scan(&prices, at(NOW));
        let view = account.view(at(NOW)).unwrap();
        assert!(!view.unpriced && (view.today - 2.0).abs() < 1e-9);
        account.scan(&prices, at(NOW));
        assert!((today(&account) - 2.0).abs() < 1e-9);
    }
}
