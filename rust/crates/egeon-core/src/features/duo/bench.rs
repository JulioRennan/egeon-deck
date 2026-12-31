//! A bancada que o Duo abre: quem trabalha nela, o que ele escreve a cada um e
//! como o veredito da revisora volta.

use super::model::{Author, Delivery, Item, ItemState, Profile, Role, Site, Step, StepState, Task};
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::workbench::model::{ViewMode, WorkbenchTemplate};

pub const MAESTRO: &str = "maestro";
pub const REVIEWER: &str = "revisora";

impl Role {
    pub fn node(self) -> &'static str {
        match self {
            Role::Maestro => MAESTRO,
            Role::Reviewer => REVIEWER,
        }
    }

    pub fn of(node: &str) -> Option<Role> {
        match node {
            MAESTRO => Some(Role::Maestro),
            REVIEWER => Some(Role::Reviewer),
            _ => None,
        }
    }
}

/// Como o Duo assina na bancada: nunca como você (D17).
pub fn signature(profile: &Profile) -> String {
    format!("{} (Duo)", profile.name)
}

/// Os dois agentes com que a bancada nasce. O maestro nasce ligado pelo core: é
/// a única bancada em que isso não é um clique seu.
pub fn template(profile: &Profile, agent: &str) -> WorkbenchTemplate {
    let node = |role: Role, prompt: String, about: &str| {
        let mut node = NodeConfig::new(NodeKind::Agent, role.node());
        node.agent = Some(agent.to_owned());
        node.config.clone_from(&profile.config);
        node.model.clone_from(&profile.model);
        node.effort.clone_from(&profile.effort);
        node.prompt = Some(prompt);
        node.description = Some(about.to_owned());
        node.maestro = (role == Role::Maestro).then_some(true);
        node
    };
    WorkbenchTemplate {
        nodes: vec![
            node(Role::Maestro, maestro(profile), "Faz o que o Duo pediu"),
            node(
                Role::Reviewer,
                reviewer(profile),
                "Confere a entrega sem alterar nada",
            ),
        ],
        base_path: None,
        view: Some(ViewMode::Chat),
        edges: None,
    }
}

fn maestro(profile: &Profile) -> String {
    let duo = signature(profile);
    format!(
        "Você é o maestro de uma bancada aberta pelo {duo}. Quem pede é ele, em mensagens que \
         começam com \"[ED] mensagem de {duo}\". O usuário pode falar com você a qualquer hora, e \
         a palavra dele vale mais.\n\n\
         Como você e o Duo se falam:\n\
         - Você responde a ele com `egeon duo`, nunca com `egeon send`. Sozinho, ele mostra a \
         tarefa, a lista de pronto e em que pé está.\n\
         - Não altere arquivo nenhum antes de a lista ser aprovada.\n\
         - `egeon duo done <número> \"como conferir\"` marca um item feito.\n\
         - `egeon duo deliver \"resumo\"` entrega, com tudo em commit nesta branch.\n\
         - Escolha que dá para desfazer: decida e registre com `egeon trace`. A que não dá: \
         pergunte e termine com [[ED:ask]]; a resposta chega por mensagem.\n\n\
         Nunca faça merge na principal, push, release nem deploy. Para dividir o trabalho, crie \
         agentes com `egeon apply`; a revisora não escreve código, só confere a entrega."
    )
}

fn reviewer(profile: &Profile) -> String {
    let duo = signature(profile);
    format!(
        "Você é a revisora de uma bancada aberta pelo {duo}. Confere a entrega de quem escreveu o \
         código. Nunca altera arquivo nem faz commit.\n\n\
         Quando chegar um pedido de conferência: leia o que mudou, rode os testes do projeto e \
         julgue item por item com `egeon duo review`. \"Ok\" só com prova que você mesma viu.\n\
         Fora dos pedidos de conferência, não faça nada."
    )
}

fn mark(item: &Item) -> &'static str {
    match item.state {
        ItemState::Pending => "a fazer",
        ItemState::Doing => "em andamento",
        ItemState::Claimed => "feito, falta conferir",
        ItemState::Verified => "conferido",
        ItemState::Removed => "retirado",
    }
}

fn list(step: &Step) -> String {
    step.items
        .iter()
        .map(|item| {
            let mut line = format!("{}. [{}] {}", item.id, mark(item), item.text);
            if item.by == Author::Maestro {
                line.push_str(" (proposto pelo maestro)");
            }
            if let Some(proof) = &item.proof {
                line.push_str(&format!("\n   prova: {}", proof.what));
            } else if let Some(claim) = &item.claim {
                line.push_str(&format!("\n   como conferir: {claim}"));
            }
            if let Some(note) = &item.note {
                line.push_str(&format!("\n   motivo: {note}"));
            }
            line
        })
        .collect::<Vec<_>>()
        .join("\n")
}

