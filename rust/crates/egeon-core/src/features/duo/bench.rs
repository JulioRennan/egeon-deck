//! A bancada que o Duo abre: quem trabalha nela, o que ele escreve a cada um e
//! como o veredito da revisora volta.

use super::model::{
    Author, Bond, Cast, Delivery, Item, ItemState, Outcome, Place, Profile, Role, Site, Step,
    StepState, Task,
};
use super::show;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::terminal::model::shell_quote;
use crate::features::workbench::model::{ViewMode, WorkbenchTemplate};

pub const MAESTRO: &str = "maestro";
pub const REVIEWER: &str = "revisora";

impl Default for Cast {
    fn default() -> Self {
        Cast {
            maestro: MAESTRO.to_owned(),
            reviewer: REVIEWER.to_owned(),
        }
    }
}

impl Cast {
    /// Os dois com que a bancada do Duo nasce.
    pub fn is_ours(&self) -> bool {
        *self == Cast::default()
    }

    pub fn node(&self, role: Role) -> &str {
        match role {
            Role::Maestro => &self.maestro,
            Role::Reviewer => &self.reviewer,
        }
    }

    pub fn role(&self, node: &str) -> Option<Role> {
        [Role::Maestro, Role::Reviewer]
            .into_iter()
            .find(|r| self.node(*r) == node)
    }
}

/// Como o Duo assina na bancada: nunca como você (D17).
pub fn signature(profile: &Profile) -> String {
    format!("{} (Duo)", profile.name)
}

/// O papel de quem confere, e o que ele faz em poucas palavras.
pub fn reviewing(profile: &Profile) -> (String, &'static str) {
    (reviewer(profile), "Confere a entrega sem alterar nada")
}

