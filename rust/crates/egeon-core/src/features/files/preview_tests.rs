use std::fs;
use std::path::Path;

use super::preview::{PreviewError, tab_of};

fn bench() -> (tempfile::TempDir, std::path::PathBuf) {
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path().join("deck");
    for path in [
        "docs/plano.md",
        "docs/Notas.MARKDOWN",
        "docs/a.mdx",
        "site/index.htm",
        "src/main.rs",
        "pasta com espaço/página.html",
    ] {
        let file = root.join(path);
        fs::create_dir_all(file.parent().unwrap()).unwrap();
        fs::write(file, "x").unwrap();
    }
    (dir, root)
}

#[test]
fn markdown_e_html_abrem_na_previa_o_resto_no_texto() {
    let (_dir, root) = bench();
    let tab = |target: &str| tab_of(&root, None, target).unwrap();
    assert_eq!(tab("docs/plano.md"), "preview:docs/plano.md");
    assert_eq!(tab("docs/Notas.MARKDOWN"), "preview:docs/Notas.MARKDOWN");
    assert_eq!(tab("docs/a.mdx"), "preview:docs/a.mdx");
    assert_eq!(tab("site/index.htm"), "preview:site/index.htm");
    assert_eq!(
        tab("pasta com espaço/página.html"),
        "preview:pasta com espaço/página.html"
    );
    assert_eq!(tab("src/main.rs"), "src/main.rs");
    // A quebra de linha que sobra de um `$(…)` não conta.
    assert_eq!(tab("src/main.rs\n"), "src/main.rs");
}

#[test]
fn relativo_a_pasta_de_quem_chama_ou_absoluto() {
    let (_dir, root) = bench();
    let src = root.join("src");
    let tab = |target: &str| tab_of(&root, Some(&src), target).unwrap();
    assert_eq!(tab("main.rs"), "src/main.rs");
    assert_eq!(tab("./main.rs"), "src/main.rs");
    assert_eq!(tab("../docs/plano.md"), "preview:docs/plano.md");
    assert_eq!(tab("../src/../docs/./plano.md"), "preview:docs/plano.md");
    let absolute = root.join("docs/plano.md");
    assert_eq!(tab(&absolute.to_string_lossy()), "preview:docs/plano.md");
}

#[test]
fn urls_http_vao_como_vieram() {
    let (_dir, root) = bench();
    for url in [
        "http://localhost:5173/",
        "HTTPS://example.com/a?b=1#c",
        "http://127.0.0.1:8080",
    ] {
        assert_eq!(tab_of(&root, None, url).unwrap(), url);
    }
    for bad in ["http://", "https://a b", "http://x/\u{7}"] {
        assert_eq!(
            tab_of(&root, None, bad),
            Err(PreviewError::BadUrl(bad.into()))
        );
    }
}

#[test]
fn recusa_o_que_nao_abre() {
    let (dir, root) = bench();
    fs::write(dir.path().join("fora.md"), "x").unwrap();
    let shown = root.display().to_string();
    let outside = |t: &str| PreviewError::Outside(t.into(), shown.clone());
    let at = |cwd: &Path, t: &str| tab_of(&root, Some(cwd), t);
    assert_eq!(at(&root, "../fora.md"), Err(outside("../fora.md")));
    assert_eq!(at(&root, "/etc/hosts"), Err(outside("/etc/hosts")));
    assert_eq!(at(dir.path(), "fora.md"), Err(outside("fora.md")));
    assert_eq!(at(&root, "."), Err(outside(".")));
    assert_eq!(
        at(&root, "docs/nada.md"),
        Err(PreviewError::Missing("docs/nada.md".into()))
    );
    assert_eq!(at(&root, "docs"), Err(PreviewError::Folder("docs".into())));
    assert_eq!(at(&root, " \n"), Err(PreviewError::Empty));
    assert_eq!(
        at(&root, "ftp://x"),
        Err(PreviewError::BadUrl("ftp://x".into()))
    );
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink(dir.path().join("fora.md"), root.join("link.md")).unwrap();
        assert_eq!(at(&root, "link.md"), Err(outside("link.md")));
    }
}

#[test]
fn o_status_de_cada_erro() {
    assert_eq!(PreviewError::NoBench.status(), 403);
    assert_eq!(PreviewError::Missing("a".into()).status(), 404);
    assert_eq!(PreviewError::Empty.status(), 400);
}
