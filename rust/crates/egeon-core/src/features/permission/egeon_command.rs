//! O comando `egeon` que o nó ACP aprova sozinho (proposta 78): ler a bancada
//! e conversar com os vizinhos é o canal do próprio Egeon, e o protocolo pede
//! um `egeon trace` por turno. Pedir permissão a cada um pararia todo turno do
//! agente à espera de alguém. O resto da cadeia (aresta, `maxSends`, fila)
//! continua valendo, porque quem confere é o `egeon`.
//!
//! Só passa a forma exata: o programa `egeon`, um dos subcomandos da lista e
//! argumentos sem nada que o shell interprete. A única exceção é o heredoc do
//! `send` e do `trace`, com o marcador entre aspas (o corpo é literal: nem `$(`
//! nem crase expandem) e fechado na última linha. Qualquer outra forma vai
//! para a bandeja.

/// Os subcomandos que só leem a bancada ou falam com um vizinho. `apply`,
/// `allow`, `deny` e o resto mudam a bancada ou decidem por alguém.
const NEIGHBOR: [&str; 5] = ["peers", "status", "peek", "send", "trace"];
/// Os que recebem o texto pelo stdin.
const WITH_BODY: [&str; 2] = ["send", "trace"];

/// O comando que o agente quer rodar pode ser aprovado sem perguntar.
pub fn approves_itself(command: &str) -> bool {
    let command = command.strip_suffix('\n').unwrap_or(command);
    let mut lines = command.split('\n');
    let Some(head) = lines.next() else {
        return false;
    };
    let body: Vec<&str> = lines.collect();
    let mut words: Vec<&str> = head.split_whitespace().collect();
    let tag = match body.last() {
        None => None,
        Some(last) => {
            let Some(tag) = heredoc_tag(&mut words) else {
                return false;
            };
            // O marcador fecha na última linha, e só nela: uma linha igual
            // antes dela fecharia o heredoc ali, e o que vem depois seria
            // comando.
            let closes = |line: &&str| line.trim_end_matches('\r') == tag;
            if !closes(last) || body[..body.len() - 1].iter().any(closes) {
                return false;
            }
            Some(tag)
        }
    };
    let [program, subcommand, arguments @ ..] = words.as_slice() else {
        return false;
    };
    *program == "egeon"
        && NEIGHBOR.contains(subcommand)
        && (tag.is_none() || WITH_BODY.contains(subcommand))
        && arguments.iter().all(|a| plain(a))
}

/// Tira do fim da linha o `<<'TAG'` (ou `<< "TAG"`) e devolve o marcador.
/// Sem aspas o corpo expandiria `$(…)` e crase: não serve.
fn heredoc_tag<'a>(words: &mut Vec<&'a str>) -> Option<&'a str> {
    let last = words.pop()?;
    let quoted = match last.strip_prefix("<<") {
        Some("") => return None,
        Some(rest) => rest,
        None => {
            let operator = words.pop()?;
            (operator == "<<").then_some(last)?
        }
    };
    let tag = ['\'', '"'].iter().find_map(|q| {
        quoted
            .strip_prefix(*q)
            .and_then(|rest| rest.strip_suffix(*q))
    })?;
    (!tag.is_empty() && tag.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')).then_some(tag)
}

/// Um argumento que o shell passa como está: endereço, número, nome.
fn plain(word: &str) -> bool {
    !word.is_empty()
        && word
            .chars()
            .all(|c| c.is_alphanumeric() || "-_./:@=+,".contains(c))
}

#[cfg(test)]
mod tests {
    use super::approves_itself;

    #[test]
    fn os_comandos_de_vizinho_passam() {
        for command in [
            "egeon peers",
            "egeon status",
            "egeon peek egeon-deck/ui 40",
            "egeon send deck/revisor <<'MB'\nolha o diff em rust/\nMB",
            "egeon trace <<'MB'\npedido: x — entrega: `echo a > prova.txt` e $(nada)\nMB",
            "egeon trace << \"FIM\"\nlinha\nFIM\n",
            "egeon send deck/b",
        ] {
            assert!(approves_itself(command), "{command}");
        }
    }

    #[test]
    fn o_que_muda_a_bancada_ou_escapa_vai_para_a_bandeja() {
        for command in [
            "egeon apply <<'JSON'\n{}\nJSON",
            "egeon allow 3",
            "egeon deny 3",
            "egeon",
            "egeon send x; rm -rf ~",
            "egeon send x && rm -rf ~",
            "egeon peek a | sh",
            "egeon trace $(rm -rf ~)",
            "egeon trace `rm -rf ~`",
            "egeon peek a > /etc/passwd",
            "egeon peek a 2>&1",
            "egeon send 'a b'",
            "EGEON_TARGET=x egeon send y",
            "/usr/bin/egeon peers",
            "sudo egeon peers",
            "egeon peers\nrm -rf ~",
            // Heredoc sem aspas: o corpo expandiria.
            "egeon trace <<MB\n$(rm -rf ~)\nMB",
            // Uma linha a mais depois do marcador roda como comando.
            "egeon trace <<'MB'\nfeito\nMB\nrm -rf ~",
            // O marcador no meio fecha antes: o resto vira comando.
            "egeon trace <<'MB'\nfeito\nMB\nrm -rf ~\nMB",
            // Heredoc só para quem lê o stdin.
            "egeon peek a <<'MB'\nx\nMB",
            "egeon trace <<'MB' ; rm -rf ~\nx\nMB",
            "egeon trace <<'M B'\nx\nM B",
            "egeon trace <<''\nx\n",
        ] {
            assert!(!approves_itself(command), "{command}");
        }
    }
}
