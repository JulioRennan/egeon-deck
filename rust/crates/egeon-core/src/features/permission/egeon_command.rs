//! O comando `egeon` que o nó ACP aprova sozinho (decisão 88, ajustada pela
//! pergunta 91): ler a bancada e conversar com os vizinhos é o canal do próprio
//! Egeon, e o protocolo pede um `egeon trace` por turno. Pedir permissão a cada
//! um pararia todo turno do agente à espera de alguém. O resto da cadeia
//! (aresta, `maxSends`, fila, os poderes de maestro) continua valendo, porque
//! quem confere é o `egeon`.
//!
//! O pedido é lido como o bash o leria, num subconjunto pequeno: comandos
//! `egeon` com argumentos que o shell passa como estão, `echo` de literal (os
//! cabeçalhos `echo "=== X ==="`) e `true` (o `|| true`), ligados por `&&`,
//! `||`, `;`, quebra de linha e parênteses de agrupamento. O heredoc só no fim
//! da linha e com o marcador entre aspas (o corpo é literal: nem `$(` nem crase
//! expandem). Qualquer outro caractere — pipe, redirecionamento, `$`, crase,
//! `&` sozinho, `\` — manda o pedido inteiro para a bandeja.

/// Os subcomandos que qualquer nó roda sem perguntar: leem a bancada ou falam
/// com um vizinho. Os de maestro (`bench`, `models`, `permissions`) só
/// respondem a quem é maestro; para os outros, a recusa é do próprio `egeon`.
const NEIGHBOR: [&str; 10] = [
    "peers",
    "status",
    "peek",
    "send",
    "trace",
    "permissions",
    "bench",
    "models",
    "guide",
    "tasks",
];
/// As ações do `egeon task`: o protocolo da fila de prompts, como o `send` e
/// o `trace`. `ask` e `note` leem o texto do stdin; o `done` leva a nota nos
/// argumentos, que podem vir entre aspas (literal, sem nada que o shell
/// expanda).
const TASK: [&str; 3] = ["done", "ask", "note"];
const TASK_BODY: [&str; 2] = ["ask", "note"];
/// O maestro também decide pelo time e confere um plano: quem confere se ele
/// pode é a rota do `egeon`. O `apply` fica de fora: cria terminal shell com
/// `cmd` livre, que rodaria sem ninguém ver (pergunta 91, até o Julio decidir).
const MAESTRO: [&str; 3] = ["allow", "deny", "plan"];
/// Os que recebem o texto pelo stdin.
const WITH_BODY: [&str; 3] = ["send", "trace", "plan"];

/// Quem pede: o maestro da bancada roda também os subcomandos de maestro.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Caller {
    Neighbor,
    Maestro,
}

impl Caller {
    fn runs(self, subcommand: &str) -> bool {
        NEIGHBOR.contains(&subcommand) || self == Self::Maestro && MAESTRO.contains(&subcommand)
    }
}

/// O comando que o agente quer rodar pode ser aprovado sem perguntar: cada
/// comando da sequência passa sozinho, e há pelo menos um `egeon`.
pub fn approves_itself(command: &str, caller: Caller) -> bool {
    let Some(all) = commands(command) else {
        return false;
    };
    let mut egeon = false;
    let passes = all.iter().all(|c| match c.words.as_slice() {
        [
            Word::Plain("egeon"),
            Word::Plain("task"),
            Word::Plain(action),
            Word::Plain(_id),
            ..,
        ] if TASK.contains(action) => {
            egeon = true;
            !c.body || TASK_BODY.contains(action)
        }
        [
            Word::Plain("egeon"),
            Word::Plain(subcommand),
            arguments @ ..,
        ] => {
            egeon = true;
            caller.runs(subcommand)
                && (!c.body || WITH_BODY.contains(subcommand))
                && arguments.iter().all(|a| matches!(a, Word::Plain(_)))
        }
        [Word::Plain("echo"), ..] => !c.body,
        [Word::Plain("true")] => !c.body,
        _ => false,
    });
    passes && egeon
}

