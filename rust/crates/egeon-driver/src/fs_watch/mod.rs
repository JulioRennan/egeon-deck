//! Aviso de arquivo alterado: implementa `ports::fs_watch::FsWatchDriver`
//! sobre o `notify`, que escolhe o meio de cada sistema (FSEvents no macOS,
//! inotify no Linux, `ReadDirectoryChangesW` no Windows).

use std::io;
use std::path::Path;

use egeon_core::ports::fs_watch::{FsWatch, FsWatchDriver, OnChange};
use notify::event::{EventKind, MetadataKind, ModifyKind};
use notify::{RecommendedWatcher, RecursiveMode, Watcher};

#[cfg(test)]
mod tests;

/// As vigias do sistema em que o programa roda.
#[derive(Debug, Default, Clone, Copy)]
pub struct SystemFsWatch;

/// Segura a vigia aberta: o `notify` para quando ela é largada.
struct Watching {
    _watcher: RecommendedWatcher,
}

impl FsWatch for Watching {}

impl FsWatchDriver for SystemFsWatch {
    fn watch(&self, root: &Path, changed: OnChange) -> io::Result<Box<dyn FsWatch>> {
        let mut watcher = notify::recommended_watcher(move |res: notify::Result<notify::Event>| {
            if let Ok(event) = res
                && counts(&event.kind)
                && !event.paths.is_empty()
            {
                changed(event.paths);
            }
        })
        .map_err(io::Error::other)?;
        watcher
            .watch(root, RecursiveMode::Recursive)
            .map_err(io::Error::other)?;
        Ok(Box::new(Watching { _watcher: watcher }))
    }
}

/// Ler não é mudar: no Linux o inotify avisa cada abertura, e o próprio
/// servidor lendo o `.html` recarregaria a página sem fim.
fn counts(kind: &EventKind) -> bool {
    !matches!(
        kind,
        EventKind::Access(_) | EventKind::Modify(ModifyKind::Metadata(MetadataKind::AccessTime))
    )
}
