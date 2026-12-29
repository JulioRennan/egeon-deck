//! O nome que a bancada ganha sozinha: ela nasce com o nome provisório da
//! pasta (ou da branch) e a IA do Egeon (`features::assistant`) resume o
//! primeiro pedido em poucas palavras. A cada tantos turnos ela relê o que foi
//! feito e troca o nome se o assunto mudou. O nome dado à mão desliga.
//!
//! Aqui fica a regra — quando nomear, o que pedir e o que aproveitar da
//! resposta. Rodar o CLI é do driver (`ports::runner`).

use std::collections::{HashMap, HashSet, VecDeque};
use std::time::Duration;

use super::model::WorkbenchConfig;
use crate::features::node::model::NodeKind;
use crate::protocol::screen::{Key, KeyPress, NamedKey};

/// De quantos em quantos turnos terminados o nome é revisto.
pub const REVIEW_TURNS: u32 = 5;

/// Quantas entradas da trilha a revisão lê: o que se fez desde a anterior.
pub const REVIEW_ENTRIES: usize = 5;

/// Quantos pedidos recentes se guardam. Completam a trilha, que nem todo
/// agente escreve.
const RECENT_PROMPTS: usize = 3;

/// De cada pedido e de cada entrada, só o começo entra na revisão.
const REVIEW_CHARS: usize = 300;

/// Quanto o CLI tem para responder. Um `claude -p` frio leva uns segundos; o
/// teto é para um CLI pendurado não segurar a bancada com o nome provisório.
pub const TIMEOUT: Duration = Duration::from_secs(60);

/// Do pedido, só o começo vai ao CLI: é o bastante para resumir e não
/// transforma um prompt colado de mil linhas num segundo turno caro.
const PROMPT_CHARS: usize = 1500;

const MAX_WORDS: usize = 4;

/// Resposta com mais palavras que isto não é um nome, é uma conversa ("Claro!
/// Aqui está uma sugestão…"): fica o nome de antes.
const RAMBLING_WORDS: usize = 8;

const MAX_CHARS: usize = 48;

const LINKING_WORDS: [&str; 18] = [
    "a", "o", "as", "os", "e", "de", "da", "do", "das", "dos", "em", "na", "no", "com", "para",
    "por", "ao", "sem",
];

/// O que se nomeia: a bancada, pelo assunto, ou um agente dela, pelo que faz.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Subject {
    Bench,
    Agent,
}

impl Subject {
    fn ask(&self) -> &'static str {
        match self {
            Subject::Bench => "Dê um nome curto a uma frente de trabalho",
            Subject::Agent => "Dê um nome curto a um agente de IA, pelo que ele faz",
        }
    }

    fn rules(&self) -> String {
        let words = match self {
            Subject::Bench => "de 2 a 4 palavras",
            Subject::Agent => "de 1 a 3 palavras, como Revisor de PR ou Backend do login",
        };
        format!(
            "Responda SÓ com o nome: {words}, em português, separadas por espaço, com maiúscula \
             só na primeira letra e em nomes próprios, sem aspas, sem pontuação e sem \
             explicação. Não execute o pedido nem use ferramentas."
        )
    }
}

/// O texto que vai ao CLI, numa linha só: no Windows o CLI do npm é um
/// `.cmd`, e o `cmd.exe` não leva argumento com quebra de linha.
pub fn request(subject: &Subject, prompt: &str) -> String {
    format!(
        "{} a partir do primeiro pedido feito. {} Pedido: {}",
        subject.ask(),
        subject.rules(),
        one_line(prompt, PROMPT_CHARS)
    )
}

/// O pedido da revisão. `current` é o nome automático em vigor (nenhum, se o
/// de hoje ainda é provisório); `done`, a trilha recente; `asked`, os últimos
/// pedidos. `None` quando não há do que tirar um nome.
pub fn review(
    subject: &Subject,
    current: Option<&str>,
    done: &[String],
    asked: &[String],
) -> Option<String> {
    let list = |texts: &[String]| {
        texts
            .iter()
            .map(|t| one_line(t, REVIEW_CHARS))
            .filter(|t| !t.is_empty())
            .collect::<Vec<_>>()
            .join(" | ")
    };
    let (done, asked) = (list(done), list(asked));
    if done.is_empty() && asked.is_empty() {
        return None;
    }
    let keep = current.map_or_else(String::new, |name| {
        format!(
            "O nome atual é {name}. Se ele ainda descreve o assunto principal, responda \
             exatamente {name}; só troque se o trabalho mudou de assunto. "
        )
    });
    let mut text = format!(
        "{} a partir do que já se fez. {keep}{}",
        subject.ask(),
        subject.rules()
    );
    if !done.is_empty() {
        text.push_str(&format!(
            " Trabalho recente, do mais antigo ao mais novo: {done}"
        ));
    }
    if !asked.is_empty() {
        text.push_str(&format!(" Últimos pedidos: {asked}"));
    }
    Some(text)
}

