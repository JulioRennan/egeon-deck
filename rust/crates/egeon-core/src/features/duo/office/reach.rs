//! O que ele faz em qualquer bancada dos projetos dele quando você pede (D38):
//! olhar de perto, mandar recado, responder, parar e mexer no time. Apagar e
//! juntar na principal continuam nos seus botões.

use super::super::decider::{Action, SpokenAgent};
use super::super::look::{Agent, Ask, Bench};
use super::super::model::{DuoId, Role, StepState};
use super::super::step::{Effect, Event};
use super::super::talk::Card;
use super::errands::Note;
use super::{Done, Office, Order, Seen};
use crate::features::workbench::model::fold;

/// Quantas vezes ele pode ir olhar antes de responder à mesma fala.
pub(super) const MAX_LOOKS: u32 = 3;

/// A quem vai um recado, como o modelo disse.
#[derive(Debug, Default)]
pub(super) struct To<'a> {
    pub task: Option<&'a str>,
    pub bench: Option<&'a str>,
    pub agent: Option<&'a str>,
}

/// O que o runtime faz com uma bancada inteira. O que não der certo volta em
/// [`Office::refused`].
#[derive(Debug, Clone, PartialEq)]
pub enum Change {
    Rename(String),
    /// Tirar das abertas, sem apagar nada.
    Close,
    /// Criar ou mudar agentes. Nunca tira nenhum.
    Team(Vec<SpokenAgent>),
}

/// O texto que veio, se disser algo.
fn said(text: Option<&str>) -> Option<&str> {
    text.map(str::trim).filter(|t| !t.is_empty())
}

impl Office {
    /// As bancadas que ele alcança, para o modelo: uma por linha.
    pub(super) fn scene_of(&self, id: &DuoId) -> String {
        let lines: Vec<String> = self
            .reach(id)
            .into_iter()
            .map(|b| self.bench_line(id, b))
            .collect();
        lines.join("\n")
    }

    fn bench_line(&self, id: &DuoId, bench: &Bench) -> String {
        let owner = match self.book.held(&bench.id) {
            None => "é da pessoa".to_owned(),
            Some((duo, ..)) if duo != id => "está com outro Duo".to_owned(),
            Some((_, _, step)) if step.state == StepState::Standby => {
                "está com você, em espera de um pedido".to_owned()
            }
            Some((_, task, step)) if step.state == StepState::WithYou => {
                format!("a pessoa assumiu, na sua tarefa {}", task.id.as_str())
            }
            Some((_, task, _)) => format!("está com você, na tarefa {}", task.id.as_str()),
        };
        let mut line = format!(
            "- {} (bench {}), em {}: {owner}. Agentes: {}",
            bench.name,
            bench.id,
            bench.project_name,
            bench.doing()
        );
        for ask in bench.asks.iter().filter(|a| !a.ours) {
            line.push_str(&match &ask.question {
                Some((question, options)) => format!(
                    "\n  {} pergunta na tela: {}{}",
                    ask.node,
                    question.chars().take(300).collect::<String>(),
                    if options.is_empty() {
                        String::new()
                    } else {
                        format!(" ({})", options.join(" / "))
                    }
                ),
                None => format!("\n  {} pede permissão para {}", ask.node, ask.what),
            });
        }
        let duo = self.duo(id).ok();
        let open = duo.iter().flat_map(|d| &d.errands);
        for errand in open.filter(|e| e.is_open() && e.workbench == bench.id) {
            if let Some(text) = &errand.text {
                let text: String = text.chars().take(160).collect();
                line.push_str(&format!(
                    "\n  recado seu a {} ainda sem resposta: {text}",
                    errand.node
                ));
            }
        }
        line
    }

