//! Número de versão comparável: `v1.10.0` é maior que `1.9.2`, o que comparar
//! como texto erraria, e `2.0.0-alpha.10` é maior que `2.0.0-alpha.9` e menor
//! que `2.0.0` (a ordem do SemVer).

use std::cmp::Ordering;

#[derive(Debug, Clone)]
pub struct AppVersion {
    parts: Vec<i64>,
    /// Os pedaços depois do `-` (`alpha`, `3`); vazio na estável.
    pre: Vec<Ident>,
}

#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord)]
enum Ident {
    // A ordem das variantes é a do SemVer: número antes de texto.
    Number(u64),
    Text(String),
}

impl AppVersion {
    /// `None` para o que não é números separados por ponto, com ou sem
    /// sufixo de pré-release (`nightly`, `1..2`, `1.6.0-`). O `+build` do fim
    /// não entra na comparação.
    pub fn parse(text: &str) -> Option<AppVersion> {
        let bare = text.strip_prefix('v').unwrap_or(text);
        let bare = bare.split('+').next().unwrap_or(bare);
        let (core, pre) = match bare.split_once('-') {
            Some((core, pre)) => (core, Some(pre)),
            None => (bare, None),
        };
        let parts: Option<Vec<i64>> = core.split('.').map(|p| p.parse().ok()).collect();
        let pre = match pre {
            None => Vec::new(),
            Some(pre) => pre
                .split('.')
                .map(|id| match id {
                    "" => None,
                    id if id.bytes().all(|b| b.is_ascii_digit()) => {
                        id.parse().ok().map(Ident::Number)
                    }
                    id if id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-') => {
                        Some(Ident::Text(id.to_owned()))
                    }
                    _ => None,
                })
                .collect::<Option<Vec<_>>>()?,
        };
        Some(AppVersion { parts: parts?, pre })
    }

    /// Alpha, beta, rc: tem sufixo depois do `-`.
    pub fn is_prerelease(&self) -> bool {
        !self.pre.is_empty()
    }
}

impl Ord for AppVersion {
    /// Parte que falta vale zero: `1.6` é `1.6.0`. Com os números iguais, a
    /// estável vem depois de qualquer pré-release dela.
    fn cmp(&self, other: &Self) -> Ordering {
        let len = self.parts.len().max(other.parts.len());
        for index in 0..len {
            let left = self.parts.get(index).copied().unwrap_or(0);
            let right = other.parts.get(index).copied().unwrap_or(0);
            if left != right {
                return left.cmp(&right);
            }
        }
        match (self.pre.is_empty(), other.pre.is_empty()) {
            (true, true) => Ordering::Equal,
            (true, false) => Ordering::Greater,
            (false, true) => Ordering::Less,
            (false, false) => self.pre.cmp(&other.pre),
        }
    }
}

impl PartialOrd for AppVersion {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl PartialEq for AppVersion {
    fn eq(&self, other: &Self) -> bool {
        self.cmp(other) == Ordering::Equal
    }
}

impl Eq for AppVersion {}
