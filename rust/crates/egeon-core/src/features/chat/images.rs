//! As imagens de um prompt, separadas do texto. O chat manda a imagem como o
//! caminho colado no último parágrafo (`ChatAttachmentsCubit.take`: o texto,
//! uma linha em branco e os caminhos, com aspas simples e `'\''` só quando
//! precisa); o Claude grava no transcript `[Image #N]` no lugar e o põe na
//! frente. Para o eco casar com o transcript e a bolha não mostrar nem um nem
//! outro, os dois lados saem daqui como o texto que sobra e quantas imagens
//! havia.

use std::sync::LazyLock;

use regex::{Captures, Regex};
use serde::{Deserialize, Serialize};

const EXTENSIONS: &str = "png|jpe?g|gif|webp|heic|heif|tiff?|bmp";

/// `[Image #4]`, como o Claude grava; o espaço depois vai junto.
static TOKEN: LazyLock<Option<Regex>> = LazyLock::new(|| Regex::new(r"\[Image #\d+\][ \t]*").ok());

/// Um caminho absoluto de imagem: entre aspas simples (com o apóstrofo do
/// nome escapado como `'\''`), entre aspas duplas, ou sem aspas (com o espaço
/// escapado `\ ` de quem arrasta o arquivo para o terminal).
static PATH: LazyLock<Option<Regex>> = LazyLock::new(|| {
    let start = r"(?:/|~/|[A-Za-z]:\\)";
    Regex::new(&format!(
        r#"(?i)'{start}(?:[^'\n]|'\\'')*\.(?:{EXTENSIONS})'|"{start}[^"\n]*\.(?:{EXTENSIONS})"|{start}(?:[^\s'"\\]|\\.)+\.(?:{EXTENSIONS})"#
    ))
    .ok()
});

/// Uma imagem da mensagem com arquivo para a UI abrir. No fio é
/// `{"path": …, "kind": "image"}`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct Attachment {
    pub path: String,
    pub kind: AttachmentKind,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum AttachmentKind {
    Image,
}

/// Os anexos de um prompt: os arquivos que o transcript deu ao cache
/// (`cached`) ou, sem eles — o eco ainda pendente —, os caminhos colados.
pub fn attachments(text: &str, cached: &[String]) -> Vec<Attachment> {
    let paths = if cached.is_empty() {
        pasted(text)
    } else {
        cached.to_vec()
    };
    paths
        .into_iter()
        .map(|path| Attachment {
            path,
            kind: AttachmentKind::Image,
        })
        .collect()
}

/// Os caminhos colados no último parágrafo, sem as aspas e os escapes. O `~/`
/// fica de fora: a UI abre o arquivo pelo caminho como ele vem.
fn pasted(text: &str) -> Vec<String> {
    let rest = TOKEN
        .as_ref()
        .map_or_else(|| text.into(), |re| re.replace_all(text, ""));
    let (_, last) = last_paragraph(&rest);
    let (Some(re), Some(_)) = (PATH.as_ref(), only_paths(last)) else {
        return Vec::new();
    };
    re.find_iter(last)
        .map(|found| unquoted(found.as_str()))
        .filter(|path| !path.starts_with('~'))
        .collect()
}

fn unquoted(raw: &str) -> String {
    if let Some(inner) = raw.strip_prefix('\'').and_then(|r| r.strip_suffix('\'')) {
        return inner.replace(r"'\''", "'");
    }
    if let Some(inner) = raw.strip_prefix('"').and_then(|r| r.strip_suffix('"')) {
        return inner.to_owned();
    }
    // No caminho do Windows a barra invertida é separador, não escape.
    if !raw.starts_with(['/', '~']) {
        return raw.to_owned();
    }
    let mut out = String::with_capacity(raw.len());
    let mut chars = raw.chars();
    while let Some(c) = chars.next() {
        out.extend(if c == '\\' { chars.next() } else { Some(c) });
    }
    out
}

fn last_paragraph(text: &str) -> (&str, &str) {
    let trimmed = text.trim_end();
    trimmed.rsplit_once("\n\n").unwrap_or(("", trimmed))
}

/// O texto sem as imagens e quantas eram. O `[Image #N]` sai de onde estiver;
/// o caminho, só do último parágrafo e só se ele for feito de caminhos de
/// imagem — no meio do texto, o caminho é assunto, não anexo.
pub fn split(text: &str) -> (String, usize) {
    let mut count = 0;
    let mut rest = text.to_owned();
    if let Some(re) = TOKEN.as_ref() {
        count += re.find_iter(&rest).count();
        rest = re.replace_all(&rest, "").into_owned();
    }
    let (head, last) = last_paragraph(&rest);
    if let Some(paths) = only_paths(last) {
        count += paths;
        rest = head.to_owned();
    }
    if count == 0 {
        return (text.to_owned(), 0);
    }
    (tidy(&rest), count)
}

/// Quantos caminhos de imagem o parágrafo tem, se não tiver mais nada.
fn only_paths(paragraph: &str) -> Option<usize> {
    let re = PATH.as_ref()?;
    let mut found = 0;
    let left = re.replace_all(paragraph, |_: &Captures| {
        found += 1;
        ""
    });
    (found > 0 && left.trim().is_empty()).then_some(found)
}

