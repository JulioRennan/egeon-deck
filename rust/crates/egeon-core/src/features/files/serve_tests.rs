#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

use std::path::{Path, PathBuf};

use super::serve::{self, Route};

const PORT: u16 = 5501;
const HOST: Option<&str> = Some("127.0.0.1:5501");

struct Site {
    _dir: tempfile::TempDir,
    root: PathBuf,
    outside: PathBuf,
}

/// Uma bancada com página, subpasta, pasta sem `index.html`, um arquivo
/// irmão da raiz (o segredo de fora) e links para dentro e para fora.
fn site() -> Site {
    let dir = tempfile::tempdir().unwrap();
    let base = dir.path().canonicalize().unwrap();
    let root = base.join("bancada");
    let outside = base.join("fora");
    for d in ["docs", "vazia", "__egeon", "img"] {
        std::fs::create_dir_all(root.join(d)).unwrap();
    }
    std::fs::create_dir_all(&outside).unwrap();
    std::fs::write(root.join("index.html"), "<p>raiz</p>").unwrap();
    std::fs::write(root.join("docs/index.html"), "<p>docs</p>").unwrap();
    std::fs::write(root.join("docs/página 1.html"), "<p>1</p>").unwrap();
    std::fs::write(root.join("img/logo.PNG"), [0x89, b'P']).unwrap();
    std::fs::write(root.join("__egeon/reload.js"), "da bancada").unwrap();
    std::fs::write(outside.join("segredo.txt"), "não").unwrap();
    std::fs::write(base.join("vizinho.txt"), "não").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::symlink;
        symlink(outside.join("segredo.txt"), root.join("link-fora.txt")).unwrap();
        symlink(&outside, root.join("pasta-fora")).unwrap();
        symlink(root.join("docs/index.html"), root.join("link-dentro.html")).unwrap();
    }
    Site {
        _dir: dir,
        root,
        outside,
    }
}

fn get(site: &Site, target: &str) -> Route {
    Route::of(&site.root, PORT, "GET", target, HOST)
}

fn file(path: &Path) -> Route {
    Route::File {
        path: path.to_owned(),
        mime: serve::mime_of(path),
    }
}

#[test]
fn pasta_serve_o_index_e_sem_ele_e_404() {
    let s = site();
    assert_eq!(get(&s, "/"), file(&s.root.join("index.html")));
    assert_eq!(get(&s, "/docs/"), file(&s.root.join("docs/index.html")));
    assert_eq!(get(&s, "/docs/?v=2"), file(&s.root.join("docs/index.html")));
    // Sem a barra, os links relativos do `index.html` achariam a pasta errada.
    assert_eq!(get(&s, "/docs"), Route::Redirect("/docs/".into()));
    assert_eq!(get(&s, "/docs?v=2"), Route::Redirect("/docs/?v=2".into()));
    assert_eq!(get(&s, "/vazia/"), Route::Status(404));
    assert_eq!(get(&s, "/nada.html"), Route::Status(404));
}

#[test]
fn caminho_codificado_e_normalizado() {
    let s = site();
    let page = file(&s.root.join("docs/página 1.html"));
    assert_eq!(get(&s, "/docs/p%C3%A1gina%201.html"), page);
    assert_eq!(get(&s, "/docs/./x/../p%C3%A1gina%201.html#topo"), page);
    assert_eq!(get(&s, "//docs//p%C3%A1gina%201.html"), page);
}

#[test]
fn fuga_por_ponto_ponto_e_404() {
    let s = site();
    for target in [
        "/../vizinho.txt",
        "/docs/../../vizinho.txt",
        "/%2e%2e/vizinho.txt",
        "/..%2Fvizinho.txt",
        "/docs/..%5C..%5Cvizinho.txt",
        "/../fora/segredo.txt",
        "/%00",
        "/%zz",
    ] {
        assert_eq!(get(&s, target), Route::Status(404), "{target}");
    }
    assert!(s.outside.join("segredo.txt").exists());
}

#[cfg(unix)]
#[test]
fn fuga_por_link_simbolico_e_404() {
    let s = site();
    assert_eq!(get(&s, "/link-fora.txt"), Route::Status(404));
    assert_eq!(get(&s, "/pasta-fora/segredo.txt"), Route::Status(404));
    assert_eq!(get(&s, "/pasta-fora/"), Route::Status(404));
    // O link que fica dentro da raiz serve o destino.
    assert_eq!(
        get(&s, "/link-dentro.html"),
        file(&s.root.join("docs/index.html"))
    );
}

