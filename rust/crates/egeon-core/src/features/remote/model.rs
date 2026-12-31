//! Os aparelhos pareados, as chaves deste computador e o código do QR.

use std::time::{Duration, SystemTime};

use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::SigningKey;
use serde::{Deserialize, Serialize};

use crate::ports::relay::RelayAccount;

/// O relay que já vem no app. Falta o domínio (pergunta aberta da
/// especificação); até lá o build pode trazer um.
pub const DEFAULT_RELAY: &str = match option_env!("EGEON_RELAY_URL") {
    Some(url) => url,
    None => "",
};

pub const PAIRING_LASTS: Duration = Duration::from_secs(120);

/// O nome vem do celular e aparece na tela e no log.
const NAME_LIMIT: usize = 60;
const UNIT_LIMIT: usize = 64;

pub fn encode(bytes: &[u8]) -> String {
    URL_SAFE_NO_PAD.encode(bytes)
}

pub fn decode(text: &str) -> Option<Vec<u8>> {
    URL_SAFE_NO_PAD.decode(text).ok()
}

/// Um celular pareado.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Device {
    /// A chave Ed25519 com que ele se prova ao relay.
    pub id: String,
    /// A chave X25519 da conversa.
    pub noise: String,
    /// O nome que ele se dá.
    pub name: String,
    /// O nome que você deu a ele.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label: Option<String>,
    /// O que não muda quando ele esquece o computador e pareia de novo, com
    /// chaves novas. Só reconhece: quem dá acesso são as chaves.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unit: Option<String>,
    #[serde(rename = "pairedAt")]
    pub paired_at: u64,
    #[serde(rename = "lastSeen", default, skip_serializing_if = "Option::is_none")]
    pub last_seen: Option<u64>,
}

impl Device {
    pub fn shown(&self) -> &str {
        self.label.as_deref().unwrap_or(&self.name)
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Settings {
    #[serde(default)]
    pub enabled: bool,
    /// Vazio é o relay público.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub relay: String,
    #[serde(rename = "keepAwake", default)]
    pub keep_awake: bool,
    #[serde(default)]
    pub devices: Vec<Device>,
}

impl Settings {
    /// Outro pareamento deste mesmo celular.
    pub fn twin(&self, id: &str, unit: Option<&str>) -> Option<&Device> {
        let unit = unit?;
        self.devices
            .iter()
            .find(|d| d.id != id && d.unit.as_deref() == Some(unit))
    }

    pub fn relay(&self) -> &str {
        if self.relay.is_empty() {
            DEFAULT_RELAY
        } else {
            &self.relay
        }
    }
}

/// O que só o cofre guarda.
#[derive(Clone)]
pub struct Keys {
    pub sign: SigningKey,
    pub noise: [u8; 32],
    /// A chave de acesso de um relay fechado.
    pub access: Option<String>,
}

#[derive(Serialize, Deserialize)]
struct StoredKeys {
    sign: String,
    noise: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    access: Option<String>,
}

impl Keys {
    pub fn generate() -> Option<Self> {
        let mut sign = [0u8; 32];
        let mut noise = [0u8; 32];
        getrandom::fill(&mut sign).ok()?;
        getrandom::fill(&mut noise).ok()?;
        Some(Self {
            sign: SigningKey::from_bytes(&sign),
            noise,
            access: None,
        })
    }

    pub fn room(&self) -> String {
        encode(self.sign.verifying_key().as_bytes())
    }

    pub fn account(&self, address: &str) -> RelayAccount {
        RelayAccount {
            address: address.to_owned(),
            access: self.access.clone(),
            identity: self.sign.to_bytes(),
        }
    }

    pub fn to_bytes(&self) -> Vec<u8> {
        serde_json::to_vec(&StoredKeys {
            sign: encode(self.sign.as_bytes()),
            noise: encode(&self.noise),
            access: self.access.clone(),
        })
        .unwrap_or_default()
    }

    pub fn from_bytes(bytes: &[u8]) -> Option<Self> {
        let stored: StoredKeys = serde_json::from_slice(bytes).ok()?;
        Some(Self {
            sign: SigningKey::from_bytes(&decode(&stored.sign)?.try_into().ok()?),
            noise: decode(&stored.noise)?.try_into().ok()?,
            access: stored.access,
        })
    }
}

/// O segredo do QR: uso único, dois minutos.
#[derive(Clone, PartialEq, Eq)]
pub struct Pairing {
    pub secret: [u8; 32],
    pub expires: SystemTime,
}

impl Pairing {
    pub fn new(now: SystemTime) -> Option<Self> {
        let mut secret = [0u8; 32];
        getrandom::fill(&mut secret).ok()?;
        Some(Self {
            secret,
            expires: now + PAIRING_LASTS,
        })
    }

    pub fn link(&self, relay: &str, keys: &Keys, noise_public: &[u8], computer: &str) -> String {
        format!(
            "egeon://pair?v=1&r={}&h={}&k={}&s={}&n={}",
            escape(relay),
            keys.room(),
            encode(noise_public),
            encode(&self.secret),
            escape(computer)
        )
    }
}

fn escape(text: &str) -> String {
    crate::protocol::files::encode_segment(text)
}

/// O desenho do QR, uma linha de `0` e `1` por fileira.
pub fn qr_rows(text: &str) -> Vec<String> {
    use qrcodegen::{QrCode, QrCodeEcc};
    let Ok(code) = QrCode::encode_text(text, QrCodeEcc::Low) else {
        return Vec::new();
    };
    (0..code.size())
        .map(|y| {
            (0..code.size())
                .map(|x| if code.get_module(x, y) { '1' } else { '0' })
                .collect()
        })
        .collect()
}

/// `wss://` sempre; `ws://` só para um relay nesta máquina, de teste.
pub fn check_relay(url: &str) -> Result<String, String> {
    let url = url.trim().trim_end_matches('/');
    let host = |rest: &str| !rest.is_empty() && !rest.contains(char::is_whitespace);
    if url.strip_prefix("wss://").is_some_and(host) {
        return Ok(url.to_owned());
    }
    let local = url.strip_prefix("ws://").is_some_and(|rest| {
        let name = rest.split(['/', ':']).next().unwrap_or_default();
        name == "127.0.0.1" || name == "localhost"
    });
    if local {
        Ok(url.to_owned())
    } else {
        Err("o endereço do relay começa com wss://".to_owned())
    }
}

pub fn clean_name(name: &str) -> String {
    clean_label(name).unwrap_or_else(|| "Celular".to_owned())
}

/// `None` quando não sobra nome.
pub fn clean_label(name: &str) -> Option<String> {
    let name: String = name
        .trim()
        .chars()
        .filter(|c| !c.is_control())
        .take(NAME_LIMIT)
        .collect();
    Some(name.trim().to_owned()).filter(|n| !n.is_empty())
}

/// Um celular de antes não o manda, e um texto estranho não identifica ninguém.
pub fn clean_unit(unit: Option<String>) -> Option<String> {
    unit.filter(|u| (16..=UNIT_LIMIT).contains(&u.len()) && u.chars().all(|c| c.is_ascii_graphic()))
}
