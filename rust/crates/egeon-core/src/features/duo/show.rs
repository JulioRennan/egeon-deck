//! O que se abre para ver o resultado de uma tarefa (D41): uma página deste
//! computador ou um arquivo da bancada.
//!
//! BLOQUEANTE: lê o disco e bate na porta; o runtime chama de fora do ator.

use std::net::{SocketAddr, TcpStream, ToSocketAddrs};
use std::path::Path;
use std::time::Duration;

use crate::features::files::preview;

/// Um servidor deste computador atende na hora, ou não está lá.
const KNOCK: Duration = Duration::from_secs(2);

pub fn is_page(shown: &str) -> bool {
    shown.contains("://")
}

/// O endereço ou o caminho do arquivo, sem a marca da prévia.
pub fn plain(shown: &str) -> &str {
    shown.strip_prefix("preview:").unwrap_or(shown)
}

/// O que o agente passou no `--show`, como a prévia o abre: ou abre agora, ou
/// não serve. O erro é para ele.
pub fn checked(root: &Path, cwd: Option<&Path>, target: &str) -> Result<String, String> {
    let shown = preview::tab_of(root, cwd, target).map_err(|e| e.to_string())?;
    if !is_page(&shown) {
        return Ok(shown);
    }
    if door(&shown).is_none() {
        return Err(format!(
            "{shown} não é deste computador: --show abre uma página em localhost ou um arquivo da \
             bancada. Endereço de fora vai no resumo"
        ));
    }
    if !answers(&shown) {
        return Err(format!(
            "nada responde em {shown}. Suba o site, deixe rodando e entregue de novo; se não há o \
             que ver no navegador, entregue sem --show"
        ));
    }
    Ok(shown)
}

/// Alguém atende nesse endereço agora.
pub fn answers(url: &str) -> bool {
    door(url).is_some_and(|all| {
        all.iter()
            .any(|at| TcpStream::connect_timeout(at, KNOCK).is_ok())
    })
}

/// Onde bater. `None` para o que não é deste computador.
fn door(url: &str) -> Option<Vec<SocketAddr>> {
    let (scheme, rest) = url.split_once("://")?;
    let authority = rest.split(['/', '?', '#']).next()?;
    // Antes do `@` vem um usuário: `http://localhost@outro.site` é de fora.
    if authority.contains('@') {
        return None;
    }
    let (host, port) = match authority.rsplit_once(':') {
        Some((host, port)) if !port.ends_with(']') => (host, port.parse().ok()?),
        _ if scheme.eq_ignore_ascii_case("https") => (authority, 443),
        _ => (authority, 80),
    };
    let host = host.to_ascii_lowercase();
    let here = ["localhost", "127.0.0.1", "[::1]"].contains(&host.as_str());
    if !here && !host.ends_with(".localhost") {
        return None;
    }
    // Há servidor que atende só num dos dois.
    let both = [("127.0.0.1", port), ("::1", port)];
    Some(
        both.iter()
            .filter_map(|at| at.to_socket_addrs().ok())
            .flatten()
            .collect(),
    )
}

#[cfg(test)]
mod tests {
    use std::net::TcpListener;

    use super::*;

    #[test]
    fn so_abre_o_que_e_deste_computador_e_responde() {
        let root = tempfile::tempdir().unwrap();
        let site = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = site.local_addr().unwrap().port();
        let check = |target: &str| checked(root.path(), None, target);
        for host in ["localhost", "127.0.0.1", "app.localhost", "LOCALHOST"] {
            let url = format!("http://{host}:{port}/contato?x=1");
            assert_eq!(check(&url), Ok(url.clone()));
        }
        for url in [
            "https://exemplo.com/",
            "http://localhost.exemplo.com/",
            "http://localhost@exemplo.com/",
            "http://192.168.0.7:3000/",
        ] {
            let why = check(url).unwrap_err();
            assert!(why.contains("não é deste computador"), "{url}: {why}");
        }
        // Porta solta outro teste pode pegar no mesmo instante; nesta não há ninguém.
        let why = check("http://localhost:1/").unwrap_err();
        assert!(why.contains("nada responde em"), "{why}");
    }

    #[test]
    fn um_arquivo_abre_como_na_previa() {
        let root = tempfile::tempdir().unwrap();
        std::fs::write(root.path().join("plano.md"), "oi").unwrap();
        let check = |target: &str| checked(root.path(), None, target);
        assert_eq!(check("plano.md").as_deref(), Ok("preview:plano.md"));
        assert!(!is_page("preview:plano.md"));
        assert!(check("nada.md").unwrap_err().contains("não existe"));
        assert!(check("/etc/hosts").unwrap_err().contains("está fora"));
    }
}