#[test]
fn so_get_e_head_e_so_o_proprio_host() {
    let s = site();
    assert_eq!(
        Route::of(&s.root, PORT, "HEAD", "/", HOST),
        file(&s.root.join("index.html"))
    );
    for method in ["POST", "PUT", "DELETE", "OPTIONS"] {
        assert_eq!(
            Route::of(&s.root, PORT, method, "/", HOST),
            Route::Status(405)
        );
    }
    for host in ["localhost:5501", "LOCALHOST:5501", "[::1]:5501"] {
        assert_eq!(
            Route::of(&s.root, PORT, "GET", "/", Some(host)),
            file(&s.root.join("index.html")),
            "{host}"
        );
    }
    // Um domínio de fora religado ao 127.0.0.1 não lê a bancada.
    for host in ["evil.example:5501", "127.0.0.1:9999", "127.0.0.1"] {
        assert_eq!(
            Route::of(&s.root, PORT, "GET", "/", Some(host)),
            Route::Status(403),
            "{host}"
        );
    }
    assert_eq!(
        Route::of(&s.root, PORT, "GET", "/", None),
        file(&s.root.join("index.html"))
    );
    assert_eq!(get(&s, "index.html"), Route::Status(400));
}

#[test]
fn o_prefixo_do_servidor_nao_serve_arquivo_da_bancada() {
    let s = site();
    assert_eq!(get(&s, "/__egeon/reload.js"), Route::Script);
    assert_eq!(get(&s, "/__egeon/reload.js?x=1"), Route::Script);
    assert_eq!(get(&s, "/__egeon/events"), Route::Events);
    assert_eq!(get(&s, "/__egeon/outro.js"), Route::Status(404));
    assert_eq!(get(&s, "/__egeon/"), Route::Status(404));
}

#[test]
fn tipo_pela_extensao() {
    let cases = [
        ("a.html", "text/html; charset=utf-8"),
        ("a.HTM", "text/html; charset=utf-8"),
        ("a.css", "text/css; charset=utf-8"),
        ("a.js", "text/javascript; charset=utf-8"),
        ("a.mjs", "text/javascript; charset=utf-8"),
        ("a.json", "application/json"),
        ("a.svg", "image/svg+xml"),
        ("a.PNG", "image/png"),
        ("a.jpg", "image/jpeg"),
        ("a.jpeg", "image/jpeg"),
        ("a.gif", "image/gif"),
        ("a.webp", "image/webp"),
        ("a.ico", "image/x-icon"),
        ("a.woff", "font/woff"),
        ("a.woff2", "font/woff2"),
        ("a.wasm", "application/wasm"),
        ("a.txt", "text/plain; charset=utf-8"),
        ("a.zip", "application/octet-stream"),
        ("Makefile", "application/octet-stream"),
    ];
    for (name, mime) in cases {
        assert_eq!(serve::mime_of(Path::new(name)), mime, "{name}");
    }
}

#[test]
fn o_script_entra_antes_do_ultimo_body_ou_no_fim() {
    let tag = serve::RELOAD_TAG;
    let page = b"<body><p>a</p></BODY>\n</html>".to_vec();
    assert_eq!(
        String::from_utf8(serve::inject(page)).unwrap(),
        format!("<body><p>a</p>{tag}</BODY>\n</html>")
    );
    // Um `</body>` dentro de um comentário antes do real não engana.
    let page = b"<!-- </body> --><body></body>".to_vec();
    assert_eq!(
        String::from_utf8(serve::inject(page)).unwrap(),
        format!("<!-- </body> --><body>{tag}</body>")
    );
    let page = b"<p>sem corpo</p>".to_vec();
    assert_eq!(
        String::from_utf8(serve::inject(page)).unwrap(),
        format!("<p>sem corpo</p>{tag}")
    );
}

#[test]
fn git_e_node_modules_nao_recarregam() {
    let root = Path::new("/b/proj");
    assert!(serve::reloads(root, Path::new("/b/proj/index.html")));
    assert!(serve::reloads(root, Path::new("/b/proj/src/app.css")));
    assert!(serve::reloads(root, Path::new("/b/proj/.github/x.yml")));
    assert!(!serve::reloads(root, Path::new("/b/proj/.git/index")));
    assert!(!serve::reloads(
        root,
        Path::new("/b/proj/web/node_modules/a/b.js")
    ));
    assert!(!serve::reloads(root, Path::new("/b/outra/index.html")));
}

#[test]
fn url_com_os_segmentos_codificados() {
    assert_eq!(
        serve::url_of(5501, "docs/página 1.html"),
        "http://127.0.0.1:5501/docs/p%C3%A1gina%201.html"
    );
    assert_eq!(
        serve::url_of(80, "index.html"),
        "http://127.0.0.1:80/index.html"
    );
}