fn standing(step: &Step) -> &'static str {
    match step.state {
        StepState::Queued => "na fila",
        StepState::Listing => "montando a lista: ninguém altera arquivo ainda",
        StepState::Working => "lista aprovada, trabalhando",
        StepState::Checking => "entregue, a revisora está conferindo",
        StepState::Fixing => "a entrega voltou para corrigir",
        StepState::Accepted => "aceita; falta o merge, que é com o usuário",
        StepState::Blocked => "impedida",
        StepState::WithYou => "com o usuário: ele assumiu a bancada",
        StepState::Abandoned => "encerrada",
    }
}

/// A tarefa por escrito: o que o `egeon duo` mostra e o que o modelo lê.
pub fn sheet(task: &Task, step: &Step) -> String {
    let mut out = format!(
        "Tarefa: {}\nPedido: {}\nEstado: {}\n",
        task.title,
        task.request,
        standing(step)
    );
    if let Some(site) = &task.site {
        out.push_str(&format!("Branch: {} (sai de {})\n", site.branch, site.base));
    }
    if let Some(delivery) = &step.delivery {
        out.push_str(&format!(
            "Entrega: commit {}, {} arquivo(s) alterado(s)\n",
            delivery.commit, delivery.files
        ));
        if let Some(summary) = &delivery.summary {
            out.push_str(&format!("O maestro disse: {summary}\n"));
        }
    }
    if let Some(review) = &step.review {
        out.push_str(&format!(
            "Revisão de {}: {}\n",
            review.by,
            if review.approved {
                "tudo certo"
            } else {
                "faltou algo"
            }
        ));
        if let Some(note) = &review.note {
            out.push_str(&format!("Observação da revisão: {note}\n"));
        }
    }
    if step.rounds > 0 {
        out.push_str(&format!("Voltas da revisão: {}\n", step.rounds));
    }
    out.push_str(&format!("\nLista de pronto:\n{}\n", list(step)));
    out
}

/// O primeiro recado: o pedido, e a lista para completar.
pub fn brief(task: &Task, step: &Step, again: bool) -> String {
    let again = if again {
        "Esta é uma nova tentativa: o que já foi feito continua nesta branch.\n\n"
    } else {
        ""
    };
    let brief = if task.brief.trim().is_empty() {
        String::new()
    } else {
        format!("{}\n\n", task.brief.trim())
    };
    format!(
        "Tarefa: {}\n\n{again}{brief}O que o usuário pediu: \"{}\"\n\n\
         O que tem de estar pronto no fim:\n{}\n\n\
         Antes de alterar qualquer arquivo, leia o código e complete a lista com o que falta do \
         lado técnico, um item por linha:\n\n\
         egeon duo items <<'MB'\n<item>\n<outro item>\nMB\n\n\
         Não falta nada? `egeon duo items --none`. Depois encerre o turno: eu confiro a lista e \
         aviso para começar.",
        task.title,
        task.request,
        list(step)
    )
}

pub fn start(step: &Step) -> String {
    format!(
        "Lista aprovada, pode trabalhar.\n\n{}\n\n\
         A cada item feito: egeon duo done <número> \"como conferir\"\n\
         No fim, com tudo em commit nesta branch: egeon duo deliver \"resumo em uma ou duas \
         linhas\"",
        list(step)
    )
}

pub fn check(task: &Task, step: &Step, site: &Site, delivery: &Delivery) -> String {
    let said = delivery.summary.as_deref().unwrap_or("(sem resumo)");
    format!(
        "Confira a entrega da tarefa \"{}\": commit {} da branch {}, que saiu de {}.\n\
         O maestro disse: {said}\n\n{}\n\n\
         Leia o que mudou, rode os testes do projeto e julgue cada item. Não altere nada. \
         Responda com uma linha por item, começando pelo número:\n\n\
         egeon duo review <<'MB'\n1 ok <o que provou>\n2 falta <o que está errado>\nMB\n\n\
         Linha sem número vale como observação. Se o projeto não tem teste automático, escreva \
         \"sem teste automático\".",
        task.title,
        delivery.commit,
        site.branch,
        site.base,
        list(step)
    )
}

pub fn correct(step: &Step, why: &str, other_agent: bool) -> String {
    let last = if other_agent {
        "\n\nEsta é a última volta. Passe a correção a outro agente, com conversa nova (crie com \
         `egeon apply`), e não a quem escreveu."
    } else {
        ""
    };
    format!(
        "A entrega voltou: {why}{last}\n\n{}\n\n\
         Corrija, marque de novo com `egeon duo done` o que voltou e entregue com `egeon duo \
         deliver`.",
        list(step)
    )
}

pub const HANDED_BACK: &str = "O usuário devolveu a bancada para mim. Rode `egeon duo`, veja no \
                               git o que mudou enquanto ela estava com ele e continue de onde parou.";

pub const INTERRUPTED: &str = "Faz tempo que nada avança, então interrompi. Rode `egeon duo`, diga \
                               em uma linha o que travou e continue por outro caminho.";

