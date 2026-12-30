//! As respostas dos comandos do canal ao vivo que são só alguns campos. As
//! maiores moram com o assunto delas (`protocol/files.rs`, `org.rs`…). O `re`,
//! o `ok` e o `error` são do envelope ([`super::message::Reply`]).

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use super::message::TerminalInfo;

use super::org::{ComponentView, Lands, TemplatePlan, TemplateView, WorkspaceFolder};
use super::route_replies::{BenchRemoved, BenchWorktreeRow};
use crate::features::chat::blocks::ChatBlock;
use crate::features::chat::thread::{ParticipantInfo, QueueInfo};
use crate::features::processes::view::{Confirm, ProcessesView};

macro_rules! reply {
    ($(#[$doc:meta])* $name:ident { $($(#[$field_doc:meta])* $field:ident: $ty:ty),* $(,)? }) => {
        $(#[$doc])*
        #[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
        pub struct $name { $($(#[$field_doc])* pub $field: $ty),* }
    };
}
pub(crate) use reply;

reply!(
    /// Comando que só confirma.
    Confirmed {}
);
reply!(TextReply { text: String });
reply!(CopiedText { text: Option<String> });
reply!(LinkUnder { link: bool });
reply!(TerminalList { terminals: Vec<TerminalInfo> });
reply!(NodeRef { node: String });
reply!(MaybeNode {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    node: Option<String>,
});
reply!(NodeIds { nodes: Vec<String> });
reply!(BenchRef { workbench: String });
reply!(ProjectRefReply { project: String });
reply!(NameReply { name: String });
reply!(DraftRef { draft: String });
reply!(ItemRef {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    item: Option<String>,
});
reply!(WorkspaceRefReply {
    workspace: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    warning: Option<String>,
});
reply!(FolderList { folders: Vec<WorkspaceFolder> });
reply!(WorkspaceSaved {
    workspace: String,
    /// Os multi-projetos recusados.
    refused: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    warning: Option<String>,
});
reply!(ParentReply { parent: String });
reply!(ProjectCreated {
    path: String,
    created: bool
});
reply!(PlannedMove { lands: Lands });
reply!(Losses { losses: Vec<String> });
reply!(RemovalPlan { live: bool, worktrees: Vec<PlannedWorktree> });
reply!(PlannedWorktree {
    path: String,
    repo: String,
    branch: Option<String>,
    owners: Vec<String>,
    /// A outra bancada que também está nela: fica no disco.
    used_by: Option<String>,
});
reply!(AccessReply {
    /// `ok`, `missing` ou `denied`.
    access: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    message: Option<String>,
});
reply!(ComponentList { components: Vec<ComponentView> });
reply!(TemplateList { templates: Vec<TemplateView> });
reply!(TemplateName { template: String });
reply!(FormNames {
    name: String,
    node: String,
    component: String
});
reply!(FolderChoice {
    cwd: String,
    shown: String
});
reply!(ChatState {
    rev: u64,
    blocks: Vec<ChatBlock>,
    participants: Vec<ParticipantInfo>,
    queues: Vec<QueueInfo>,
    permissions: Vec<PermissionCard>,
});
reply!(
    /// Um pedido de permissão na bandeja do chat.
    PermissionCard {
        id: String,
        address: String,
        tool: String,
        summary: String,
        detail: String,
        /// O CLI aceita "permitir sempre".
        always: bool,
        questions: Vec<QuestionCard>,
        /// Desde quando espera, em segundos do Unix.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        opened_at: Option<u64>,
    }
);
reply!(QuestionCard {
    question: String,
    options: Vec<String>,
    /// O que o agente explicou de cada opção, na ordem delas; vazia se não
    /// explicou nenhuma.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    details: Vec<String>,
    multi_select: bool,
});
reply!(Completions {
    items: Vec<Completion>,
    /// Início e fim, em UTF-16, do que a sugestão troca.
    range: (usize, usize),
});
reply!(Completion {
    label: String,
    insert: String,
    detail: String,
    kind: String,
});

/// Com `dry_run`, só a pergunta; sem ele, a lista de processos que ficou.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
#[serde(untagged)]
pub enum ProcessesAnswer {
    List(ProcessesView),
    Ask(Confirm),
}

/// Com `dry_run`, o resumo; sem ele, o nome do template gravado.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
#[serde(untagged)]
pub enum TemplateAnswer {
    Plan(TemplatePlan),
    Saved(TemplateName),
}

reply!(BenchGone {
    workbench: String,
    removed: Vec<String>,
    sweeping: Vec<String>,
    kept: Vec<KeptByOther>,
    worktrees: Vec<BenchWorktreeRow>,
});
reply!(KeptByOther {
    path: String,
    used_by: String
});

impl BenchGone {
    /// O corpo do `/remove` com a bancada pelo id, como no resto do canal.
    pub fn new(workbench: String, body: BenchRemoved) -> Self {
        Self {
            workbench,
            removed: body.removed,
            sweeping: body.sweeping,
            kept: body
                .kept
                .into_iter()
                .map(|k| KeptByOther {
                    path: k.path,
                    used_by: k.used_by,
                })
                .collect(),
            worktrees: body.worktrees,
        }
    }
}
