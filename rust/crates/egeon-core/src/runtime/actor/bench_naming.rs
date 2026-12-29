//! A bancada se nomeia pelo primeiro prompt (`features::workbench::naming`).
//! Aqui ficam as fontes do prompt — a linha digitada, o chat, o `egeon send` e
//! o gancho do CLI — e o job que roda o CLI fora do ator.

use super::Actor;
use crate::features::workbench::naming;
use crate::ports::runner::RunError;
use crate::protocol::handler::RouteRequest;
use crate::protocol::message::NodeId;
use crate::protocol::routes::FeatureRoute;
use crate::protocol::screen::KeyPress;

/// O que você mandou a um terminal pelo `/ui`.
pub(super) enum Typed<'a> {
    Text(&'a str),
    Paste(&'a str),
    Key(&'a KeyPress),
}

/// Um prompt que chegou a um agente, ainda sem saber se nomeia a bancada.
pub(super) struct Prompted {
    address: String,
    /// `None` quando só se sabe que houve prompt (o gancho do CLI).
    text: Option<String>,
}

impl Actor {
    /// A linha digitada num terminal de agente de bancada ainda sem nome: o
    /// Enter que a fecha é o primeiro prompt.
    pub(super) fn naming_typed(&mut self, terminal: &NodeId, typed: Typed<'_>) {
        // Quem fala por gancho manda o prompt de verdade no `/conversation`:
        // adivinhar pelas teclas fica para o CLI sem gancho.
        let Some(address) = self
            .nodes
            .get(terminal)
            .filter(|n| !n.hooked)
            .and_then(|n| n.address.clone())
        else {
            return;
        };
        if !self.awaits_name(&address) {
            return;
        }
        let line = self.naming.line(terminal.as_str());
        let submitted = match typed {
            Typed::Text(text) => line.typed(text),
            Typed::Paste(text) => {
                line.pasted(text);
                None
            }
            Typed::Key(press) => line.key(press),
        };
        if let Some(text) = submitted {
            self.bench_prompted(&address, Some(&text));
        }
    }

    /// O prompt que uma rota do dispatch entrega, lido antes de ela rodar: o
    /// texto do `egeon send` (`/message`, `/dispatch`) e o aviso do gancho
    /// (`/conversation`, `/activity?event=prompt`), que não traz o texto.
    pub(super) fn naming_route(&self, route: FeatureRoute, req: &RouteRequest) -> Option<Prompted> {
        let coordination = &self.dispatch.coordination;
        let origin = req
            .origin
            .as_deref()
            .filter(|o| coordination.dispatcher.target(o).is_some());
        let sent = |target: &str, text: Option<String>| {
            let address = origin
                .and_then(|o| coordination.dispatcher.resolve(target, o))
                .unwrap_or_else(|| target.to_owned());
            Prompted { address, text }
        };
        let prompted = match route {
            FeatureRoute::Message => sent(
                req.param("target").unwrap_or_default(),
                Some(String::from_utf8_lossy(&req.body).into_owned()),
            ),
            FeatureRoute::Dispatch => {
                let request: crate::features::dispatch::request::DispatchRequest =
                    serde_json::from_slice(&req.body).ok()?;
                sent(&request.target, request.text)
            }
            FeatureRoute::Conversation if req.param("noturn").is_none() => Prompted {
                address: coordination.hook_caller(req.origin.as_deref(), req.param("target"))?,
                text: Some(String::from_utf8_lossy(&req.body).into_owned())
                    .filter(|t| !t.trim().is_empty()),
            },
            FeatureRoute::Activity if req.param("event") == Some("prompt") => Prompted {
                address: coordination.hook_caller(req.origin.as_deref(), req.param("target"))?,
                text: None,
            },
            _ => return None,
        };
        // Sem filtrar por nome pendente: o `bench_prompted` também diz às
        // skills que o agente recebeu mensagem.
        Some(prompted)
    }

    pub(super) fn naming_delivered(&mut self, prompted: Prompted) {
        self.bench_prompted(&prompted.address, prompted.text.as_deref());
    }

    /// A bancada ganhou nome à mão ou saiu: o que você digitou nela não fica
    /// guardado.
    pub(super) fn naming_forget(&mut self, id: &str) {
        self.naming.forget_lines(&format!("{id}."));
    }

    /// A bancada do endereço ainda espera nome, e ninguém está resumindo.
    fn awaits_name(&self, address: &str) -> bool {
        let Some((bench, node)) = address.split_once('/') else {
            return false;
        };
        self.org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)
            .is_some_and(|b| naming::names_bench(b, node) && !self.naming.running(&b.id))
    }

    /// Um agente recebeu prompt. Se a bancada dele ainda tem o nome
    /// provisório, o CLI dele resume o pedido num job; sem texto, ou sem como
    /// rodar o CLI, vale a reserva.
    pub(super) fn bench_prompted(&mut self, address: &str, prompt: Option<&str>) {
        self.skills_prompted(address);
        // Na conversa por voz, a mensagem nova corta a fala dele.
        self.speech_prompted(address);
        // Comando de barra não é o pedido: espera o próximo prompt.
        if !self.awaits_name(address) || prompt.is_some_and(naming::is_command) {
            return;
        }
        let Some((bench_name, node_id)) = address.split_once('/') else {
            return;
        };
        let Some(bench) = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench_name)
            .cloned()
        else {
            return;
        };
        self.naming.start(&bench.id);
        self.naming.forget_lines(&format!("{}.", bench.id));
        let prompt = prompt.map(str::trim).filter(|p| !p.is_empty());
        let home = self.config.default_cwd.clone();
        let shot = bench
            .nodes
            .iter()
            .find(|n| n.id == node_id)
            .zip(prompt)
            .and_then(|(node, prompt)| {
                let profile = self.org.profiles.get(node.agent.as_deref()?)?;
                let cwd = bench.directory(node, &home.to_string_lossy()).path;
                naming::command(
                    profile,
                    node,
                    &self.base_environment(),
                    &home,
                    cwd.into(),
                    prompt,
                )
            });
        let Some(shot) = shot else {
            self.finish_naming(&bench.id, None);
            return;
        };
        crate::log!(
            "bancada \"{}\": pedindo nome a {}",
            bench.name,
            shot.line.first().map_or("?", String::as_str)
        );
        let runner = self.drivers.runner.clone();
        let id = bench.id.clone();
        self.blocking(
            move || runner.run(&shot),
            Box::new(
                move |actor: &mut Actor, result: Result<Result<String, RunError>, String>| {
                    let name = match result {
                        Ok(Ok(out)) => {
                            let name = naming::parse(&out);
                            if name.is_none() {
                                crate::log!("nome da bancada: resposta sem nome — {}", out.trim());
                            }
                            name
                        }
                        Ok(Err(error)) => {
                            crate::log!("nome da bancada: o CLI falhou — {error}");
                            None
                        }
                        Err(error) => {
                            crate::log!("nome da bancada: {error}");
                            None
                        }
                    };
                    actor.finish_naming(&id, name);
                },
            ),
        );
    }

    /// Dá o nome (ou a reserva) e desliga o automático. Quem renomeou à mão
    /// enquanto o CLI pensava ganha: o resumo é descartado.
    fn finish_naming(&mut self, id: &str, name: Option<String>) {
        self.naming.finish(id);
        let Some(index) = self.org.state.workbenches.iter().position(|w| w.id == id) else {
            return;
        };
        let bench = &self.org.state.workbenches[index];
        if !bench.auto_name {
            return;
        }
        // Fora da pasta do projeto dela, a bancada está numa worktree. A pasta
        // decide, e não o git: a raiz de um multi-projeto não é um repositório.
        let in_worktree = self
            .org
            .state
            .workspaces
            .iter()
            .find_map(|w| w.project_with_id(bench.project.as_deref()?))
            .is_some_and(|p| !p.owns(&bench.path, &self.org.home));
        let Some(name) = name.or_else(|| naming::fallback(bench, in_worktree)) else {
            return;
        };
        self.rename(index, &name);
        self.org.state.workbenches[index].auto_name = false;
        self.apply_org(vec![
            crate::features::workspace::routes::OrgEffect::PersistWorkbenches,
        ]);
    }
}
