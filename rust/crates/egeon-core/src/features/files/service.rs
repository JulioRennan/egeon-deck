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
    let body = lines.join("\n");
    // Trecho que já tem ``` dentro fecharia a cerca antes da hora.
    let mut fence = "```".to_owned();
    while body.contains(&fence) {
        fence.push('`');
    }
    format!("Em `{rel}` ({range}):\n{fence}{language}\n{body}\n{fence}")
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
