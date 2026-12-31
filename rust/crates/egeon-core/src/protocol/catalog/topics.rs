//! Os tópicos do canal ao vivo.

use schemars::JsonSchema;
use serde::Serialize;

use super::Audience::{Internal, Public};
use super::Subject::{Agents, Benches, Files, Library, Screen, Skills, System, Talk};
use super::{TopicSpec, shape};
use crate::features::chat::view::BlockOp;
use crate::protocol::app::{AppEffect, AppState};
use crate::protocol::chat::VoiceNotice;
use crate::protocol::dictation::DictationState;
use crate::protocol::duo::DuosState;
use crate::protocol::files::{FileState, FilesState};
use crate::protocol::library::LibraryState;
use crate::protocol::limits::LimitsState;
use crate::protocol::node::{NodeDetail, NodeEffect, UsageState};
use crate::protocol::org::{NodesState, WorkspacesState};
use crate::protocol::remote::RemoteState;
use crate::protocol::replies::TerminalList;
use crate::protocol::screen::{Effect, Frame};
use crate::protocol::skills::SkillsState;
use crate::protocol::template::TemplateState;
use crate::protocol::voice_mode::VoiceMode;
use crate::protocol::voice_words::VoiceWordsState;

#[derive(Serialize, JsonSchema)]
pub struct VoiceModeEvent {
    /// a conversa aberta, ou null
    voice_mode: Option<VoiceMode>,
}

#[derive(Serialize, JsonSchema)]
pub struct VoiceWordsEvent {
    /// o dicionário inteiro
    voice_words: VoiceWordsState,
}

#[derive(Serialize, JsonSchema)]
pub struct DictationEvent {
    /// se há como ditar, e o ditado em curso
    dictation: DictationState,
}

/// O nó por dentro, ou um pedido à janela.
#[derive(Serialize, JsonSchema)]
#[serde(untagged)]
pub enum NodeEvent {
    State(Box<NodeDetail>),
    Effect(NodeEffect),
}

#[derive(Serialize, JsonSchema)]
#[serde(untagged)]
pub enum ChatEvent {
    /// As mudanças desde a anterior.
    Changes {
        /// Id da bancada.
        workbench: String,
        /// Número da mudança; pular um é ter perdido algo.
        rev: u64,
        /// As mudanças, na ordem.
        ops: Vec<BlockOp>,
    },
    Voice {
        voice: VoiceNotice,
    },
}

/// A tela, ou um pedido dela: sino, área de transferência.
#[derive(Serialize, JsonSchema)]
#[serde(untagged)]
pub enum ScreenEvent {
    Frame(Frame),
    Effect(Effect),
}

/// O estado do app, ou um pedido do core à janela.
#[derive(Serialize, JsonSchema)]
#[serde(untagged)]
pub enum AppEvent {
    State(AppState),
    Effect(AppEffect),
}

pub const TOPICS: &[TopicSpec] = &[
    TopicSpec {
        pattern: "workspaces",
        subject: Benches,
        audience: Public,
        about: "A árvore, as abas, o estado e o cronômetro de cada bancada.",
        event: shape::<WorkspacesState>,
        example: "workspaces",
    },
    TopicSpec {
        pattern: "workbench/<bancada>/nodes",
        subject: Agents,
        audience: Public,
        about: "Os agentes, terminais e ligações da bancada.",
        event: shape::<NodesState>,
        example: "nodes",
    },
    TopicSpec {
        pattern: "workbench/<bancada>/usage",
        subject: System,
        audience: Public,
        about: "O consumo da bancada.",
        event: shape::<UsageState>,
        example: "usage",
    },
    TopicSpec {
        pattern: "node/<bancada>/<nó>",
        subject: Agents,
        audience: Public,
        about: "Um nó por dentro: modelo, esforço, contexto, fila.",
        event: shape::<NodeEvent>,
        example: "node_agent",
    },
    TopicSpec {
        pattern: "chat/<bancada>",
        subject: Talk,
        audience: Public,
        about: "O chat da bancada, ao vivo.",
        event: shape::<ChatEvent>,
        example: "CHAT",
    },
    TopicSpec {
        pattern: "chat/<bancada>/<nó>",
        subject: Talk,
        audience: Public,
        about: "A conversa de um agente só.",
        event: shape::<ChatEvent>,
        example: "CHAT",
    },
    TopicSpec {
        pattern: "terminals",
        subject: Screen,
        audience: Public,
        about: "A lista de terminais.",
        event: shape::<TerminalList>,
        example: "terminals",
    },
    TopicSpec {
        pattern: "screen/<terminal>",
        subject: Screen,
        audience: Public,
        about: "A tela de um terminal, quadro a quadro.",
        event: shape::<ScreenEvent>,
        example: "screen_full",
    },
    TopicSpec {
        pattern: "limits",
        subject: System,
        audience: Public,
        about: "Quanto cada conta do Claude já usou das janelas de 5 horas e de 7 dias, ou quanto gastou, se não tem limite.",
        event: shape::<LimitsState>,
        example: "limits",
    },
    TopicSpec {
        pattern: "remote",
        subject: System,
        audience: Internal,
        about: "O acesso pelo celular: a conexão com o relay, os aparelhos e o pareamento.",
        event: shape::<RemoteState>,
        example: "remote",
    },
    TopicSpec {
        pattern: "voice_mode",
        subject: Talk,
        audience: Internal,
        about: "A conversa por voz aberta, ou null.",
        event: shape::<VoiceModeEvent>,
        example: "voice_mode_falando",
    },
    TopicSpec {
        pattern: "voice_words",
        subject: System,
        audience: Internal,
        about: "O dicionário de pronúncia da voz.",
        event: shape::<VoiceWordsEvent>,
        example: "voice_words",
    },
    TopicSpec {
        pattern: "duos",
        subject: Talk,
        audience: Public,
        about: "O Duo: a ficha, o que ele faz agora, as tarefas, a conversa e a memória.",
        event: shape::<DuosState>,
        example: "duos",
    },
    TopicSpec {
        pattern: "dictation",
        subject: Talk,
        audience: Internal,
        about: "O ditado em curso, e se há como ditar.",
        event: shape::<DictationEvent>,
        example: "dictation_gravando",
    },
    TopicSpec {
        pattern: "library",
        subject: Library,
        audience: Public,
        about: "Os componentes e templates salvos.",
        event: shape::<LibraryState>,
        example: "library",
    },
    TopicSpec {
        pattern: "skills/<bancada>",
        subject: Skills,
        audience: Public,
        about: "As skills e o que vale para cada agente.",
        event: shape::<SkillsState>,
        example: "skills",
    },
    TopicSpec {
        pattern: "files/<bancada>",
        subject: Files,
        audience: Public,
        about: "O git, a atividade nos arquivos e as abas do editor.",
        event: shape::<FilesState>,
        example: "files",
    },
    TopicSpec {
        pattern: "file/<bancada>/<caminho>",
        subject: Files,
        audience: Public,
        about: "Um arquivo aberto, com o texto.",
        event: shape::<FileState>,
        example: "file",
    },
    TopicSpec {
        pattern: "template/<rascunho>",
        subject: Library,
        audience: Internal,
        about: "Um template aberto para montar.",
        event: shape::<TemplateState>,
        example: "template",
    },
    TopicSpec {
        pattern: "app",
        subject: System,
        audience: Internal,
        about: "Atualização, limpeza de órfãos e pedidos do core à janela.",
        event: shape::<AppEvent>,
        example: "app_idle",
    },
];
