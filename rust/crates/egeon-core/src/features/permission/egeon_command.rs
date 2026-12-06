//! O comando `egeon` que o nó ACP aprova sozinho (proposta 78): ler a bancada
//! e conversar com os vizinhos é o canal do próprio Egeon, e o protocolo pede
//! um `egeon trace` por turno. Pedir permissão a cada um pararia todo turno do
//! agente à espera de alguém. O resto da cadeia (aresta, `maxSends`, fila)
//! continua valendo, porque quem confere é o `egeon`.
//!
//! Só passa a forma exata: o programa `egeon`, um dos subcomandos da lista e
//! argumentos sem nada que o shell interprete. A única exceção é o heredoc do
//! `send` e do `trace`, com o marcador entre aspas (o corpo é literal: nem `$(`
//! nem crase expandem). Vários desses seguidos, um por linha, também passam:
//! cada linha depois do corpo é conferida como comando. Qualquer outra forma
//! vai para a bandeja.

/// Os subcomandos que só leem a bancada ou falam com um vizinho. `apply`,
/// `allow`, `deny` e o resto mudam a bancada ou decidem por alguém.
const NEIGHBOR: [&str; 5] = ["peers", "status", "peek", "send", "trace"];
/// Os que recebem o texto pelo stdin.
const WITH_BODY: [&str; 2] = ["send", "trace"];

/// O comando que o agente quer rodar pode ser aprovado sem perguntar. Vale
/// também uma sequência, um comando por linha (o `agy` junta o `send` e o
/// `trace` do fim do turno num pedido só), desde que cada um passe sozinho.
pub fn approves_itself(command: &str) -> bool {
    statements(command).is_some_and(|all| {
        !all.is_empty()
            && all.iter().all(|s| {
                let [program, subcommand, arguments @ ..] = s.words.as_slice() else {
                    return false;
                };
                *program == "egeon"
                    && NEIGHBOR.contains(subcommand)
                    && (!s.body || WITH_BODY.contains(subcommand))
                    && arguments.iter().all(|a| plain(a))
            })
    })
}

/// Os subcomandos `egeon` do pedido, na ordem (`["send", "trace"]`). `None`
/// quando há algo além de comandos `egeon` que o shell rode como estão.
pub fn egeon_subcommands(command: &str) -> Option<Vec<String>> {
    statements(command)?
        .iter()
        .map(|s| match s.words.as_slice() {
            ["egeon", subcommand, arguments @ ..] if arguments.iter().all(|a| plain(a)) => {
                Some((*subcommand).to_owned())
            }
            _ => None,
        })
        .collect()
}

/// Uma linha de comando da sequência: as palavras, sem o `<<'TAG'`, e se
/// abria um corpo.
struct Statement<'a> {
    words: Vec<&'a str>,
    body: bool,
}

/// O pedido partido como o shell o lê: cada linha é um comando, e o heredoc
/// leva as linhas do corpo até o marcador. `None` quando o shell poderia ler
/// diferente (heredoc torto ou sem fechar, `\r`).
fn statements(command: &str) -> Option<Vec<Statement<'_>>> {
    // O bash só fecha o heredoc na linha idêntica ao marcador: com `\r` no
    // meio, "MB\r" fecharia aqui e não lá, e o que o bash roda como comando
    // passaria por corpo.
    if command.contains('\r') {
        return None;
    }
    let command = command.strip_suffix('\n').unwrap_or(command);
    let lines: Vec<&str> = command.split('\n').collect();
    let mut at = 0;
    let mut out = Vec::new();
    while let Some(line) = lines.get(at) {
        at += 1;
        if line.trim().is_empty() {
            continue;
        }
        let mut words: Vec<&str> = line.split_whitespace().collect();
        let opens = words.last().is_some_and(|w| w.starts_with("<<"))
            || words.len() >= 2 && words[words.len() - 2] == "<<";
        if opens {
            let tag = heredoc_tag(&mut words)?;
            // O corpo vai até a primeira linha que é só o marcador: é ali que o
            // shell fecha, e o que vem depois é comando, conferido como tal.
            let close = lines[at..].iter().position(|l| *l == tag)?;
            at += close + 1;
        }
        out.push(Statement { words, body: opens });
    }
    Some(out)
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
            // O fim de turno do agy: o send e o trace num pedido só.
            "egeon send e2e/m <<'MB'\n5\nMB\negeon trace <<'MB'\npedido: x — entrega: y\nMB",
            "egeon peers\n\negeon status",
        ] {
            assert!(approves_itself(command), "{command}");
        }
        assert_eq!(
            super::egeon_subcommands("egeon send m <<'MB'\noi\nMB\negeon trace <<'MB'\nx\nMB"),
            Some(vec!["send".to_owned(), "trace".to_owned()])
        );
        assert_eq!(super::egeon_subcommands("egeon send m\nrm -rf ~"), None);
        assert_eq!(super::egeon_subcommands("egeon send x; rm -rf ~"), None);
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
            "",
            "\n",
            // Na sequência, basta um que não passe.
            "egeon allow p4\negeon trace <<'MB'\nok\nMB",
            "egeon send m <<'MB'\n5\nMB\negeon apply <<'JSON'\n{}\nJSON",
            "egeon trace <<'MB'\nok\nMB\negeon send m <<'MB'\nx",
            "egeon peers\negeon peek a | sh",
            // O `\r` faria o parser e o bash discordarem de onde o corpo acaba.
            "egeon send a <<'MB'\nMB\r\negeon trace <<'XX'\nMB\nrm -rf ~\nXX\n",
            "egeon trace <<'MB'\nok\r\nMB",
        ] {
            assert!(!approves_itself(command), "{command}");
        }
    }
}
