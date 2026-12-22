//! O nome que a bancada ganha sozinha: ela nasce com o nome provisório da
//! pasta (ou da branch, numa worktree) e, no primeiro prompt que um agente dela
//! recebe, o CLI desse agente resume o pedido em poucas palavras. Uma vez só; o
//! nome dado à mão desliga.
//!
//! Aqui fica a regra — quando nomear, o que pedir ao CLI, o que aproveitar da
//! resposta e a reserva. Rodar o CLI é do driver (`ports::runner`).

use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::time::Duration;

use super::model::WorkbenchConfig;
use crate::features::agent::model::AgentProfile;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::ports::runner::OneShot;
use crate::protocol::screen::{Key, KeyPress, NamedKey};

/// Quanto o CLI tem para responder. Um `claude -p` frio leva uns segundos; o
/// teto é para um CLI pendurado não segurar a bancada com o nome provisório.
pub const TIMEOUT: Duration = Duration::from_secs(60);

/// Do pedido, só o começo vai ao CLI: é o bastante para resumir e não
/// transforma um prompt colado de mil linhas num segundo turno caro.
const PROMPT_CHARS: usize = 1500;

const MAX_WORDS: usize = 4;

/// Resposta com mais palavras que isto não é um nome, é uma conversa ("Claro!
/// Aqui está uma sugestão…"): vale a reserva.
const RAMBLING_WORDS: usize = 8;

const MAX_CHARS: usize = 48;

/// O texto que vai ao CLI, numa linha só: no Windows o CLI do npm é um
/// `.cmd`, e o `cmd.exe` não leva argumento com quebra de linha.
pub fn request(prompt: &str) -> String {
    let prompt: String = prompt
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(PROMPT_CHARS)
        .collect();
    format!(
        "Dê um nome curto a uma frente de trabalho a partir do primeiro pedido feito nela. \
         Responda SÓ com o nome: de 2 a 4 palavras, em português, sem aspas, sem pontuação \
         e sem explicação. Não execute o pedido nem use ferramentas. Pedido: {prompt}"
    )
}

/// O nome que a resposta do CLI dá, pronto para ser a primeira parte do
/// endereço: minúsculo, palavras ligadas por hífen. Com espaço, todo
/// `egeon send` de agente precisaria de aspas; com barra, o endereço quebraria.
pub fn parse(output: &str) -> Option<String> {
    let line = output.lines().map(str::trim).find(|l| !l.is_empty())?;
    let line = line
        .strip_prefix("Nome:")
        .or_else(|| line.strip_prefix("nome:"))
        .unwrap_or(line);
    let words: Vec<String> = line
        .split(|c: char| c.is_whitespace() || c == '-' || c == '_' || c == '/')
        .map(|w| {
            w.chars()
                .filter(|c| c.is_alphanumeric())
                .flat_map(char::to_lowercase)
                .collect::<String>()
        })
        .filter(|w| !w.is_empty())
        .collect();
    if words.is_empty() || words.len() > RAMBLING_WORDS {
        return None;
    }
    let mut name = String::new();
    for word in words.iter().take(MAX_WORDS) {
        let next = if name.is_empty() {
            word.clone()
        } else {
            format!("{name}-{word}")
        };
        if next.chars().count() > MAX_CHARS {
            break;
        }
        name = next;
    }
    (!name.is_empty()).then_some(name)
}

/// Texto que não é pedido de trabalho: comando de barra da TUI (`/login`
/// com a chave colada, `/model`), shell (`!ls`). Não nomeia, e não vai ao CLI.
pub fn is_command(prompt: &str) -> bool {
    let prompt = prompt.trim_start();
    prompt.starts_with('/') || prompt.starts_with('!')
}

/// O nome provisório, que já é endereço: o nome do projeto ou da pasta pode
/// ter espaço ou barra, e `bancada/nó` precisaria de aspas ou quebraria.
pub fn provisional(name: &str) -> String {
    name.split(|c: char| c.is_whitespace() || c == '/' || c == '\\')
        .filter(|w| !w.is_empty())
        .collect::<Vec<_>>()
        .join("-")
}