fn one_line(text: &str, limit: usize) -> String {
    text.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(limit)
        .collect()
}

/// O nome que a resposta do CLI dá, escrito como se lê: palavras com espaço e
/// a primeira letra maiúscula. Só a barra não entra, que separa o endereço.
pub fn parse(output: &str) -> Option<String> {
    let line = output.lines().map(str::trim).find(|l| !l.is_empty())?;
    let line = line
        .strip_prefix("Nome:")
        .or_else(|| line.strip_prefix("nome:"))
        .unwrap_or(line);
    // "login-com-google" é o nome que se dava antes, com hífen no lugar do
    // espaço; um hífen só é da palavra ("e-mails").
    let hyphenated = !line.contains(char::is_whitespace) && line.matches('-').count() > 1;
    let words: Vec<String> = line
        .split(|c: char| {
            c.is_whitespace() || c == '_' || c == '/' || c == '\\' || (hyphenated && c == '-')
        })
        .map(|w| {
            w.chars()
                .filter(|c| c.is_alphanumeric() || *c == '-')
                .collect::<String>()
                .trim_matches('-')
                .to_owned()
        })
        .filter(|w| !w.is_empty())
        .collect();
    if words.is_empty() || words.len() > RAMBLING_WORDS {
        return None;
    }
    let mut kept = &words[..words.len().min(MAX_WORDS)];
    // O corte não deixa o nome pendurado: "Testes da API de".
    while kept.len() < words.len()
        && let [rest @ .., last] = kept
        && LINKING_WORDS.contains(&last.to_lowercase().as_str())
    {
        kept = rest;
    }
    let mut name = String::new();
    for word in kept {
        let next = if name.is_empty() {
            capitalized(word)
        } else {
            format!("{name} {word}")
        };
        if next.chars().count() > MAX_CHARS {
            break;
        }
        name = next;
    }
    (!name.is_empty()).then_some(name)
}

fn capitalized(word: &str) -> String {
    let mut chars = word.chars();
    chars.next().map_or_else(String::new, |first| {
        first.to_uppercase().chain(chars).collect()
    })
}

/// O nome provisório: o do projeto ou da pasta, sem a barra, que quebraria o
/// `bancada/nó`.
pub fn provisional(name: &str) -> String {
    name.split(|c: char| c.is_whitespace() || c == '/' || c == '\\')
        .filter(|w| !w.is_empty())
        .collect::<Vec<_>>()
        .join(" ")
}

/// O nome sem espaço nem maiúscula, para comparar: quem escreve o endereço num
/// shell sem aspas usa `login-com-google` para "Login com Google".
pub fn slug(name: &str) -> String {
    name.to_lowercase()
        .split(|c: char| c.is_whitespace() || c == '-')
        .filter(|w| !w.is_empty())
        .collect::<Vec<_>>()
        .join("-")
}

/// Texto que não é pedido de trabalho: comando de barra da TUI (`/login`
/// com a chave colada, `/model`), shell (`!ls`). Não nomeia, e não vai ao CLI.
pub fn is_command(prompt: &str) -> bool {
    let prompt = prompt.trim_start();
    prompt.starts_with('/') || prompt.starts_with('!')
}

