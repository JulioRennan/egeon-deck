//! O acesso remoto (decisão 138), do lado da janela: o tópico `remote` e os
//! comandos dele. Tudo interno: um celular não gerencia os aparelhos.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Como está a conexão com o relay.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum RemoteLink {
    /// O acesso remoto está desligado.
    #[default]
    Off,
    /// Abrindo a primeira conexão.
    Connecting,
    /// Conectado ao relay.
    Online,
    /// Caiu e está tentando de novo.
    Reconnecting,
    /// Não dá para ligar; o motivo está em `problem`.
    Failed,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteDevice {
    pub id: String,
    /// O nome que você deu ou, sem ele, o que o aparelho se dá.
    pub name: String,
    /// Em segundos desde 1970, como `last_seen`.
    pub paired_at: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_seen: Option<u64>,
    /// Está conectado agora.
    pub online: bool,
}

/// O código na tela, ou o aparelho que o usou e espera a sua confirmação.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemotePairing {
    /// O desenho do QR, uma linha de `0` e `1` por fileira.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub qr: Vec<String>,
    /// O mesmo código em texto, para colar no celular.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub link: String,
    /// Quando o código vence, em segundos desde 1970.
    pub expires_at: u64,
    /// O nome do aparelho que pede para entrar.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub asking: Option<String>,
    /// Ele já está pareado, com este nome: aceitar troca a conexão antiga pela
    /// nova.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub replaces: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteState {
    /// O acesso remoto está ligado.
    pub enabled: bool,
    /// Como está a conexão com o relay.
    pub link: RemoteLink,
    /// Por que não está conectado.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// O endereço em uso; vazio quando não há nenhum.
    pub relay: String,
    /// O endereço que vem no app, para o "Voltar ao padrão".
    pub default_relay: String,
    /// O computador não dorme enquanto o acesso remoto estiver ligado.
    pub keep_awake: bool,
    /// Os celulares pareados.
    pub devices: Vec<RemoteDevice>,
    /// O pareamento em curso.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub pairing: Option<RemotePairing>,
}

/// Muda só o que vier.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteSet {
    /// Liga ou desliga o acesso remoto.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub enabled: Option<bool>,
    /// Vazio volta ao padrão.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub relay: Option<String>,
    /// A chave de um relay fechado; vazia tira.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub access_key: Option<String>,
    /// Impede o computador de dormir enquanto o acesso remoto estiver ligado.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub keep_awake: Option<bool>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteTest {
    /// O endereço a testar; vazio é o padrão.
    pub relay: String,
    /// A chave de um relay fechado; sem ela, vale a que já está guardada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub access_key: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemotePair {
    /// Mostra um código novo, ou o tira da tela.
    pub on: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteConfirm {
    pub accept: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteDeviceRef {
    /// O `id` do aparelho, como vem no tópico `remote`.
    pub device: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RemoteRename {
    /// O `id` do aparelho, como vem no tópico `remote`.
    pub device: String,
    /// Vazio volta ao nome que o aparelho se dá.
    pub name: String,
}
