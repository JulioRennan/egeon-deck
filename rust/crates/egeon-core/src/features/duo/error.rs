use super::model::StepState;

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum DuoError {
    #[error("id inválido: {0:?}")]
    BadId(String),
    #[error("hora inválida: {0:?}")]
    BadTime(String),
    #[error("a tarefa precisa de ao menos uma etapa")]
    NoSteps,
    #[error("etapa repetida: {0}")]
    DuplicateStep(String),
    #[error("a etapa {step} depende de {after}, que não existe")]
    UnknownDependency { step: String, after: String },
    #[error("as etapas dependem umas das outras em círculo: {}", .0.join(", "))]
    Cycle(Vec<String>),
    #[error("etapa não encontrada: {0}")]
    UnknownStep(String),
    #[error("item não encontrado: {0}")]
    UnknownItem(String),
    #[error("isto já não está entre o que dá para conferir")]
    UnknownCheck,
    #[error("o item {0} já está conferido ou aceito")]
    AlreadyDone(String),
    #[error("item repetido: {0}")]
    DuplicateItem(String),
    #[error("a etapa está em {from:?} e não aceita isto")]
    WrongState { from: StepState },
    #[error("a etapa ainda espera: {}", .0.join(", "))]
    DependenciesPending(Vec<String>),
    #[error("a lista está vazia")]
    EmptyList,
    #[error("itens ainda não feitos: {}", .0.join(", "))]
    Undone(Vec<String>),
    #[error("itens sem prova da entrega atual: {}", .0.join(", "))]
    Unproven(Vec<String>),
    #[error("a etapa ainda não tem entrega")]
    NoDelivery,
    #[error("falta a leitura de quem não escreveu o código")]
    NotReviewed,
    #[error("quem escreveu não revisa: {0}")]
    ReviewerIsAuthor(String),
    #[error("só o Duo tira um item que ele escreveu")]
    NotYourItem,
    #[error("a bancada está com você: devolva para ele continuar")]
    WithYou,
    #[error("a bancada já está com outra etapa: {0}")]
    WorkbenchTaken(String),
    #[error("a tarefa ainda não está pronta")]
    NotReady,
    #[error("a tarefa já foi encerrada")]
    Closed,
}