/// Os dois agentes com que a bancada nasce. O maestro nasce ligado pelo core: é
/// a única bancada em que isso não é um clique seu.
pub fn template(profile: &Profile, agent: &str) -> WorkbenchTemplate {
    let cast = Cast::default();
    let (role, about) = reviewing(profile);
    let node = |role: Role, prompt: String, about: &str| {
        let mut node = NodeConfig::new(NodeKind::Agent, cast.node(role));
        node.agent = Some(agent.to_owned());
        node.config.clone_from(&profile.config);
        let lead = profile.maestro_model.as_ref();
        node.model = lead
            .filter(|_| role == Role::Maestro)
            .or(profile.model.as_ref())
            .cloned();
        node.effort.clone_from(&profile.effort);
        node.prompt = Some(prompt);
        node.description = Some(about.to_owned());
        node.maestro = (role == Role::Maestro).then_some(true);
        node
    };
    WorkbenchTemplate {
        nodes: vec![
            node(Role::Maestro, maestro(profile), "Faz o que o Duo pediu"),
            node(Role::Reviewer, role, about),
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
         a palavra dele vale mais.\n\n{TALKING}\n\n\
         Para dividir o trabalho, crie agentes com `egeon apply`; a revisora não escreve código, \
         só confere a entrega."
    )
}

const TALKING: &str = "Como você e o Duo se falam:\n\
     - Você responde a ele com `egeon duo`, nunca com `egeon send`. Sozinho, ele mostra a tarefa, a \
     lista de pronto e em que pé está.\n\
     - Não altere arquivo nenhum antes de a lista ser aprovada.\n\
     - `egeon duo start <número>` diz em que item você está, antes de mexer nele: o usuário \
     acompanha por aí. Um por vez; vários números, só quando andam mesmo em paralelo; com `--only`, os outros que você \
     tinha começado voltam a ficar por fazer.\n\
     - `egeon duo done <número> \"como conferir\"` marca um item feito.\n\
     - `egeon duo deliver \"resumo\"` entrega o trabalho pronto. Com `--show <endereço ou \
     arquivo>`, o usuário abre o resultado com um clique.\n\
     - Escolha que dá para desfazer: decida e registre com `egeon trace`. A que não dá: pergunte e \
     termine com [[ED:ask]]; a resposta chega por mensagem.\n\n\
     Merge na principal e push, só quando o Duo disser que o usuário deu o sim. Release e deploy, \
     nunca.";

/// Quem já trabalhava na bancada não nasceu sabendo do Duo.
fn terms(profile: &Profile) -> String {
    let duo = signature(profile);
    format!(
        "O usuário deixou esta bancada comigo, o {duo}. O que você já sabe e as suas regras \
         continuam valendo; o usuário pode falar com você a qualquer hora, e a palavra dele vale \
         mais.\n\n{TALKING}\n\n---\n\n"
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
        ItemState::Waived => "aceito pelo usuário como está",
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
        StepState::Standby => "em espera de um pedido",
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
    let in_place = task.site.as_ref().is_some_and(Site::in_place);
    if let Some(site) = &task.site {
        out.push_str(&if in_place {
            "Onde: direto na pasta do projeto, sem branch própria\n".to_owned()
        } else {
            format!("Branch: {} (sai de {})\n", site.branch, site.base)
        });
    }
    if task.apart.is_some() {
        out.push_str(
            "Destino: não vai para a principal, e ninguém pede o merge dela. Aceita, ela se conclui, e \
             o que fez fica guardado\n",
        );
    }
    if let Some(delivery) = &step.delivery {
        let commit = if in_place {
            "sem commit ainda".to_owned()
        } else {
            format!("commit {}", delivery.commit)
        };
        out.push_str(&format!(
            "Entrega: {commit}, {} arquivo(s) alterado(s)\n",
            delivery.files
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
    if let Some(shown) = &step.show {
        out.push_str(&format!("Dá para ver em: {}\n", show::plain(shown)));
    }
    if step.rounds > 0 {
        out.push_str(&format!("Voltas da revisão: {}\n", step.rounds));
    }
    out.push_str(&format!("\nLista de pronto:\n{}\n", list(step)));
    out
}

/// O primeiro recado: o pedido, e a lista para completar.
///
/// `near` são as tarefas de que ela depende e que ficaram fora da principal.
pub fn brief(profile: &Profile, task: &Task, step: &Step, near: &[&Task]) -> String {
    let terms = if task.bond == Bond::Adopted {
        terms(profile)
    } else {
        String::new()
    };
    let again = if step.tries > 0 {
        "Esta é uma nova tentativa: o que já foi feito continua aí.\n\n"
    } else {
        ""
    };
    let brief = if task.brief.trim().is_empty() {
        String::new()
    } else {
        format!("{}\n\n", task.brief.trim())
    };
    let near = whereabouts(near);
    let apart = if task.apart.is_some() {
        format!("{APART}\n\n")
    } else {
        String::new()
    };
    format!(
        "{terms}Tarefa: {}\n\n{again}{brief}{near}{apart}O que o usuário pediu: \"{}\"\n\n\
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

/// O que a bancada de um plano, pesquisa, design ou protótipo precisa saber.
const APART: &str = "Esta tarefa é um design, um plano, uma pesquisa ou um protótipo: ela não vai para \
                     a principal. Não mude o que o projeto já tem; o que você fizer fica em arquivos \
                     novos, em commit nesta branch, e é por ela que o usuário o abre depois.";

/// Onde está o que ela precisa e não acha na principal.
fn whereabouts(near: &[&Task]) -> String {
    let lines: Vec<String> = near
        .iter()
        .filter(|t| t.outcome == Some(Outcome::Done))
        .filter_map(|t| {
            let site = t.site.as_ref()?;
            let said = t.steps.iter().rev().find_map(|s| s.delivery.as_ref());
            let said = said.and_then(|d| d.summary.as_deref());
            let said = said.map_or_else(String::new, |s| format!(" O maestro dela disse: {s}"));
            let place = if site.in_place() {
                "está na pasta do projeto".to_owned()
            } else {
                format!("está na branch {}, e não na principal", site.branch)
            };
            Some(format!("O que \"{}\" fez {place}.{said}\n\n", t.title))
        })
        .collect();
    lines.concat()
}

/// Quando entregar: a bancada sem branch própria só faz commit depois do sim.
fn ending(task: &Task) -> String {
    let site = task.site.as_ref();
    let when = if task.apart.is_some() && site.is_some_and(Site::in_place) {
        "Você trabalha direto na pasta do projeto: não faça commit. No fim: egeon duo deliver \
         \"resumo em uma ou duas linhas\""
    } else if site.is_some_and(Site::in_place) {
        "Você trabalha direto na pasta do projeto: não faça commit, ele vem depois do sim do \
         usuário. No fim: egeon duo deliver \"resumo em uma ou duas linhas\""
    } else {
        "No fim, com tudo em commit nesta branch: egeon duo deliver \"resumo em uma ou duas linhas\""
    };
    if task.apart.is_some() {
        return format!(
            "{when}\n\n{APART} Se é um documento ou uma página, entregue com --show: é o que o botão \
             de ver abre. O que só existe fora daqui, como uma prancheta, vai no resumo, com o link \
             inteiro.\n\n{SHOWING}"
        );
    }
    format!("{when}\n\n{SHOWING}")
}

/// O usuário não vai atrás de como abrir: quem entrega diz (D41).
const SHOWING: &str = "O usuário pode querer ver o resultado antes do sim dele. Se ele se vê no \
                       navegador, deixe o site rodando num terminal `shell` desta bancada (crie \
                       com `egeon apply`, com o comando em `cmd` e numa porta livre) e entregue com \
                       o endereço da página que mudou: egeon duo deliver --show \
                       http://localhost:<porta>/<página> \"resumo\". Se é um documento, --show \
                       <arquivo>. Se não há o que ver, entregue sem --show.";

pub fn start(task: &Task, step: &Step) -> String {
    format!(
        "Lista aprovada, pode trabalhar.\n\n{}\n\n\
         Ao começar cada item: egeon duo start <número>\n\
         A cada item feito: egeon duo done <número> \"como conferir\"\n{}",
        list(step),
        ending(task)
    )
}

/// Outro pedido para quem já trabalha, ou já tinha entregado.
pub fn more(task: &Task, step: &Step, said: &str) -> String {
    format!(
        "Chegou mais um pedido para esta tarefa: {said}\n\nA lista agora:\n{}\n\n\
         O que já estava combinado continua valendo. Faltou algo do lado técnico? `egeon duo \
         items`. Ao começar cada item, `egeon duo start <número>`.\n{}",
        list(step),
        ending(task)
    )
}

/// Você aprovou o que foi feito direto na pasta do projeto.
pub fn commit(title: &str) -> String {
    format!(
        "O usuário aprovou \"{title}\". Faça o commit nesta branch só do que é desta tarefa, sem \
         push. Se já está em commit, ou se nenhum arquivo mudou, não faça nada. Termine dizendo em \
         uma linha como ficou."
    )
}

/// Você deu o resultado por bom, e parte dele ainda não está em commit.
pub const AS_IT_IS: &str = "O usuário aceitou o resultado como está: não mude mais nada. Faça o \
                            commit do que falta desta tarefa, com os arquivos novos dela, e \
                            entregue com `egeon duo deliver`.";

/// Você deu o sim, e a principal fica num servidor.
pub fn land(title: &str, site: &Site) -> String {
    let base = &site.base;
    let folders = if let [only] = site.places.as_slice() {
        format!("em {}", only.path)
    } else {
        let all: Vec<&str> = site.places.iter().map(|p| p.path.as_str()).collect();
        format!("em cada um destes repositórios: {}", all.join(", "))
    };
    format!(
        "O usuário deu o sim: leve \"{title}\" para a {base} do servidor. É a branch {branch}, \
         {folders}.\n\n\
         Faça do jeito que este projeto faz. Se for por pull request, abra ou atualize o desta \
         branch, espere a verificação automática e faça o merge dele. Este sim vale para o push da \
         branch e para esse merge, e para mais nada: não mude o código, não force o push, não pule \
         verificação, não faça release nem deploy.\n\n\
         Se faltar a aprovação de alguém ou uma permissão, pare aí. Termine dizendo em uma linha \
         como ficou, com o link do pull request, se houver.",
        branch = site.branch
    )
}

pub fn check(task: &Task, step: &Step, site: &Site, delivery: &Delivery) -> String {
    let said = delivery.summary.as_deref().unwrap_or("(sem resumo)");
    let what = if site.in_place() {
        let since: Vec<String> = site
            .places
            .iter()
            .filter_map(|p| {
                let from = &p.since.as_ref()?.commit;
                Some(format!("`git -C {} diff {from}`", shell_quote(&p.path)))
            })
            .collect();
        if since.is_empty() {
            "foi feita direto na pasta, que não tem git".to_owned()
        } else {
            format!(
                "foi feita direto na pasta do projeto, ainda sem commit. O que mudou desde o \
                 pedido: {}; arquivo novo aparece no `git status`",
                since.join(", ")
            )
        }
    } else if task.apart.is_some() {
        format!(
            "commit {} da branch {}. Esta tarefa não vai para a principal: o que ela fez fica guardado \
             nessa branch, então arquivo novo dela fora do git (`git status`) é falta. Se tudo foi \
             feito fora daqui, confira pelo link do resumo",
            delivery.commit, site.branch
        )
    } else {
        let mut tips: Vec<String> = site.places.iter().map(Place::tip).collect();
        tips.dedup();
        format!(
            "commit {} da branch {}, que vai para {}. Só o que está em commit entra lá: se ficou \
             arquivo novo da tarefa fora do git (`git status`), é falta",
            delivery.commit,
            site.branch,
            tips.join(" e ")
        )
    };
    let shown = step.show.as_deref().map_or_else(String::new, |s| {
        format!(
            " O resultado abre em {}: confira por lá também, como quem usa.",
            show::plain(s)
        )
    });
    let waived = if step.live_items().any(|i| i.state == ItemState::Waived) {
        "\n\nO que o usuário aceitou como está não se julga. Se algo quebrou fora dos itens, \
         escreva a linha \"geral falta <o que quebrou>\"; se está tudo certo, \"geral ok <o que \
         provou>\"."
    } else {
        ""
    };
    format!(
        "Confira a entrega da tarefa \"{}\": {what}.\n\
         O maestro disse: {said}\n\n{}\n\n\
         Leia o que mudou, rode os testes do projeto e julgue cada item. Não altere \
         nada.{shown} Responda com uma linha por item, começando pelo número:\n\n\
         egeon duo review <<'MB'\n1 ok <o que provou>\n2 falta <o que está errado>\nMB\n\n\
         Linha sem número vale como observação. Se o projeto não tem teste automático, escreva \
         \"sem teste automático\".{waived}",
        task.title,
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
         Ao retomar cada item, `egeon duo start <número>`. Corrija, marque de novo com `egeon duo done` o que voltou e entregue com `egeon duo \
         deliver`.",
        list(step)
    )
}

/// A principal andou: trazer o que entrou e entregar de novo.
pub fn catch_up(site: &Site, entered: &str) -> String {
    let folders: Vec<String> = site
        .places
        .iter()
        .map(|p| format!("git -C {} merge {}", shell_quote(&p.path), p.tip()))
        .collect();
    format!(
        "Entrou na {}: {entered}. Com tudo o que é seu em commit, traga isso para a sua \
         branch:\n\n{}\n\n\
         Se conflitar, resolva sem perder o que entrou. Rode a verificação do projeto e entregue de \
         novo com `egeon duo deliver`. A lista não muda: a revisora confere tudo outra vez.",
        site.base,
        folders.join("\n")
    )
}

/// Você quis ver o resultado, e o site não está mais no ar.
pub fn rise(url: &str) -> String {
    format!(
        "O usuário quer ver o resultado desta tarefa, e nada responde em {url}. Suba o site de novo \
         num terminal `shell` desta bancada, nesse mesmo endereço, e deixe rodando. Não altere mais \
         nada. Se não der, diga por quê em uma linha."
    )
}

/// Um recado fora de tarefa. Quem não nasceu com o Duo tentaria responder pelo
/// `egeon send`, e ele não é um terminal.
pub fn aside(text: &str) -> String {
    format!(
        "{text}\n\n(Responda aqui mesmo, sem `egeon send`: eu leio a sua última mensagem quando o \
         turno acabar.)"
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
             Senão, diga em que item está com `egeon duo start` e continue."
        }
    }
}

/// O veredito da revisora, item por item.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Verdict {
    /// `(item, aprovado, o que provou ou o que falta)`.
    pub items: Vec<(String, bool, String)>,
    /// Algo quebrou fora dos itens.
    pub broken: bool,
    pub note: Option<String>,
}

impl Verdict {
    pub fn approved(&self) -> bool {
        !self.broken && self.items.iter().all(|(_, ok, _)| *ok)
    }
}

/// O que ela escreve no lugar do número quando fala da entrega inteira.
const WHOLE: &str = "geral";

pub fn verdict(step: &Step, text: &str) -> Result<Verdict, String> {
    let judged = step.live_items().filter(|i| i.state != ItemState::Waived);
    let known: Vec<&str> = judged.map(|i| i.id.as_str()).collect();
    let mut broken = false;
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
        if id == WHOLE {
            broken |= !approved;
            notes.push(line);
            continue;
        }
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
    if items.is_empty() && notes.is_empty() {
        return Err(format!("faltou a linha \"{WHOLE}\""));
    }
    Ok(Verdict {
        items,
        broken,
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
            workspaces: None,
            config: Some("/tmp/conta".into()),
            model: Some("opus".into()),
            effort: None,
            voice: None,
            held: false,
            limit: 3,
            routine_model: Some("haiku".into()),
            maestro_model: Some("sonnet".into()),
            tone: crate::protocol::duo::DuoTone::Direct,
        };
        let template = template(&profile, "claude");
        let [maestro, reviewer] = template.nodes.as_slice() else {
            panic!("dois agentes");
        };
        assert!(maestro.is_maestro() && !reviewer.is_maestro());
        assert_eq!(maestro.config.as_deref(), Some("/tmp/conta"));
        assert_eq!(maestro.model.as_deref(), Some("sonnet"));
        assert_eq!(reviewer.model.as_deref(), Some("opus"));
        assert_eq!(
            profile.clone().for_lane(false).model.as_deref(),
            Some("opus")
        );
        assert_eq!(profile.for_lane(true).model.as_deref(), Some("haiku"));
        assert!(maestro.prompt.as_deref().unwrap().contains("Egeon (Duo)"));
        assert_eq!(Cast::default().role(&reviewer.id), Some(Role::Reviewer));
    }
}
