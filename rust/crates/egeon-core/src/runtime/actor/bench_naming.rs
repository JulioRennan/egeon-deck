//! A bancada se nomeia pelo primeiro prompt e revê o nome conforme o trabalho
//! anda (`features::workbench::naming`). Aqui ficam as fontes do prompt — a
//! linha digitada, o chat, o `egeon send` e o gancho do CLI —, a contagem de
//! turnos, o job que pergunta à IA do Egeon fora do ator, e os nomes antigos
//! que continuam valendo como endereço.

use super::Actor;
use crate::features::node::model::NodeKind;
use crate::features::trace::store::recent_texts;
use crate::features::workbench::model::WorkbenchConfig;
use crate::features::workbench::naming::{self, Subject};
use crate::ports::runner::RunError;
use crate::protocol::handler::RouteRequest;
use crate::protocol::message::NodeId;
use crate::protocol::routes::FeatureRoute;
use crate::protocol::screen::KeyPress;

/// Quem ganha nome: a bancada ou um agente dela.
#[derive(Clone)]
struct Named {
    /// O id da bancada, que não muda com o nome.
    bench: String,
    node: Option<String>,
}

impl Named {
    fn bench(id: &str) -> Self {
        Named {
            bench: id.to_owned(),
            node: None,
        }
    }

    fn agent(bench: &str, node: &str) -> Self {
        Named {
            bench: bench.to_owned(),
            node: Some(node.to_owned()),
        }
    }

    fn key(&self) -> String {
        match &self.node {
            None => self.bench.clone(),
            Some(node) => format!("{}/{node}", self.bench),
        }
    }

    fn subject(&self) -> Subject {
        match self.node {
            None => Subject::Bench,
            Some(_) => Subject::Agent,
        }
    }
}

