//! A árvore da bancada: listar uma pasta, achar arquivo pelo nome (⌘P) e
//! procurar no conteúdo (⌘⇧F), sempre sem o `.git` e sem o que o `.gitignore`
//! ignora.
//!
//! Síncrono: o ator chama de `spawn_blocking`.

use std::cmp::Reverse;
use std::path::Path;

use ignore::WalkBuilder;

use super::disk;
use super::model::{FilesError, MAX_BYTES};
use crate::protocol::files::{DirEntry, FoundFile, SearchMatch};

/// Teto de arquivos que o ⌘P e o ⌘⇧F percorrem: um repositório sem
/// `.gitignore` com um `node_modules` não pode segurar a resposta.
const MAX_WALK: usize = 50_000;
/// O corte do texto da linha achada.
const MAX_LINE_CHARS: usize = 240;

fn walker(dir: &Path, depth: Option<usize>) -> WalkBuilder {
    let mut builder = WalkBuilder::new(dir);
    builder
        .hidden(false)
        .require_git(false)
        .max_depth(depth)
        // Só o `.gitignore`: o `.ignore` e o global do usuário são dele, não
        // do repositório.
        .ignore(false)
        .git_global(false)
        .filter_entry(|e| e.file_name() != ".git");
    builder
}

/// Pastas primeiro, depois arquivos, cada grupo em ordem alfabética sem caixa.
pub fn list(root: &Path, dir: &str) -> Result<Vec<DirEntry>, FilesError> {
    let path = disk::resolve(root, dir)?;
    if !path.is_dir() {
        return Err(FilesError::Missing);
    }
    let mut entries: Vec<DirEntry> = walker(&path, Some(1))
        .build()
        .filter_map(Result::ok)
        .filter(|e| e.depth() == 1)
        .map(|e| DirEntry {
            name: e.file_name().to_string_lossy().into_owned(),
            dir: e.file_type().is_some_and(|t| t.is_dir()),
        })
        .collect();
    entries.sort_by(|a, b| {
        b.dir
            .cmp(&a.dir)
            .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
            .then_with(|| a.name.cmp(&b.name))
    });
    Ok(entries)
}

/// Os arquivos da bancada, relativos à raiz, com `/`.
pub fn files(root: &Path) -> Vec<String> {
    walker(root, None)
        .build()
        .filter_map(Result::ok)
        .filter(|e| e.file_type().is_some_and(|t| t.is_file()))
        .filter_map(|e| relative(root, e.path()))
        .take(MAX_WALK)
        .collect()
}

fn relative(root: &Path, path: &Path) -> Option<String> {
    let rel = path.strip_prefix(root).ok()?;
    let parts: Vec<String> = rel
        .components()
        .map(|c| c.as_os_str().to_string_lossy().into_owned())
        .collect();
    (!parts.is_empty()).then(|| parts.join("/"))
}

/// A busca difusa do ⌘P: as letras da busca na ordem, em qualquer lugar do
/// caminho. Vence quem casa no nome do arquivo, em sequência e no começo de
/// palavra. Busca vazia: `first` (mudanças pendentes e abas abertas) na
/// frente, depois o resto em ordem.
pub fn find(all: &[String], query: &str, first: &[String], limit: usize) -> Vec<FoundFile> {
    let query: Vec<char> = query
        .chars()
        .filter(|c| !c.is_whitespace())
        .flat_map(char::to_lowercase)
        .collect();
    if query.is_empty() {
        let mut out: Vec<String> = first.iter().filter(|p| all.contains(p)).cloned().collect();
        let mut rest: Vec<&String> = all.iter().filter(|p| !out.contains(p)).collect();
        rest.sort();
        out.extend(rest.into_iter().cloned());
        out.truncate(limit);
        return out
            .into_iter()
            .map(|path| FoundFile {
                path,
                hits: Vec::new(),
            })
            .collect();
    }
    let mut scored: Vec<(i64, &String, Vec<usize>)> = all
        .iter()
        .filter_map(|path| {
            let (score, hits) = fuzzy(path, &query)?;
            Some((score, path, hits))
        })
        .collect();
    scored.sort_by_key(|(score, path, _)| (Reverse(*score), path.len(), (*path).clone()));
    scored
        .into_iter()
        .take(limit)
        .map(|(_, path, hits)| FoundFile {
            path: path.clone(),
            hits,
        })
        .collect()
}

