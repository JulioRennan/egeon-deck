//! Dono: o nó de agente que fala ACP (proposta 75). O processo sobe pelo
//! [`PipeDriver`](crate::ports::pipe::PipeDriver), sem terminal, e o
//! [`AcpClient`] guarda os pedidos e a conversa; aqui só se passam bytes entre
//! os dois e se traduz o que o agente disse para o que as features já
//! entendem: o gancho do dispatch, o pedido da mesa de permissões e o turno do
//! chat.
//!
//! O nó mora no mesmo [`Node`] dos terminais, com um [`PipeSession`] no lugar do
//! pty: o pid do `agy acp` passa a ser o dono do nó para o `egeon` de dentro
//! dele (o `run_command` é filho direto), e remover, encerrar o app e contar os
//! vivos seguem o caminho de sempre.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::SystemTime;

use serde_json::Value;
use tokio::sync::mpsc;

use super::{Actor, DEFAULT_SIZE, Msg, Node};
use crate::commons::ids::NodeId;
use crate::features::acp::model::{
    AuthMethod, PermissionKind, PermissionOption, RequestId, RpcError, SessionUpdate, StopReason,
};
use crate::features::acp::service::{AcpClient, AcpEvent, OpenSession};
use crate::features::acp::turn::{TurnBuilder, step_of};
use crate::features::agent::antigravity::{self, ASK_QUESTION};
use crate::features::agent::claude::transcript::agent_envelope;
use crate::features::chat::model::{ChatPart, ChatTurn};
use crate::features::dispatch::failure::ApiFailure;
use crate::features::dispatch::marker::HookEvent;
use crate::features::dispatch::stop::StopReport;
use crate::features::dispatch::target::Hook;
use crate::features::permission::model::{PermissionAnswer, PermissionAsk};
use crate::features::permission::service::PermissionState;
use crate::log;
use crate::ports::pipe::{PipeError, PipeEvent, PipeExit, PipeProcess, PipeSpec};
use crate::ports::procs::ProcessSignal;
use crate::ports::pty::{PtyError, PtySession, PtySignal, PtySize};
use crate::protocol::message::TerminalInfo;
use crate::protocol::org::{AcpLoginMethod, AcpView};

/// Quanto do stderr do agente fica guardado: o fim dele diz por que caiu.
const STDERR_TAIL: usize = 8 * 1024;
/// Linhas do `peek` de um nó sem tela.
const PEEK_LINES: usize = 40;
/// O nome com que o app se apresenta no `initialize`.
const CLIENT_NAME: &str = "egeon-deck";

/// O que subir: montado pelo `open_terminal` com o ambiente e o papel do nó.
pub(super) struct AcpLaunch {
    pub terminal: NodeId,
    pub bench: String,
    pub node: String,
    pub resolved: String,
    pub address: String,
    pub cwd: PathBuf,
    pub command: Vec<String>,
    pub env: Vec<(String, String)>,
    pub system_prompt: Option<String>,
    /// A conversa de antes (`conversationId` do nó), que o agente tenta retomar.
    pub previous: Option<String>,
    pub model: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Phase {
    Starting,
    Ready,
    Login,
    Exited,
}

impl Phase {
    fn as_str(self) -> &'static str {
        match self {
            Self::Starting => "starting",
            Self::Ready => "ready",
            Self::Login => "login",
            Self::Exited => "exited",
        }
    }
}

/// Um pedido de permissão do agente, aberto na mesa com o id `desk`.
struct OpenPermission {
    desk: String,
    request: RequestId,
    options: Vec<PermissionOption>,
}

/// O que o ator guarda de um nó ACP além do [`Node`].
pub(super) struct AcpNode {
    process: Arc<dyn PipeProcess>,
    client: AcpClient,
    bench: String,
    node: String,
    phase: Phase,
    detail: Option<String>,
    methods: Vec<AuthMethod>,
    /// O pedido de abertura, guardado para depois do login.
    open: OpenSession,
    /// O papel ainda por entregar: vai no `_meta` do `session/new` quando o
    /// agente aceita; senão, como primeira mensagem, depois de aberta.
    role: Option<String>,
    model: Option<String>,
    turn: Option<TurnBuilder>,
    permissions: Vec<OpenPermission>,
    /// A pergunta da `ask_question` aberta na mesa, pelo id dela.
    question: Option<String>,
    stderr: Vec<u8>,
    peek: Vec<String>,
}

