//! O servidor do `.html` da bancada (decisão 99), a parte sem rede: o que um
//! pedido pede, o tipo de cada arquivo, o script que recarrega e onde ele
//! entra na página. A escuta e as conexões estão em [`super::server`].

use std::fs;
use std::path::{Path, PathBuf};

use crate::protocol::files::{decode_segment, encode_segment};

/// O prefixo do próprio servidor: nunca serve arquivo da bancada.
pub const OWN: &str = "/__egeon/";
pub const RELOAD_JS: &str = "/__egeon/reload.js";
pub const EVENTS: &str = "/__egeon/events";

/// O que entra em toda página `text/html`.
pub const RELOAD_TAG: &str = "<script src=\"/__egeon/reload.js\"></script>";

/// Recarrega a página no `reload`. O `EventSource` reconecta sozinho se o
/// servidor cair e voltar.
pub const RELOAD_SCRIPT: &str = "(() => {\n  const events = new EventSource(\"/__egeon/events\");\n  events.addEventListener(\"reload\", () => location.reload());\n})();\n";

/// O que responder a um pedido.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Route {
    /// Um arquivo da bancada, já resolvido e dentro da raiz.
    File {
        path: PathBuf,
        mime: &'static str,
    },
    /// A pasta pedida sem a barra no fim: o `index.html` dela só acha os
    /// vizinhos relativos com a barra.
    Redirect(String),
    Script,
    Events,
    Status(u16),
}

impl Route {
    /// O que o servidor responde a `method target`, com `root` já resolvida
    /// (`canonicalize`). `host` é o cabeçalho `Host`: outro nome que não o do
    /// próprio servidor é uma página de fora religando um domínio ao
    /// 127.0.0.1 para ler a bancada (DNS rebinding).
    pub fn of(root: &Path, port: u16, method: &str, target: &str, host: Option<&str>) -> Self {
        if method != "GET" && method != "HEAD" {
            return Self::Status(405);
        }
        if host.is_some_and(|h| !own_host(h, port)) {
            return Self::Status(403);
        }
        let raw = target.split(['?', '#']).next().unwrap_or_default();
        if !raw.starts_with('/') {
            return Self::Status(400);
        }
        if raw.starts_with(OWN) {
            return match raw {
                RELOAD_JS => Self::Script,
                EVENTS => Self::Events,
                _ => Self::Status(404),
            };
        }
        let Some(parts) = segments(raw) else {
            return Self::Status(404);
        };
        let Some(real) = inside(root, &root.join(parts.iter().collect::<PathBuf>())) else {
            return Self::Status(404);
        };
        if real.is_dir() {
            if !raw.ends_with('/') {
                let query = &target[raw.len()..];
                return Self::Redirect(format!("{raw}/{query}"));
            }
            return match inside(root, &real.join("index.html")) {
                Some(index) if index.is_file() => Self::file(index),
                _ => Self::Status(404),
            };
        }
        if real.is_file() {
            Self::file(real)
        } else {
            Self::Status(404)
        }
    }

    fn file(path: PathBuf) -> Self {
        let mime = mime_of(&path);
        Self::File { path, mime }
    }
}

/// Os segmentos do caminho, decodificados e normalizados. `None` quando um
/// `..` sobe além da raiz ou um segmento traz separador, NUL ou escape
/// quebrado.
fn segments(raw: &str) -> Option<Vec<String>> {
    let mut out: Vec<String> = Vec::new();
    for piece in raw.split('/') {
        let part = decode_segment(piece)?;
        if part.contains(['/', '\\', '\0']) {
            return None;
        }
        match part.as_str() {
            "" | "." => {}
            ".." => {
                out.pop()?;
            }
            _ => out.push(part),
        }
    }
    Some(out)
}

/// O destino real de `path`, se existe e fica sob `root`: é o que barra o
/// link simbólico que aponta para fora.
fn inside(root: &Path, path: &Path) -> Option<PathBuf> {
    fs::canonicalize(path).ok().filter(|p| p.starts_with(root))
}

fn own_host(host: &str, port: u16) -> bool {
    let host = host.trim();
    ["127.0.0.1", "localhost", "[::1]"]
        .iter()
        .any(|name| host.eq_ignore_ascii_case(&format!("{name}:{port}")))
}

/// O `Content-Type` pela extensão.
pub fn mime_of(path: &Path) -> &'static str {
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .map(str::to_ascii_lowercase)
        .unwrap_or_default();
    match ext.as_str() {
        "html" | "htm" => "text/html; charset=utf-8",
        "css" => "text/css; charset=utf-8",
        "js" | "mjs" => "text/javascript; charset=utf-8",
        "json" => "application/json",
        "svg" => "image/svg+xml",
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "ico" => "image/x-icon",
        "woff" => "font/woff",
        "woff2" => "font/woff2",
        "wasm" => "application/wasm",
        "txt" => "text/plain; charset=utf-8",
        _ => "application/octet-stream",
    }
}

pub fn is_html(mime: &str) -> bool {
    mime.starts_with("text/html")
}

/// A página com o script de recarregar antes do último `</body>`, sem
/// diferença de caixa; sem ele, no fim.
pub fn inject(mut html: Vec<u8>) -> Vec<u8> {
    const CLOSE: &[u8] = b"</body>";
    let at = html
        .windows(CLOSE.len())
        .rposition(|w| w.eq_ignore_ascii_case(CLOSE))
        .unwrap_or(html.len());
    html.splice(at..at, RELOAD_TAG.bytes());
    html
}

/// A mudança em `path` recarrega a prévia? O que fica sob `.git/` e
/// `node_modules/` não: o próprio git e o instalador mexem ali o tempo todo.
pub fn reloads(root: &Path, path: &Path) -> bool {
    let Ok(rel) = path.strip_prefix(root) else {
        return false;
    };
    !rel.components()
        .any(|c| matches!(c.as_os_str().to_str(), Some(".git" | "node_modules")))
}

/// A URL de `rel` (relativo à raiz, com `/`) no servidor da porta `port`.
pub fn url_of(port: u16, rel: &str) -> String {
    let path: Vec<String> = rel.split('/').map(encode_segment).collect();
    format!("http://127.0.0.1:{port}/{}", path.join("/"))
}
