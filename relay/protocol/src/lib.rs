//! O que o relay fala com o computador e com o celular (decisão 138).
//!
//! - `/v1/host/<sala>`: o computador. Prova a chave, manda o [`Roster`] e fica
//!   de plantão; cada celular que chega vira um [`Notice::Visit`].
//! - `/v1/visit/<sala>`: o celular. Prova a chave dele, que tem de estar na
//!   lista, ou traz o tíquete do pareamento.
//! - `/v1/answer/<visita>`: o computador atende aquela visita. Dali em diante
//!   o relay só repassa mensagens binárias entre as duas pontas.
//!
//! A sala é a chave pública Ed25519 do computador em base64url. Tudo depois do
//! encontro é Noise entre as pontas: o relay não tem chave nenhuma.

use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::{Signature, Signer, SigningKey, VerifyingKey};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

/// O teto de uma mensagem do Noise; nada mais trafega em binário.
pub const MAX_MESSAGE: usize = 65_535;

/// Aparelhos na lista de um computador: folga sobre os que conectam juntos.
pub const MAX_ROSTER: usize = 64;

/// O cabeçalho com a chave de acesso de um relay fechado.
pub const ACCESS_HEADER: &str = "x-egeon-key";

/// Por que o relay fechou a conexão.
pub mod close {
    /// A assinatura não confere, ou o aparelho não está autorizado.
    pub const REFUSED: u16 = 4401;
    /// O computador não está ligado ao relay, ou não atendeu.
    pub const HOST_AWAY: u16 = 4404;
    /// O computador já tem o máximo de aparelhos conectados.
    pub const TOO_MANY_DEVICES: u16 = 4429;
    /// O tráfego do dia deste computador acabou.
    pub const DAILY_TRAFFIC: u16 = 4430;
    /// O relay chegou ao teto dele, de conexões ou do mês.
    pub const RELAY_FULL: u16 = 4431;
    /// Tentativas de pareamento demais deste endereço.
    pub const TOO_MANY_PAIRINGS: u16 = 4432;
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Challenge {
    pub challenge: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Proof {
    /// A chave pública de quem assina; a do computador já é a sala.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub device: Option<String>,
    pub signature: String,
    /// Só no pareamento.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ticket: Option<String>,
}

/// Quem pode falar com este computador. Vale o último mandado.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Roster {
    pub devices: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ticket: Option<String>,
}

/// O que chega ao computador de plantão.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Notice {
    /// A prova valeu: a sala está aberta.
    Ready,
    /// Um celular espera em `/v1/answer/<id>`.
    Visit {
        id: String,
        device: String,
        pairing: bool,
    },
}

pub fn encode(bytes: &[u8]) -> String {
    URL_SAFE_NO_PAD.encode(bytes)
}

pub fn decode(text: &str) -> Option<Vec<u8>> {
    URL_SAFE_NO_PAD.decode(text).ok()
}

pub fn public_of(key: &SigningKey) -> String {
    encode(key.verifying_key().as_bytes())
}

/// O tíquete sai do segredo do QR por uma via só: o relay confere o tíquete e
/// não chega ao segredo, que é o que protege o pareamento.
pub fn ticket_of(secret: &[u8]) -> String {
    let mut hash = Sha256::new();
    hash.update(b"egeon-relay/1 ticket\n");
    hash.update(secret);
    encode(&hash.finalize())
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Role {
    Host,
    Visit,
}

/// O papel e a sala entram na assinatura para que ela não sirva em outro lugar.
fn statement(role: Role, room: &str, challenge: &str) -> Vec<u8> {
    let role = match role {
        Role::Host => "host",
        Role::Visit => "visit",
    };
    format!("egeon-relay/1 {role}\n{room}\n{challenge}").into_bytes()
}

pub fn prove(key: &SigningKey, role: Role, room: &str, challenge: &str) -> String {
    encode(&key.sign(&statement(role, room, challenge)).to_bytes())
}

pub fn proves(signer: &str, role: Role, room: &str, challenge: &str, signature: &str) -> bool {
    let signature = decode(signature).and_then(|b| Signature::from_slice(&b).ok());
    match (public_key(signer), signature) {
        (Some(key), Some(signature)) => key
            .verify_strict(&statement(role, room, challenge), &signature)
            .is_ok(),
        _ => false,
    }
}

fn public_key(text: &str) -> Option<VerifyingKey> {
    let bytes = <[u8; 32]>::try_from(decode(text)?).ok()?;
    VerifyingKey::from_bytes(&bytes).ok()
}

pub fn is_public_key(text: &str) -> bool {
    public_key(text).is_some()
}

#[cfg(test)]
mod tests {
    #![allow(clippy::unwrap_used)]
    use super::*;

    /// Quem escreve outro cliente ou outro relay confere a conta por aqui; o
    /// app do celular, em Dart, faz isso. Regrava com `EGEON_UPDATE_FIXTURES=1`.
    #[test]
    fn os_vetores_batem() {
        let identity = SigningKey::from_bytes(&[9; 32]);
        let room = public_of(&SigningKey::from_bytes(&[8; 32]));
        let secret = [7u8; 32];
        let vectors = serde_json::json!({
            "identity": encode(&[9; 32]),
            "device": public_of(&identity),
            "room": room,
            "challenge": "desafio",
            "signature_visit": prove(&identity, Role::Visit, &room, "desafio"),
            "signature_host": prove(&identity, Role::Host, &room, "desafio"),
            "secret": encode(&secret),
            "ticket": ticket_of(&secret),
        });
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/fixtures/vectors.json");
        let text = serde_json::to_string_pretty(&vectors).unwrap() + "\n";
        if std::env::var_os("EGEON_UPDATE_FIXTURES").is_some() {
            std::fs::write(path, &text).unwrap();
        }
        assert_eq!(std::fs::read_to_string(path).unwrap(), text);
    }
}