/// A reserva quando o CLI falha ou não há o que resumir: o nome do primeiro
/// terminal da bancada. Na de worktree (`in_worktree`) fica o que ela tem, o da
/// branch, que diz mais do trabalho do que o de um terminal.
pub fn fallback(bench: &WorkbenchConfig, in_worktree: bool) -> Option<String> {
    if in_worktree {
        return Some(bench.name.clone());
    }
    bench
        .nodes
        .iter()
        .find(|n| matches!(n.kind, NodeKind::Agent | NodeKind::Shell))
        .map(|n| n.id.clone())
        .filter(|id| !id.trim().is_empty())
}

/// Quem pode dar o nome: bancada ainda com o nome provisório e um nó de
/// agente dela.
pub fn names_bench(bench: &WorkbenchConfig, node: &str) -> bool {
    bench.auto_name
        && bench
            .nodes
            .iter()
            .any(|n| n.id == node && n.kind == NodeKind::Agent)
}

/// O processo que resume o pedido: o CLI do próprio nó, sem TUI, com a
/// configuração dele (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`) e na pasta dele.
/// Sem o endereço do terminal no ambiente: um gancho que rode lá dentro não
/// pode se passar pelo agente. `None` quando o perfil não sabe rodar assim.
pub fn command(
    profile: &AgentProfile,
    node: &NodeConfig,
    base: &[(String, String)],
    home: &Path,
    cwd: PathBuf,
    prompt: &str,
) -> Option<OneShot> {
    let line = profile.one_shot_line(&request(prompt))?;
    let mut env: BTreeMap<String, String> = base.iter().cloned().collect();
    env.extend(profile.resolved_environment(home));
    if let (Some(config), Some(variable)) = (&node.config, &profile.config_env) {
        env.insert(variable.clone(), config.clone());
    }
    Some(OneShot {
        line,
        cwd,
        env: env.into_iter().collect(),
        timeout: TIMEOUT,
    })
}

/// A linha que você está digitando num terminal, para saber o que foi pedido
/// quando o Enter sai. É uma aproximação da caixa de texto da TUI: seta e
/// atalho de edição não são seguidos — só serve para dar nome.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct TypedLine {
    text: String,
}

impl TypedLine {
    /// Texto que chegou como digitado (`input`): `\r` e `\n` fecham a linha.
    pub fn typed(&mut self, text: &str) -> Option<String> {
        let mut submitted = None;
        for c in text.chars() {
            match c {
                '\r' | '\n' => submitted = self.submit().or(submitted),
                '\u{7f}' | '\u{8}' => {
                    self.text.pop();
                }
                c if c.is_control() => {}
                c => self.text.push(c),
            }
        }
        submitted
    }

    /// Texto colado: entra inteiro, quebras de linha inclusive.
    pub fn pasted(&mut self, text: &str) {
        self.text.push_str(text);
    }

    pub fn key(&mut self, press: &KeyPress) -> Option<String> {
        let mods = press.mods;
        if mods.ctrl || mods.meta || mods.alt {
            return None;
        }
        match &press.key {
            // Shift+Enter é quebra de linha na caixa da TUI, não envio.
            Key::Named(NamedKey::Enter) if mods.shift => {
                self.text.push('\n');
                None
            }
            Key::Named(NamedKey::Enter) => self.submit(),
            Key::Named(NamedKey::Backspace) => {
                self.text.pop();
                None
            }
            Key::Named(NamedKey::Space) => {
                self.text.push(' ');
                None
            }
            Key::Named(_) => None,
            Key::Char(c) => {
                self.text
                    .push_str(press.text.as_deref().unwrap_or(c.as_str()));
                None
            }
        }
    }

    /// Uma palavra só é resposta de menu ("1", "s") ou segredo colado, não
    /// pedido; comando de barra também não conta.
    fn submit(&mut self) -> Option<String> {
        let line = std::mem::take(&mut self.text);
        let line = line.trim();
        let words = line.split_whitespace().count();
        (words >= 2 && !is_command(line)).then(|| line.to_owned())
    }
}

/// O que a nomeação guarda entre um evento e outro: as bancadas cujo CLI está
/// resumindo agora e a linha de cada terminal ainda sem nome.
#[derive(Debug, Default)]
pub struct Naming {
    running: HashSet<String>,
    lines: HashMap<String, TypedLine>,
}

impl Naming {
    /// Marca a bancada `id` como em nomeação; `false` se ela já estava.
    pub fn start(&mut self, id: &str) -> bool {
        self.running.insert(id.to_owned())
    }

