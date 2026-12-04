//! O que a tela do Claude diz da voz: o texto do prompt e os avisos de
//! gravação, que ficam no rodapé, embaixo da caixa do prompt.

use crate::protocol::screen::Frame;

/// O retrato da voz numa tela.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct VoiceScreen {
    /// O texto na caixa do prompt; `None` quando a caixa não está na tela (um
    /// diálogo no lugar dela).
    pub prompt: Option<String>,
    /// `keep holding…`: contando os Espaços, ainda sem gravar.
    pub warming: bool,
    /// `listening…`: gravando.
    pub recording: bool,
    /// `Transcribing…`: soltou e o texto ainda não chegou.
    pub transcribing: bool,
    /// O erro de voz que o CLI mostrou ("No speech detected." e afins).
    pub error: Option<String>,
}

/// O começo das falhas de gravação e transcrição do Claude Code 2.1.x.
const ERRORS: [&str; 10] = [
    "No speech detected",
    "No audio detected",
    "Voice connection failed",
    "Voice input is",
    "Voice stream error",
    "Couldn't start recording",
    "Couldn't record",
    "voice mode isn't ready",
    "audio recording isn't available",
    "Voice mode needs",
];

/// O que o `/voice hold` responde quando não liga.
pub const ENABLE_ERRORS: [&str; 7] = [
    "Voice mode needs",
    "Voice mode isn't available",
    "Voice mode is turned",
    "Microphone access is denied",
    "No audio recording tool found",
    "Couldn't update settings",
    "audio recording isn't available",
];

/// O que o `/voice hold` responde quando liga.
pub const ENABLED: &str = "Turned on voice mode";

/// A régua que fecha a caixa do prompt em cima e embaixo.
fn is_rule(row: &str) -> bool {
    let row = row.trim();
    row.chars().count() >= 8 && row.chars().all(|c| c == '─')
}

impl VoiceScreen {
    /// Lê de baixo para cima: a caixa do prompt é a última linha com `❯` logo
    /// depois de uma régua. Os avisos só valem dali para baixo (e três linhas
    /// acima, onde o CLI põe a notificação), para a conversa que cita
    /// "Transcribing…" não contar.
    pub fn read(rows: &[String]) -> Self {
        let opening = (1..rows.len())
            .rev()
            .find(|&i| rows[i].trim_start().starts_with('❯') && is_rule(&rows[i - 1]));
        let Some(start) = opening else {
            return Self::default();
        };
        let body: Vec<&str> = rows[start..]
            .iter()
            .take_while(|r| !is_rule(r))
            .map(String::as_str)
            .collect();
        let prompt = body
            .iter()
            .enumerate()
            .map(|(i, line)| {
                let line = line.trim();
                if i == 0 {
                    line.trim_start_matches('❯').trim()
                } else {
                    line
                }
            })
            .filter(|l| !l.is_empty())
            .collect::<Vec<_>>()
            .join(" ");
        let footer = &rows[start + body.len()..];
        let has = |needle: &str| footer.iter().any(|r| r.contains(needle));
        let near = &rows[start.saturating_sub(4)..];
        Self {
            prompt: Some(prompt),
            warming: has("keep holding"),
            recording: has("listening…"),
            transcribing: has("Transcribing…"),
            error: first_line(near, &ERRORS),
        }
    }
}

/// A primeira linha que traz um dos textos, sem o recuo e o `⎿` da frente.
pub fn first_line(rows: &[String], starts: &[&str]) -> Option<String> {
    rows.iter().find_map(|row| {
        let line = row.trim().trim_start_matches('⎿').trim();
        starts
            .iter()
            .any(|s| line.contains(s))
            .then(|| line.to_owned())
    })
}

/// Quantas linhas da tela trazem um dos textos: o `/voice hold` de antes ainda
/// pode estar na conversa, e só uma linha a mais é resposta ao de agora.
pub fn count_lines(rows: &[String], needles: &[&str]) -> usize {
    rows.iter()
        .filter(|r| needles.iter().any(|n| r.contains(n)))
        .count()
}

/// Quantos Espaços há entre o texto do prompt e o cursor que o Claude desenha
/// (a célula em vídeo inverso: o cursor do terminal ele estaciona em outro
/// lugar). É o tanto que um apagar pode tirar sem comer texto. Sem caixa ou
/// sem cursor, zero: na dúvida não se apaga.
pub fn typed_spaces(frame: &Frame) -> u32 {
    let Some(line) = frame.lines.iter().rev().find(|l| {
        l.spans
            .first()
            .is_some_and(|s| s.text.trim_start().starts_with('❯'))
    }) else {
        return 0;
    };
    let Some(cursor) = line.spans.iter().find(|s| s.style.inverse) else {
        return 0;
    };
    let mut end = 0u16;
    let mut marker_only = true;
    for span in line.spans.iter().filter(|s| s.col < cursor.col) {
        let kept = span.text.trim_end();
        if kept.is_empty() {
            continue;
        }
        let blank = span.text.chars().count() - kept.chars().count();
        end = span.col + span.cells.saturating_sub(blank as u16);
        marker_only &= kept.trim() == "❯";
    }
    let gap = cursor.col.saturating_sub(end);
    // O `❯ ` da caixa vazia: o espaço depois do marcador é da caixa.
    u32::from(if marker_only {
        gap.saturating_sub(1)
    } else {
        gap
    })
}