impl AcpNode {
    fn view(&self) -> AcpView {
        AcpView {
            state: self.phase.as_str().to_owned(),
            detail: self.detail.clone(),
            methods: if self.phase == Phase::Login {
                self.methods
                    .iter()
                    .map(|m| AcpLoginMethod {
                        id: m.id.clone(),
                        name: m.name.clone(),
                        description: m.description.clone(),
                    })
                    .collect()
            } else {
                Vec::new()
            },
        }
    }

    fn send(&self, lines: impl IntoIterator<Item = String>) {
        for line in lines {
            if let Err(error) = self.process.write(line.as_bytes()) {
                log!(
                    "acp[{}/{}]: escrita perdida — {error}",
                    self.bench,
                    self.node
                );
            }
        }
    }

    fn last_stderr(&self) -> Option<String> {
        let text = String::from_utf8_lossy(&self.stderr);
        text.lines()
            .rev()
            .find(|l| !l.trim().is_empty())
            .map(|l| l.trim().chars().take(300).collect())
    }
}

/// O processo com canos no lugar do pty. Não há o que escrever nem
/// redimensionar: a entrada vai pelo cliente ACP.
struct PipeSession(Arc<dyn PipeProcess>);

impl PtySession for PipeSession {
    fn pid(&self) -> u32 {
        self.0.pid()
    }

    fn write(&self, _: &[u8]) -> Result<(), PtyError> {
        Err(PtyError::Io("o nó fala ACP: não há terminal".to_owned()))
    }

    fn resize(&self, _: PtySize) -> Result<(), PtyError> {
        Ok(())
    }

    fn signal(&self, signal: PtySignal) -> Result<(), PtyError> {
        // Sem terminal não há HUP a repassar: desligar é pedir para sair.
        let signal = match signal {
            PtySignal::Kill => ProcessSignal::Kill,
            PtySignal::Hangup | PtySignal::Interrupt | PtySignal::Terminate => {
                ProcessSignal::Terminate
            }
        };
        self.0.signal(signal).map_err(|error| match error {
            PipeError::Gone => PtyError::Gone,
            other => PtyError::Io(other.to_string()),
        })
    }
}

/// O texto que o `peek` mostra de um turno: a prosa e uma linha por passo.
fn peek_of(turn: &ChatTurn) -> Vec<String> {
    let mut lines: Vec<String> = Vec::new();
    for part in turn.chain() {
        match part {
            ChatPart::Text(text) => lines.extend(text.lines().map(str::to_owned)),
            ChatPart::Step(step) => lines.push(format!("{} {}", step.glyph, step.text)),
        }
    }
    let skip = lines.len().saturating_sub(PEEK_LINES);
    lines.split_off(skip)
}

/// Erro de login: o `-32000` do protocolo (`auth_required`) ou a mensagem
/// que diz. Palavra inteira: "auth" solto casaria "author".
fn needs_login(error: &RpcError) -> bool {
    if error.code == -32000 {
        return true;
    }
    error
        .message
        .to_lowercase()
        .split(|c: char| !c.is_alphanumeric())
        .any(|word| {
            matches!(
                word,
                "auth" | "authentication" | "unauthenticated" | "unauthorized" | "login"
            )
        })
}

/// A falha do prompt no vocabulário do dispatch, para a nova tentativa.
fn failure_of(error: &RpcError) -> ApiFailure {
    let message = error.message.to_lowercase();
    let kind = if needs_login(error) {
        "authentication_failed"
    } else if message.contains("quota") || message.contains("rate") || message.contains("429") {
        "rate_limit"
    } else if message.contains("overload") || message.contains("503") {
        "overloaded"
    } else {
        "server_error"
    };
    ApiFailure {
        error: kind.to_owned(),
        detail: Some(error.message.clone()).filter(|m| !m.is_empty()),
    }
}

