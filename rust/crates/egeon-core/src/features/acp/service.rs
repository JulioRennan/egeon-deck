//! O cliente ACP, sem entrada e saída: recebe os bytes do stdout do agente e
//! devolve eventos e as linhas a escrever no stdin dele. Quem tem o processo
//! (o ator do nó) só passa bytes de um lado para o outro; os pedidos em aberto
//! e o estado da sessão moram aqui, num dono só.

use std::collections::HashMap;

use serde_json::Value;
use thiserror::Error;

use super::model::{
    AgentCapabilities, AvailableCommand, ConfigOption, ConfigOptions, INVALID_PARAMS, Incoming,
    InitializeResult, METHOD_NOT_FOUND, PermissionRequest, PromptResponse, RequestId, RpcError,
    SESSION_NOT_FOUND, SessionModels, SessionModes, SessionSetup, SessionUpdate, UpdateNotice,
    cancel_params, encode_error, encode_notification, encode_request, encode_result,
    initialize_params, new_session_params, parse_line, permission_outcome, prompt_params,
    reopen_params, set_config_params,
};

/// Teto de uma linha. As maiores do `agy` (a lista de modelos, um resultado de
/// ferramenta) ficam em dezenas de KB; o que passar disto é descartado até a
/// próxima quebra, em vez de a memória crescer sem fim.
const MAX_LINE: usize = 32 * 1024 * 1024;
/// Quanto de uma linha estragada vai para o evento, para o log.
const GARBLED_EXCERPT: usize = 200;

#[derive(Debug, Error, PartialEq, Eq)]
pub enum AcpError {
    #[error("o agente ainda não respondeu ao initialize")]
    NotReady,
    #[error("não há conversa aberta")]
    NoSession,
    #[error("a conversa já está abrindo")]
    Opening,
    #[error("o agente está no meio de um turno")]
    Busy,
    #[error("não há pedido de permissão aberto com esse id")]
    UnknownPermission,
    #[error("o pedido não oferece a opção {0}")]
    UnknownOption(String),
    #[error("o agente não oferece o seletor {0}")]
    UnknownConfig(String),
    #[error("o seletor {config} não tem o valor {value}")]
    UnknownValue { config: String, value: String },
}

/// O que abrir: a pasta da conversa, a conversa de antes (que o agente tenta
/// retomar) e o `_meta` do `session/new`, onde vai o que é de um agente só (o
/// papel, no `agy`).
#[derive(Debug, Clone, PartialEq)]
pub struct OpenSession {
    pub cwd: String,
    pub previous: Option<String>,
    pub meta: Option<Value>,
}

/// O que o cliente tem a dizer depois de uma leitura.
#[derive(Debug, Clone, PartialEq)]
pub enum AcpEvent {
    /// O `initialize` respondeu: o agente e as capacidades dele.
    Ready(Box<InitializeResult>),
    /// A conversa está aberta. `reopened` quando é a de antes; `lost` traz a de
    /// antes quando o agente não a tinha e uma nova foi criada no lugar.
    SessionOpened {
        session_id: String,
        reopened: bool,
        lost: Option<String>,
    },
    /// Uma atualização da conversa. `replay` enquanto o `session/load` repõe o
    /// histórico, que o chat já tem.
    Update { update: SessionUpdate, replay: bool },
    /// O agente pede permissão e espera a resposta ([`AcpClient::answer_permission`]).
    PermissionAsked {
        id: RequestId,
        request: Box<PermissionRequest>,
    },
    /// O `authenticate` deu certo: a conversa pode ser aberta.
    Authenticated,
    /// O turno acabou: a resposta do `session/prompt`.
    TurnEnded(PromptResponse),
    /// Os seletores mudaram por pedido nosso.
    ConfigChanged(Vec<ConfigOption>),
    /// Um pedido nosso falhou. No `session/prompt` é a falha da API.
    Failed { method: String, error: RpcError },
    /// Uma linha que não é JSON-RPC: vai para o log.
    Garbled { reason: String, excerpt: String },
}

/// O que sai de [`AcpClient::receive`]: eventos e as respostas que o cliente
/// já deu sozinho (a pedido desconhecido, ou o `session/new` que substitui a
/// conversa perdida), a escrever no stdin do agente.
#[derive(Debug, Default, PartialEq)]
pub struct Received {
    pub events: Vec<AcpEvent>,
    pub replies: Vec<String>,
}

