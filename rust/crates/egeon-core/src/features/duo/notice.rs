//! O que a fala do Duo diz na notificação do sistema (decisão 151).

use super::model::DuoId;
use super::talk::Card;
use crate::features::activity::notice::clip;
use crate::features::chat::markdown;

/// Uma fala que ainda não virou aviso.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Said {
    pub duo: DuoId,
    /// O nome dele.
    pub name: String,
    /// A tarefa ou a rotina de que ele fala.
    pub about: Option<String>,
    pub text: String,
    /// Ele espera você.
    pub waits: bool,
}

/// O aviso pronto, menos o que é do sistema.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DuoNotice {
    pub duo: DuoId,
    pub title: String,
    pub body: String,
    pub waits: bool,
}

/// Cartões em que o próximo passo é seu.
pub fn card_waits(card: &Card) -> bool {
    match card {
        Card::Question { .. }
        | Card::Stuck { .. }
        | Card::Delivery { .. }
        | Card::Remove { .. } => true,
        Card::Routine { suggests, .. } => *suggests,
        Card::Status
        | Card::Task { .. }
        | Card::Bench { .. }
        | Card::Kept { .. }
        | Card::Memory { .. }
        | Card::Errand { .. }
        | Card::Benches { .. } => false,
    }
}

/// O cartão sem texto, em palavras: na conversa ele se explica sozinho.
pub fn card_text(card: &Card) -> &'static str {
    match card {
        Card::Status => "Este é o quadro das tarefas.",
        Card::Task { .. } => "Anotei a tarefa.",
        Card::Bench { .. } => "Abri a bancada.",
        Card::Delivery { .. } => "Está pronta: falta o seu sim para o merge.",
        Card::Question { .. } => "Tenho uma pergunta para você.",
        Card::Stuck { .. } => "A tarefa travou e preciso de você.",
        Card::Kept { .. } => "A bancada da tarefa ficou.",
        Card::Memory { .. } => "Mudei a minha memória.",
        Card::Errand { .. } => "Mandei o recado.",
        Card::Benches { .. } => "Estas são as bancadas.",
        Card::Remove { .. } => "Falta o seu clique para apagar a bancada.",
        Card::Routine { suggests: true, .. } => "Sugiro abrir uma tarefa. Posso?",
        Card::Routine { .. } => "A rotina está pronta.",
    }
}

/// A última linha pergunta algo. O `?` no meio de um endereço não conta.
pub fn asks(text: &str) -> bool {
    let last = text.trim().lines().last().unwrap_or_default();
    last.split_whitespace().any(|word| {
        word.trim_end_matches(['*', '_', '"', ')', '”'])
            .ends_with('?')
    })
}

/// O que ele disse de uma vez é um aviso só: a resposta com o cartão dela não
/// toca duas vezes. O que espera você vem na frente, para o corte não o levar.
pub fn gather(said: Vec<Said>) -> Vec<DuoNotice> {
    let mut by_duo: Vec<Vec<Said>> = Vec::new();
    for one in said {
        match by_duo.iter_mut().find(|g| g[0].duo == one.duo) {
            Some(group) => group.push(one),
            None => by_duo.push(vec![one]),
        }
    }
    by_duo.into_iter().filter_map(notice).collect()
}

fn notice(mut group: Vec<Said>) -> Option<DuoNotice> {
    group.sort_by_key(|s| !s.waits);
    let first = group.first()?;
    let waits = first.waits;
    let mut title = first.name.clone();
    if waits {
        title.push_str(" precisa de você");
    }
    let about = if waits {
        first.about.as_ref()
    } else {
        group.iter().find_map(|s| s.about.as_ref())
    };
    if let Some(about) = about {
        title.push_str(" · ");
        title.push_str(about);
    }
    let text = group
        .iter()
        .map(|s| markdown::plain_text(&markdown::blocks(&s.text)))
        .collect::<Vec<_>>()
        .join(" ");
    let flat = text.split_whitespace().collect::<Vec<_>>().join(" ");
    Some(DuoNotice {
        duo: first.duo.clone(),
        title,
        body: clip(&flat),
        waits,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn said(text: &str, waits: bool, about: Option<&str>) -> Said {
        Said {
            duo: DuoId::new("egeon").unwrap(),
            name: "Egeon".into(),
            about: about.map(str::to_owned),
            text: text.into(),
            waits,
        }
    }

    #[test]
    fn o_que_ele_diz_de_uma_vez_e_um_aviso_so_com_a_pergunta_na_frente() {
        let all = gather(vec![
            said("Olhei o **chat**.", false, None),
            said("Posso apagar a tabela?", true, Some("Chat rápido")),
        ]);
        assert_eq!(all.len(), 1);
        assert_eq!(all[0].title, "Egeon precisa de você · Chat rápido");
        assert_eq!(all[0].body, "Posso apagar a tabela? Olhei o chat.");
        assert!(all[0].waits);
    }

    #[test]
    fn mostra_o_comeco_sem_as_marcas_do_texto() {
        let long = format!("Veja [o plano](https://x.y/z)\n\n- {}", "a".repeat(300));
        let one = gather(vec![said(&long, false, None)]).remove(0);
        assert_eq!(one.title, "Egeon");
        assert!(one.body.starts_with("Veja o plano • aaa"), "{}", one.body);
        // 180 letras e as reticências, como o aviso de um terminal.
        assert_eq!(one.body.chars().count(), 181);
    }

    #[test]
    fn so_a_pergunta_no_fim_espera_resposta() {
        for text in ["Qual projeto?", "Achei dois.\n\n**Qual deles?** Me diga."] {
            assert!(asks(text), "{text}");
        }
        for text in ["", "Por quê? Explico.\nPronto.", "Veja https://x.y/?a=1"] {
            assert!(!asks(text), "{text}");
        }
    }
}
