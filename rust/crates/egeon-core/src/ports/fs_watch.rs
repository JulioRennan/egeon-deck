//! Interface do aviso de arquivo alterado: é o que recarrega a prévia do
//! `.html` servida pelo core (decisão 99).
//!
//! Implementada por `egeon-driver`. Cada sistema avisa de um jeito (FSEvents,
//! inotify, `ReadDirectoryChangesW`); o que conta como mudança e a pausa que
//! junta as rajadas são do core.

use std::io;
use std::path::{Path, PathBuf};

/// Quem recebe os caminhos alterados de cada lote. Roda numa thread do
/// driver, fora do runtime: não pode bloquear.
pub type OnChange = Box<dyn Fn(Vec<PathBuf>) + Send + Sync>;

/// Abre vigias de pasta.
pub trait FsWatchDriver: Send + Sync {
    /// Vigia `root` e tudo abaixo dela. Os caminhos chegam absolutos, sem
    /// leitura de arquivo contando como mudança.
    fn watch(&self, root: &Path, changed: OnChange) -> io::Result<Box<dyn FsWatch>>;
}

/// Uma vigia aberta. Largar o valor para de vigiar.
pub trait FsWatch: Send {}
