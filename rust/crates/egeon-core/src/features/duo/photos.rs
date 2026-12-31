//! As fotos que você manda ao Duo. Cada uma é copiada para a pasta dele — a
//! original costuma ser temporária — e vai ao modelo dentro da própria chamada:
//! ele não abre arquivo nenhum (D8).
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use std::fs;
use std::io::Read as _;
use std::path::{Path, PathBuf};

use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Value, json};

use crate::features::json_file::{PersistError, write_atomic};

pub const DIRECTORY: &str = "fotos";
/// Quantas cabem numa mensagem.
pub const AT_ONCE: usize = 10;
/// O Claude reduz a foto grande sozinho; acima disto não é foto de tela nem de
/// celular.
const MAX_MB: u64 = 20;
const MB: u64 = 1024 * 1024;
/// O que uma chamada leva, somadas as fotos.
const MAX_CALL_MB: u64 = 40;

#[derive(Debug, thiserror::Error)]
pub enum PhotoError {
    #[error("são no máximo {AT_ONCE} fotos por mensagem")]
    TooMany,
    #[error("não consegui abrir a foto {name}: {source}")]
    Read {
        name: String,
        #[source]
        source: std::io::Error,
    },
    #[error("{0} não é uma foto que ele consiga ver: mande PNG, JPG, GIF, WebP ou HEIC")]
    Format(String),
    #[error("{0} passa de {MAX_MB} MB")]
    TooBig(String),
    #[error(transparent)]
    Write(#[from] PersistError),
}

/// A extensão e o tipo, pelo começo do arquivo: o nome não diz a verdade.
fn kind(bytes: &[u8]) -> Option<(&'static str, &'static str)> {
    let brand = || {
        bytes
            .get(8..12)
            .filter(|_| bytes.get(4..8) == Some(b"ftyp"))
    };
    if bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
        Some(("png", "image/png"))
    } else if bytes.starts_with(b"\xff\xd8\xff") {
        Some(("jpg", "image/jpeg"))
    } else if bytes.starts_with(b"GIF8") {
        Some(("gif", "image/gif"))
    } else if bytes.starts_with(b"RIFF") && bytes.get(8..12) == Some(b"WEBP") {
        Some(("webp", "image/webp"))
    } else if matches!(
        brand(),
        Some(b"heic" | b"heix" | b"heim" | b"heis" | b"hevc" | b"mif1" | b"msf1")
    ) {
        Some(("heic", "image/heic"))
    } else {
        None
    }
}

/// Copia as fotos para `directory` e devolve o nome de cada uma. Uma que não
/// serve recusa todas: mandar só parte mudaria o que você quis dizer.
pub fn keep(directory: &Path, paths: &[String], now: u64) -> Result<Vec<String>, PhotoError> {
    if paths.len() > AT_ONCE {
        return Err(PhotoError::TooMany);
    }
    let read = |path: &String| -> Result<(&'static str, Vec<u8>), PhotoError> {
        let name = Path::new(path)
            .file_name()
            .map_or_else(|| path.clone(), |n| n.to_string_lossy().into_owned());
        let failed = |source| PhotoError::Read {
            name: name.clone(),
            source,
        };
        let mut bytes = Vec::new();
        // O teto vale na leitura: um arquivo que não acaba não enche a memória.
        fs::File::open(path)
            .map_err(failed)?
            .take(MAX_MB * MB + 1)
            .read_to_end(&mut bytes)
            .map_err(failed)?;
        if bytes.len() as u64 > MAX_MB * MB {
            return Err(PhotoError::TooBig(name));
        }
        let (extension, _) = kind(&bytes).ok_or(PhotoError::Format(name))?;
        Ok((extension, bytes))
    };
    let photos = paths.iter().map(read).collect::<Result<Vec<_>, _>>()?;
    let mut names = Vec::new();
    for (n, (extension, bytes)) in photos.into_iter().enumerate() {
        let name = format!("{now}-{}.{extension}", n + 1);
        write_atomic(&directory.join(&name), &bytes)?;
        names.push(name);
    }
    Ok(names)
}

