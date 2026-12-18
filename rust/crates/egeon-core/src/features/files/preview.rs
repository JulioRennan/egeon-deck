//! O `egeon preview` (decisão 100): do que o agente passou para a aba que o
//! grupo de editores abre.

use std::fs;
use std::path::{Component, Path, PathBuf};

use super::disk;
use super::model::{FilesError, Tab};

/// Os erros na voz de quem chamou: o agente lê e corrige a chamada.
#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum PreviewError {
    #[error("o egeon preview só abre de dentro de um terminal de bancada")]
    NoBench,
    #[error("passe um arquivo da bancada ou uma URL http(s)://")]
    Empty,
    #[error("{0} não é uma URL que a prévia abra")]
    BadUrl(String),
    #[error("{0} está fora da pasta da bancada ({1})")]
    Outside(String, String),
    #[error("{0} não existe")]
    Missing(String),
    #[error("{0} é uma pasta: passe um arquivo")]
    Folder(String),
}

impl PreviewError {
    pub fn status(&self) -> u16 {
        match self {
            Self::NoBench => 403,
            Self::Missing(_) => 404,
            _ => 400,
        }
    }
}

/// A aba de `target`: a URL http(s) como veio; o arquivo, relativo a `cwd`
/// (ou à raiz, sem `cwd`) ou absoluto, vira o caminho relativo à raiz — na
/// prévia quando é markdown ou HTML, como a UI abre esses arquivos.
pub fn tab_of(root: &Path, cwd: Option<&Path>, target: &str) -> Result<String, PreviewError> {
    let target = target.trim_matches(['\r', '\n']);
    if target.trim().is_empty() {
        return Err(PreviewError::Empty);
    }
    // Outro esquema (`ftp://`, `file://`) é URL que a prévia não abre, não
    // um caminho.
    if target.contains("://") {
        return match Tab::of(target) {
            Some(Tab::Web(_)) => Ok(target.to_owned()),
            _ => Err(PreviewError::BadUrl(target.to_owned())),
        };
    }
    let outside = || PreviewError::Outside(target.to_owned(), root.display().to_string());
    let given = Path::new(target);
    let full = if given.is_absolute() {
        given.to_path_buf()
    } else {
        cwd.unwrap_or(root).join(given)
    };
    let rel = relative(root, &full).ok_or_else(outside)?;
    let on_disk = match disk::resolve(root, &rel) {
        Ok(path) => path,
        Err(FilesError::Outside) => return Err(outside()),
        Err(_) => return Err(PreviewError::Missing(target.to_owned())),
    };
    match fs::metadata(&on_disk) {
        Ok(meta) if meta.is_dir() => Err(PreviewError::Folder(target.to_owned())),
        Ok(_) => Ok(if previews(&rel) {
            format!("preview:{rel}")
        } else {
            rel
        }),
        Err(_) => Err(PreviewError::Missing(target.to_owned())),
    }
}

/// O que a UI abre direto na prévia, e não no texto: markdown e HTML.
fn previews(rel: &str) -> bool {
    let lower = rel.to_ascii_lowercase();
    [".md", ".markdown", ".mdx", ".html", ".htm"]
        .iter()
        .any(|ext| lower.ends_with(ext))
}

/// `full` relativo à raiz, com `/`. O `..` de quem chama de uma subpasta vale;
/// o que sai da raiz não. A pasta atual do shell pode vir pelo caminho real
/// (`/private/tmp` no lugar de `/tmp`) e a raiz não: sem casar letra a letra,
/// os dois se comparam pelo destino real.
fn relative(root: &Path, full: &Path) -> Option<String> {
    let full = lexical(full);
    let root_lex = lexical(root);
    let inside = match full.strip_prefix(&root_lex) {
        Ok(inside) => inside.to_path_buf(),
        Err(_) => {
            let real_root = fs::canonicalize(root).ok()?;
            real(&full)?.strip_prefix(real_root).ok()?.to_path_buf()
        }
    };
    let parts: Vec<String> = inside
        .components()
        .map(|c| match c {
            Component::Normal(name) => Some(name.to_string_lossy().into_owned()),
            _ => None,
        })
        .collect::<Option<_>>()?;
    (!parts.is_empty()).then(|| parts.join("/"))
}

/// Sem `.` nem `..`, sem tocar no disco.
fn lexical(path: &Path) -> PathBuf {
    let mut out = PathBuf::new();
    for part in path.components() {
        match part {
            Component::CurDir => {}
            Component::ParentDir => {
                out.pop();
            }
            other => out.push(other),
        }
    }
    out
}

/// O destino real do ancestral mais fundo que existe, com o resto em cima.
fn real(path: &Path) -> Option<PathBuf> {
    let existing = path.ancestors().find(|p| p.exists())?;
    let rest = path.strip_prefix(existing).ok()?;
    Some(fs::canonicalize(existing).ok()?.join(rest))
}