/// Contexto usado e a janela do modelo, em tokens.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ContextUsage {
    pub used: u64,
    pub size: u64,
}

/// A conversa aberta, como o agente a descreveu até agora.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SessionState {
    pub id: String,
    /// Um `session/prompt` em curso.
    pub busy: bool,
    /// O `session/cancel` saiu e a resposta do prompt ainda não voltou.
    pub cancelling: bool,
    pub commands: Vec<AvailableCommand>,
    pub config: Vec<ConfigOption>,
    pub modes: Option<SessionModes>,
    pub models: Option<SessionModels>,
    pub usage: Option<ContextUsage>,
    pub title: Option<String>,
    /// Pedidos de permissão sem resposta, na ordem em que chegaram.
    pub permissions: Vec<(RequestId, PermissionRequest)>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Reopen {
    Resume,
    Load,
}

impl Reopen {
    fn method(self) -> &'static str {
        match self {
            Self::Resume => "session/resume",
            Self::Load => "session/load",
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
enum Pending {
    Initialize,
    New {
        request: OpenSession,
        lost: Option<String>,
    },
    Reopen {
        request: OpenSession,
        session_id: String,
        how: Reopen,
    },
    Prompt,
    SetConfig,
    Authenticate,
}

impl Pending {
    fn method(&self) -> &'static str {
        match self {
            Self::Initialize => "initialize",
            Self::New { .. } => "session/new",
            Self::Reopen { how, .. } => how.method(),
            Self::Prompt => "session/prompt",
            Self::SetConfig => "session/set_config_option",
            Self::Authenticate => "authenticate",
        }
    }
}

#[derive(Debug, Default)]
pub struct AcpClient {
    next_id: i64,
    pending: HashMap<i64, Pending>,
    partial: Vec<u8>,
    /// Descartando o resto de uma linha longa demais.
    discarding: bool,
    capabilities: Option<AgentCapabilities>,
    session: Option<SessionState>,
}

impl AcpClient {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn capabilities(&self) -> Option<&AgentCapabilities> {
        self.capabilities.as_ref()
    }

    pub fn session(&self) -> Option<&SessionState> {
        self.session.as_ref()
    }

    /// O primeiro pedido, antes de qualquer outro.
    pub fn initialize(&mut self, name: &str, version: &str) -> String {
        self.request(
            Pending::Initialize,
            "initialize",
            initialize_params(name, version),
        )
    }

    /// Abre a conversa: retoma a de antes se houver (`session/resume`, que não
    /// reenvia o histórico, ou `session/load`), e cria uma nova se o agente não
    /// a tiver. Também é o "limpar": sem `previous`, uma conversa nova.
    pub fn open(&mut self, request: OpenSession) -> Result<String, AcpError> {
        let capabilities = self.capabilities.as_ref().ok_or(AcpError::NotReady)?;
        if self
            .pending
            .values()
            .any(|p| matches!(p, Pending::New { .. } | Pending::Reopen { .. }))
        {
            return Err(AcpError::Opening);
        }
        if self.session.as_ref().is_some_and(|s| s.busy) {
            return Err(AcpError::Busy);
        }
        let how = if capabilities.session.resume {
            Some(Reopen::Resume)
        } else if capabilities.load_session {
            Some(Reopen::Load)
        } else {
            None
        };
        Ok(match (request.previous.clone(), how) {
            (Some(session_id), Some(how)) => {
                let params = reopen_params(&session_id, &request.cwd);
                self.request(
                    Pending::Reopen {
                        request,
                        session_id,
                        how,
                    },
                    how.method(),
                    params,
                )
            }
            // Sem como retomar, a conversa de antes está perdida para este agente.
            (lost, _) => self.new_session(request, lost),
        })
    }

    fn new_session(&mut self, request: OpenSession, lost: Option<String>) -> String {
        let params = new_session_params(&request.cwd, request.meta.as_ref());
        self.request(Pending::New { request, lost }, "session/new", params)
    }