/// A opção do pedido que corresponde à sua resposta.
fn pick(options: &[PermissionOption], answer: PermissionAnswer) -> Option<String> {
    let wanted = match answer {
        PermissionAnswer::Allow => [PermissionKind::AllowOnce, PermissionKind::AllowAlways],
        PermissionAnswer::Always => [PermissionKind::AllowAlways, PermissionKind::AllowOnce],
        PermissionAnswer::Deny => [PermissionKind::RejectOnce, PermissionKind::RejectAlways],
    };
    wanted
        .iter()
        .find_map(|kind| options.iter().find(|o| &o.kind == kind))
        .map(|o| o.option_id.clone())
}

/// As escolhas da pergunta respondida, como a mesa as guardou na saída.
fn answers_of(output: &Value) -> BTreeMap<String, String> {
    output
        .pointer("/hookSpecificOutput/decision/updatedInput/answers")
        .and_then(Value::as_object)
        .map(|answers| {
            answers
                .iter()
                .filter_map(|(q, a)| Some((q.clone(), a.as_str()?.to_owned())))
                .collect()
        })
        .unwrap_or_default()
}

impl Node {
    /// As linhas de texto do nó para o `peek` e o marcador: a tela, ou o chat
    /// do nó ACP.
    pub(super) fn text_rows(&mut self) -> Vec<String> {
        match &self.acp {
            Some(acp) => acp.peek.clone(),
            None => self.screen.rows_text(),
        }
    }
}

impl Actor {
    pub(super) fn launch_acp(&mut self, launch: AcpLaunch) {
        if let Some(gone) = self.launch_gone_at(&launch.bench, &launch.node, &launch.resolved) {
            log!("terminal {}: não subo, {gone}", launch.address);
            return;
        }
        if self
            .nodes
            .get(&launch.terminal)
            .is_some_and(|n| n.session.is_some())
        {
            return;
        }
        let Some((program, args)) = launch.command.split_first() else {
            log!("terminal {}: perfil ACP sem comando", launch.address);
            return;
        };
        let screen = match self.drivers.screens.create(DEFAULT_SIZE) {
            Ok(screen) => screen,
            Err(error) => {
                log!("terminal {}: não subiu — {error}", launch.address);
                return;
            }
        };
        let child = match self.drivers.pipes.spawn(PipeSpec {
            program: PathBuf::from(program),
            args: args.to_vec(),
            env: launch.env,
            cwd: Some(launch.cwd.clone()),
        }) {
            Ok(child) => child,
            Err(error) => {
                log!("terminal {}: não subiu — {error}", launch.address);
                return;
            }
        };
        let process: Arc<dyn PipeProcess> = Arc::from(child.process);
        let generation = self.next_generation;
        self.next_generation += 1;
        tokio::spawn(forward_pipe(
            launch.terminal.clone(),
            generation,
            child.events,
            self.inbox.clone(),
        ));
        let mut client = AcpClient::new();
        let hello = client.initialize(CLIENT_NAME, &self.config.version);
        let acp = AcpNode {
            process: process.clone(),
            client,
            bench: launch.bench,
            node: launch.node,
            phase: Phase::Starting,
            detail: None,
            methods: Vec::new(),
            open: OpenSession {
                cwd: launch.cwd.to_string_lossy().into_owned(),
                previous: launch.previous,
                meta: None,
            },
            role: launch.system_prompt.filter(|p| !p.is_empty()),
            model: launch.model,
            turn: None,
            permissions: Vec::new(),
            question: None,
            stderr: Vec::new(),
            peek: Vec::new(),
        };
        acp.send([hello]);
        let info = TerminalInfo {
            id: launch.terminal.clone(),
            cwd: launch.cwd.to_string_lossy().into_owned(),
            command: Some(launch.command.join(" ")),
            pid: process.pid(),
            cols: DEFAULT_SIZE.cols,
            rows: DEFAULT_SIZE.rows,
            alive: true,
            exit_code: None,
        };
        log!("terminal {}: ACP, pid {}", launch.address, info.pid);
        self.nodes.insert(
            launch.terminal.clone(),
            Node {
                info,
                address: Some(launch.address),
                launched: SystemTime::now(),
                // Quem diz quando o turno começa e acaba é o protocolo, como o
                // gancho de quem tem.
                hooked: true,
                trust: None,
                trust_retries: 0,
                generation,
                session: Some(Box::new(PipeSession(process))),
                screen,
                dirty: false,
                acp: Some(Box::new(acp)),
            },
        );
        // Já no Dispatcher: a conversa pode abrir antes do próximo tique, e o
        // `Start` de um alvo desconhecido se perderia.
        self.dispatch_register(&launch.terminal, SystemTime::now());
        self.publish_terminals();
        self.publish_org();
    }

