//! O Noise entre o celular e o computador, com o `snow`.
//!
//! `IKpsk2` no pareamento: o celular já leu a chave do computador no QR, e o
//! segredo do QR entra como chave pré-compartilhada. `KK` nas sessões: as duas
//! pontas já se conhecem. Nenhum dos dois leva dado nas mensagens do aperto de
//! mão, que um atacante pode repetir; quem prova estar vivo é a primeira
//! mensagem cifrada depois dele.

use snow::{Builder, HandshakeState, StatelessTransportState, params::NoiseParams};

pub const PAIR: &str = "Noise_IKpsk2_25519_ChaChaPoly_BLAKE2s";
pub const SESSION: &str = "Noise_KK_25519_ChaChaPoly_BLAKE2s";

/// O teto de uma mensagem do Noise.
pub const MAX_MESSAGE: usize = 65_535;
/// O que cabe de texto numa mensagem: 16 bytes são da autenticação.
pub const MAX_PLAIN: usize = MAX_MESSAGE - 16;

#[derive(Debug, thiserror::Error)]
pub enum NoiseError {
    #[error("a cifra recusou: {0}")]
    Snow(#[from] snow::Error),
    #[error("as mensagens acabaram; reconecte")]
    Exhausted,
}

/// Prende a conversa à sala e ao aparelho com que o relay fez a emenda: um
/// relay que troque as pontas não completa o aperto de mão.
pub fn prologue(room: &str, device: &str) -> Vec<u8> {
    format!("egeon-remote/1\n{room}\n{device}").into_bytes()
}

pub enum Peer<'a> {
    /// A chave que o celular mostrar; o segredo do QR é que o autoriza.
    Pairing {
        secret: &'a [u8; 32],
    },
    Known {
        noise: &'a [u8],
    },
}

pub fn responder(
    private: &[u8; 32],
    peer: &Peer<'_>,
    prologue: &[u8],
) -> Result<HandshakeState, NoiseError> {
    let name = match peer {
        Peer::Pairing { .. } => PAIR,
        Peer::Known { .. } => SESSION,
    };
    let params: NoiseParams = name.parse()?;
    let builder = Builder::new(params)
        .local_private_key(private)?
        .prologue(prologue)?;
    let builder = match peer {
        Peer::Pairing { secret } => builder.psk(2, secret)?,
        Peer::Known { noise } => builder.remote_public_key(noise)?,
    };
    Ok(builder.build_responder()?)
}

/// A chave pública X25519 de uma privada.
pub fn public_of(private: &[u8; 32]) -> Result<Vec<u8>, NoiseError> {
    use snow::params::DHChoice;
    use snow::resolvers::{CryptoResolver, DefaultResolver};
    let mut dh = DefaultResolver
        .resolve_dh(&DHChoice::Curve25519)
        .ok_or(snow::Error::Dh)?;
    dh.set(private);
    Ok(dh.pubkey().to_vec())
}

/// Uma direção da conversa. O WebSocket entrega na ordem e sem perda; mensagem
/// repetida, trocada ou tirada pelo relay não abre, e a conexão cai.
pub struct Cipher {
    state: std::sync::Arc<StatelessTransportState>,
    nonce: u64,
}

pub fn split(handshake: HandshakeState) -> Result<(Cipher, Cipher), NoiseError> {
    let state = std::sync::Arc::new(handshake.into_stateless_transport_mode()?);
    let half = |state| Cipher { state, nonce: 0 };
    Ok((half(state.clone()), half(state)))
}

impl Cipher {
    fn step(&mut self) -> Result<u64, NoiseError> {
        let nonce = self.nonce;
        // O último valor é reservado pelo Noise.
        if nonce >= u64::MAX - 1 {
            return Err(NoiseError::Exhausted);
        }
        self.nonce += 1;
        Ok(nonce)
    }

    pub fn seal(&mut self, plain: &[u8]) -> Result<Vec<u8>, NoiseError> {
        let nonce = self.step()?;
        let mut out = vec![0; plain.len() + 16];
        let size = self.state.write_message(nonce, plain, &mut out)?;
        out.truncate(size);
        Ok(out)
    }

    pub fn open(&mut self, sealed: &[u8]) -> Result<Vec<u8>, NoiseError> {
        let nonce = self.step()?;
        let mut out = vec![0; sealed.len()];
        let size = self.state.read_message(nonce, sealed, &mut out)?;
        out.truncate(size);
        Ok(out)
    }
}
