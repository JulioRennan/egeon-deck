//! Os arquivos do Duo:
//!
//! ```text
//! duos/<id>/duo.json              a ficha
//! duos/<id>/trabalhos/<id>.json   cada tarefa, inteira
//! duos/<id>/rotinas.json          as rotinas
//! duos/<id>/recados.json          os recados fora de tarefa, e o que voltou
//! duos/<id>/memoria.json          o que ela disse e vale sempre
//! duos/<id>/conversa.jsonl        as falas, só anexa
//! duos/<id>/registro.jsonl        o que aconteceu, só anexa
//! duos/<id>/fotos/                as fotos que você mandou
//! duos-dispensados/<id>-<hora>/   o Duo que você dispensou, inteiro
//! ```
//!
//! O que muda no lugar é JSON trocado de uma vez; JSONL fica para o que só
//! cresce. A verdade é o arquivo da tarefa: se o app cair entre ele e o
//! registro, falta uma linha no registro e nenhum estado se perde.
//!
//! Funções síncronas: o core as chama de `spawn_blocking`, com um dono só.

use std::collections::BTreeMap;
use std::fs;
use std::io::{Read, Seek, SeekFrom, Write as _};
use std::path::{Path, PathBuf};

use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};

use super::book::{Book, Duo};
use super::model::{DuoId, Profile, Task};
use super::office::{LINES, Room, Write};
use super::photos;
use super::routine::Routine;
use super::talk::{Fact, Line};
use crate::features::json_file::{PersistError, parse, read_bytes, write_pretty};

pub const DIRECTORY: &str = "duos";
const PROFILE: &str = "duo.json";
const TASKS: &str = "trabalhos";
const ROUTINES: &str = "rotinas.json";
const ERRANDS: &str = "recados.json";
const LOG: &str = "registro.jsonl";
const TALK: &str = "conversa.jsonl";
const MEMORY: &str = "memoria.json";
const DISMISSED: &str = "duos-dispensados";

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LogEntry {
    pub at: u64,
    pub text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub task: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub step: Option<String>,
}

#[derive(Debug, Default)]
pub struct Loaded {
    pub book: Book,
    pub rooms: BTreeMap<DuoId, Room>,
    /// Arquivos que não abriram, já com outro nome: no lugar de antes, a
    /// gravação seguinte passaria por cima do que ainda dá para recuperar.
    pub broken: Vec<PathBuf>,
}

impl Loaded {
    fn read<T: DeserializeOwned>(&mut self, file: &Path) -> Option<T> {
        let bytes = read_bytes(file)?;
        match parse(&bytes) {
            Ok(value) => Some(value),
            Err(_) => {
                let aside = file.with_extension("json.quebrado");
                let moved = fs::rename(file, &aside).is_ok();
                self.broken
                    .push(if moved { aside } else { file.to_owned() });
                None
            }
        }
    }
}

#[derive(Debug, Clone)]
pub struct DuoStore {
    root: PathBuf,
}

impl DuoStore {
    /// `data` é a pasta de dados do app.
    pub fn new(data: &Path) -> Self {
        DuoStore {
            root: data.join(DIRECTORY),
        }
    }

    pub fn load(&self) -> Loaded {
        let mut loaded = Loaded::default();
        for directory in sorted(&self.root) {
            let Some(profile) = loaded.read::<Profile>(&directory.join(PROFILE)) else {
                continue;
            };
            let mut tasks: Vec<Task> = sorted(&directory.join(TASKS))
                .into_iter()
                .filter(|f| f.extension().is_some_and(|e| e == "json"))
                .filter_map(|f| loaded.read(&f))
                .collect();
            tasks.sort_by(|a, b| (a.created_at, &a.id).cmp(&(b.created_at, &b.id)));
            let routines = loaded.read(&directory.join(ROUTINES)).unwrap_or_default();
            let errands = loaded.read(&directory.join(ERRANDS)).unwrap_or_default();
            let facts: Vec<Fact> = loaded.read(&directory.join(MEMORY)).unwrap_or_default();
            let lines: Vec<Line> = recent(&directory.join(TALK), LINES);
            loaded
                .rooms
                .insert(profile.id.clone(), Room::remembering(lines, facts));
            loaded.book.duos.push(Duo {
                profile,
                tasks,
                routines,
                errands,
            });
        }
        loaded
    }

    pub fn save_profile(&self, profile: &Profile) -> Result<(), PersistError> {
        write_pretty(&self.directory(&profile.id).join(PROFILE), profile)
    }

