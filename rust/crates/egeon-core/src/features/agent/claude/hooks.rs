//! Faz o CLI do agente contar ao app o que acabou de acontecer no terminal.
//!
//! Três ganchos, e cada um responde uma pergunta que de fora não tem resposta:
//!
//! - `UserPromptSubmit` — qual conversa está aberta. Sem isso o app só conhece a
//!   que ele mesmo criou: um `/resume`, `/clear` ou fork feito pelo usuário na
//!   TUI é invisível, e o arranque seguinte retoma a conversa antiga (ADR-014).
//! - `Stop` — o turno acabou. É o instante exato, sem depender de o pty se calar
//!   nem de o modelo lembrar de escrever o marcador; e diz se ficou trabalho de
//!   fundo rodando, que é fato do CLI e não palavra do modelo (ADR-067).
//! - `Notification` — o CLI está pedindo permissão: o diálogo é desenhado pelo
//!   programa, não é mensagem do modelo (ADR-024).
//!
//! Além deles, a linha de status, que traz os limites de uso da conta.
//!
//! O `UserPromptSubmit` é a cada prompt de propósito, e não `SessionStart`: o app
//! se corrige sozinho no turno seguinte mesmo que uma transição escape.
//!
//! O gancho é o próprio `egeon hook <evento>` (decisão 15): um processo nativo no
//! lugar do `agent-hook.sh`, que fazia bash, curl e python3 a cada prompt. O
//! arquivo de settings é nosso e vai por `--settings`. Nada é escrito no
//! `~/.claude/settings.json` do usuário.

use std::fs;
use std::path::{Path, PathBuf};

use serde_json::{Value, json};

/// Variável de ambiente que diz ao gancho que ele está dentro do Egeon. Não é
/// identidade: quem fala vem do pid da conexão (ADR-040).
pub const TARGET_VARIABLE: &str = "EGEON_TARGET";
/// A pasta de dados do app: o `egeon` acha o socket por ela.
pub const HOME_VARIABLE: &str = "EGEON_HOME";
/// Qual cópia do app roda (estável ou dev).
pub const FLAVOR_VARIABLE: &str = "EGEON_FLAVOR";

/// As variáveis que o core põe no ambiente dos terminais filhos para o `egeon`
/// e os ganchos acharem o app.
pub const CHILD_ENVIRONMENT: [&str; 3] = [TARGET_VARIABLE, HOME_VARIABLE, FLAVOR_VARIABLE];

/// Quanto o pedido de permissão vale: a pergunta fica no chat enquanto estiver
/// aberta. Era 580 s, e a que esperou mais que isso sumia do chat e ficava só
/// no terminal — o que se digitava no chat caía no diálogo como resposta. O
/// gancho vivo não pendura nada: a tecla no terminal, o prompt e o stop fecham
/// o pedido e ele sai. Não há "sem limite" no `claude-hooks.json`: o CLI mede o
/// timeout com o timer do Node, que estoura em 2³¹ ms (~24,8 dias) e aí dispara
/// na hora. Este é o maior teto seguro, uns 23 dias.
pub const PERMISSION_WAIT: u32 = 2_000_000 - 20;

pub fn settings_file(directory: &Path) -> PathBuf {
    directory.join("claude-hooks.json")
}

/// A linha de comando é interpretada por um shell e o caminho carrega o nome da
/// pasta do usuário: as aspas são o que faz o gancho sobreviver a um home com
/// espaço no nome.
///
/// No Windows o Claude Code roda o gancho pelo Git Bash ou pelo PowerShell, e
/// não há forma com aspas que sirva aos dois (o PowerShell pede `&` antes de
/// um caminho entre aspas, e o bash não aceita o `&`). Com barras normais e
/// sem espaço, o caminho cru vale nos dois; com espaço no nome do usuário vai
/// o `egeon` do `PATH`, que no agente lançado pelo Egeon já começa pela pasta
/// dele. Vale o mesmo para qualquer caractere que um dos dois shells leia
/// (`'`, `(`, `&`, `$`, `;`, crase).
pub(crate) fn command(egeon: &Path, event: &str) -> String {
    let text = egeon.to_string_lossy();
    if !is_windows_path(&text) {
        return format!("\"{text}\" hook {event}");
    }
    let bare = text.replace('\\', "/");
    let safe = bare
        .chars()
        .all(|c| c.is_alphanumeric() || matches!(c, '.' | '_' | '-' | ':' | '/'));
    if !safe {
        return format!("egeon hook {event}");
    }
    format!("{bare} hook {event}")
}