    pub(super) fn pipe_event(&mut self, id: NodeId, generation: u64, event: PipeEvent) {
        match event {
            PipeEvent::Stdout(bytes) => {
                let Some(acp) = self.live(&id, generation).and_then(|n| n.acp.as_mut()) else {
                    return;
                };
                let received = acp.client.receive(&bytes);
                acp.send(received.replies);
                for event in received.events {
                    self.acp_event(&id, event);
                }
            }
            PipeEvent::Stderr(bytes) => {
                let Some(acp) = self.live(&id, generation).and_then(|n| n.acp.as_mut()) else {
                    return;
                };
                acp.stderr.extend_from_slice(&bytes);
                let excess = acp.stderr.len().saturating_sub(STDERR_TAIL);
                acp.stderr.drain(..excess);
            }
            PipeEvent::Exited(exit) => self.acp_exited(&id, generation, exit),
        }
    }

    fn acp_address(&self, id: &NodeId) -> Option<String> {
        self.nodes.get(id)?.address.clone()
    }

    fn acp_mut(&mut self, id: &NodeId) -> Option<&mut AcpNode> {
        self.nodes.get_mut(id)?.acp.as_deref_mut()
    }

    /// Relata ao dispatch como se fosse o gancho do CLI.
    fn acp_hook(&mut self, address: &str, hook: Hook) {
        self.dispatch_hook(address, hook);
    }