/// Os subcomandos `egeon` do pedido, na ordem (`["send", "trace"]`). `None`
/// quando há algo além de comandos `egeon` que o shell rode como estão.
pub fn egeon_subcommands(command: &str) -> Option<Vec<String>> {
    let all = commands(command)?;
    if all.is_empty() {
        return None;
    }
    all.iter()
        .map(|c| match c.words.as_slice() {
            [
                Word::Plain("egeon"),
                Word::Plain(subcommand),
                arguments @ ..,
            ] if arguments.iter().all(|a| matches!(a, Word::Plain(_))) => {
                Some((*subcommand).to_owned())
            }
            _ => None,
        })
        .collect()
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Word<'a> {
    /// Uma palavra que o shell passa como está: endereço, número, flag.
    Plain(&'a str),
    /// Um literal entre aspas, sem nada que o shell expanda.
    Quoted,
}

/// Um comando simples da sequência: as palavras, sem o `<<'TAG'`, e se abria
/// um corpo.
#[derive(Default)]
struct Command<'a> {
    words: Vec<Word<'a>>,
    body: bool,
}

/// O pedido partido nos comandos simples que o bash rodaria. `None` quando o
/// shell poderia ler diferente ou rodar algo fora do subconjunto.
fn commands(text: &str) -> Option<Vec<Command<'_>>> {
    // O bash só fecha o heredoc na linha idêntica ao marcador: com `\r` no
    // meio, "MB\r" fecharia aqui e não lá, e o que o bash roda como comando
    // passaria por corpo.
    if text.contains('\r') {
        return None;
    }
    let lines: Vec<&str> = text.split('\n').collect();
    let mut out = Vec::new();
    let mut current = Command::default();
    let mut depth = 0usize;
    let mut at = 0;
    while let Some(line) = lines.get(at) {
        at += 1;
        let mut rest = *line;
        let mut tag = None;
        loop {
            rest = rest.trim_start_matches([' ', '\t']);
            if rest.is_empty() {
                break;
            }
            // O heredoc fecha a linha: depois dele o bash ainda leria comando
            // na mesma linha, e o corpo começaria só na seguinte.
            if tag.is_some() {
                return None;
            }
            if let Some(after) = ["&&", "||", ";"]
                .iter()
                .find_map(|op| rest.strip_prefix(op))
            {
                close(&mut current, &mut out);
                rest = after;
            } else if let Some(after) = rest.strip_prefix('(') {
                // Só no começo de um comando: `nome ( … )` seria uma função,
                // e `((` é aritmética, não agrupamento.
                if !current.words.is_empty() || after.starts_with('(') {
                    return None;
                }
                depth += 1;
                rest = after;
            } else if let Some(after) = rest.strip_prefix(')') {
                close(&mut current, &mut out);
                depth = depth.checked_sub(1)?;
                rest = after;
            } else if let Some(after) = rest.strip_prefix("<<") {
                if current.words.is_empty() {
                    return None;
                }
                let (found, after) = heredoc_tag(after)?;
                tag = Some(found);
                current.body = true;
                rest = after;
            } else {
                let (word, after) = word(rest)?;
                current.words.push(word);
                rest = after;
            }
        }
        if let Some(tag) = tag {
            // O corpo vai até a primeira linha que é só o marcador: é ali que o
            // shell fecha, e o que vem depois é comando, conferido como tal.
            let end = lines[at..].iter().position(|l| *l == tag)?;
            at += end + 1;
        }
        close(&mut current, &mut out);
    }
    (depth == 0).then_some(out)
}

fn close<'a>(current: &mut Command<'a>, out: &mut Vec<Command<'a>>) {
    if !current.words.is_empty() {
        out.push(std::mem::take(current));
    }
}

/// O marcador do `<<'TAG'` (ou `<< "TAG"`) e o resto da linha. Sem aspas o
/// corpo expandiria `$(…)` e crase: não serve.
fn heredoc_tag(text: &str) -> Option<(&str, &str)> {
    let text = text.trim_start_matches([' ', '\t']);
    let quote = text.chars().next().filter(|c| *c == '\'' || *c == '"')?;
    let inner = &text[1..];
    let end = inner.find(quote)?;
    let tag = &inner[..end];
    let rest = &inner[end + 1..];
    let valid = !tag.is_empty() && tag.chars().all(|c| c.is_ascii_alphanumeric() || c == '_');
    (valid && ends_word(rest)).then_some((tag, rest))
}