/// O que você mandou a um terminal pelo `/ui`.
pub(super) enum Typed<'a> {
    Text(&'a str),
    Paste(&'a str),
    Key(&'a KeyPress),
}

/// Um prompt que chegou a um agente de bancada que se nomeia sozinha.
pub(super) struct Prompted {
    address: String,
    text: String,
}

impl Actor {
    /// A linha digitada num terminal de agente de bancada que se nomeia: o
    /// Enter que a fecha é o prompt.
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
        if !self.names_itself(&address) {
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
            self.bench_prompted(&address, &text);
        }
    }

    /// O prompt que uma rota do dispatch entrega, lido antes de ela rodar: o
    /// texto do `egeon send` (`/message`, `/dispatch`) e o do gancho
    /// (`/conversation`). O gancho que avisa sem dizer o texto não serve: o
    /// nome sai do próximo prompt, ou da revisão.
    pub(super) fn naming_route(&self, route: FeatureRoute, req: &RouteRequest) -> Option<Prompted> {
        let coordination = &self.dispatch.coordination;
        let origin = req
            .origin
            .as_deref()
            .filter(|o| coordination.dispatcher.target(o).is_some());
        let sent = |target: &str, text: String| {
            let address = origin
                .and_then(|o| coordination.dispatcher.resolve(target, o))
                .unwrap_or_else(|| target.to_owned());
            Prompted { address, text }
        };
        let prompted = match route {
            FeatureRoute::Message => sent(
                req.param("target").unwrap_or_default(),
                String::from_utf8_lossy(&req.body).into_owned(),
            ),
            FeatureRoute::Dispatch => {
                let request: crate::features::dispatch::request::DispatchRequest =
                    serde_json::from_slice(&req.body).ok()?;
                sent(&request.target, request.text?)
            }
            FeatureRoute::Conversation if req.param("noturn").is_none() => Prompted {
                address: coordination.hook_caller(req.origin.as_deref(), req.param("target"))?,
                text: String::from_utf8_lossy(&req.body).into_owned(),
            },
            _ => return None,
        };
        // Sem filtrar por nome pendente: o `bench_prompted` também diz às
        // skills que o agente recebeu mensagem.
        Some(prompted)
    }

    pub(super) fn naming_delivered(&mut self, prompted: Prompted) {
        self.bench_prompted(&prompted.address, &prompted.text);
    }

    /// A bancada ganhou nome à mão ou saiu: o que você pediu nela não fica
    /// guardado.
    pub(super) fn naming_forget(&mut self, id: &str) {
        self.naming.forget(id);
    }

    fn names_itself(&self, address: &str) -> bool {
        self.naming_bench(address).is_some() || self.naming_node(address).is_some()
    }

    /// O agente do endereço, se ele se nomeia sozinho.
    fn naming_node(&self, address: &str) -> Option<Named> {
        let (bench, node) = address.split_once('/')?;
        let bench = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)?;
        bench
            .nodes
            .iter()
            .any(|n| n.id == node && n.names_itself())
            .then(|| Named::agent(&bench.id, node))
    }

    /// O nome que a tela mostra no lugar do id do nó.
    pub(super) fn shown_name(&self, bench: &str, node: &str) -> Option<String> {
        let bench = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench)?;
        bench.nodes.iter().find(|n| n.id == node)?.name.clone()
    }

    /// O nome em vigor, se foi a IA que o deu.
    fn given_name(&self, named: &Named) -> Option<String> {
        let bench = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.id == named.bench)?;
        match &named.node {
            None => bench.auto_named.then(|| bench.name.clone()),
            Some(node) => bench.nodes.iter().find(|n| n.id == *node)?.name.clone(),
        }
    }

    /// A posição da bancada do endereço, se ela se nomeia sozinha e o nó é um
    /// agente dela.
    fn naming_bench(&self, address: &str) -> Option<usize> {
        let (bench, node) = address.split_once('/')?;
        self.org
            .state
            .workbenches
            .iter()
            .position(|b| b.name == bench && naming::names_bench(b, node))
    }

    /// Um agente recebeu prompt. O primeiro dá o nome à bancada; os outros
    /// ficam guardados para a revisão.
    pub(super) fn bench_prompted(&mut self, address: &str, prompt: &str) {
        self.skills_prompted(address);
        // Na conversa por voz, a mensagem nova corta a fala dele.
        self.speech_prompted(address);
        let prompt = prompt.trim();
        // Comando de barra não é o pedido: espera o próximo prompt.
        if prompt.is_empty() || naming::is_command(prompt) {
            return;
        }
        for named in self.named_by(address) {
            self.naming.asked(&named.key(), prompt);
            if self.given_name(&named).is_none() {
                let request = naming::request(&named.subject(), prompt);
                self.ask_name(named, move || Some(request));
            }
        }
    }

    /// Um agente terminou um turno: de tantos em tantos, o nome é revisto.
    pub(super) fn naming_turn_ended(&mut self, address: &str) {
        for named in self.named_by(address) {
            if self.naming.turn(&named.key()) {
                self.review_name(named);
            }
        }
    }

    /// O que ganha nome com o trabalho do agente do endereço: a bancada, ele
    /// ou os dois.
    fn named_by(&self, address: &str) -> Vec<Named> {
        let bench = self
            .naming_bench(address)
            .map(|i| Named::bench(&self.org.state.workbenches[i].id));
        bench.into_iter().chain(self.naming_node(address)).collect()
    }

    /// Relê o que se fez e pergunta se o nome ainda serve.
    fn review_name(&mut self, named: Named) {
        let current = self.given_name(&named);
        let asked = self.naming.prompts(&named.key());
        let workbenches = self.config.paths.workbenches_dir();
        let (subject, bench, node) = (named.subject(), named.bench.clone(), named.node.clone());
        self.ask_name(named, move || {
            let done = recent_texts(
                &workbenches,
                &bench,
                node.as_deref(),
                naming::REVIEW_ENTRIES,
            );
            naming::review(&subject, current.as_deref(), &done, &asked)
        });
    }

    /// "Nomear automaticamente" no menu do terminal. Desligar volta ao id.
    pub(super) fn set_node_auto_name(&mut self, index: usize, position: usize, on: bool) {
        let bench = &mut self.org.state.workbenches[index];
        let bench_id = bench.id.clone();
        let node = &mut bench.nodes[position];
        if node.kind != NodeKind::Agent || node.names_itself() == on {
            return;
        }
        node.auto_name = Some(on);
        node.name = None;
        let named = Named::agent(&bench_id, &node.id);
        self.naming.forget(&named.key());
        if on {
            self.review_name(named);
        }
    }

    /// "Nomear automaticamente" no menu da bancada. Ligar já pede um nome pelo
    /// que se fez nela; sem trilha, o próximo prompt o dá.
    pub(super) fn set_auto_name(&mut self, index: usize, on: bool) {
        let bench = &mut self.org.state.workbenches[index];
        if bench.auto_name == on {
            return;
        }
        bench.auto_name = on;
        bench.auto_named = false;
        let id = bench.id.clone();
        self.naming.forget(&id);
        if on {
            self.review_name(Named::bench(&id));
        }
    }

    /// Pergunta o nome à IA do Egeon fora do ator. `request` roda lá, porque
    /// pode ler a trilha; `None` dele é não haver o que resumir.
    fn ask_name(
        &mut self,
        named: Named,
        request: impl FnOnce() -> Option<String> + Send + 'static,
    ) {
        let key = named.key();
        if self.naming.running(&key) {
            return;
        }
        let Some(call) = self.assistant_call(naming::TIMEOUT) else {
            return;
        };
        self.naming.start(&key);
        self.naming.restart_turns(&key);
        let runner = self.drivers.runner.clone();
        let work = move || -> Option<Result<String, RunError>> {
            let shot = call(&request()?)?;
            crate::log!(
                "nome de {key}: pedindo a {}",
                shot.line.first().map_or("?", String::as_str)
            );
            Some(runner.run(&shot))
        };
        self.blocking(
            work,
            Box::new(
                move |actor: &mut Actor,
                      result: Result<Option<Result<String, RunError>>, String>| {
                    let name = match result {
                        Ok(None) => None,
                        Ok(Some(Ok(out))) => {
                            let name = naming::parse(&out);
                            if name.is_none() {
                                crate::log!("nome da bancada: resposta sem nome — {}", out.trim());
                            }
                            name
                        }
                        Ok(Some(Err(error))) => {
                            crate::log!("nome da bancada: o CLI falhou — {error}");
                            None
                        }
                        Err(error) => {
                            crate::log!("nome da bancada: {error}");
                            None
                        }
                    };
                    actor.finish_naming(&named, name);
                },
            ),
        );
    }

    /// Dá o nome. Sem resposta que sirva, fica o de antes, e a próxima revisão
    /// tenta de novo. Quem renomeou à mão enquanto o CLI pensava ganha.
    fn finish_naming(&mut self, named: &Named, name: Option<String>) {
        self.naming.finish(&named.key());
        let Some(name) = name else { return };
        let benches = &mut self.org.state.workbenches;
        let Some(index) = benches.iter().position(|w| w.id == named.bench) else {
            return;
        };
        let bench = &mut benches[index];
        match &named.node {
            None => {
                if !bench.auto_name {
                    return;
                }
                bench.auto_named = true;
                self.rename(index, &name);
            }
            Some(id) => {
                let name = free_name(&name, id, bench);
                let Some(node) = bench
                    .nodes
                    .iter_mut()
                    .find(|n| n.id == *id && n.names_itself())
                else {
                    return;
                };
                crate::log!("terminal {}/{id}: agora é \"{name}\"", bench.name);
                node.name = Some(name);
            }
        }
        self.apply_org(vec![
            crate::features::workspace::routes::OrgEffect::PersistWorkbenches,
        ]);
    }

    /// O agente guarda na conversa o nome que a bancada tinha, e o usuário fala
    /// do terminal pelo nome que vê: o alvo escrito com um deles é levado ao
    /// endereço de hoje antes de a rota o ler.
    pub(super) fn follow_renames(&self, route: FeatureRoute, request: &mut RouteRequest) {
        let origin = request.origin.clone();
        let current = |value: &str| self.current_address(value, origin.as_deref());
        for key in ["target", "to", "from", "workbench"] {
            if let Some(value) = request.query.get_mut(key)
                && let Some(new) = current(value)
            {
                *value = new;
            }
        }
        if route == FeatureRoute::Dispatch
            && let Ok(mut body) = serde_json::from_slice::<serde_json::Value>(&request.body)
            && let Some(new) = body["target"].as_str().and_then(current)
        {
            body["target"] = new.into();
            request.body = body.to_string().into_bytes();
        }
    }

    /// `antigo/nó` ou `antigo` com o nome de hoje, e o nome do terminal com o id
    /// dele; o nome escrito com hífen no lugar do espaço também serve. `None`
    /// quando já é o de hoje ou não é de ninguém: o nome de uma bancada viva e o
    /// id de um nó ganham.
    fn current_address(&self, value: &str, origin: Option<&str>) -> Option<String> {
        let benches = &self.org.state.workbenches;
        let Some((name, node)) = value.split_once('/') else {
            if value.is_empty()
                || benches
                    .iter()
                    .any(|b| b.name == value || b.nodes.iter().any(|n| n.id == value))
            {
                return None;
            }
            let sibling = origin
                .and_then(|o| o.split_once('/'))
                .and_then(|(bench, _)| benches.iter().find(|b| b.name == bench))
                .and_then(|b| node_called(b, value));
            return sibling.or_else(|| self.bench_called(value).map(|b| b.name.clone()));
        };
        let bench = benches
            .iter()
            .find(|b| b.name == name)
            .or_else(|| self.bench_called(name))?;
        let node = node_called(bench, node).unwrap_or_else(|| node.to_owned());
        let address = format!("{}/{node}", bench.name);
        (address != value).then_some(address)
    }

    fn bench_called(&self, name: &str) -> Option<&WorkbenchConfig> {
        if name.is_empty() {
            return None;
        }
        let benches = &self.org.state.workbenches;
        let slug = naming::slug(name);
        let former = |same: &dyn Fn(&str) -> bool| {
            benches
                .iter()
                .find(|b| b.former_names.iter().any(|f| same(f)))
        };
        benches
            .iter()
            .find(|b| naming::slug(&b.name) == slug)
            .or_else(|| former(&|f| f == name))
            .or_else(|| former(&|f| naming::slug(f) == slug))
    }
}

/// O id do nó que a tela chama de `name`; `None` se `name` já é um id.
fn node_called(bench: &WorkbenchConfig, name: &str) -> Option<String> {
    if bench.nodes.iter().any(|n| n.id == name) {
        return None;
    }
    let slug = naming::slug(name);
    bench
        .nodes
        .iter()
        .find(|n| n.name.as_deref().is_some_and(|n| naming::slug(n) == slug))
        .map(|n| n.id.clone())
}

/// Dois agentes da bancada não ficam com o mesmo nome na tela: o segundo ganha
/// um número.
fn free_name(name: &str, id: &str, bench: &WorkbenchConfig) -> String {
    let taken = |candidate: &str| {
        let slug = naming::slug(candidate);
        bench.nodes.iter().any(|n| {
            n.id != id
                && (naming::slug(&n.id) == slug
                    || n.name.as_deref().is_some_and(|n| naming::slug(n) == slug))
        })
    };
    let mut free = name.to_owned();
    let mut number = 2;
    while taken(&free) {
        free = format!("{name} {number}");
        number += 1;
    }
    free
}
