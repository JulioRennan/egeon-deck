//! Os painéis da bancada (decisão 102): canvas, chat e arquivos lado a lado,
//! em qualquer combinação, numa ordem que a bancada guarda.
//!
//! O Arquivos aberto não mora aqui: é o `editor.side`, que o `egeon preview`
//! e o ⌥⌘-clique já ligam. Guardar o mesmo fato em dois lugares faria o
//! painel abrir num e ficar fechado no outro.

use serde::{Deserialize, Deserializer, Serialize};

use super::model::ViewMode;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, schemars::JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum Panel {
    Canvas,
    Chat,
    Files,
}

impl Panel {
    /// A ordem padrão, a dos ícones do cabeçalho e de ⌥⌘1 a ⌥⌘3.
    pub const ALL: [Panel; 3] = [Panel::Canvas, Panel::Chat, Panel::Files];

    fn from_raw(raw: &str) -> Option<Panel> {
        match raw {
            "canvas" => Some(Panel::Canvas),
            "chat" => Some(Panel::Chat),
            "files" => Some(Panel::Files),
            _ => None,
        }
    }
}

impl<'de> Deserialize<'de> for Panel {
    fn deserialize<D: Deserializer<'de>>(de: D) -> Result<Self, D::Error> {
        let raw = String::deserialize(de)?;
        Panel::from_raw(&raw)
            .ok_or_else(|| serde::de::Error::custom(format!("painel desconhecido '{raw}'")))
    }
}

/// Um painel desconhecido no arquivo some da lista em vez de levar a bancada
/// inteira junto.
fn lenient_panels<'de, D: Deserializer<'de>>(de: D) -> Result<Vec<Panel>, D::Error> {
    let raw = Option::<Vec<serde_json::Value>>::deserialize(de)?.unwrap_or_default();
    Ok(raw
        .iter()
        .filter_map(|v| v.as_str().and_then(Panel::from_raw))
        .collect())
}

/// O que fica em `workbenches.json`, em `panels`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, Default)]
pub struct Panels {
    #[serde(default, deserialize_with = "lenient_panels")]
    pub order: Vec<Panel>,
    /// Canvas e chat abertos; o arquivos fica de fora (ver o topo do módulo).
    #[serde(default, deserialize_with = "lenient_panels")]
    pub open: Vec<Panel>,
    /// A largura do chat quando divide a bancada, em px lógicos. A do
    /// arquivos é o `editor.side_width`.
    #[serde(default, rename = "chatWidth", skip_serializing_if = "Option::is_none")]
    pub chat_width: Option<f64>,
}

/// A ordem sem repetir, com quem faltar no fim pela ordem padrão.
pub fn normalized_order(order: &[Panel]) -> Vec<Panel> {
    let mut out: Vec<Panel> = Vec::with_capacity(3);
    for p in order.iter().chain(Panel::ALL.iter()) {
        if !out.contains(p) {
            out.push(*p);
        }
    }
    out
}

/// Os painéis como a tela os mostra: ordem completa e os abertos nela.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct PanelsView {
    pub order: Vec<Panel>,
    pub open: Vec<Panel>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub chat_width: Option<f64>,
}

impl PanelsView {
    /// A bancada sem `panels` abre pelo `view` antigo; o arquivos aberto é o
    /// `side` do editor. Nenhum aberto volta ao canvas: a bancada nunca fica
    /// vazia.
    pub fn resolve(panels: Option<&Panels>, view: ViewMode, side: bool) -> PanelsView {
        let order = normalized_order(panels.map(|p| p.order.as_slice()).unwrap_or(&[]));
        let (mut open, files) = match panels {
            Some(p) => (
                p.open
                    .iter()
                    .copied()
                    .filter(|x| *x != Panel::Files)
                    .collect::<Vec<_>>(),
                side,
            ),
            None => match view {
                ViewMode::Canvas => (vec![Panel::Canvas], side),
                ViewMode::Chat => (vec![Panel::Chat], side),
                ViewMode::Files => (vec![], true),
            },
        };
        if files {
            open.push(Panel::Files);
        }
        if open.is_empty() {
            open.push(Panel::Canvas);
        }
        let open = order.iter().copied().filter(|p| open.contains(p)).collect();
        PanelsView {
            order,
            open,
            chat_width: panels.and_then(|p| p.chat_width),
        }
    }
}

/// Largura que não serve (zero, negativa, `NaN`) não é gravada.
pub fn valid_width(w: Option<f64>) -> Option<f64> {
    w.filter(|w| w.is_finite() && *w > 0.0)
}