/// O prompt como aparece numa citação: o texto sem as imagens e, só com
/// imagem, "imagem" ou "N imagens".
pub fn quoted(text: &str) -> String {
    match split(text) {
        (rest, 0) => rest,
        (rest, _) if !rest.is_empty() => rest,
        (_, 1) => "imagem".to_owned(),
        (_, n) => format!("{n} imagens"),
    }
}

/// O buraco que o caminho deixou: fim de linha com espaço e linhas em branco
/// de sobra.
fn tidy(text: &str) -> String {
    let mut out: Vec<&str> = Vec::new();
    for line in text.lines().map(str::trim_end) {
        if line.is_empty() && out.last().is_none_or(|l| l.is_empty()) {
            continue;
        }
        out.push(line);
    }
    while out.last().is_some_and(|l| l.is_empty()) {
        out.pop();
    }
    out.join("\n").trim().to_owned()
}

#[cfg(test)]
mod tests {
    use super::{attachments, quoted, split};

    fn paths(text: &str) -> Vec<String> {
        attachments(text, &[]).into_iter().map(|a| a.path).collect()
    }

    #[test]
    fn caminhos_colados_saem_sem_aspas_nem_escape() {
        let sent = "olha\n\n'/tmp/João'\\''s às 15.png' \"/tmp/b c.PNG\" /tmp/d\\ e.jpg";
        assert_eq!(
            paths(sent),
            ["/tmp/João's às 15.png", "/tmp/b c.PNG", "/tmp/d e.jpg"]
        );
        assert_eq!(paths(r"veja\n\n"), Vec::<String>::new());
        assert_eq!(paths("x\n\nC:\\fotos\\a.png"), ["C:\\fotos\\a.png"]);
        assert!(paths("o ícone está em /app/icon.png, troca").is_empty());
        assert!(paths("[Image #1]olha").is_empty());
        assert!(paths("x\n\n~/Desktop/a.png").is_empty());
    }

    #[test]
    fn com_cache_o_caminho_do_texto_nao_vale() {
        let cached = ["/h/cache/chat-images/ab.png".to_owned()];
        let got = attachments("x\n\n/tmp/a.png", &cached);
        assert_eq!(got.len(), 1);
        assert_eq!(got[0].path, cached[0]);
        assert_eq!(
            serde_json::to_value(&got[0]).unwrap(),
            serde_json::json!({"path": cached[0], "kind": "image"})
        );
    }

    #[test]
    fn captura_entre_aspas_com_espaco_e_acento() {
        let sent = "beleza agora estruture as urls pensando nesse dominio por favor\n\n\
                    '/var/folders/x1/T/TemporaryItems/NSIRD_screencaptureui_Ab12/\
                    Captura de Tela 2026-12-04 às 15.04.53.png'";
        let text = "beleza agora estruture as urls pensando nesse dominio por favor";
        assert_eq!(split(sent), (text.to_owned(), 1));
        let recorded = format!("[Image #4]{text}");
        assert_eq!(split(&recorded), (text.to_owned(), 1));
    }

    #[test]
    fn duas_imagens_aspas_duplas_e_caminho_escapado() {
        let sent =
            "compara as duas\n\n\"/Users/j/Desktop/Antes.PNG\" /Users/j/Desktop/Depois\\ 2.jpg";
        assert_eq!(split(sent), ("compara as duas".to_owned(), 2));
        assert_eq!(
            split("[Image #1] [Image #2] compara as duas"),
            ("compara as duas".to_owned(), 2)
        );
    }

    /// O apóstrofo do nome, escapado pelo chat como `'\''`.
    #[test]
    fn apostrofo_no_nome() {
        let sent = "olha\n\n'/Users/j/Desktop/João'\\''s shot.png'";
        assert_eq!(split(sent), ("olha".to_owned(), 1));
    }

    /// No meio do texto, ou num último parágrafo que não é só caminho, o
    /// caminho é assunto: fica, e não vira chip.
    #[test]
    fn caminho_no_texto_nao_e_anexo() {
        let middle = "o ícone está em /Users/j/app/icon.png, troca";
        assert_eq!(split(middle), (middle.to_owned(), 0));
        let mixed = "veja\n\ntroca /Users/j/app/icon.png pelo novo";
        assert_eq!(split(mixed), (mixed.to_owned(), 0));
    }

    #[test]
    fn so_imagem_e_texto_sem_imagem() {
        assert_eq!(split("'/tmp/a b.png'"), (String::new(), 1));
        assert_eq!(split("[Image #7]"), (String::new(), 1));
        let plain = "abre src/main.rs e /etc/hosts  com calma\n\n\nok";
        assert_eq!(split(plain), (plain.to_owned(), 0), "sem imagem, intacto");
    }

    #[test]
    fn citacao_de_so_imagem_diz_quantas() {
        assert_eq!(quoted("[Image #3]"), "imagem");
        assert_eq!(quoted("[Image #1][Image #2]"), "2 imagens");
        assert_eq!(quoted("[Image #1]olha"), "olha");
        assert_eq!(quoted("oi"), "oi");
    }
}
