//! Ler e gravar um arquivo da bancada: o caminho relativo preso à raiz, o
//! texto até 2 MiB, o binário reconhecido e a gravação que confere a versão.
//!
//! Síncrono: o ator chama de `spawn_blocking`.

use std::fs;
use std::io::Read;
use std::path::{Component, Path, PathBuf};

use super::model::{BINARY_PROBE, FilesError, MAX_BYTES, version_of};

/// O caminho de `rel` dentro de `root`. `""` é a própria raiz. `..`, caminho
/// absoluto fora dela e link que sai dela são recusados.
pub fn resolve(root: &Path, rel: &str) -> Result<PathBuf, FilesError> {
    let given = Path::new(rel);
    let rel = if given.is_absolute() {
        given.strip_prefix(root).map_err(|_| FilesError::Outside)?
    } else {
        given
    };
    let mut out = root.to_path_buf();
    for part in rel.components() {
        match part {
            Component::Normal(name) => out.push(name),
            Component::CurDir => {}
            _ => return Err(FilesError::Outside),
        }
    }
    // Um link dentro da raiz pode apontar para fora: confere o destino real
    // do que já existe (ou da pasta, para o arquivo que vai nascer).
    let real_root = fs::canonicalize(root).unwrap_or_else(|_| root.to_path_buf());
    let probe = if out.exists() {
        Some(out.clone())
    } else {
        out.parent().filter(|p| p.exists()).map(Path::to_path_buf)
    };
    if let Some(real) = probe.and_then(|p| fs::canonicalize(p).ok())
        && !real.starts_with(&real_root)
    {
        return Err(FilesError::Outside);
    }
    Ok(out)
}

/// O arquivo como o tópico `file/…` o mostra.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct FileRead {
    pub exists: bool,
    pub binary: bool,
    pub too_large: bool,
    pub text: Option<String>,
    pub version: Option<String>,
}

impl FileRead {
    /// O texto, ou o erro que diz por que não há.
    pub fn text_or_error(&self) -> Result<&str, FilesError> {
        if !self.exists {
            return Err(FilesError::Missing);
        }
        if self.too_large {
            return Err(FilesError::TooLarge);
        }
        if self.binary {
            return Err(FilesError::Binary);
        }
        self.text.as_deref().ok_or(FilesError::Missing)
    }
}

/// A versão do que está no disco agora; `None` se não existe (ou é pasta).
pub fn stat(path: &Path) -> Option<String> {
    let meta = fs::metadata(path).ok().filter(|m| m.is_file())?;
    Some(version_of(meta.modified().ok()?, meta.len()))
}

pub fn read(path: &Path) -> FileRead {
    let Some(meta) = fs::metadata(path).ok().filter(|m| m.is_file()) else {
        return FileRead::default();
    };
    let version = meta.modified().ok().map(|m| version_of(m, meta.len()));
    let mut out = FileRead {
        exists: true,
        version,
        ..FileRead::default()
    };
    if meta.len() > MAX_BYTES {
        out.too_large = true;
        return out;
    }
    let mut bytes = Vec::with_capacity(meta.len() as usize);
    // O teto também na leitura: o arquivo pode crescer entre o `stat` e aqui.
    let read = fs::File::open(path).and_then(|f| f.take(MAX_BYTES + 1).read_to_end(&mut bytes));
    if read.is_err() {
        return FileRead::default();
    }
    if bytes.len() as u64 > MAX_BYTES {
        out.too_large = true;
        return out;
    }
    if is_binary(&bytes) {
        out.binary = true;
        return out;
    }
    match String::from_utf8(bytes) {
        Ok(text) => out.text = Some(text),
        // Sem UTF-8 não há como desenhar nem gravar de volta sem estragar.
        Err(_) => out.binary = true,
    }
    out
}

pub fn is_binary(bytes: &[u8]) -> bool {
    memchr::memchr(0, &bytes[..bytes.len().min(BINARY_PROBE)]).is_some()
}

/// Grava `text` se o disco ainda está na versão `expected` (ou com `force`),
/// e devolve a versão nova.
pub fn write(path: &Path, text: &str, expected: &str, force: bool) -> Result<String, FilesError> {
    let shown = path.display().to_string();
    if !force {
        match stat(path) {
            None => return Err(FilesError::Missing),
            Some(now) if now != expected => return Err(FilesError::Conflict),
            Some(_) => {}
        }
    }
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| FilesError::Write(shown.clone(), e.to_string()))?;
    }
    fs::write(path, text).map_err(|e| FilesError::Write(shown.clone(), e.to_string()))?;
    stat(path).ok_or_else(|| FilesError::Write(shown, "sumiu depois de gravar".into()))
}

/// As linhas `from..=to` (1-based) de `text`, sem o `\r` do fim.
pub fn lines_of(text: &str, from: usize, to: usize) -> Vec<&str> {
    let from = from.max(1);
    text.split('\n')
        .skip(from - 1)
        .take(to.saturating_sub(from) + 1)
        .map(|l| l.strip_suffix('\r').unwrap_or(l))
        .collect()
}
