//! O catálogo do socket (decisão 130): cada comando, rota e tópico, com o que
//! recebe e o que devolve. É a fonte única — as rotas HTTP casam por aqui
//! ([`super::routes`]), os testes conferem contra os tipos daqui cada resposta
//! e evento que o ator manda, e a documentação (`docs/api/*.json` e
//! `docs/catalogo-socket.html`) sai daqui.
//!
//! Comando, rota ou tópico novo sem linha na tabela não passa nos testes.

pub mod commands;
pub mod fields;
pub mod routes;
pub mod topics;

#[cfg(test)]
pub(crate) mod check;
#[cfg(test)]
mod docs;
#[cfg(test)]
mod tests;

use schemars::{JsonSchema, Schema, SchemaGenerator};

/// O tipo de uma resposta ou de um corpo, como esquema JSON.
pub type Shape = fn(&mut SchemaGenerator) -> Schema;

pub fn shape<T: JsonSchema>(generator: &mut SchemaGenerator) -> Schema {
    generator.subschema_for::<T>()
}

/// A quem serve: `Public` ao Duo, ao celular e a scripts; `Internal` só à
/// janela do app e aos ganchos dos CLIs.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Audience {
    Public,
    Internal,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Effect {
    Reads,
    Changes,
    /// Apaga, encerra, grava arquivo ou faz algo rodar no computador.
    Careful,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Subject {
    Talk,
    Agents,
    Benches,
    Workspaces,
    Tasks,
    Files,
    Skills,
    Library,
    Screen,
    System,
    FromAgents,
    Plumbing,
}

impl Subject {
    pub const ALL: [Subject; 12] = [
        Self::Talk,
        Self::Agents,
        Self::Benches,
        Self::Workspaces,
        Self::Tasks,
        Self::Files,
        Self::Skills,
        Self::Library,
        Self::Screen,
        Self::System,
        Self::FromAgents,
        Self::Plumbing,
    ];

    pub fn title(self) -> &'static str {
        match self {
            Self::Talk => "Falar com os agentes",
            Self::Agents => "Agentes e ligações",
            Self::Benches => "Bancadas",
            Self::Workspaces => "Workspaces e projetos",
            Self::Tasks => "Fila de tarefas",
            Self::Files => "Arquivos e git",
            Self::Skills => "Skills",
            Self::Library => "Componentes e templates",
            Self::Screen => "Tela do terminal",
            Self::System => "Consumo e sistema",
            Self::FromAgents => "Para os próprios agentes",
            Self::Plumbing => "Navegador, ganchos e testes",
        }
    }

    pub fn about(self) -> &'static str {
        match self {
            Self::Talk => {
                "Mandar mensagem, ler o chat e responder quando um agente pede permissão."
            }
            Self::Agents => "Criar, configurar, reiniciar e ligar um agente ao outro.",
            Self::Benches => "Abrir, criar, organizar e remover bancadas e as worktrees delas.",
            Self::Workspaces => "A árvore da barra lateral.",
            Self::Tasks => "O que espera a vez de ir para um agente.",
            Self::Files => "Ler, procurar e gravar arquivos, e ver o que mudou.",
            Self::Skills => "A biblioteca de skills e quem usa cada uma.",
            Self::Library => "Agentes e bancadas prontos para reusar.",
            Self::Screen => "Ver o terminal e digitar nele de longe.",
            Self::System => "Quanto se gastou, o que está rodando e a versão do Egeon.",
            Self::FromAgents => {
                "O que um agente usa de dentro do terminal dele, pelo comando egeon."
            }
            Self::Plumbing => "Peças de dentro do app. Ninguém de fora precisa delas.",
        }
    }
}

/// Uma resposta de exemplo: a do nome dado em `fixtures/protocol/replies.json`,
/// ou escrita aqui. O teste confere as duas contra o tipo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Example {
    Confirmed,
    Fixture(&'static str),
    Json(&'static str),
}

/// Um comando do canal ao vivo. A entrada é o próprio
/// [`CommandKind`](super::message::CommandKind).
pub struct CommandSpec {
    pub name: &'static str,
    pub subject: Subject,
    pub audience: Audience,
    pub effect: Effect,
    pub about: &'static str,
    pub reply: Shape,
    pub example: Example,
    pub note: &'static str,
}

impl CommandSpec {
    const fn new(
        name: &'static str,
        subject: Subject,
        audience: Audience,
        effect: Effect,
        about: &'static str,
        reply: Shape,
        example: Example,
    ) -> Self {
        Self {
            name,
            subject,
            audience,
            effect,
            about,
            reply,
            example,
            note: "",
        }
    }

    const fn note(mut self, note: &'static str) -> Self {
        self.note = note;
        self
    }
}

pub fn command(name: &str) -> Option<&'static CommandSpec> {
    commands::COMMANDS.iter().find(|c| c.name == name)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Method {
    Get,
    Post,
}

impl Method {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Get => "GET",
            Self::Post => "POST",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ParamKind {
    Text,
    Number,
    /// `1` liga; ausente não.
    Flag,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Param {
    pub name: &'static str,
    pub kind: ParamKind,
    pub required: bool,
    pub about: &'static str,
}

const fn required(name: &'static str, kind: ParamKind, about: &'static str) -> Param {
    Param {
        name,
        kind,
        required: true,
        about,
    }
}

const fn optional(name: &'static str, kind: ParamKind, about: &'static str) -> Param {
    Param {
        name,
        kind,
        required: false,
        about,
    }
}

pub enum Body {
    None,
    Text(&'static str),
    Bytes(&'static str),
    Json(&'static str, Shape),
}

/// Uma rota HTTP. O caminho casa inteiro, sem a query.
pub struct RouteSpec {
    pub method: Method,
    pub path: &'static str,
    /// Quem atende; `None` nas do terminal e no `/ui`, que o
    /// [`super::routes::route`] trata.
    pub feature: Option<super::routes::FeatureRoute>,
    pub subject: Subject,
    pub audience: Audience,
    pub effect: Effect,
    pub about: &'static str,
    pub params: &'static [Param],
    pub body: Body,
    /// `None` só no `/ui`, que vira canal em vez de responder.
    pub reply: Option<Shape>,
    /// A query (e, depois de uma linha em branco, o corpo) do exemplo.
    pub request: &'static str,
    pub response: &'static str,
    /// O comando do canal ao vivo que faz a mesma coisa.
    pub command: Option<&'static str>,
    /// O comando do `egeon` que usa a rota.
    pub cli: Option<&'static str>,
    /// O jeito antigo de chamar, que segue valendo: rota que muda algo era
    /// `GET` até a decisão 130.
    pub old: &'static [(Method, &'static str)],
    pub note: &'static str,
}

/// Um tópico do canal ao vivo.
pub struct TopicSpec {
    /// Com as partes que variam entre `<` e `>`.
    pub pattern: &'static str,
    pub subject: Subject,
    pub audience: Audience,
    pub about: &'static str,
    pub event: Shape,
    /// O evento de exemplo em `fixtures/protocol/events.json`.
    pub example: &'static str,
}

/// O tópico da tabela que casa com um nome de verdade
/// (`node/1a2b/front` → `node/<bancada>/<nó>`).
pub fn topic(name: &str) -> Option<&'static TopicSpec> {
    let parts: Vec<&str> = name.split('/').collect();
    topics::TOPICS.iter().find(|spec| {
        let pattern: Vec<&str> = spec.pattern.split('/').collect();
        pattern.len() == parts.len()
            && pattern
                .iter()
                .zip(&parts)
                .all(|(p, n)| p.starts_with('<') || p == n)
    })
}
