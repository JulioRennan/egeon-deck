//! A biblioteca do `/ui`: os componentes e os templates salvos, no tópico
//! `library`, e os comandos que mexem neles sem bancada (decisão 116).

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use super::org::{ComponentView, NodeFormSubmit, TemplateView};

/// O estado do tópico `library`, inteiro a cada mudança.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct LibraryState {
    pub components: Vec<ComponentView>,
    pub templates: Vec<TemplateView>,
}

/// Um item da biblioteca, pelo nome: duplicar e excluir.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LibraryRef {
    pub name: String,
}

/// Abre o formulário de um componente, fora de qualquer bancada: sem `name`,
/// de um novo. A resposta é um `NodeFormView` sem pastas.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ComponentForm {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
}

/// Grava o formulário no componente `name`, que pode mudar de nome; sem ele,
/// cria outro. Responde `{name}` com o nome que ficou: um já usado por outro
/// sai com número.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SaveComponent {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    pub form: NodeFormSubmit,
}
