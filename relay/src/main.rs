//! `egeon-relay`: tudo vem do ambiente (ver o README desta pasta).

use std::process::ExitCode;
use std::sync::Arc;

use egeon_relay::{Limits, Totals, serve, serve_metrics};
use tokio::net::TcpListener;

fn env(name: &str) -> Option<String> {
    std::env::var(name).ok().filter(|v| !v.is_empty())
}

#[tokio::main]
async fn main() -> ExitCode {
    match run().await {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("egeon-relay: {error}");
            ExitCode::FAILURE
        }
    }
}

async fn run() -> Result<(), Box<dyn std::error::Error>> {
    let limits = Limits::from_env(env)?;
    let address = env("EGEON_RELAY_LISTEN").unwrap_or_else(|| "127.0.0.1:8787".to_owned());
    let metrics = env("EGEON_RELAY_METRICS").unwrap_or_else(|| "127.0.0.1:9787".to_owned());
    let totals = Arc::new(Totals::default());
    let listener = TcpListener::bind(&address).await?;
    let local = TcpListener::bind(&metrics).await?;
    eprintln!("egeon-relay: escutando em {address}; métricas em {metrics}");
    tokio::select! {
        () = serve(listener, limits, totals.clone()) => {}
        () = serve_metrics(local, totals) => {}
        () = stop() => {}
    }
    Ok(())
}

/// O `docker stop` manda SIGTERM; sem tratá-lo, o PID 1 espera ser morto.
async fn stop() {
    let interrupt = tokio::signal::ctrl_c();
    #[cfg(unix)]
    if let Ok(mut term) = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
    {
        tokio::select! {
            _ = term.recv() => {}
            _ = interrupt => {}
        }
        return;
    }
    let _ = interrupt.await;
}