/// A palavra no começo de `text` e o que sobra. Palavra colada em aspas ou em
/// qualquer caractere de fora do subconjunto não é lida.
fn word(text: &str) -> Option<(Word<'_>, &str)> {
    let first = text.chars().next()?;
    let (word, rest) = if first == '\'' || first == '"' {
        let inner = &text[1..];
        let end = inner.find(first)?;
        let literal = &inner[..end];
        // Entre aspas duplas o bash ainda expande `$`, crase e `\`; o `!` fica
        // de fora por precaução.
        if first == '"' && literal.contains(['$', '`', '\\', '!']) {
            return None;
        }
        (Word::Quoted, &inner[end + 1..])
    } else {
        let end = text.find(|c: char| !plain(c)).unwrap_or(text.len());
        if end == 0 {
            return None;
        }
        (Word::Plain(&text[..end]), &text[end..])
    };
    ends_word(rest).then_some((word, rest))
}

/// Depois da palavra só vem espaço, fim de linha ou operador do subconjunto.
fn ends_word(rest: &str) -> bool {
    rest.is_empty()
        || rest.starts_with([' ', '\t', ';', ')'])
        || rest.starts_with("&&")
        || rest.starts_with("||")
}

/// Um caractere que o shell passa como está.
fn plain(c: char) -> bool {
    c.is_alphanumeric() || "-_./:@=+,".contains(c)
}