    fn agent_named<'a>(&self, bench: &'a Bench, wanted: Option<&str>) -> Result<&'a Agent, String> {
        let Some(wanted) = said(wanted) else {
            let cast = bench.cast();
            return cast
                .and_then(|c| bench.agent(&c.maestro))
                .ok_or_else(|| format!("\"{}\" não tem nenhum agente", bench.name));
        };
        let name = fold(wanted);
        bench
            .agents
            .iter()
            .find(|a| fold(&a.node) == name)
            .ok_or_else(|| format!("não achei o agente \"{wanted}\" em \"{}\"", bench.name))
    }

    // ── Olhar ──────────────────────────────────────────────────────────────

    /// Ele quer olhar antes de responder: nada mais desta resposta vale, porque
    /// o que ele vai ler pode mudar tudo.
    pub(super) fn look_closer(&mut self, id: &DuoId, wanted: Vec<(String, Option<String>)>) {
        let mut found = Vec::new();
        let mut missing = Vec::new();
        for (bench, agent) in wanted {
            let seen = self.bench_named(id, &bench).and_then(|b| {
                let agent = match said(agent.as_deref()) {
                    Some(agent) => Some(self.agent_named(&b, Some(agent))?.node.clone()),
                    None => None,
                };
                Ok((b.id, agent))
            });
            match seen {
                Ok(place) if !found.contains(&place) => found.push(place),
                Ok(_) => {}
                Err(why) => missing.push(why),
            }
        }
        if let Some(room) = self.rooms.get_mut(id) {
            let seen = room.seen.get_or_insert_with(Seen::default);
            seen.rounds += 1;
            seen.reading = !found.is_empty();
            for why in missing {
                seen.text.push_str(&format!("{why}\n"));
            }
            room.pending |= found.is_empty();
        }
        if !found.is_empty() {
            let (duo, benches) = (id.clone(), found);
            self.orders.push(Order::Inspect { duo, benches });
        }
    }

    /// O que o runtime leu das bancadas que ele quis olhar.
    pub fn inspected(&mut self, id: &DuoId, text: &str, now: u64) {
        let Some(room) = self.rooms.get_mut(id) else {
            return;
        };
        let Some(seen) = room.seen.as_mut().filter(|s| s.reading) else {
            return;
        };
        seen.reading = false;
        seen.text.push_str(text);
        seen.text.push_str("\n\n");
        room.pending = true;
        self.changed = true;
        self.pump(now);
    }

    // ── Falar ──────────────────────────────────────────────────────────────

    /// Recado a uma bancada qualquer. Na que trabalha numa tarefa dele, vai para
    /// a tarefa; nas outras, ele espera a resposta e conta a você.
    pub(super) fn tell_bench(
        &mut self,
        id: &DuoId,
        to: &To<'_>,
        text: &str,
        photos: Vec<String>,
        now: u64,
    ) -> Result<Option<Card>, String> {
        let bench = self.bench_named(id, to.bench.unwrap_or_default())?;
        let agent = self.agent_named(&bench, to.agent)?;
        let node = agent.node.clone();
        // Com a pergunta aberta na tela dele, o recado é a resposta.
        let asked = bench.asks.iter().find(|a| a.node == node);
        if let Some((ask, (_, options))) = asked.and_then(|a| Some((a, a.question.as_ref()?))) {
            self.reply_ask(&ask.id, options, text);
            return Ok(None);
        }
        let held = self.book.held(&bench.id);
        if let Some((duo, task, step)) = held
            && duo == id
            && step.state.is_active()
            && self.cast(&bench.id).role(&node) == Some(Role::Maestro)
        {
            let (task, step) = (task.id.clone(), step.id.clone());
            self.apply(id, &task, &step, Event::Answered, now)?;
            self.letter_with(id, &task, &step, Role::Maestro, text.trim(), photos);
            return Ok(None);
        }
        let note = Note {
            text: text.to_owned(),
            photos,
            turn: 0,
        };
        let errand = self.send_errand(id, &bench, &node, note, now)?;
        Ok(Some(Card::Errand { errand }))
    }

    /// O pedido de permissão que você mandou responder.
    fn permission_at(&self, id: &DuoId, bench: &str, agent: Option<&str>) -> Result<Ask, String> {
        let bench = self.bench_named(id, bench)?;
        let wanted = match said(agent) {
            Some(agent) => Some(self.agent_named(&bench, Some(agent))?.node.clone()),
            None => None,
        };
        let mut open = bench
            .asks
            .iter()
            .filter(|a| a.question.is_none() && wanted.as_ref().is_none_or(|node| a.node == *node));
        let first = open
            .next()
            .ok_or_else(|| format!("\"{}\" não tem pedido de permissão aberto", bench.name))?;
        if open.next().is_some() {
            return Err(format!(
                "\"{}\" tem mais de um pedido aberto: faltou dizer de qual agente",
                bench.name
            ));
        }
        Ok(first.clone())
    }

    // ── Agir ───────────────────────────────────────────────────────────────

    /// As ações sobre bancadas. Só na conversa: quem manda é você.
    pub(super) fn bench_action(
        &mut self,
        id: &DuoId,
        action: Action,
        now: u64,
    ) -> Result<Option<Card>, String> {
        match action {
            Action::Show { benches } => {
                let found: Result<Vec<String>, String> = benches
                    .iter()
                    .map(|b| self.bench_named(id, b).map(|b| b.id))
                    .collect();
                let benches = found?;
                if benches.is_empty() {
                    return Err("faltou dizer que bancadas mostrar".to_owned());
                }
                Ok(Some(Card::Benches { benches }))
            }
            Action::Allow { bench, agent } => {
                let ask = self.permission_at(id, &bench, agent.as_deref())?;
                self.orders.push(Order::Allow { ask: ask.id });
                Ok(None)
            }
            Action::Deny { bench, agent, why } => {
                let ask = self.permission_at(id, &bench, agent.as_deref())?;
                let why = said(why.as_deref()).unwrap_or("O usuário não liberou.");
                let why = why.to_owned();
                self.orders.push(Order::Refuse { ask: ask.id, why });
                Ok(None)
            }
            Action::Stop { bench, agent } => {
                self.stop_bench(id, &bench, agent.as_deref(), now)?;
                Ok(None)
            }
            Action::Restart { bench, agent } => {
                self.restart_agent(id, &bench, agent.as_deref(), now)?;
                Ok(None)
            }
            Action::Agents { bench, agents } => {
                if agents.is_empty() {
                    return Err("faltou dizer que agentes criar ou mudar".to_owned());
                }
                self.change(id, &bench, Change::Team(agents))
            }
            Action::RenameBench { bench, title } => {
                self.change(id, &bench, Change::Rename(title.trim().to_owned()))
            }
            Action::CloseBench { bench } => self.change(id, &bench, Change::Close),
            Action::RemoveBench { bench } => {
                let bench = self.bench_named(id, &bench)?;
                Ok(Some(Card::Remove {
                    workbench: bench.id,
                    name: bench.name,
                }))
            }
            _ => Err("isso não se decide na conversa".to_owned()),
        }
    }

    fn change(&mut self, id: &DuoId, bench: &str, what: Change) -> Result<Option<Card>, String> {
        let workbench = self.bench_named(id, bench)?.id;
        self.orders.push(Order::Change {
            duo: id.clone(),
            workbench,
            what,
        });
        Ok(None)
    }

    /// O que você mandou fazer numa bancada não deu certo.
    pub fn refused(&mut self, id: &DuoId, why: &str, now: u64) {
        let text = format!("Isto eu não consegui fazer: {why}.");
        self.speak(id, &text, None, now);
    }

    /// A que trabalha para ele passa a ser sua, como no "para tudo": só
    /// interromper faria o prazo dela mandar seguir de novo.
    fn stop_bench(&mut self, id: &DuoId, bench: &str, agent: Option<&str>, now: u64) -> Done {
        let bench = self.bench_named(id, bench)?;
        let node = match said(agent) {
            Some(agent) => Some(self.agent_named(&bench, Some(agent))?.node.clone()),
            None => None,
        };
        let held = self
            .book
            .held(&bench.id)
            .filter(|(duo, _, step)| *duo == id && step.state.is_active())
            .map(|(_, task, step)| (task.id.clone(), step.id.clone()));
        if let (Some((task, step)), None) = (held, &node) {
            return self.pause(id, &task, &step, now);
        }
        let workbench = bench.id;
        self.orders.push(Order::Interrupt { workbench, node });
        Ok(())
    }

    fn restart_agent(&mut self, id: &DuoId, bench: &str, agent: Option<&str>, now: u64) -> Done {
        let bench = self.bench_named(id, bench)?;
        let node = self.agent_named(&bench, agent)?.node.clone();
        let held = self
            .book
            .held(&bench.id)
            .filter(|(duo, _, step)| *duo == id && step.state.is_active())
            .map(|(_, task, step)| (task.id.clone(), step.id.clone(), step.at_work()));
        if let Some((task, step, who)) = held
            && self.cast(&bench.id).node(who) == node
        {
            self.execute(id, &task, Effect::Restart { step }, now);
            return Ok(());
        }
        let workbench = bench.id;
        self.orders.push(Order::Restart { workbench, node });
        Ok(())
    }
}
