//! Números por extenso: o modelo de voz erra algarismo.

use std::borrow::Cow;
use std::sync::LazyLock;

use regex::{Captures, Regex};

// Literais fixos: se um deles não compilasse, os testes daqui cairiam.
static NUMBER: LazyLock<Option<Regex>> = LazyLock::new(|| Regex::new(r"\d+(?:[.,:]\d+)*").ok());
static MONEY: LazyLock<Option<Regex>> =
    LazyLock::new(|| Regex::new(r"(US\$|R\$)\s*(\d+(?:[.,]\d+)*)").ok());

const UNITS: [&str; 20] = [
    "zero",
    "um",
    "dois",
    "três",
    "quatro",
    "cinco",
    "seis",
    "sete",
    "oito",
    "nove",
    "dez",
    "onze",
    "doze",
    "treze",
    "quatorze",
    "quinze",
    "dezesseis",
    "dezessete",
    "dezoito",
    "dezenove",
];
const TENS: [&str; 10] = [
    "",
    "",
    "vinte",
    "trinta",
    "quarenta",
    "cinquenta",
    "sessenta",
    "setenta",
    "oitenta",
    "noventa",
];
const HUNDREDS: [&str; 10] = [
    "",
    "cento",
    "duzentos",
    "trezentos",
    "quatrocentos",
    "quinhentos",
    "seiscentos",
    "setecentos",
    "oitocentos",
    "novecentos",
];

/// Menor que mil.
fn small(n: usize) -> String {
    match n {
        0..20 => UNITS[n].to_owned(),
        100 => "cem".to_owned(),
        20..100 if n.is_multiple_of(10) => TENS[n / 10].to_owned(),
        20..100 => format!("{} e {}", TENS[n / 10], UNITS[n % 10]),
        _ if n.is_multiple_of(100) => HUNDREDS[n / 100 % 10].to_owned(),
        _ => format!("{} e {}", HUNDREDS[n / 100 % 10], small(n % 100)),
    }
}

fn words(n: usize) -> String {
    let (millions, thousands, rest) = (n / 1_000_000 % 1000, n / 1000 % 1000, n % 1000);
    let mut parts = Vec::new();
    match millions {
        0 => {}
        1 => parts.push("um milhão".to_owned()),
        m => parts.push(format!("{} milhões", small(m))),
    }
    match thousands {
        0 => {}
        1 => parts.push("mil".to_owned()),
        t => parts.push(format!("{} mil", small(t))),
    }
    if rest == 0 && !parts.is_empty() {
        return parts.join(" ");
    }
    // "mil e cinco", "mil e quinhentos", mas "mil duzentos e trinta".
    let joint = !parts.is_empty() && (rest < 100 || rest.is_multiple_of(100));
    let head = parts.join(" ");
    let tail = small(rest);
    match (head.is_empty(), joint) {
        (true, _) => tail,
        (false, true) => format!("{head} e {tail}"),
        (false, false) => format!("{head} {tail}"),
    }
}

/// Um grupo de algarismos: zero à esquerda ou número enorme sai um a um.
fn group(digits: &str) -> String {
    let coded = digits.len() > 1 && digits.starts_with('0');
    match digits.parse::<usize>() {
        Ok(n) if !coded && digits.len() <= 9 => words(n),
        _ => digits
            .chars()
            .filter_map(|c| c.to_digit(10))
            .map(|d| UNITS[d as usize])
            .collect::<Vec<_>>()
            .join(" "),
    }
}

fn number(raw: &str) -> String {
    let joined = |separator: char, word: &str| {
        raw.split(separator)
            .map(number)
            .collect::<Vec<_>>()
            .join(word)
    };
    if raw.contains(':') {
        return joined(':', " e ");
    }
    if let Some((whole, fraction)) = raw.split_once(',') {
        if fraction.chars().all(|c| c == '0') {
            return number(whole);
        }
        return format!("{} vírgula {}", number(whole), number(fraction));
    }
    if let Some((first, rest)) = raw.split_once('.') {
        // "1.500" é milhar; "2.4" e "2.0.1" são versão ou decimal do inglês.
        if first.len() <= 3 && !first.starts_with('0') && rest.split('.').all(|g| g.len() == 3) {
            return group(&raw.replace('.', ""));
        }
        return joined('.', " ponto ");
    }
    group(raw)
}

pub(super) fn spell(text: &str) -> String {
    let (Some(money), Some(numbers)) = (MONEY.as_ref(), NUMBER.as_ref()) else {
        return text.to_owned();
    };
    let text: Cow<str> = money.replace_all(text, |c: &Captures| {
        let unit = if &c[1] == "R$" { "reais" } else { "dólares" };
        format!("{} {unit}", &c[2])
    });
    let mut out = String::with_capacity(text.len());
    let mut last = 0;
    for found in numbers.find_iter(&text) {
        out.push_str(&text[last..found.start()]);
        if out.ends_with(char::is_alphabetic) {
            out.push(' ');
        }
        out.push_str(&number(found.as_str()));
        if text[found.end()..].starts_with(char::is_alphabetic) {
            out.push(' ');
        }
        last = found.end();
    }
    out.push_str(&text[last..]);
    out
}

#[cfg(test)]
mod tests {
    use super::spell;

    #[test]
    fn numeros_por_extenso() {
        for (raw, said) in [
            ("0", "zero"),
            ("21 testes", "vinte e um testes"),
            ("100", "cem"),
            ("101", "cento e um"),
            ("1.500", "mil e quinhentos"),
            ("2026", "dois mil e vinte e seis"),
            ("1234", "mil duzentos e trinta e quatro"),
            ("2000000", "dois milhões"),
            ("2,4 GB", "dois vírgula quatro GB"),
            ("0,05", "zero vírgula zero cinco"),
            ("versão 2.0.1", "versão dois ponto zero ponto um"),
            ("14:30", "quatorze e trinta"),
            ("M4", "M quatro"),
            ("R$ 10,00", "dez reais"),
            ("3.", "três."),
        ] {
            assert_eq!(spell(raw), said, "{raw}");
        }
    }
}