#[cfg(test)]
mod tests {
    use super::{Caller, approves_itself, egeon_subcommands};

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
            // Os de leitura da bancada: quem não é maestro leva a recusa do egeon.
            "egeon permissions",
            "egeon bench",
            "egeon models",
            "egeon guide",
            "egeon peers && egeon status; egeon peek a 20 || true",
            "echo \"=== BENCH ===\" && egeon bench",
            // O protocolo da fila de prompts.
            "egeon tasks",
            "egeon task done 3",
            "egeon task done t-9 \"feito: testes passando\" && egeon trace <<'MB'\nok\nMB",
            "egeon task ask 3 <<'MB'\nqual banco? `psql` ou $(sqlite)\nMB",
            "egeon task note 3 <<'MB'\nachei o bug\nMB",
        ] {
            assert!(approves_itself(command, Caller::Neighbor), "{command}");
            assert!(approves_itself(command, Caller::Maestro), "{command}");
        }
        assert_eq!(
            egeon_subcommands("egeon send m <<'MB'\noi\nMB\negeon trace <<'MB'\nx\nMB"),
            Some(vec!["send".to_owned(), "trace".to_owned()])
        );
        assert_eq!(egeon_subcommands("egeon send m\nrm -rf ~"), None);
        assert_eq!(egeon_subcommands("egeon send x; rm -rf ~"), None);
        assert_eq!(egeon_subcommands("echo oi && egeon send x"), None);
    }

    #[test]
    fn o_maestro_aprova_sozinho_o_que_o_egeon_confere() {
        // As formas do log real da bancada com maestro agy.
        for command in [
            "egeon allow 3",
            "egeon deny p3-1796576374991",
            "egeon plan <<'JSON'\n{\"nodes\": []}\nJSON",
            "(egeon allow p3-1796576374991 --always || true) && egeon permissions",
            "(egeon allow p15-1 --always || true) && (egeon allow p17-2 --always || true) && egeon trace <<'MB'\npedido: aprovar — entrega: ok\nMB",
            "echo \"=== PEDIDOS ===\" && egeon permissions && echo '=== BENCH ===' && egeon bench",
            "egeon allow 3; egeon deny 4",
            "( egeon permissions )",
            "egeon allow p4\negeon trace <<'MB'\nok\nMB",
            "egeon send m <<'MB'\n5\nMB\negeon plan <<'JSON'\n{}\nJSON",
        ] {
            assert!(approves_itself(command, Caller::Maestro), "{command}");
        }
        for command in [
            "egeon allow 3",
            "egeon deny 3",
            "egeon apply <<'JSON'\n{}\nJSON",
            "egeon plan <<'JSON'\n{}\nJSON",
            "(egeon allow p3 --always || true) && egeon permissions",
            "egeon allow p4\negeon trace <<'MB'\nok\nMB",
        ] {
            assert!(!approves_itself(command, Caller::Neighbor), "{command}");
        }
    }

    #[test]
    fn o_que_escapa_vai_para_a_bandeja() {
        for command in [
            "egeon",
            "egeon hook stop",
            "egeon task",
            "egeon task done",
            "egeon task kill 3",
            "egeon task done <<'MB'\nx\nMB",
            "egeon task done 3 <<'MB'\nx\nMB",
            "egeon task done 3 \"$(rm -rf ~)\"",
            "egeon task done 3 nota > /etc/passwd",
            "egeon task note 3 \"x\" | sh",
            // O `apply` pode criar shell com `cmd` livre: vai à bandeja.
            "egeon apply <<'JSON'\n{\"nodes\": [{\"id\": \"x\", \"kind\": \"shell\"}]}\nJSON",
            "egeon send m <<'MB'\n5\nMB\negeon apply <<'JSON'\n{}\nJSON",
            "((egeon status,x))",
            "egeon send x; rm -rf ~",
            "egeon send x && rm -rf ~",
            "(egeon allow x) && rm -rf ~",
            "(egeon allow x || rm -rf ~)",
            "egeon peek a | sh",
            "egeon bench | sh",
            "egeon bench | python3 -c \"import json\"",
            "egeon permissions && echo \"=== X ===\" && egeon bench | python3 -c 'print(1)'",
            "egeon peek a & rm -rf ~",
            "egeon trace $(rm -rf ~)",
            "egeon trace `rm -rf ~`",
            "echo \"$(rm -rf ~)\" && egeon peers",
            "echo \"`rm -rf ~`\" && egeon peers",
            "echo \"a\\\"b\" && egeon peers",
            "echo \"oi\"$(rm) && egeon peers",
            "echo 'a'b && egeon peers",
            "echo \"=== só cabeçalho ===\"",
            "true",
            "echo oi > /etc/passwd && egeon peers",
            "egeon peek a > /etc/passwd",
            "egeon peek a 2>&1",
            "egeon send 'a b'",
            "egeon send \"a\"",
            "EGEON_TARGET=x egeon send y",
            "/usr/bin/egeon peers",
            "sudo egeon peers",
            "! egeon peers",
            "egeon peers # comentário",
            "{ egeon peers; }",
            "egeon () ( egeon peers ); egeon peers",
            "egeon peers (rm)",
            "(egeon peers",
            "egeon peers)",
            "egeon peers\nrm -rf ~",
            "egeon peers \\\n&& rm -rf ~",
            // Heredoc sem aspas: o corpo expandiria.
            "egeon trace <<MB\n$(rm -rf ~)\nMB",
            "egeon trace <<-'MB'\nx\nMB",
            // Uma linha a mais depois do marcador roda como comando.
            "egeon trace <<'MB'\nfeito\nMB\nrm -rf ~",
            // O marcador no meio fecha antes: o resto vira comando.
            "egeon trace <<'MB'\nfeito\nMB\nrm -rf ~\nMB",
            // Heredoc só para quem lê o stdin, e nunca no meio da linha.
            "egeon peek a <<'MB'\nx\nMB",
            "echo <<'MB'\nx\nMB\negeon peers",
            "egeon trace <<'MB' ; rm -rf ~\nx\nMB",
            "egeon trace <<'MB' && egeon peers\nx\nMB",
            "egeon trace <<'M B'\nx\nM B",
            "egeon trace <<''\nx\n",
            "egeon trace <<'MB'\nnunca fecha",
            "",
            "\n",
            // Na sequência, basta um que não passe.
            "egeon trace <<'MB'\nok\nMB\negeon send m <<'MB'\nx",
            "egeon peers\negeon peek a | sh",
            // O `\r` faria o parser e o bash discordarem de onde o corpo acaba.
            "egeon send a <<'MB'\nMB\r\negeon trace <<'XX'\nMB\nrm -rf ~\nXX\n",
            "egeon trace <<'MB'\nok\r\nMB",
            "egeon peers\r",
        ] {
            assert!(!approves_itself(command, Caller::Maestro), "{command}");
            assert!(!approves_itself(command, Caller::Neighbor), "{command}");
        }
    }
}