/// A mensagem que leva o texto e as fotos, numa linha, como o CLI a lê com
/// `--input-format stream-json`. A foto que não abre vai dita no lugar dela.
pub fn message(context: &str, photos: &[PathBuf]) -> String {
    let text = |text: String| json!({"type": "text", "text": text});
    let mut content: Vec<Value> = Vec::new();
    let mut left = MAX_CALL_MB * MB;
    for (n, path) in photos.iter().enumerate() {
        let n = n + 1;
        let bytes = fs::read(path).unwrap_or_default();
        let size = bytes.len() as u64;
        match kind(&bytes) {
            Some((_, media)) if size <= left => {
                left -= size;
                content.push(text(format!("Foto {n}:")));
                content.push(json!({"type": "image", "source": {
                    "type": "base64", "media_type": media, "data": STANDARD.encode(&bytes)}}));
            }
            Some(_) => content.push(text(format!("Foto {n}: não coube nesta resposta."))),
            None => content.push(text(format!("Foto {n}: o arquivo não está mais aqui."))),
        }
    }
    content.push(text(context.to_owned()));
    let line = json!({"type": "user", "message": {"role": "user", "content": content}});
    format!("{line}\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    const PNG: &[u8] = b"\x89PNG\r\n\x1a\nresto";

    struct Folder(PathBuf);

    impl Folder {
        fn new(name: &str) -> Self {
            let dir =
                std::env::temp_dir().join(format!("egeon-fotos-{name}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            Folder(dir)
        }

        fn file(&self, name: &str, bytes: &[u8]) -> String {
            let path = self.0.join(name);
            fs::write(&path, bytes).unwrap();
            path.to_string_lossy().into_owned()
        }
    }

    impl Drop for Folder {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn guarda_a_copia_pelo_que_o_arquivo_e_e_nao_pelo_nome() {
        let folder = Folder::new("guarda");
        let paths = [
            folder.file("print.jpg", PNG),
            folder.file("IMG_1.HEIC", b"\0\0\0\x18ftypheicresto"),
        ];
        let kept = folder.0.join(DIRECTORY);
        let names = keep(&kept, &paths, 7).unwrap();
        assert_eq!(names, ["7-1.png", "7-2.heic"]);
        fs::remove_file(&paths[0]).unwrap();
        assert_eq!(fs::read(kept.join("7-1.png")).unwrap(), PNG);
    }

    #[test]
    fn o_que_nao_e_foto_recusa_a_mensagem_inteira() {
        let folder = Folder::new("recusa");
        let kept = folder.0.join(DIRECTORY);
        let (photo, text) = (folder.file("a.png", PNG), folder.file("b.png", b"segredo"));
        let why = keep(&kept, &[photo.clone(), text], 1).unwrap_err();
        assert!(why.to_string().starts_with("b.png não é uma foto"), "{why}");
        assert!(!kept.exists());
        let gone = folder.0.join("sumiu.png").to_string_lossy().into_owned();
        assert!(matches!(
            keep(&kept, &[gone], 1),
            Err(PhotoError::Read { .. })
        ));
        assert!(matches!(
            keep(&kept, &vec![photo; AT_ONCE + 1], 1),
            Err(PhotoError::TooMany)
        ));
    }

    #[test]
    fn a_mensagem_leva_as_fotos_numeradas_e_o_texto_no_fim() {
        let folder = Folder::new("mensagem");
        let photo = PathBuf::from(folder.file("a.png", PNG));
        let line = message("olha a foto 1", &[photo, folder.0.join("sumiu.png")]);
        assert!(line.ends_with("}\n") && line.trim_end().lines().count() == 1);
        let value: Value = serde_json::from_str(&line).unwrap();
        let content = value["message"]["content"].as_array().unwrap();
        assert_eq!(content[0]["text"], "Foto 1:");
        assert_eq!(content[1]["source"]["media_type"], "image/png");
        assert_eq!(content[1]["source"]["data"], STANDARD.encode(PNG));
        assert_eq!(content[2]["text"], "Foto 2: o arquivo não está mais aqui.");
        assert_eq!(content[3]["text"], "olha a foto 1");
    }
}
