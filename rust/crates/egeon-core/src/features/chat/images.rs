//! As imagens de um prompt, separadas do texto. O chat manda a imagem como o
//! caminho colado no último parágrafo (`ChatAttachmentsCubit.take`: o texto,
//! uma linha em branco e os caminhos, com aspas simples e `'\''` só quando
//! precisa); o Claude grava no transcript `[Image #N]` no lugar e o põe na
//! frente. Para o eco casar com o transcript e a bolha não mostrar nem um nem
//! outro, os dois lados saem daqui como o texto que sobra e quantas imagens
//! havia.

use std::sync::LazyLock;

use regex::{Captures, Regex};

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
    let trimmed = rest.trim_end();
    let (head, last) = trimmed.rsplit_once("\n\n").unwrap_or(("", trimmed));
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
    use super::{quoted, split};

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
