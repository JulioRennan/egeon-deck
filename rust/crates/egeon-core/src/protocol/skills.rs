//! O contrato `/ui` das skills (decisão 93, `docs/migracao/contrato-skills.md`):
//! o tópico `skills/<bancada>` e os comandos `skill_*`.
//!
//! O tópico manda o estado inteiro na assinatura e a cada mudança da
//! biblioteca, dos vínculos ou dos nós da bancada. Comando que muda algo
//! responde só `{re, ok}`; o estado novo chega pelo tópico.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::commons::ids::{NodeId, WorkbenchId};
pub use crate::features::skills::model::{SkillFile, SkillLinks, SkillLook};

/// O estado do tópico `skills/<bancada>`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillsState {
    pub library: Vec<SkillView>,
    pub workbench: SkillLinks,
    /// Os agentes e os shells da bancada; web e fila ficam de fora.
    pub nodes: Vec<NodeSkills>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum SkillSource {
    /// Da biblioteca do Egeon: a única que se edita, apaga, vincula ou desliga.
    Egeon,
    /// Da pasta `skills/` da config do CLI de um nó; o CLI já a carrega.
    Imported,
    /// Do `.claude/skills` da raiz da bancada; o CLI já a carrega.
    Repo,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillView {
    pub name: String,
    pub description: String,
    pub source: SkillSource,
    pub global: bool,
    /// A pasta de config de onde veio a importada.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub config: Option<String>,
    /// Os arquivos da pasta da skill, relativos a ela; o `SKILL.md` primeiro.
    pub files: Vec<String>,
    /// As outras bancadas em que a skill está vinculada: `bancada` (vínculo
    /// da bancada) ou `bancada/nó`, pelo nome. Só as do Egeon têm.
    #[serde(default)]
    pub elsewhere: Vec<String>,
    /// O item e a cor dela; só as do Egeon têm. Sem eles, a UI dá um automático.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub look: Option<SkillLook>,
}

/// Como a skill chega ao CLI do nó.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum Delivery {
    /// Pasta de skills do nó (`--add-dir`): muda em tempo real.
    Live,
    /// Índice no system prompt: vale quando o terminal reinicia.
    Index,
    /// Comando próprio, sem as flags do perfil: não recebe nada.
    None,
}

/// De onde vem uma skill que vale num nó.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum SkillOrigin {
    Node,
    Workbench,
    Global,
    Repo,
    Imported,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct EffectiveSkill {
    pub name: String,
    pub from: SkillOrigin,
}

/// O tipo do nó na lista: shell aparece para dizer que não recebe skill.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum SkillNodeKind {
    Agent,
    Shell,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NodeSkills {
    pub node: NodeId,
    pub kind: SkillNodeKind,
    pub linked: Vec<String>,
    pub off: Vec<String>,
    pub delivery: Delivery,
    pub effective: Vec<EffectiveSkill>,
    /// Skills do Egeon que valem ali e têm o nome de uma importada ou do
    /// repositório daquele nó.
    pub conflicts: Vec<String>,
    /// As skills que entraram, saíram, ligaram ou desligaram e que o agente
    /// ainda não recebeu: limpa quando o core entrega a próxima mensagem a
    /// ele (entrega `live`) ou quando o terminal sobe de novo.
    #[serde(default)]
    pub pending: Vec<String>,
    /// As skills que o agente usou na conversa atual (a ferramenta `Skill`).
    #[serde(default)]
    pub used: Vec<String>,
    /// As skills de fora (importadas e do repositório) desligadas ou religadas
    /// no agente depois que o terminal subiu: o bloqueio delas vai na linha de
    /// comando, então só vale quando ele reiniciar. Some na subida.
    #[serde(default)]
    pub restart: Vec<String>,
}

// ---- Comandos ----

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillRef {
    pub name: String,
}

/// Cria, edita ou renomeia. O `SKILL.md` vem sem frontmatter.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillSave {
    pub name: String,
    /// O nome de antes: ausente cria; igual a `name` edita; outro renomeia.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub previous: Option<String>,
    pub description: String,
    pub global: bool,
    pub files: Vec<SkillFile>,
    /// Ausente, a skill fica com o que tem.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub look: Option<SkillLook>,
}

/// Troca só o item e a cor.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillLookSet {
    pub name: String,
    #[serde(flatten)]
    pub look: SkillLook,
}

/// Vincular ou desvincular: sem `node`, a bancada inteira.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillLink {
    pub workbench: WorkbenchId,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
}

/// Liga ou desliga uma skill. Na bancada, só global; no nó, também a
/// vinculada à bancada, a importada e a do repositório.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillToggle {
    pub workbench: WorkbenchId,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub node: Option<NodeId>,
    pub on: bool,
}

/// A resposta do `skill_read`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SkillDetail {
    pub name: String,
    pub description: String,
    pub global: bool,
    pub source: SkillSource,
    /// O `SKILL.md` primeiro e sem o frontmatter.
    pub files: Vec<SkillFile>,
    /// O item e a cor escolhidos; sem eles, a UI dá um automático.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub look: Option<SkillLook>,
}