    pub fn save_task(&self, duo: &DuoId, task: &Task) -> Result<(), PersistError> {
        let name = format!("{}.json", task.id.as_str());
        write_pretty(&self.directory(duo).join(TASKS).join(name), task)
    }

    pub fn save_routines(&self, duo: &DuoId, routines: &[Routine]) -> Result<(), PersistError> {
        write_pretty(&self.directory(duo).join(ROUTINES), &routines)
    }

    pub fn log(&self, duo: &DuoId, entry: &LogEntry) -> Result<(), PersistError> {
        self.add(duo, LOG, entry)
    }

    pub fn recent_log(&self, duo: &DuoId, count: usize) -> Vec<LogEntry> {
        recent(&self.directory(duo).join(LOG), count)
    }

    /// Tudo o que ficou registrado de uma tarefa, na ordem.
    pub fn history(&self, duo: &DuoId, task: &DuoId) -> Vec<LogEntry> {
        let mut entries = self.recent_log(duo, usize::MAX);
        entries.retain(|e| e.task.as_deref() == Some(task.as_str()));
        entries
    }

    /// Grava o que o [`super::office::Office`] mandou.
    pub fn write(&self, write: &Write) -> Result<(), PersistError> {
        match write {
            Write::Profile(profile) => self.save_profile(profile),
            Write::Task(duo, task) => self.save_task(duo, task),
            Write::Line(duo, line) => self.add(duo, TALK, line),
            Write::Facts(duo, facts) => write_pretty(&self.directory(duo).join(MEMORY), facts),
            Write::Log(duo, entry) => self.log(duo, entry),
            Write::Routines(duo, routines) => self.save_routines(duo, routines),
            Write::Errands(duo, errands) => {
                write_pretty(&self.directory(duo).join(ERRANDS), errands)
            }
            Write::Dismiss(duo, at) => self.dismiss(duo, *at),
        }
    }

    /// Tira o Duo da lista sem apagar nada: a pasta muda de lugar inteira.
    fn dismiss(&self, duo: &DuoId, now: u64) -> Result<(), PersistError> {
        let from = self.directory(duo);
        let kept = self.root.with_file_name(DISMISSED);
        fs::create_dir_all(&kept)
            .and_then(|()| fs::rename(&from, kept.join(format!("{}-{now}", duo.as_str()))))
            .map_err(|source| PersistError::Io { path: from, source })
    }

    fn add<T: Serialize>(&self, duo: &DuoId, file: &str, entry: &T) -> Result<(), PersistError> {
        let path = self.directory(duo).join(file);
        let mut line = serde_json::to_vec(entry).map_err(|source| PersistError::Encode {
            path: path.clone(),
            source,
        })?;
        line.push(b'\n');
        append(&path, &line).map_err(|source| PersistError::Io { path, source })
    }

    fn directory(&self, duo: &DuoId) -> PathBuf {
        self.root.join(duo.as_str())
    }

    pub fn photos(&self, duo: &DuoId) -> PathBuf {
        self.directory(duo).join(photos::DIRECTORY)
    }
}

/// As últimas `count` linhas, da mais antiga para a mais nova. Linha cortada
/// por uma queda é pulada.
fn recent<T: DeserializeOwned>(file: &Path, count: usize) -> Vec<T> {
    let bytes = read_bytes(file).unwrap_or_default();
    let entries: Vec<T> = bytes
        .split(|b| *b == b'\n')
        .filter_map(|line| serde_json::from_slice(line).ok())
        .collect();
    let skip = entries.len().saturating_sub(count);
    entries.into_iter().skip(skip).collect()
}

/// Se a última linha ficou cortada, a nova começa em outra: senão as duas se
/// perderiam juntas.
fn append(path: &Path, line: &[u8]) -> std::io::Result<()> {
    if let Some(directory) = path.parent() {
        fs::create_dir_all(directory)?;
    }
    let mut file = fs::OpenOptions::new()
        .create(true)
        .read(true)
        .append(true)
        .open(path)?;
    let mut bytes = vec![];
    if file.metadata()?.len() > 0 {
        file.seek(SeekFrom::End(-1))?;
        let mut last = [0];
        file.read_exact(&mut last)?;
        if last != *b"\n" {
            bytes.push(b'\n');
        }
    }
    bytes.extend_from_slice(line);
    file.write_all(&bytes)?;
    file.sync_data()
}

fn sorted(directory: &Path) -> Vec<PathBuf> {
    let mut paths: Vec<PathBuf> = fs::read_dir(directory)
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .collect();
    paths.sort();
    paths
}