    /// Um turno. Com a conversa ocupada, [`AcpError::Busy`]: a fila é de quem
    /// chama.
    pub fn prompt(&mut self, text: &str) -> Result<String, AcpError> {
        let session = self.session.as_mut().ok_or(AcpError::NoSession)?;
        if session.busy {
            return Err(AcpError::Busy);
        }
        session.busy = true;
        let params = prompt_params(&session.id, text);
        Ok(self.request(Pending::Prompt, "session/prompt", params))
    }

    /// Cancela o turno em curso: o `session/cancel` e a resposta `cancelled` a
    /// cada pedido de permissão aberto, como o protocolo manda. O turno acaba
    /// quando o agente responde o prompt (com `cancelled`). Sem turno, nada.
    pub fn cancel(&mut self) -> Vec<String> {
        let Some(session) = self.session.as_mut().filter(|s| s.busy) else {
            return Vec::new();
        };
        session.cancelling = true;
        let mut lines = vec![encode_notification(
            "session/cancel",
            cancel_params(&session.id),
        )];
        lines.extend(
            session
                .permissions
                .drain(..)
                .map(|(id, _)| encode_result(&id, permission_outcome(None))),
        );
        lines
    }

    /// Responde um pedido de permissão com uma das opções que ele trouxe.
    pub fn answer_permission(
        &mut self,
        id: &RequestId,
        option_id: &str,
    ) -> Result<String, AcpError> {
        let session = self.session.as_mut().ok_or(AcpError::NoSession)?;
        let index = session
            .permissions
            .iter()
            .position(|(open, _)| open == id)
            .ok_or(AcpError::UnknownPermission)?;
        if !session.permissions[index]
            .1
            .options
            .iter()
            .any(|o| o.option_id == option_id)
        {
            return Err(AcpError::UnknownOption(option_id.to_owned()));
        }
        session.permissions.remove(index);
        Ok(encode_result(id, permission_outcome(Some(option_id))))
    }

    /// Responde o pedido sem escolher opção (`cancelled`): a resposta que a
    /// mesa recebeu não tem par entre as opções, ou o pedido saiu da mesa. O
    /// agente não fica esperando um pedido que ninguém mais vai responder.
    pub fn decline_permission(&mut self, id: &RequestId) -> Result<String, AcpError> {
        let session = self.session.as_mut().ok_or(AcpError::NoSession)?;
        let index = session
            .permissions
            .iter()
            .position(|(open, _)| open == id)
            .ok_or(AcpError::UnknownPermission)?;
        session.permissions.remove(index);
        Ok(encode_result(id, permission_outcome(None)))
    }

    /// Entra por um dos `authMethods` do `initialize`. O agente pode abrir o
    /// navegador; a resposta só volta quando o login acabar.
    pub fn authenticate(&mut self, method_id: &str) -> Result<String, AcpError> {
        if self.capabilities.is_none() {
            return Err(AcpError::NotReady);
        }
        Ok(self.request(
            Pending::Authenticate,
            "authenticate",
            serde_json::json!({ "methodId": method_id }),
        ))
    }

    /// Troca um seletor (modelo, esforço, modo) sem reiniciar o agente.
    pub fn set_config(&mut self, config_id: &str, value: &str) -> Result<String, AcpError> {
        let session = self.session.as_ref().ok_or(AcpError::NoSession)?;
        let option = session
            .config
            .iter()
            .find(|o| o.id == config_id)
            .ok_or_else(|| AcpError::UnknownConfig(config_id.to_owned()))?;
        if !option.options.is_empty() && !option.options.iter().any(|c| c.value == value) {
            return Err(AcpError::UnknownValue {
                config: config_id.to_owned(),
                value: value.to_owned(),
            });
        }
        let params = set_config_params(&session.id, config_id, value);
        Ok(self.request(Pending::SetConfig, "session/set_config_option", params))
    }

    fn request(&mut self, pending: Pending, method: &str, params: Value) -> String {
        self.next_id += 1;
        let id = self.next_id;
        self.pending.insert(id, pending);
        encode_request(id, method, params)
    }

