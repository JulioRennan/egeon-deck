//! A tabela de rotas: de uma requisição HTTP para o que o runtime tem de
//! fazer. Pura — quem atende é o runtime.
//!
//! O casamento é pelo método e pelo caminho inteiro, como estão na tabela do
//! catálogo ([`ROUTES`]). O do Swift procurava o nome da rota em qualquer
//! pedaço do endereço, inclusive nos parâmetros (decisão 130).

use super::catalog::routes::ROUTES;
use super::handler::RouteRequest;
use super::http::Request;
use super::message::{CreateTerminal, NodeId};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Route {
    About,
    ListTerminals,
    CreateTerminal(CreateTerminal),
    Input {
        node: NodeId,
        bytes: Vec<u8>,
    },
    /// Upgrade para o canal `/ui`.
    Ui,
    /// Uma rota cujo handler é de uma feature: o runtime entrega a
    /// requisição ao arquivo do dono (`runtime/actor/<x>_commands.rs`).
    Feature {
        route: FeatureRoute,
        request: RouteRequest,
    },
}

/// Quem atende cada rota da tabela.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FeatureRoute {
    Targets,
    Conversation,
    PermissionAnswer,
    Permissions,
    PermissionOpen,
    PermissionPoll,
    Activity,
    Retry,
    Message,
    Maestro,
    MaestroGuide,
    Trace,
    Tasks,
    Task,
    ProjectNew,
    NodeClear,
    WorkbenchClear,
    ChatClear,
    Move,
    WorkbenchColor,
    Tabs,
    Apps,
    ProcessesReap,
    ProcessesKill,
    Processes,
    Workspaces,
    Peers,
    Status,
    Geometry,
    Compose,
    Chat,
    Update,
    /// Os limites das contas do Claude, e o gancho que os conta.
    Limits,
    LimitsReport,
    Queue,
    Peek,
    Activate,
    Worktree,
    Edge,
    Remove,
    Model,
    Usage,
    About,
    Layout,
    Sidebar,
    Shot,
    Dispatch,
    /// O `egeon preview` (decisão 100): o corpo é o caminho ou a URL.
    Preview,
    /// O `egeon pronounce`: o dicionário de pronúncia da voz.
    Pronounce,
    /// O `egeon duo`: a tarefa do Duo que toca a bancada.
    Duo,
}

/// A rota da tabela ([`ROUTES`]) para um método e um caminho inteiro, sem a
/// query. Vale também o jeito antigo de chamar que a rota declara.
fn declared(method: &str, path: &str) -> Option<FeatureRoute> {
    ROUTES
        .iter()
        .find(|spec| {
            (spec.method.as_str() == method && spec.path == path)
                || spec
                    .old
                    .iter()
                    .any(|(m, p)| m.as_str() == method && *p == path)
        })
        .and_then(|spec| spec.feature)
}

/// Os métodos que o caminho aceita, para dizer a quem errou só o método.
fn accepted(path: &str) -> Vec<&'static str> {
    ROUTES
        .iter()
        .filter(|spec| spec.feature.is_some() && spec.path == path)
        .map(|spec| spec.method.as_str())
        .collect()
}

/// O 404 do Swift, palavra por palavra: scripts de hoje leem este texto.
pub const NOT_FOUND: &str = "use GET /targets, POST /dispatch, POST /message ou POST /conversation";

/// Rota que não deu: o status e a mensagem que vão no JSON de erro.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Rejected {
    pub status: u16,
    pub error: String,
}

impl Rejected {
    fn new(status: u16, error: impl Into<String>) -> Self {
        Self {
            status,
            error: error.into(),
        }
    }
}

pub fn route(req: &Request) -> Result<Route, Rejected> {
    let path = req.path();
    let method = req.method.as_str();

    if path == "/ui" {
        if req.is_ui_upgrade() {
            return Ok(Route::Ui);
        }
        return Err(Rejected::new(
            400,
            "o canal /ui pede GET com Upgrade: egeon-ndjson",
        ));
    }

    if let Some(rest) = path.strip_prefix("/terminal/") {
        let Some(raw) = rest.strip_suffix("/input") else {
            return Err(Rejected::new(404, "use POST /terminal/<id>/input"));
        };
        if method != "POST" {
            return Err(Rejected::new(405, "use POST /terminal/<id>/input"));
        }
        let node = NodeId::new(raw).map_err(|e| Rejected::new(400, e.to_string()))?;
        return Ok(Route::Input {
            node,
            bytes: req.body.clone(),
        });
    }

    match method {
        "POST" if path == "/terminal" => {
            // Corpo vazio vale: é o shell do usuário na pasta padrão.
            let spec = if req.body.iter().all(u8::is_ascii_whitespace) {
                CreateTerminal::default()
            } else {
                serde_json::from_slice(&req.body)
                    .map_err(|e| Rejected::new(400, format!("json inválido: {e}")))?
            };
            Ok(Route::CreateTerminal(spec))
        }
        "GET" if path == "/terminals" => Ok(Route::ListTerminals),
        _ => feature(req),
    }
}

fn feature(req: &Request) -> Result<Route, Rejected> {
    let path = req.path();
    let route = declared(&req.method, path)
        // Caminho desconhecido debaixo de `/maestro/`: é o maestro que diz
        // quais existem.
        .or_else(|| {
            path.starts_with("/maestro/")
                .then_some(FeatureRoute::Maestro)
        });
    match route {
        Some(FeatureRoute::About) => Ok(Route::About),
        Some(route) => Ok(Route::Feature {
            route,
            request: RouteRequest::from_http(req, None),
        }),
        None => match accepted(path).as_slice() {
            [] => Err(Rejected::new(404, NOT_FOUND)),
            methods => Err(Rejected::new(
                405,
                format!("use {} {path}", methods.join(" ou ")),
            )),
        },
    }
}
