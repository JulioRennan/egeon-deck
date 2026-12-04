//! As imagens que só existem dentro do transcript: o Claude as grava em base64,
//! e o arquivo que você colou costuma ser temporário. Cada uma vira um arquivo
//! em `<home>/cache/chat-images/<sha256>.<ext>` — o mesmo conteúdo, um arquivo
//! só —, que é o que a UI abre. Roda nos jobs de disco, nunca no ator.
//!
//! A data do arquivo é a do último uso: gravar de novo ou ler o histórico que o
//! cita a renova, e o arranque apaga o que passou de [`KEEP`].

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};

use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use serde_json::Value;
use sha2::{Digest, Sha256};

use crate::features::json_file::write_atomic;

/// O Claude reduz a imagem antes de gravar (a API aceita 5 MB); o dobro é
/// folga, e acima disso não é uma captura de tela.
pub const MAX_IMAGE_BYTES: usize = 10 * 1024 * 1024;

/// Quanto uma imagem sem uso fica no cache. Varrida, a bolha volta à pastilha.
pub const KEEP: Duration = Duration::from_secs(30 * 24 * 60 * 60);

#[derive(Debug, thiserror::Error)]
pub enum ImageError {
    #[error("imagem de mais de {MAX_IMAGE_BYTES} bytes")]
    TooBig,
    #[error("formato de imagem desconhecido: {0}")]
    Format(String),
    #[error("base64 inválido: {0}")]
    Base64(#[from] base64::DecodeError),
    #[error(transparent)]
    Write(#[from] crate::features::json_file::PersistError),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImageCache {
    dir: PathBuf,
}

impl ImageCache {
    pub fn new(dir: PathBuf) -> ImageCache {
        ImageCache { dir }
    }

    /// O arquivo de um bloco `image` do transcript. Só a fonte `base64`: bloco
    /// que aponta para arquivo ou URL não é seguido.
    pub fn store(&self, block: &Value, now: SystemTime) -> Result<PathBuf, ImageError> {
        let source = block.get("source");
        let field = |key| source.and_then(|s| s.get(key)).and_then(Value::as_str);
        if field("type") != Some("base64") {
            return Err(ImageError::Format("fonte que não é base64".to_owned()));
        }
        let media = field("media_type").unwrap_or_default();
        let extension = match media {
            "image/png" => "png",
            "image/jpeg" => "jpg",
            "image/gif" => "gif",
            "image/webp" => "webp",
            other => return Err(ImageError::Format(other.to_owned())),
        };
        let data = field("data").unwrap_or_default();
        // Antes de decodificar: o teto existe também para não alocar à toa.
        if data.len() / 4 * 3 > MAX_IMAGE_BYTES + 2 {
            return Err(ImageError::TooBig);
        }
        let bytes = STANDARD.decode(data)?;
        if bytes.len() > MAX_IMAGE_BYTES {
            return Err(ImageError::TooBig);
        }
        let name: String = Sha256::digest(&bytes)
            .iter()
            .map(|byte| format!("{byte:02x}"))
            .collect();
        let path = self.dir.join(format!("{name}.{extension}"));
        if fs::metadata(&path).map_or(true, |m| m.len() != bytes.len() as u64) {
            write_atomic(&path, &bytes)?;
        } else {
            self.touch(&path, now);
        }
        Ok(path)
    }

    /// Marca o uso de um arquivo do cache. Caminho de fora dele — o histórico é
    /// editável à mão — não é tocado.
    pub fn touch(&self, path: &Path, now: SystemTime) {
        if path.parent() != Some(self.dir.as_path()) {
            return;
        }
        // Varrido ou sem permissão: não há o que renovar.
        let _ = fs::File::options()
            .write(true)
            .open(path)
            .and_then(|file| file.set_modified(now));
    }

    /// Apaga o que não é usado há mais de [`KEEP`]; devolve quantos saíram.
    /// Só arquivo comum direto na pasta: link e subpasta não são do cache.
    pub fn sweep(&self, now: SystemTime) -> usize {
        let Ok(entries) = fs::read_dir(&self.dir) else {
            return 0;
        };
        entries
            .flatten()
            .filter(|entry| {
                entry.metadata().is_ok_and(|meta| {
                    meta.is_file()
                        && meta.modified().is_ok_and(|used| {
                            now.duration_since(used).is_ok_and(|idle| idle > KEEP)
                        })
                })
            })
            .filter(|entry| fs::remove_file(entry.path()).is_ok())
            .count()
    }
}
