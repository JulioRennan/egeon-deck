//! O modo canvas do template no `/ui` (decisão 117): um template aberto, que
//! só vai ao `templates.json` ao salvar. O estado sai inteiro em
//! `template/<id>` a cada mudança.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use super::org::{NodesState, Rect};
use crate::commons::ids::{NodeId, WorkbenchId};

/// O que abrir: um template salvo, a cópia de uma bancada ou, sem nenhum dos
/// dois, um vazio.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateOpen {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub template: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub workbench: Option<WorkbenchId>,
}

/// Um template aberto, pelo id que o `template_open` deu.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateRef {
    pub draft: WorkbenchId,
}

/// Muda o template aberto. `add` e `set_shell` respondem `{node}`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateEdit {
    pub draft: WorkbenchId,
    pub edit: TemplateChange,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum TemplateChange {
    Rename {
        name: String,
    },
    /// Um nó do componente; sem ele, um terminal comum.
    Add {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        component: Option<String>,
        frame: Rect,
    },
    SetShell {
        node: NodeId,
        name: String,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        command: Option<String>,
        /// Relativa à pasta da bancada; ausente, a própria.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        cwd: Option<String>,
    },
    Place {
        frames: Vec<PlacedNode>,
    },
    Remove {
        node: NodeId,
    },
    /// Liga os dois, nos dois sentidos.
    Link {
        from: NodeId,
        to: NodeId,
    },
    Unlink {
        from: NodeId,
        to: NodeId,
    },
    /// O botão da linha: ida, ida e volta, volta.
    Turn {
        from: NodeId,
        to: NodeId,
    },
    /// Sem `max_sends`, sem limite.
    Limit {
        from: NodeId,
        to: NodeId,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        max_sends: Option<u32>,
    },
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct PlacedNode {
    pub node: NodeId,
    pub frame: Rect,
}

/// Grava. Com o nome de outro template já salvo, só com `replace`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateSave {
    pub draft: WorkbenchId,
    #[serde(default)]
    pub replace: bool,
}

/// A resposta do `template_save`: `exists` quer dizer que nada foi gravado,
/// porque já há outro com este nome.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateSaved {
    pub template: String,
    pub exists: bool,
}

/// Um template salvo solto numa bancada (decisão 118): os nós entram somados
/// aos dela, com o canto do conjunto em `x`, `y` do canvas. Responde `{nodes}`,
/// os nomes que ficaram.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct AddTemplate {
    pub workbench: WorkbenchId,
    pub template: String,
    pub x: f64,
    pub y: f64,
}

/// O estado do tópico `template/<id>`: os campos dos nós de uma bancada, com o
/// id do template aberto em `workbench`, e o `template`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateState {
    pub template: TemplateHead,
    #[serde(flatten)]
    pub nodes: NodesState,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TemplateHead {
    /// Vazio enquanto não tem nome.
    pub name: String,
    /// O template salvo que se edita.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub origin: Option<String>,
    /// Há o que salvar.
    pub dirty: bool,
}