/// A pontuação e os índices (em caracteres) que casaram. Tenta primeiro só
/// no nome do arquivo; se não casa ali, no caminho inteiro, valendo menos.
fn fuzzy(path: &str, query: &[char]) -> Option<(i64, Vec<usize>)> {
    let chars: Vec<char> = path.chars().collect();
    let name_start = chars.iter().rposition(|c| *c == '/').map_or(0, |i| i + 1);
    if let Some((score, hits)) = subsequence(&chars, name_start, query) {
        return Some((score + 1000, hits));
    }
    subsequence(&chars, 0, query)
}

fn subsequence(chars: &[char], from: usize, query: &[char]) -> Option<(i64, Vec<usize>)> {
    let lower: Vec<char> = chars
        .iter()
        .map(|c| c.to_lowercase().next().unwrap_or(*c))
        .collect();
    let mut hits = Vec::with_capacity(query.len());
    let mut at = from;
    for q in query {
        let found = (at..lower.len()).find(|i| lower[*i] == *q)?;
        hits.push(found);
        at = found + 1;
    }
    let mut score: i64 = 0;
    for (n, hit) in hits.iter().enumerate() {
        let boundary = *hit == 0 || matches!(chars[hit - 1], '/' | '_' | '-' | '.' | ' ');
        let camel = *hit > 0 && chars[*hit].is_uppercase() && chars[hit - 1].is_lowercase();
        if boundary || camel {
            score += 10;
        }
        if n > 0 && hits[n - 1] + 1 == *hit {
            score += 15;
        }
    }
    score -= i64::try_from(hits.last().unwrap_or(&0) - hits[0]).unwrap_or(0);
    Some((score, hits))
}

/// A busca do ⌘⇧F. Pula binário e arquivo acima de 2 MiB. `truncated` quando
/// havia mais que `limit`.
pub fn search(
    root: &Path,
    query: &str,
    regex: bool,
    case_sensitive: bool,
    limit: usize,
) -> Result<(Vec<SearchMatch>, bool), FilesError> {
    let pattern = if regex {
        query.to_owned()
    } else {
        regex::escape(query)
    };
    let matcher = regex::RegexBuilder::new(&pattern)
        .case_insensitive(!case_sensitive)
        .build()
        .map_err(|e| FilesError::Pattern(e.to_string()))?;
    let mut out = Vec::new();
    if query.is_empty() {
        return Ok((out, false));
    }
    let mut paths = files(root);
    paths.sort();
    for rel in paths {
        let path = root.join(&rel);
        if std::fs::metadata(&path).map_or(true, |m| m.len() > MAX_BYTES) {
            continue;
        }
        let Ok(bytes) = std::fs::read(&path) else {
            continue;
        };
        if disk::is_binary(&bytes) {
            continue;
        }
        let Ok(text) = String::from_utf8(bytes) else {
            continue;
        };
        for (index, line) in text.split('\n').enumerate() {
            let line = line.strip_suffix('\r').unwrap_or(line);
            let Some(found) = matcher.find(line) else {
                continue;
            };
            if found.as_str().is_empty() {
                continue;
            }
            if out.len() == limit {
                return Ok((out, true));
            }
            out.push(SearchMatch {
                path: rel.clone(),
                line: index + 1,
                column: line[..found.start()].chars().count() + 1,
                text: line.chars().take(MAX_LINE_CHARS).collect(),
            });
        }
    }
    Ok((out, false))
}