    /// Bytes do stdout do agente, em qualquer corte: a linha pela metade
    /// espera o resto.
    pub fn receive(&mut self, bytes: &[u8]) -> Received {
        let mut received = Received::default();
        let mut rest = bytes;
        while let Some(end) = memchr::memchr(b'\n', rest) {
            let (head, tail) = rest.split_at(end);
            rest = &tail[1..];
            if self.discarding {
                self.discarding = false;
                self.partial.clear();
                continue;
            }
            self.partial.extend_from_slice(head);
            let line = std::mem::take(&mut self.partial);
            self.line(&line, &mut received);
        }
        if !self.discarding {
            self.partial.extend_from_slice(rest);
            if self.partial.len() > MAX_LINE {
                self.partial.clear();
                self.discarding = true;
                received.events.push(AcpEvent::Garbled {
                    reason: format!("linha maior que {MAX_LINE} bytes, descartada"),
                    excerpt: String::new(),
                });
            }
        }
        received
    }

    fn line(&mut self, line: &[u8], received: &mut Received) {
        let line = line.strip_suffix(b"\r").unwrap_or(line);
        if line.iter().all(u8::is_ascii_whitespace) {
            return;
        }
        match parse_line(line) {
            Ok(Incoming::Response { id, outcome }) => self.response(id, outcome, received),
            Ok(Incoming::Request { id, method, params }) => {
                self.agent_request(id, &method, params, received);
            }
            Ok(Incoming::Notification { method, params }) => {
                self.notification(&method, params, received);
            }
            Err(reason) => received.events.push(AcpEvent::Garbled {
                reason,
                excerpt: String::from_utf8_lossy(line)
                    .chars()
                    .take(GARBLED_EXCERPT)
                    .collect(),
            }),
        }
    }

    fn response(&mut self, id: RequestId, outcome: Result<Value, RpcError>, out: &mut Received) {
        let RequestId::Number(number) = id else {
            return;
        };
        let Some(pending) = self.pending.remove(&number) else {
            return;
        };
        let method = pending.method().to_owned();
        let result = match outcome {
            Ok(result) => result,
            Err(error) => return self.failure(pending, error, out),
        };
        match pending {
            Pending::Initialize => {
                let info: InitializeResult = serde_json::from_value(result).unwrap_or_default();
                self.capabilities = Some(info.agent_capabilities.clone());
                out.events.push(AcpEvent::Ready(Box::new(info)));
            }
            Pending::New { lost, .. } => {
                let setup: SessionSetup = serde_json::from_value(result).unwrap_or_default();
                let Some(session_id) = setup.session_id.clone() else {
                    return out.events.push(AcpEvent::Failed {
                        method,
                        error: RpcError {
                            code: INVALID_PARAMS,
                            message: "a resposta não trouxe sessionId".into(),
                            data: None,
                        },
                    });
                };
                self.opened(&session_id, setup);
                out.events.push(AcpEvent::SessionOpened {
                    session_id,
                    reopened: false,
                    lost,
                });
            }
            Pending::Reopen { session_id, .. } => {
                let setup: SessionSetup = serde_json::from_value(result).unwrap_or_default();
                let session_id = setup.session_id.clone().unwrap_or(session_id);
                self.opened(&session_id, setup);
                out.events.push(AcpEvent::SessionOpened {
                    session_id,
                    reopened: true,
                    lost: None,
                });
            }
            Pending::Prompt => {
                self.turn_over();
                match serde_json::from_value::<PromptResponse>(result) {
                    Ok(response) => out.events.push(AcpEvent::TurnEnded(response)),
                    Err(error) => out.events.push(AcpEvent::Failed {
                        method,
                        error: RpcError {
                            code: INVALID_PARAMS,
                            message: error.to_string(),
                            data: None,
                        },
                    }),
                }
            }
            Pending::SetConfig => {
                // Resposta sem a lista (nula, `{}`) não apaga os seletores: o
                // cabeçalho perderia as famílias e o próximo pedido não sairia.
                let given = result
                    .get("configOptions")
                    .is_some_and(Value::is_array)
                    .then(|| serde_json::from_value::<ConfigOptions>(result).ok())
                    .flatten();
                let session = self.session.as_mut();
                let options = match (given, session) {
                    (Some(given), Some(session)) => {
                        session.config.clone_from(&given.config_options);
                        given.config_options
                    }
                    (Some(given), None) => given.config_options,
                    (None, session) => session.map(|s| s.config.clone()).unwrap_or_default(),
                };
                out.events.push(AcpEvent::ConfigChanged(options));
            }
            Pending::Authenticate => out.events.push(AcpEvent::Authenticated),
        }
    }