    fn acp_event(&mut self, id: &NodeId, event: AcpEvent) {
        let Some(address) = self.acp_address(id) else {
            return;
        };
        let now = SystemTime::now();
        match event {
            AcpEvent::Ready(info) => {
                let Some(acp) = self.acp_mut(id) else { return };
                acp.methods.clone_from(&info.auth_methods);
                if antigravity::appends_system_prompt(info.agent_capabilities.meta.as_ref())
                    && let Some(role) = acp.role.take()
                {
                    acp.open.meta = Some(antigravity::session_meta(&role));
                }
                let open = acp.open.clone();
                match acp.client.open(open) {
                    Ok(line) => acp.send([line]),
                    Err(error) => log!("acp[{address}]: conversa não abriu — {error}"),
                }
            }
            AcpEvent::SessionOpened {
                session_id,
                reopened,
                lost,
            } => self.acp_opened(id, &address, &session_id, reopened, lost),
            AcpEvent::Authenticated => {
                let Some(acp) = self.acp_mut(id) else { return };
                acp.phase = Phase::Starting;
                acp.detail = None;
                let open = acp.open.clone();
                match acp.client.open(open) {
                    Ok(line) => acp.send([line]),
                    Err(error) => log!("acp[{address}]: conversa não abriu — {error}"),
                }
                self.publish_org();
            }
            AcpEvent::Update { update, replay } => {
                // O `session/load` repõe o que o chat já tem gravado.
                if replay {
                    return;
                }
                self.acp_update(id, &update, now);
            }
            AcpEvent::PermissionAsked {
                id: request,
                request: asked,
            } => {
                let call = &asked.tool_call;
                let step = step_of(call);
                let tool = call
                    .name
                    .clone()
                    .or_else(|| call.kind.clone())
                    .unwrap_or_else(|| "ferramenta".to_owned());
                let detail = call
                    .args
                    .as_ref()
                    .or(call.raw_input.as_ref())
                    .and_then(|a| a.get("toolSummary"))
                    .and_then(Value::as_str)
                    .map(str::to_owned);
                let input = call
                    .raw_input
                    .as_ref()
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let ask = PermissionAsk::from_protocol(
                    "", &address, &tool, &step.text, detail, input, now,
                );
                let ask = self.dispatch.coordination.desk.open_prepared(ask, now);
                self.dispatch_notify_approver(&ask);
                if let Some(acp) = self.acp_mut(id) {
                    acp.permissions.push(OpenPermission {
                        desk: ask.id.clone(),
                        request,
                        options: asked.options.clone(),
                    });
                }
                self.acp_update(id, &SessionUpdate::ToolCallUpdate(call.clone()), now);
                self.acp_hook(&address, Hook::new(HookEvent::Ask));
            }
            AcpEvent::TurnEnded(response) => {
                let Some(acp) = self.acp_mut(id) else { return };
                let Some(mut turn) = acp.turn.take() else {
                    log!("acp[{address}]: fim de turno sem turno aberto");
                    return;
                };
                turn.finish(&response, now);
                acp.peek = peek_of(turn.turn());
                let question = (response.stop_reason == StopReason::EndTurn)
                    .then(|| antigravity::pending_question(turn.calls()))
                    .flatten();
                let last = turn.last_text();
                if response.stop_reason == StopReason::Cancelled {
                    log!("acp[{address}]: turno interrompido");
                }
                self.acp_close_turn(id, turn.turn().clone(), now);
                let report = StopReport {
                    last_message: last,
                    asked: question.is_some(),
                    ..StopReport::default()
                };
                self.acp_hook(
                    &address,
                    Hook {
                        event: HookEvent::Stop,
                        transcript: None,
                        report,
                        failure: None,
                    },
                );
                // Depois do `Stop`, que fecha os pedidos do terminal: a pergunta
                // é deste fim de turno, e vive até você responder.
                if let Some((_, input)) = question {
                    let summary = PermissionAsk::summary(ASK_QUESTION, &input);
                    let ask = PermissionAsk::from_protocol(
                        "",
                        &address,
                        ASK_QUESTION,
                        &summary,
                        None,
                        input,
                        now,
                    );
                    let ask = self.dispatch.coordination.desk.open_prepared(ask, now);
                    if let Some(acp) = self.acp_mut(id) {
                        acp.question = Some(ask.id);
                    }
                }
            }
            AcpEvent::ConfigChanged(_) => self.publish_org(),
            AcpEvent::Failed { method, error } => self.acp_failed(id, &address, &method, &error),
            AcpEvent::Garbled { reason, excerpt } => {
                log!("acp[{address}]: linha ignorada ({reason}) {excerpt}");
            }
        }
    }

    fn acp_opened(
        &mut self,
        id: &NodeId,
        address: &str,
        session_id: &str,
        reopened: bool,
        lost: Option<String>,
    ) {
        let Some(acp) = self.acp_mut(id) else { return };
        acp.phase = Phase::Ready;
        acp.detail = None;
        acp.open.previous = Some(session_id.to_owned());
        if let Some(lost) = &lost {
            log!("conversa[{address}]: {lost} não existe mais no agente; nova {session_id}");
        }
        // Sem `_meta`, o papel entra como primeira mensagem — só na conversa
        // nova: a retomada já o recebeu na estreia.
        let role = acp.role.take().filter(|_| !reopened);
        if let Some(model) = acp.model.clone() {
            let current = acp
                .client
                .session()
                .and_then(|s| s.config.iter().find(|o| o.id == "model"))
                .and_then(|o| o.current_value.clone());
            if current.as_deref() != Some(model.as_str()) {
                match acp.client.set_config("model", &model) {
                    Ok(line) => acp.send([line]),
                    Err(error) => log!("acp[{address}]: modelo {model} não aplicado — {error}"),
                }
            }
        }
        self.record_conversation(address, session_id, None);
        self.acp_hook(address, Hook::new(HookEvent::Start));
        if let Some(role) = role {
            self.dispatch_enqueue_role(address, role);
        }
        self.publish_org();
    }