pub const RESTARTED: &str = "Reiniciei você porque nada avançava; a conversa é a mesma. Rode \
                             `egeon duo` para ver em que pé está e continue.";

pub const AFTER_FAILURE: &str = "Você parou por um erro do serviço. Rode `egeon duo` para ver em \
                                 que pé está e continue de onde parou.";

/// O que falta fazer, para quem parou sem avisar.
pub fn nudge(state: StepState, to: Role) -> &'static str {
    match (to, state) {
        (Role::Reviewer, _) => {
            "Faltou o veredito. Mande uma linha por item com `egeon duo review`; `egeon duo` \
             mostra a lista."
        }
        (Role::Maestro, StepState::Listing) => {
            "Faltou a lista. Complete com `egeon duo items`, um item por linha, ou `egeon duo \
             items --none` se não falta nada."
        }
        (Role::Maestro, _) => {
            "Você parou sem entregar. Terminou? `egeon duo done` nos itens e `egeon duo deliver`. \
             Senão, continue."
        }
    }
}

/// O veredito da revisora, item por item.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Verdict {
    /// `(item, aprovado, o que provou ou o que falta)`.
    pub items: Vec<(String, bool, String)>,
    pub note: Option<String>,
}

pub fn verdict(step: &Step, text: &str) -> Result<Verdict, String> {
    let known: Vec<&str> = step.live_items().map(|i| i.id.as_str()).collect();
    let clean = |word: &str| {
        word.trim_matches(|c: char| !c.is_alphanumeric())
            .to_lowercase()
    };
    let mut items: Vec<(String, bool, String)> = Vec::new();
    let mut notes: Vec<&str> = Vec::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        let line_body = line.trim_start_matches(['-', '*', ' ']);
        let mut words = line_body.splitn(3, char::is_whitespace);
        let (id, word) = (
            clean(words.next().unwrap_or_default()),
            clean(words.next().unwrap_or_default()),
        );
        let approved = match word.as_str() {
            "ok" => true,
            "falta" => false,
            _ => {
                notes.push(line);
                continue;
            }
        };
        if !known.contains(&id.as_str()) {
            return Err(format!("não há item {id} na lista"));
        }
        let what = words.next().unwrap_or_default().trim();
        if what.is_empty() {
            return Err(format!("o item {id} veio sem prova nem motivo"));
        }
        items.retain(|(other, _, _)| *other != id);
        items.push((id, approved, what.to_owned()));
    }
    let missing: Vec<&str> = known
        .into_iter()
        .filter(|id| !items.iter().any(|(judged, _, _)| judged == id))
        .collect();
    if !missing.is_empty() {
        return Err(format!("faltou julgar: {}", missing.join(", ")));
    }
    Ok(Verdict {
        items,
        note: (!notes.is_empty()).then(|| notes.join("\n")),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn step() -> Step {
        let items = vec![
            Item::new("1", "Abre rápido", Author::Duo),
            Item::new("2", "Sem piscar", Author::Maestro),
        ];
        Step::new("1", "Chat", &[], items, 0)
    }

    #[test]
    fn veredito_le_uma_linha_por_item_e_guarda_o_resto() {
        let read = verdict(
            &step(),
            "Rodei os testes.\n- 1. OK: abriu em 80 ms\n2 falta pisca ao trocar de aba\n",
        )
        .unwrap();
        assert_eq!(
            read.items,
            vec![
                ("1".to_owned(), true, "abriu em 80 ms".to_owned()),
                ("2".to_owned(), false, "pisca ao trocar de aba".to_owned()),
            ]
        );
        assert_eq!(read.note.as_deref(), Some("Rodei os testes."));
    }

    #[test]
    fn veredito_incompleto_ou_sem_prova_volta() {
        assert_eq!(
            verdict(&step(), "1 ok abriu").unwrap_err(),
            "faltou julgar: 2"
        );
        assert!(verdict(&step(), "1 ok\n2 ok x").unwrap_err().contains('1'));
        assert!(
            verdict(&step(), "9 ok x")
                .unwrap_err()
                .contains("não há item 9")
        );
    }

    #[test]
    fn a_bancada_nasce_com_maestro_ligado_e_revisora() {
        let profile = Profile {
            id: super::super::model::DuoId::new("egeon").unwrap(),
            name: "Egeon".into(),
            face: "dragao".into(),
            projects: vec![],
            config: Some("/tmp/conta".into()),
            model: Some("opus".into()),
            effort: None,
            voice: None,
            held: false,
        };
        let template = template(&profile, "claude");
        let [maestro, reviewer] = template.nodes.as_slice() else {
            panic!("dois agentes");
        };
        assert!(maestro.is_maestro() && !reviewer.is_maestro());
        assert_eq!(maestro.config.as_deref(), Some("/tmp/conta"));
        assert!(maestro.prompt.as_deref().unwrap().contains("Egeon (Duo)"));
        assert_eq!(Role::of(&reviewer.id), Some(Role::Reviewer));
    }
}