    fn failure(&mut self, pending: Pending, error: RpcError, out: &mut Received) {
        let method = pending.method().to_owned();
        match pending {
            Pending::Reopen {
                request,
                session_id,
                ..
            } if error.code == SESSION_NOT_FOUND => {
                let line = self.new_session(request, Some(session_id));
                out.replies.push(line);
            }
            Pending::Prompt => {
                self.turn_over();
                out.events.push(AcpEvent::Failed { method, error });
            }
            _ => out.events.push(AcpEvent::Failed { method, error }),
        }
    }

    fn opened(&mut self, session_id: &str, setup: SessionSetup) {
        self.session = Some(SessionState {
            id: session_id.to_owned(),
            config: setup.config_options,
            modes: setup.modes,
            models: setup.models,
            ..SessionState::default()
        });
    }

    fn turn_over(&mut self) {
        if let Some(session) = self.session.as_mut() {
            session.busy = false;
            session.cancelling = false;
            session.permissions.clear();
        }
    }

    /// A conversa que está para abrir pelo `session/load`, cujo histórico o
    /// agente reenvia antes de responder.
    fn loading(&self) -> Option<&str> {
        self.pending.values().find_map(|p| match p {
            Pending::Reopen {
                session_id,
                how: Reopen::Load,
                ..
            } => Some(session_id.as_str()),
            _ => None,
        })
    }

    fn notification(&mut self, method: &str, params: Value, out: &mut Received) {
        if method != "session/update" {
            return;
        }
        let Some(notice) = UpdateNotice::from_params(params) else {
            return;
        };
        let loading = self.loading().map(str::to_owned);
        let replay = loading.is_some() && notice.session_id == loading;
        // De outra conversa (a que foi trocada há pouco): não é desta.
        if !replay
            && let (Some(session), Some(id)) = (&self.session, &notice.session_id)
            && &session.id != id
        {
            return;
        }
        if let Some(session) = self.session.as_mut().filter(|_| !replay) {
            match &notice.update {
                SessionUpdate::AvailableCommands(commands) => session.commands = commands.clone(),
                SessionUpdate::ConfigOptions(options) => session.config = options.clone(),
                SessionUpdate::CurrentMode(mode) => {
                    if let Some(modes) = session.modes.as_mut() {
                        modes.current_mode_id = Some(mode.clone());
                    }
                    // O seletor de modo é o que o cabeçalho lê: o modo que o
                    // agente trocou sozinho (o fim de um plano) chega só aqui.
                    if let Some(selector) = session
                        .config
                        .iter_mut()
                        .find(|o| o.category.as_deref() == Some(super::catalog::MODE))
                    {
                        selector.current_value = Some(mode.clone());
                    }
                }
                SessionUpdate::Usage { used, size } => {
                    session.usage = Some(ContextUsage {
                        used: *used,
                        size: *size,
                    });
                }
                SessionUpdate::Info { title } => session.title.clone_from(title),
                _ => {}
            }
        }
        out.events.push(AcpEvent::Update {
            update: notice.update,
            replay,
        });
    }

    fn agent_request(&mut self, id: RequestId, method: &str, params: Value, out: &mut Received) {
        if method != "session/request_permission" {
            // Sem `fs` nem `terminal` anunciados, nenhum outro pedido é esperado;
            // a resposta de erro não deixa o agente esperando para sempre.
            out.replies.push(encode_error(
                &id,
                METHOD_NOT_FOUND,
                &format!("o Egeon não atende {method}"),
            ));
            return;
        }
        let Some(session) = self.session.as_mut() else {
            out.replies
                .push(encode_error(&id, INVALID_PARAMS, "não há conversa aberta"));
            return;
        };
        let Ok(request) = serde_json::from_value::<PermissionRequest>(params) else {
            out.replies.push(encode_error(
                &id,
                INVALID_PARAMS,
                "pedido de permissão ilegível",
            ));
            return;
        };
        session.permissions.push((id.clone(), request.clone()));
        out.events.push(AcpEvent::PermissionAsked {
            id,
            request: Box::new(request),
        });
    }
}
