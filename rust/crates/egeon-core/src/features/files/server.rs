//! O servidor do `.html` da bancada (decisão 99), a parte com rede: a escuta
//! em 127.0.0.1, uma tarefa por conexão e o `reload` por SSE. Só `GET` e
//! `HEAD`, uma resposta por conexão (`Connection: close`).
//!
//! A escuta TCP fica no core: é rede portável, sem `cfg` por sistema. O aviso
//! de arquivo alterado vem do driver ([`crate::ports::fs_watch`]).

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{Semaphore, broadcast, mpsc};

use super::serve::{self, Route};
use crate::protocol::http::{Parsed, parse_request, reason};

/// A pausa que junta uma rajada de gravações num `reload` só.
pub const SETTLE: Duration = Duration::from_millis(150);
/// Quem grava sem parar (um log) ainda recarrega a página de tanto em tanto.
const SETTLE_MAX: Duration = Duration::from_secs(1);
/// O cabeçalho de um `GET` cabe folgado nisto; mais é abuso.
const MAX_HEAD: usize = 16 << 10;
const HEAD_TIMEOUT: Duration = Duration::from_secs(10);
/// Conexões abertas ao mesmo tempo, as SSE inclusas.
const MAX_CONNS: usize = 64;
/// O comentário que mantém a SSE viva e descobre a página que fechou.
const PING_EVERY: Duration = Duration::from_secs(25);

/// Atende `listener` servindo `root` (já resolvida) até a tarefa ser
/// abortada. Cada sinal em `changes` é uma mudança sob a raiz; o `reload` sai
/// a quem escuta a SSE depois de [`SETTLE`] sem mudança nova.
pub async fn run(listener: TcpListener, root: PathBuf, mut changes: mpsc::Receiver<()>) {
    let port = listener.local_addr().map(|a| a.port()).unwrap_or_default();
    let site = Arc::new(Site { root, port });
    let (reload, _) = broadcast::channel::<()>(8);
    let slots = Arc::new(Semaphore::new(MAX_CONNS));
    let settle = async {
        while changes.recv().await.is_some() {
            settled(&mut changes).await;
            let _ = reload.send(());
        }
        // Sem vigia o servidor segue servindo, só não recarrega.
        std::future::pending::<()>().await;
    };
    let accept = async {
        loop {
            let Ok((stream, _)) = listener.accept().await else {
                tokio::time::sleep(Duration::from_millis(50)).await;
                continue;
            };
            let Ok(slot) = Arc::clone(&slots).try_acquire_owned() else {
                continue;
            };
            let site = Arc::clone(&site);
            // A assinatura não segura o canal: abortado o servidor, o
            // emissor cai e as SSE abertas terminam.
            let reloads = reload.subscribe();
            tokio::spawn(async move {
                handle(stream, &site, reloads).await;
                drop(slot);
            });
        }
    };
    tokio::join!(settle, accept);
}

/// Espera a rajada acabar: [`SETTLE`] sem mudança nova, ou [`SETTLE_MAX`].
async fn settled(changes: &mut mpsc::Receiver<()>) {
    let cap = tokio::time::sleep(SETTLE_MAX);
    tokio::pin!(cap);
    loop {
        tokio::select! {
            () = &mut cap => return,
            next = tokio::time::timeout(SETTLE, changes.recv()) => match next {
                Ok(Some(())) => {}
                _ => return,
            },
        }
    }
}

struct Site {
    root: PathBuf,
    port: u16,
}

async fn handle(mut stream: TcpStream, site: &Site, reloads: broadcast::Receiver<()>) {
    let Ok(Some(request)) = tokio::time::timeout(HEAD_TIMEOUT, read_head(&mut stream)).await else {
        return;
    };
    let head = request.method == "HEAD";
    let route = {
        let root = site.root.clone();
        let port = site.port;
        let method = request.method.clone();
        let target = request.target.clone();
        let host = request.header("host").map(str::to_owned);
        tokio::task::spawn_blocking(move || {
            Route::of(&root, port, &method, &target, host.as_deref())
        })
        .await
        .unwrap_or(Route::Status(500))
    };
    let _ = match route {
        Route::File { path, mime } => send_file(&mut stream, &path, mime, head).await,
        Route::Script => {
            let body = serve::RELOAD_SCRIPT.as_bytes();
            send(
                &mut stream,
                200,
                &[("Content-Type", "text/javascript; charset=utf-8")],
                body,
                head,
            )
            .await
        }
        Route::Events => events(stream, reloads, head).await,
        Route::Redirect(to) => send(&mut stream, 301, &[("Location", &to)], b"", head).await,
        Route::Status(405) => {
            send(
                &mut stream,
                405,
                &[("Allow", "GET, HEAD")],
                b"405 Method Not Allowed\n",
                head,
            )
            .await
        }
        Route::Status(status) => {
            let body = format!("{status} {}\n", reason(status));
            send(&mut stream, status, &[], body.as_bytes(), head).await
        }
    };
}