    fn acp_update(&mut self, id: &NodeId, update: &SessionUpdate, now: SystemTime) {
        let Some(acp) = self.acp_mut(id) else { return };
        let Some(turn) = acp.turn.as_mut() else {
            return;
        };
        if !turn.apply(update) {
            return;
        }
        let snapshot = turn.turn().clone();
        acp.peek = peek_of(&snapshot);
        let (bench, node) = (acp.bench.clone(), acp.node.clone());
        let out = self.chat_with(|rt, host| rt.live_turn(host, &bench, &node, snapshot, now));
        self.chat_out(out);
    }

    /// O turno fechado vai ao histórico, e os pedidos dele saem da mesa: o
    /// agente não espera mais por eles.
    fn acp_close_turn(&mut self, id: &NodeId, turn: ChatTurn, now: SystemTime) {
        let Some(acp) = self.acp_mut(id) else { return };
        let (bench, node) = (acp.bench.clone(), acp.node.clone());
        let open: Vec<String> = acp.permissions.drain(..).map(|p| p.desk).collect();
        for desk in open {
            self.dispatch
                .coordination
                .desk
                .withdraw(&desk, "o turno acabou");
        }
        let out = self.chat_with(|rt, host| rt.record_turn(host, &bench, &node, turn, now));
        self.chat_out(out);
    }

    fn acp_failed(&mut self, id: &NodeId, address: &str, method: &str, error: &RpcError) {
        let now = SystemTime::now();
        log!(
            "acp[{address}]: {method} falhou ({}) — {}",
            error.code,
            error.message
        );
        match method {
            "session/prompt" => {
                let Some(acp) = self.acp_mut(id) else { return };
                if let Some(mut turn) = acp.turn.take() {
                    turn.fail(&error.message, now);
                    acp.peek = peek_of(turn.turn());
                    self.acp_close_turn(id, turn.turn().clone(), now);
                }
                let mut hook = Hook::new(HookEvent::Failure);
                hook.failure = Some(failure_of(error));
                self.acp_hook(address, hook);
            }
            "session/new" | "session/load" | "session/resume" | "initialize" | "authenticate" => {
                let Some(acp) = self.acp_mut(id) else { return };
                if needs_login(error) || method == "authenticate" {
                    acp.phase = Phase::Login;
                } else {
                    acp.phase = Phase::Starting;
                }
                acp.detail = Some(error.message.clone()).filter(|m| !m.is_empty());
                self.publish_org();
            }
            _ => {}
        }
    }

    fn acp_exited(&mut self, id: &NodeId, generation: u64, exit: PipeExit) {
        let now = SystemTime::now();
        let Some(node) = self.live(id, generation) else {
            return;
        };
        node.info.alive = false;
        node.info.exit_code = Some(match exit {
            PipeExit::Code(code) => code,
            PipeExit::Signal(sig) => 128 + sig,
        });
        node.session = None;
        let address = node.address.clone().unwrap_or_default();
        let turn = node.acp.as_deref_mut().and_then(|acp| {
            acp.phase = Phase::Exited;
            acp.detail = acp.last_stderr();
            acp.turn.take()
        });
        log!("acp[{address}]: o agente saiu ({exit:?})");
        self.dispatch
            .coordination
            .dispatcher
            .session_ended(&address);
        if let Some(mut turn) = turn {
            turn.fail("o agente saiu no meio do turno", now);
            self.acp_close_turn(id, turn.turn().clone(), now);
        }
        if let Some(question) = self.acp_mut(id).and_then(|acp| acp.question.take()) {
            self.dispatch
                .coordination
                .desk
                .withdraw(&question, "o agente saiu");
        }
        self.publish_terminals();
        self.publish_org();
    }

