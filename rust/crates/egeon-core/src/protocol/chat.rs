//! O chat de uma bancada no `/ui` (decisão 29): o tópico `chat/<wb id>` e os
//! comandos do composer, dos passos e da bandeja de permissão.
//!
//! O evento do tópico é o `ChatUpdate` de `features::chat::view`
//! (`{topic, workbench, rev, ops}`), com o diff de blocos por id. Na
//! assinatura e em `rev` perdido vem um `reset`; `chat_snapshot` devolve o
//! retrato inteiro a quem preferir pedir.

use std::collections::BTreeMap;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::commons::ids::{NodeId, WorkbenchId};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatRef {
    pub workbench: WorkbenchId,
    /// A conversa de um nó (`chat/<wb>/<nó>`), em vez da bancada. O
    /// `chat_clear` limpa a bancada inteira e o ignora.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
}

/// "+ Nova fila" (ADR-088): cria o nó de fila já ligado a `agent` (o
/// participante em foco na UI); sem ele, ao primeiro agente; bancada sem
/// agente ganha a fila solta, como o `createQueue` do Swift. Resposta:
/// `{node}`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatNewQueue {
    pub workbench: WorkbenchId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub agent: Option<crate::commons::ids::NodeId>,
}

/// Abre ou fecha um passo, ou sobe o nível de uma capa: o `/chat?expand=` do
/// Swift.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatStep {
    pub workbench: WorkbenchId,
    /// O passo da conversa de um nó, como em [`ChatRef::node`].
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    pub block: String,
}

/// Traz para a janela do chat a mensagem `message_key` e as de depois dela: o
/// "Ver turno na conversa" do editor rola até um turno que já saiu da janela
/// carregada. Os blocos chegam pelo tópico antes da resposta.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatReveal {
    pub workbench: WorkbenchId,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    #[serde(alias = "messageKey")]
    pub message_key: String,
}

/// A mensagem de `message_key`, que espera o turno do agente acabar, entra no
/// turno em curso (decisão 122). O que se escreve no chat já entra sozinho.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatSendNow {
    pub workbench: WorkbenchId,
    #[serde(alias = "messageKey")]
    pub message_key: String,
}

/// O composer: `to` são os agentes que recebem, e `quote` cita uma mensagem
/// pelo `message_key`. `private` é o envio pelo chat privado do agente, fora da
/// Geral (decisão 63).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatSend {
    pub workbench: WorkbenchId,
    pub to: Vec<NodeId>,
    pub text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub quote: Option<String>,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub private: bool,
    /// Trechos de arquivo citados (decisão 94): o core lê as linhas do disco e
    /// põe um bloco por citação antes do texto.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub quotes: Vec<super::files::Quote>,
}

/// O menu do composer: o core acha o gatilho (`@` ou `/`) antes do cursor e
/// responde `{items:[{label,insert,detail?,kind}], range:[ini,fim]}`. O
/// `caret` conta em UTF-16, como o campo de texto da UI. `to` escolhe de qual
/// agente vem a lista de `/`; `search` é a busca dessa lista.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChatComplete {
    pub workbench: WorkbenchId,
    pub text: String,
    pub caret: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub to: Option<NodeId>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub search: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum PermissionChoice {
    Allow,
    Always,
    Deny,
}

/// Os botões da bandeja, como o `/permission/answer` do Swift: `answer`;
/// `choice` quando o pedido traz opções (a pergunta do agente); ou `answers`
/// quando o AskUserQuestion faz mais de uma pergunta (`{pergunta: [opções]}`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PermissionAnswer {
    pub workbench: WorkbenchId,
    pub request: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub answer: Option<PermissionChoice>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub choice: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub answers: Option<BTreeMap<String, Vec<String>>>,
}

/// O botão de voz do composer: `to` é o participante que ouve. `private`
/// (no soltar) é o envio pelo chat privado dele, como no `chat_send`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceTarget {
    pub workbench: WorkbenchId,
    pub to: NodeId,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub private: bool,
}

/// O andamento do botão de voz (`voice_hold`/`voice_release`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum VoiceState {
    /// Ligando o voice mode do CLI (`/voice hold`); `message` avisa que ele
    /// fica ligado nesse CLI fora do app também.
    Enabling,
    /// Segurando; o CLI ainda conta os Espaços.
    Warming,
    Recording,
    /// Soltou; esperando o texto no prompt.
    Transcribing,
    /// Transcrito e enviado com Enter: vem com `text`.
    Sent,
    /// Vem com `message`, pronta para mostrar.
    Error,
    /// Acabou sem gravar nem enviar; `message` às vezes diz por quê.
    Idle,
}

/// Um passo do botão de voz, sem o nó.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceEvent {
    pub state: VoiceState,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub message: Option<String>,
}

/// O corpo do `voice` no tópico `chat/<wb id>`: `{node, state, text?, message?}`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct VoiceNotice {
    pub node: NodeId,
    #[serde(flatten)]
    pub event: VoiceEvent,
}
