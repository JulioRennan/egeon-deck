#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

use std::path::PathBuf;
use std::sync::mpsc;
use std::time::Duration;

use egeon_core::ports::fs_watch::FsWatchDriver;

use super::SystemFsWatch;

#[test]
fn gravar_um_arquivo_avisa_com_o_caminho() {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path().canonicalize().unwrap();
    std::fs::create_dir_all(root.join("src")).unwrap();
    let (tx, rx) = mpsc::channel::<Vec<PathBuf>>();
    let watch = SystemFsWatch
        .watch(&root, Box::new(move |paths| drop(tx.send(paths))))
        .unwrap();
    // O FSEvents só começa a contar um instante depois de aberto.
    std::thread::sleep(Duration::from_millis(300));
    std::fs::write(root.join("src/index.html"), "<p>oi</p>").unwrap();

    let target = root.join("src/index.html");
    let deadline = std::time::Instant::now() + Duration::from_secs(10);
    let mut seen = false;
    while std::time::Instant::now() < deadline {
        if let Ok(paths) = rx.recv_timeout(Duration::from_millis(200))
            && paths.iter().any(|p| p == &target)
        {
            seen = true;
            break;
        }
    }
    drop(watch);
    assert!(seen, "a gravação não foi avisada");
}

#[test]
fn ler_nao_conta_como_mudanca() {
    use notify::event::{AccessKind, EventKind, MetadataKind, ModifyKind};
    assert!(!super::counts(&EventKind::Access(AccessKind::Any)));
    assert!(!super::counts(&EventKind::Modify(ModifyKind::Metadata(
        MetadataKind::AccessTime
    ))));
    assert!(super::counts(&EventKind::Modify(ModifyKind::Any)));
}
