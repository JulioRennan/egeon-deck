//! Uma bancada de perto, para ele responder sobre ela (D38): a pasta, a trilha
//! e a última conversa de cada agente. Código ele não lê.
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use std::path::{Path, PathBuf};
use std::time::SystemTime;

use super::{Bench, doing};
use crate::features::agent::claude::transcript;
use crate::features::duo::git;
use crate::features::trace::store::recent_entries;
use crate::features::usage::PriceTable;
use crate::features::worktree::git::Git;
use crate::features::worktree::routes::OrgSnapshot;

/// As últimas anotações da trilha.
const ENTRIES: usize = 10;
/// Letras do pedido e da resposta; de um agente só cabe mais.
const ASKED: usize = 700;
const SAID: usize = 2_500;
const SAID_ALONE: usize = 8_000;
const SCREEN: usize = 2_000;

/// O que o ator sabe da bancada, antes de ir ao disco.
#[derive(Debug, Clone)]
pub struct Near {
    pub bench: Bench,
    pub path: String,
    pub agents: Vec<Close>,
    /// Ele quis olhar um agente só.
    pub alone: bool,
}

#[derive(Debug, Clone)]
pub struct Close {
    pub node: String,
    /// O que ele faz e com que modelo, como a ficha dele diz.
    pub about: String,
    pub transcript: Option<PathBuf>,
    /// O fim da tela, para quem não tem conversa que se leia.
    pub screen: Vec<String>,
}

/// O disco de que a leitura precisa.
pub struct Places {
    pub git: Git,
    pub org: OrgSnapshot,
    pub home: String,
    /// A pasta que guarda as trilhas.
    pub workbenches: PathBuf,
}

pub fn near(places: &Places, near: &Near) -> String {
    let bench = &near.bench;
    let mut parts = vec![format!(
        "### {} (bench {}), em {}",
        bench.name, bench.id, bench.project_name
    )];
    if !near.alone {
        parts.push(folder(places, near));
        parts.push(trail(&places.workbenches, &bench.id));
    }
    let said = if near.alone { SAID_ALONE } else { SAID };
    for agent in &near.agents {
        let activity = bench.agent(&agent.node).map(|a| doing(&a.activity));
        parts.push(format!(
            "Agente {}{}: {}.\n{}",
            agent.node,
            agent.about,
            activity.unwrap_or_else(|| "não se sabe".to_owned()),
            talk(agent, said)
        ));
        for ask in bench.asks.iter().filter(|a| a.node == agent.node) {
            parts.push(match &ask.question {
                Some((question, options)) => format!(
                    "Ele espera resposta na tela: {question}\nOpções: {}",
                    options.join(" / ")
                ),
                None => format!("Ele espera permissão para {}", ask.what),
            });
        }
    }
    if near.agents.is_empty() {
        parts.push("Não tem agente.".to_owned());
    }
    parts.join("\n\n")
}

fn folder(places: &Places, near: &Near) -> String {
    let located = git::located(
        &places.git,
        &places.org,
        &near.bench.project,
        &near.path,
        &places.home,
    );
    match located {
        Ok(found) => {
            let found: Vec<_> = found.into_iter().map(|(place, _)| place).collect();
            git::glance(&places.git, &found)
        }
        Err(why) => format!("Não deu para ler o git dela: {why}"),
    }
}

fn trail(workbenches: &Path, bench: &str) -> String {
    let entries = recent_entries(workbenches, bench, ENTRIES);
    if entries.is_empty() {
        return "Na trilha dela não há nada anotado.".to_owned();
    }
    format!(
        "O que os agentes anotaram na trilha, do mais antigo ao mais novo:\n- {}",
        entries.join("\n- ")
    )
}

/// A última troca com ele, da conversa gravada ou da tela.
fn talk(agent: &Close, limit: usize) -> String {
    let prices = PriceTable::from_built_in();
    let context = transcript::Context {
        now: SystemTime::now(),
        prices: &prices,
        images: None,
        known: None,
    };
    let turn = agent.transcript.as_ref().and_then(|path| {
        transcript::last_turn(path, None, transcript::LAST_TURN_TAIL_BYTES, &context)
    });
    if let Some((turn, _)) = turn {
        let reply = turn.reply_text.trim();
        return format!(
            "Último pedido que recebeu:\n{}\nO que ele disse por último:\n{}",
            start_of(turn.prompt.trim(), ASKED),
            if reply.is_empty() {
                "(ainda nada neste turno)".to_owned()
            } else {
                end_of(reply, limit)
            }
        );
    }
    let screen = agent.screen.join("\n");
    if screen.trim().is_empty() {
        return "Ainda não conversou com ninguém, ou a bancada está fechada.".to_owned();
    }
    format!("O fim da tela dele:\n{}", end_of(&screen, SCREEN))
}

fn start_of(text: &str, limit: usize) -> String {
    if text.chars().count() <= limit {
        return text.to_owned();
    }
    let kept: String = text.chars().take(limit).collect();
    format!("{kept}…")
}

/// O fim é onde está a conclusão.
fn end_of(text: &str, limit: usize) -> String {
    let count = text.chars().count();
    if count <= limit {
        return text.to_owned();
    }
    let kept: String = text.chars().skip(count - limit).collect();
    format!("…{kept}")
}