    /// A entrega do dispatch: o prompt vira um `session/prompt` e abre o turno
    /// do chat.
    pub(super) fn acp_prompt(&mut self, address: &str, text: &str, images: &[String]) {
        let now = SystemTime::now();
        let Some(id) = self
            .node_at(address)
            .filter(|(_, n)| n.acp.is_some())
            .map(|(id, _)| id.clone())
        else {
            log!("dispatch[{address}]: prompt sem nó ACP");
            return;
        };
        // Sem colagem não há anexo: o caminho vai no texto, e o agente abre.
        let text = if images.is_empty() {
            text.to_owned()
        } else {
            format!("{text}\n\n{}", images.join("\n"))
        };
        let Some(acp) = self.acp_mut(&id) else { return };
        match acp.client.prompt(&text) {
            Ok(line) => {
                let ms = now
                    .duration_since(SystemTime::UNIX_EPOCH)
                    .map_or(0, |d| d.as_millis());
                let (from, shown) = match agent_envelope(&text) {
                    Some((from, body)) => (Some(from), body),
                    None => (None, text.clone()),
                };
                acp.turn = Some(TurnBuilder::new(&format!("acp-{ms}"), &shown, now, from));
                acp.send([line]);
                let (bench, node) = (acp.bench.clone(), acp.node.clone());
                if let Some(turn) = acp.turn.as_ref().map(|t| t.turn().clone()) {
                    let out =
                        self.chat_with(|rt, host| rt.live_turn(host, &bench, &node, turn, now));
                    self.chat_out(out);
                }
            }
            Err(error) => {
                log!("dispatch[{address}]: prompt recusado — {error}");
                let mut hook = Hook::new(HookEvent::Failure);
                hook.failure = Some(ApiFailure {
                    error: "invalid_request".to_owned(),
                    detail: Some(error.to_string()),
                });
                self.acp_hook(address, hook);
            }
        }
    }

    /// Leva ao agente as respostas que a mesa recebeu: a permissão vira a
    /// resposta JSON-RPC; a pergunta, o próximo prompt.
    pub(super) fn acp_settle(&mut self) {
        let now = SystemTime::now();
        let ids: Vec<NodeId> = self
            .nodes
            .iter()
            .filter(|(_, n)| {
                n.acp
                    .as_ref()
                    .is_some_and(|a| !a.permissions.is_empty() || a.question.is_some())
            })
            .map(|(id, _)| id.clone())
            .collect();
        for id in ids {
            let Some(address) = self.acp_address(&id) else {
                continue;
            };
            let Some(acp) = self.nodes.get_mut(&id).and_then(|n| n.acp.as_deref_mut()) else {
                continue;
            };
            let desk = &mut self.dispatch.coordination.desk;
            let mut lines = Vec::new();
            acp.permissions
                .retain(|open| match desk.state(&open.desk, now) {
                    PermissionState::Pending => true,
                    PermissionState::Gone => {
                        // O cliente já não o tem quando o turno acabou ou foi
                        // cancelado: aí não há o que responder.
                        if let Ok(line) = acp.client.decline_permission(&open.request) {
                            lines.push(line);
                        }
                        false
                    }
                    PermissionState::Answered(answer) => {
                        let _ = desk.take_output(&open.desk);
                        let reply = match pick(&open.options, answer) {
                            Some(option) => acp.client.answer_permission(&open.request, &option),
                            None => {
                                log!(
                                    "acp[{address}]: o pedido não tem opção para {}; vai cancelado",
                                    answer.as_str()
                                );
                                acp.client.decline_permission(&open.request)
                            }
                        };
                        match reply {
                            Ok(line) => lines.push(line),
                            Err(error) => log!("acp[{address}]: resposta perdida — {error}"),
                        }
                        false
                    }
                });
            acp.send(lines);
            let mut reply = None;
            if let Some(question) = acp.question.clone() {
                match desk.state(&question, now) {
                    PermissionState::Pending => {}
                    PermissionState::Gone => acp.question = None,
                    PermissionState::Answered(_) => {
                        acp.question = None;
                        let output = desk.take_output(&question).unwrap_or_default();
                        let answers = answers_of(&output);
                        if !answers.is_empty() {
                            reply = Some(antigravity::answer_prompt(&answers));
                        }
                    }
                }
            }
            if let Some(text) = reply {
                self.dispatch
                    .coordination
                    .dispatcher
                    .enqueue(&address, text);
            }
        }
    }