/// `C:\…`, `C:/…` ou `\\servidor\…`: o caminho que o driver do Windows dá.
fn is_windows_path(text: &str) -> bool {
    let bytes = text.as_bytes();
    let drive = bytes.len() >= 3
        && bytes[0].is_ascii_alphabetic()
        && bytes[1] == b':'
        && matches!(bytes[2], b'\\' | b'/');
    drive || text.starts_with(r"\\")
}

/// Só os ganchos e a linha de status. Nada de chave interna do CLI aqui dentro: o que este arquivo
/// quebrar, quebra todo terminal de agente de uma vez. Os eventos são os do
/// `egeon hook`: `start`, `prompt`, `stop`, `failure`, `permission` e `ask`.
///
/// Com `voice`, também o `say`, a cada lote de linhas que o agente escreve: um
/// processo por linha, que só se paga onde há conversa por voz.
pub fn settings_body(egeon: &Path, voice: bool) -> String {
    let hook = |event: &str, timeout: u32| json!([{ "type": "command", "command": command(egeon, event), "timeout": timeout }]);
    let plain = |event: &str| json!([{ "hooks": hook(event, 5) }]);
    let mut value: Value = json!({
        "hooks": {
            "SessionStart": plain("start"),
            "UserPromptSubmit": plain("prompt"),
            "Stop": plain("stop"),
            "StopFailure": plain("failure"),
            "PermissionRequest": [{ "hooks": hook("permission", PERMISSION_WAIT + 20) }],
            "Notification": [{ "matcher": "permission_prompt", "hooks": hook("ask", 5) }],
        }
    });
    if voice {
        value["hooks"]["MessageDisplay"] = plain("say");
    }
    // A linha de status é o único lugar em que o CLI conta os limites da conta
    // (decisão 132). O `egeon` roda em seguida a que você configurou; no
    // Windows não há um shell só para isso, e a sua fica como está.
    if !is_windows_path(&egeon.to_string_lossy()) {
        value["statusLine"] = json!({"type": "command", "command": command(egeon, "limits")});
    }
    serde_json::to_string_pretty(&value).unwrap_or_default()
}

/// Escrito no arranque: é um arquivo feito para ser lido e ajustado, e para isso
/// precisa existir antes de alguém precisar dele. `egeon` é o caminho do binário
/// `egeon`. Devolve o erro de gravação, que o chamador registra.
pub fn install(directory: &Path, egeon: &Path, voice: bool) -> std::io::Result<()> {
    fs::create_dir_all(directory)?;
    // Nomes anteriores: o script de relato da conversa e o `agent-hook.sh` que o
    // `egeon hook` substituiu. Deixá-los no diretório é convidar a editar o
    // arquivo errado.
    for old in ["report-session.sh", "agent-hook.sh"] {
        let _ = fs::remove_file(directory.join(old));
    }
    super::write_atomic(
        &settings_file(directory),
        settings_body(egeon, voice).as_bytes(),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn caminho_do_windows_vai_cru_com_barras_ou_pelo_path_com_espaco() {
        assert_eq!(
            command(Path::new("/Users/eu/.egeon-next/bin/egeon"), "stop"),
            "\"/Users/eu/.egeon-next/bin/egeon\" hook stop"
        );
        assert_eq!(
            command(Path::new(r"C:\Users\eu\.egeon-next\bin\egeon.exe"), "stop"),
            "C:/Users/eu/.egeon-next/bin/egeon.exe hook stop"
        );
        assert_eq!(
            command(
                Path::new(r"C:\Users\Eu Mesmo\.egeon-next\bin\egeon.exe"),
                "ask"
            ),
            "egeon hook ask"
        );
        for odd in ["O'Brien", "eu (casa)", "a&b", "x$y", "p;q", "c`d"] {
            let path = format!(r"C:\Users\{odd}\.egeon-next\bin\egeon.exe");
            assert_eq!(
                command(Path::new(&path), "stop"),
                "egeon hook stop",
                "{odd}"
            );
        }
        assert_eq!(
            command(
                Path::new(r"C:\Users\joão\.egeon-next\bin\egeon.exe"),
                "stop"
            ),
            "C:/Users/joão/.egeon-next/bin/egeon.exe hook stop"
        );
        assert!(is_windows_path(r"\\servidor\pasta\egeon.exe"));
        assert!(!is_windows_path("C:"));
    }
}