/// O cabeçalho do pedido. O corpo, se houver, é ignorado: só `GET` e `HEAD`
/// passam.
async fn read_head(stream: &mut TcpStream) -> Option<crate::protocol::http::Request> {
    let mut buf = Vec::with_capacity(1024);
    let mut chunk = [0u8; 2048];
    loop {
        let n = stream.read(&mut chunk).await.ok()?;
        buf.extend_from_slice(&chunk[..n]);
        // O corpo não interessa: o pedido termina no fim do cabeçalho.
        if let Some(end) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
            buf.truncate(end + 4);
            return match parse_request(&buf, true) {
                Ok(Parsed::Complete { request, .. }) => Some(request),
                _ => None,
            };
        }
        if n == 0 || buf.len() > MAX_HEAD {
            return None;
        }
    }
}

async fn send_file(
    stream: &mut TcpStream,
    path: &std::path::Path,
    mime: &str,
    head: bool,
) -> std::io::Result<()> {
    let ctype = [("Content-Type", mime)];
    if serve::is_html(mime) {
        let Ok(html) = tokio::fs::read(path).await else {
            return send(stream, 404, &[], b"404 Not Found\n", head).await;
        };
        return send(stream, 200, &ctype, &serve::inject(html), head).await;
    }
    let Ok(mut file) = tokio::fs::File::open(path).await else {
        return send(stream, 404, &[], b"404 Not Found\n", head).await;
    };
    let len = file.metadata().await.map(|m| m.len()).unwrap_or_default();
    stream
        .write_all(head_of(200, &ctype, Some(len)).as_bytes())
        .await?;
    if !head {
        tokio::io::copy(&mut file, stream).await?;
    }
    stream.flush().await
}

async fn send(
    stream: &mut TcpStream,
    status: u16,
    headers: &[(&str, &str)],
    body: &[u8],
    head: bool,
) -> std::io::Result<()> {
    let len = u64::try_from(body.len()).unwrap_or(u64::MAX);
    stream
        .write_all(head_of(status, headers, Some(len)).as_bytes())
        .await?;
    if !head {
        stream.write_all(body).await?;
    }
    stream.flush().await
}

/// A SSE do `reload`: fica aberta até a página fechar ou o servidor parar.
async fn events(
    mut stream: TcpStream,
    mut reloads: broadcast::Receiver<()>,
    head: bool,
) -> std::io::Result<()> {
    let start = head_of(200, &[("Content-Type", "text/event-stream")], None);
    stream.write_all(start.as_bytes()).await?;
    if head {
        return stream.flush().await;
    }
    stream.write_all(b": egeon\n\n").await?;
    stream.flush().await?;
    let (mut read, mut write) = stream.split();
    let mut sink = [0u8; 256];
    let mut ping = tokio::time::interval(PING_EVERY);
    ping.tick().await;
    loop {
        tokio::select! {
            got = reloads.recv() => match got {
                Ok(()) | Err(broadcast::error::RecvError::Lagged(_)) => {
                    write.write_all(b"event: reload\ndata: reload\n\n").await?;
                    write.flush().await?;
                }
                Err(broadcast::error::RecvError::Closed) => return Ok(()),
            },
            _ = ping.tick() => {
                write.write_all(b": ping\n\n").await?;
                write.flush().await?;
            }
            n = read.read(&mut sink) => {
                if n.unwrap_or(0) == 0 {
                    return Ok(());
                }
            }
        }
    }
}

fn head_of(status: u16, headers: &[(&str, &str)], len: Option<u64>) -> String {
    let mut out = format!("HTTP/1.1 {status} {}\r\n", reason(status));
    for (name, value) in headers {
        out.push_str(&format!("{name}: {value}\r\n"));
    }
    if let Some(len) = len {
        out.push_str(&format!("Content-Length: {len}\r\n"));
    }
    out.push_str("Cache-Control: no-store\r\nConnection: close\r\n\r\n");
    out
}
