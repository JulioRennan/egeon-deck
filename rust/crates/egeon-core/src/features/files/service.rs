//! As regras que juntam disco e texto: a citação de trecho no composer.

use super::disk::lines_of;
use super::model::language_of;

/// O bloco que vai antes do texto do `chat_send` por trecho citado:
/// ``Em `caminho` (linhas a–b):`` e o trecho num bloco de código com a
/// linguagem.
pub fn quote_block(rel: &str, from: usize, to: usize, text: &str) -> String {
    let (from, to) = (from.max(1), to.max(from.max(1)));
    let lines = lines_of(text, from, to);
    let range = if from == to {
        format!("linha {from}")
    } else {
        format!("linhas {from}–{to}")
    };
    let language = match language_of(rel) {
        "plaintext" => "",
        other => other,
    };
    format!(
        "Em `{rel}` ({range}):\n{}",
        fenced(&lines.join("\n"), language)
    )
}

/// O trecho citado da prévia web (decisão 98) ou do diff: o seletor e o `outerHTML`
/// cortado que a UI mandou, no bloco com a linguagem.
pub fn snippet_block(snippet: &str, language: &str) -> String {
    let language: String = language
        .chars()
        .filter(|c| c.is_ascii_alphanumeric() || matches!(c, '+' | '-' | '_'))
        .collect();
    // O trecho escolhido na tela de diff (decisão 124) diz de onde é na
    // primeira linha dele.
    let origin = if language == "diff" {
        "Neste diff"
    } else {
        "Na prévia web"
    };
    format!(
        "{origin}:\n{}",
        fenced(snippet.trim_end_matches(['\n', '\r']), &language)
    )
}

/// O bloco de uma citação ao agente: as linhas do arquivo, o trecho da prévia
/// web e o comentário, nessa ordem (decisão 98). `None` sem arquivo nem trecho.
pub fn cited(
    file: Option<String>,
    snippet: Option<(&str, &str)>,
    comment: Option<&str>,
) -> Option<String> {
    let mut parts: Vec<String> = file.into_iter().collect();
    if let Some((snippet, language)) = snippet.filter(|(s, _)| !s.trim().is_empty()) {
        parts.push(snippet_block(snippet, language));
    }
    if parts.is_empty() {
        return None;
    }
    if let Some(comment) = comment.map(str::trim).filter(|c| !c.is_empty()) {
        parts.push(comment.to_owned());
    }
    Some(parts.join("\n\n"))
}

fn fenced(body: &str, language: &str) -> String {
    // Trecho que já tem ``` dentro fecharia a cerca antes da hora.
    let mut fence = "```".to_owned();
    while body.contains(&fence) {
        fence.push('`');
    }
    format!("{fence}{language}\n{body}\n{fence}")
}

/// O texto do composer com os blocos das citações na frente.
pub fn with_quotes(blocks: &[String], text: &str) -> String {
    if blocks.is_empty() {
        return text.to_owned();
    }
    let mut out = blocks.join("\n\n");
    if !text.trim().is_empty() {
        out.push_str("\n\n");
        out.push_str(text);
    }
    out
}