    /// `node_cancel`: interrompe o turno sem matar o agente.
    pub(super) fn acp_cancel(&mut self, address: &str) -> Result<(), String> {
        let id = self
            .node_at(address)
            .filter(|(_, n)| n.acp.is_some())
            .map(|(id, _)| id.clone())
            .ok_or_else(|| format!("o nó {address} não fala ACP"))?;
        let acp = self.acp_mut(&id).ok_or("o nó não fala ACP")?;
        let lines = acp.client.cancel();
        if lines.is_empty() {
            return Err("não há turno em curso".to_owned());
        }
        acp.send(lines);
        // O cliente já respondeu `cancelled` a cada pedido aberto.
        let open: Vec<String> = acp.permissions.drain(..).map(|p| p.desk).collect();
        for desk in open {
            self.dispatch
                .coordination
                .desk
                .withdraw(&desk, "turno interrompido");
        }
        log!("acp[{address}]: interrompido por você");
        Ok(())
    }

    /// `node_login`: entra por um dos métodos que o agente ofereceu.
    pub(super) fn acp_login(&mut self, address: &str, method: &str) -> Result<(), String> {
        let id = self
            .node_at(address)
            .filter(|(_, n)| n.acp.is_some())
            .map(|(id, _)| id.clone())
            .ok_or_else(|| format!("o nó {address} não fala ACP"))?;
        let acp = self.acp_mut(&id).ok_or("o nó não fala ACP")?;
        if !acp.methods.iter().any(|m| m.id == method) {
            return Err(format!("o agente não oferece o login {method}"));
        }
        let line = acp.client.authenticate(method).map_err(|e| e.to_string())?;
        acp.send([line]);
        acp.phase = Phase::Starting;
        acp.detail = None;
        self.publish_org();
        Ok(())
    }

    /// O estado da conexão do nó ACP `terminal`, para a vista.
    pub(super) fn acp_view(&self, terminal: &NodeId) -> Option<AcpView> {
        self.nodes.get(terminal)?.acp.as_ref().map(|a| a.view())
    }
}

/// Leva os eventos do processo ao ator, como o `forward` do pty: esperar no
/// `send` faz a leitura parar com o ator cheio, em vez de a memória crescer.
async fn forward_pipe(
    node: NodeId,
    generation: u64,
    mut events: mpsc::Receiver<PipeEvent>,
    inbox: mpsc::Sender<Msg>,
) {
    while let Some(event) = events.recv().await {
        let msg = Msg::Pipe {
            node: node.clone(),
            generation,
            event,
        };
        if inbox.send(msg).await.is_err() {
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn error(code: i64, message: &str) -> RpcError {
        RpcError {
            code,
            message: message.to_owned(),
            data: None,
        }
    }

    #[test]
    fn login_pelo_codigo_ou_pela_palavra_inteira() {
        assert!(needs_login(&error(-32000, "")));
        assert!(needs_login(&error(-32603, "Authentication required")));
        assert!(needs_login(&error(-32603, "please login first")));
        assert!(needs_login(&error(-32603, "auth: token expirado")));
        assert!(!needs_login(&error(-32603, "author field missing")));
        assert!(!needs_login(&error(-32603, "loginless mode")));
    }

    #[test]
    fn resposta_sem_par_nas_opcoes_nao_escolhe() {
        let options: Vec<PermissionOption> = serde_json::from_value(serde_json::json!([
            {"optionId": "ok", "name": "Allow", "kind": "allow_once"}
        ]))
        .expect("opções");
        assert_eq!(
            pick(&options, PermissionAnswer::Always).as_deref(),
            Some("ok")
        );
        assert_eq!(pick(&options, PermissionAnswer::Deny), None);
    }
}