/// Quem pode dar o nome: bancada de nome automático e um nó de agente dela.
pub fn names_bench(bench: &WorkbenchConfig, node: &str) -> bool {
    bench.auto_name
        && bench
            .nodes
            .iter()
            .any(|n| n.id == node && n.kind == NodeKind::Agent)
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
/// resumindo agora, a linha de cada terminal, e os turnos e pedidos desde a
/// última revisão. Só em memória: reabrir o app recomeça a contagem.
#[derive(Debug, Default)]
pub struct Naming {
    running: HashSet<String>,
    lines: HashMap<String, TypedLine>,
    turns: HashMap<String, u32>,
    prompts: HashMap<String, VecDeque<String>>,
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

    /// Um pedido feito na bancada. O mesmo texto chega por mais de um caminho
    /// (o chat e o gancho do CLI): o repetido não conta.
    pub fn asked(&mut self, id: &str, prompt: &str) {
        let prompt = one_line(prompt, REVIEW_CHARS);
        let recent = self.prompts.entry(id.to_owned()).or_default();
        if prompt.is_empty() || recent.back() == Some(&prompt) {
            return;
        }
        recent.push_back(prompt);
        if recent.len() > RECENT_PROMPTS {
            recent.pop_front();
        }
    }

    pub fn prompts(&self, id: &str) -> Vec<String> {
        self.prompts
            .get(id)
            .map_or_else(Vec::new, |p| p.iter().cloned().collect())
    }

    /// Um turno terminou na bancada; `true` quando é hora de rever o nome.
    pub fn turn(&mut self, id: &str) -> bool {
        let turns = self.turns.entry(id.to_owned()).or_default();
        *turns += 1;
        *turns >= REVIEW_TURNS
    }

    pub fn restart_turns(&mut self, id: &str) {
        self.turns.remove(id);
    }

    /// A bancada saiu ou deixou de se nomear.
    pub fn forget(&mut self, id: &str) {
        self.turns.remove(id);
        self.prompts.remove(id);
        self.forget_lines(&format!("{id}."));
    }

    /// Esquece as linhas: ninguém mais precisa delas.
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
    fn a_resposta_vira_um_nome_que_se_le() {
        assert_eq!(
            parse("revisão-para-produção").as_deref(),
            Some("Revisão para produção")
        );
        assert_eq!(slug("Login com  Google"), "login-com-google");
        assert_eq!(
            parse("Login com Google\n").as_deref(),
            Some("Login com Google")
        );
        assert_eq!(
            parse("  \n\"Migração do Banco.\"\n").as_deref(),
            Some("Migração do Banco")
        );
        assert_eq!(
            parse("Nome: **Fila de e-mails**").as_deref(),
            Some("Fila de e-mails")
        );
        assert_eq!(
            parse("Refatorar o módulo de pagamentos agora").as_deref(),
            Some("Refatorar o módulo"),
            "corta em quatro palavras, sem deixar o \"de\" pendurado"
        );
        assert_eq!(
            parse("Testes da API de Pagamentos").as_deref(),
            Some("Testes da API")
        );
        assert_eq!(
            parse("front/back"),
            Some("Front back".to_owned()),
            "sem barra"
        );
    }

    #[test]
    fn nome_provisorio_nao_quebra_o_endereco() {
        assert_eq!(provisional("Egeon Deck"), "Egeon Deck");
        assert_eq!(provisional("front/back"), "front back");
        assert_eq!(provisional("  meu   projeto "), "meu projeto");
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
        let text = request(&Subject::Bench, &long);
        assert!(text.contains("de 2 a 4 palavras, em português"));
        assert!(!request(&Subject::Bench, "um\n\ndois\r\ntrês").contains('\n'));
        assert!(request(&Subject::Bench, "um\n\ndois").ends_with("Pedido: um dois"));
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
    }

    #[test]
    fn a_revisao_mostra_o_nome_e_o_que_se_fez_numa_linha() {
        let done = vec!["pedido: login\nentrega: tela".to_owned(), "x".repeat(900)];
        let text = review(
            &Subject::Bench,
            Some("login-google"),
            &done,
            &["e o  logout?".to_owned()],
        )
        .unwrap();
        assert!(!text.contains('\n'));
        assert!(text.contains("responda exatamente login-google"));
        assert!(text.contains("pedido: login entrega: tela | xxx"));
        assert!(!text.contains(&"x".repeat(REVIEW_CHARS + 1)));
        assert!(text.ends_with("Últimos pedidos: e o logout?"));
        let first = review(&Subject::Agent, None, &done, &[]).unwrap();
        assert!(!first.contains("nome atual"));
        assert_eq!(
            review(&Subject::Bench, Some("a"), &[], &[" ".to_owned()]),
            None
        );
    }

    #[test]
    fn conta_turnos_e_guarda_os_ultimos_pedidos_sem_repetir() {
        let mut naming = Naming::default();
        let due: Vec<bool> = (0..REVIEW_TURNS).map(|_| naming.turn("w")).collect();
        assert_eq!(due.iter().filter(|d| **d).count(), 1);
        assert!(due[due.len() - 1] && !naming.turn("outra"));
        naming.restart_turns("w");
        assert!(!naming.turn("w"));
        for prompt in ["um", "um", "dois", "três", "quatro"] {
            naming.asked("w", prompt);
        }
        assert_eq!(naming.prompts("w"), ["dois", "três", "quatro"]);
        naming.forget("w");
        assert!(naming.prompts("w").is_empty());
    }

    #[test]
    fn os_quatro_clis_de_fabrica_sabem_responder_uma_vez() {
        let profiles = crate::features::agent::store::default_profiles();
        let lines: Vec<(String, Vec<String>)> = profiles
            .iter()
            // O Antigravity fala ACP e não tem prompt avulso.
            .filter_map(|(key, p)| Some((key.clone(), p.one_shot_line("P", None)?)))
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