    pub fn finish(&mut self, id: &str) {
        self.running.remove(id);
    }

    pub fn running(&self, id: &str) -> bool {
        self.running.contains(id)
    }

    /// A linha do terminal `terminal`, criada na primeira tecla.
    pub fn line(&mut self, terminal: &str) -> &mut TypedLine {
        self.lines.entry(terminal.to_owned()).or_default()
    }

    /// Esquece as linhas: a bancada já tem nome e ninguém mais precisa delas.
    pub fn forget_lines(&mut self, prefix: &str) {
        self.lines
            .retain(|terminal, _| !terminal.starts_with(prefix));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::protocol::screen::Mods;

    #[test]
    fn a_resposta_vira_um_nome_de_endereco() {
        assert_eq!(
            parse("Login com Google\n").as_deref(),
            Some("login-com-google")
        );
        assert_eq!(
            parse("  \n\"Migração do Banco.\"\n").as_deref(),
            Some("migração-do-banco")
        );
        assert_eq!(
            parse("Nome: **Fila de e-mails**").as_deref(),
            Some("fila-de-e-mails")
        );
        assert_eq!(
            parse("Refatorar o módulo de pagamentos agora").as_deref(),
            Some("refatorar-o-módulo-de"),
            "corta em quatro palavras"
        );
        assert_eq!(
            parse("front/back"),
            Some("front-back".to_owned()),
            "sem barra"
        );
    }

    #[test]
    fn nome_provisorio_nao_quebra_o_endereco() {
        assert_eq!(provisional("Egeon Deck"), "Egeon-Deck");
        assert_eq!(provisional("front/back"), "front-back");
        assert_eq!(provisional("  meu   projeto "), "meu-projeto");
        assert_eq!(provisional("deck"), "deck");
        assert!(is_command("/model opus") && is_command("  !ls"));
        assert!(!is_command("conserta /tmp"));
    }

    #[test]
    fn conversa_ou_nada_nao_e_nome() {
        assert_eq!(parse(""), None);
        assert_eq!(parse("  \n \n"), None);
        assert_eq!(parse("\"...\""), None);
        assert_eq!(
            parse("Claro! Aqui está uma sugestão de nome curto para essa frente de trabalho"),
            None
        );
    }

    #[test]
    fn o_pedido_vai_cortado_e_com_a_instrucao() {
        let long = "x".repeat(5000);
        let text = request(&long);
        assert!(text.contains("de 2 a 4 palavras, em português"));
        assert!(!request("um\n\ndois\r\ntrês").contains('\n'));
        assert!(request("um\n\ndois").ends_with("Pedido: um dois"));
        assert!(text.ends_with(&"x".repeat(PROMPT_CHARS)));
        assert!(!text.contains(&"x".repeat(PROMPT_CHARS + 1)));
    }

    fn press(key: Key, text: Option<&str>) -> KeyPress {
        KeyPress {
            key,
            mods: Mods::default(),
            text: text.map(str::to_owned),
        }
    }

    #[test]
    fn a_linha_digitada_sai_no_enter() {
        let mut line = TypedLine::default();
        assert_eq!(line.typed("conserta o loginn"), None);
        assert_eq!(line.typed("\u{7f}"), None);
        assert_eq!(line.typed("\r").as_deref(), Some("conserta o login"));
        assert_eq!(line.typed("\r"), None, "Enter na linha vazia não é pedido");
        assert_eq!(line.typed("1\r"), None, "resposta de menu");
        assert_eq!(line.typed("sk-ant-segredo\r"), None, "uma palavra só");
        assert_eq!(
            line.typed("/login sk-ant-segredo\r"),
            None,
            "comando de barra"
        );
        assert_eq!(line.typed("!ls -la\r"), None, "shell");

        line.key(&press(Key::Char("a".into()), Some("A")));
        line.key(&press(Key::Named(NamedKey::Space), None));
        line.pasted("bc\nde");
        let mut shift = press(Key::Named(NamedKey::Enter), None);
        shift.mods.shift = true;
        assert_eq!(line.key(&shift), None);
        let mut ctrl = press(Key::Char("c".into()), None);
        ctrl.mods.ctrl = true;
        assert_eq!(line.key(&ctrl), None);
        assert_eq!(
            line.key(&press(Key::Named(NamedKey::Enter), None))
                .as_deref(),
            Some("A bc\nde")
        );
    }

    #[test]
    fn so_agente_de_bancada_sem_nome_da_o_nome() {
        let mut bench = WorkbenchConfig::new("deck", "/tmp/deck", vec![]);
        bench.nodes = serde_json::from_str(
            r#"[{"type":"shell","id":"dev"},{"type":"agent","id":"back","agent":"claude"}]"#,
        )
        .unwrap_or_default();
        assert!(!names_bench(&bench, "back"), "nome escolhido");
        bench.auto_name = true;
        assert!(names_bench(&bench, "back"));
        assert!(!names_bench(&bench, "dev"), "shell não");
        assert!(!names_bench(&bench, "outro"));
        assert_eq!(fallback(&bench, false).as_deref(), Some("dev"));
        assert_eq!(fallback(&bench, true).as_deref(), Some("deck"));
        bench.nodes.clear();
        assert_eq!(fallback(&bench, false), None);
    }

    #[test]
    fn o_cli_roda_com_a_config_do_no_e_sem_o_endereco() {
        let profile = crate::features::agent::claude::profile::claude_code();
        let node: NodeConfig = serde_json::from_str(
            r#"{"type":"agent","id":"back","agent":"claude","config":"/h/.claude-x","model":"opus"}"#,
        )
        .unwrap_or_else(|e| panic!("{e}"));
        let base = vec![
            ("PATH".to_owned(), "/bin".to_owned()),
            ("CLAUDE_CONFIG_DIR".to_owned(), "/h/.claude".to_owned()),
        ];
        let shot = command(
            &profile,
            &node,
            &base,
            Path::new("/h"),
            PathBuf::from("/repo"),
            "conserta o login",
        )
        .unwrap_or_else(|| panic!("o claude sabe"));
        assert_eq!(
            shot.line[..3],
            ["claude", "-p", "--tools"].map(String::from)
        );
        assert_eq!(shot.line[3], "", "nenhuma ferramenta");
        assert!(shot.line.contains(&"--no-session-persistence".to_owned()));
        let last = shot.line.last().map_or("", String::as_str);
        assert!(last.ends_with("Pedido: conserta o login"));
        assert!(
            !shot
                .line
                .iter()
                .any(|a| a == "--model" || a == "--settings" || a == "--resume"),
            "sem modelo, ganchos nem conversa"
        );
        assert_eq!(shot.cwd, PathBuf::from("/repo"));
        assert!(
            shot.env
                .contains(&("CLAUDE_CONFIG_DIR".into(), "/h/.claude-x".into()))
        );
        assert!(shot.env.iter().all(|(k, _)| k != "EGEON_TARGET"));
        assert_eq!(shot.timeout, TIMEOUT);

        let mut mute = profile.clone();
        mute.one_shot = None;
        assert!(command(&mute, &node, &base, Path::new("/h"), "/r".into(), "x").is_none());
    }

    #[test]
    fn os_quatro_clis_de_fabrica_sabem_responder_uma_vez() {
        let profiles = crate::features::agent::store::default_profiles();
        let lines: Vec<(String, Vec<String>)> = profiles
            .iter()
            // O Antigravity fala ACP e não tem prompt avulso: a bancada dele se
            // nomeia pelo primeiro terminal.
            .filter_map(|(key, p)| Some((key.clone(), p.one_shot_line("P")?)))
            .collect();
        let expected = |cmd: &[&str]| cmd.iter().map(|s| (*s).to_owned()).collect::<Vec<_>>();
        assert_eq!(
            lines,
            vec![
                (
                    "claude".to_owned(),
                    expected(&[
                        "claude",
                        "-p",
                        "--tools",
                        "",
                        "--no-session-persistence",
                        "--strict-mcp-config",
                        "P"
                    ])
                ),
                (
                    "codex".to_owned(),
                    expected(&[
                        "codex",
                        "exec",
                        "--skip-git-repo-check",
                        "--sandbox",
                        "read-only",
                        "P"
                    ])
                ),
                (
                    "opencode".to_owned(),
                    expected(&["opencode", "run", "--agent", "plan", "P"])
                ),
            ]
        );
    }
}
