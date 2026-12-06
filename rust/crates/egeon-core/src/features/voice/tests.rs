use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde_json::json;

use super::screen::Probe;
use super::session::REPEAT;
use super::{Effect, Session, VoiceEvent, VoiceScreen, VoiceSetting, VoiceState};

const RULE: &str = "────────────────────────────────────────";

fn at(ms: u64) -> SystemTime {
    UNIX_EPOCH + Duration::from_secs(1_000) + Duration::from_millis(ms)
}

/// A tela do Claude: a conversa, a caixa do prompt entre as réguas e o rodapé.
fn screen(conversation: &[&str], prompt: &str, footer: &str) -> Vec<String> {
    let mut rows: Vec<String> = conversation.iter().map(|r| (*r).to_owned()).collect();
    rows.push(RULE.to_owned());
    rows.push(format!("❯ {prompt}"));
    rows.push(RULE.to_owned());
    rows.push(format!("  {footer}"));
    rows
}

fn idle() -> Vec<String> {
    screen(&["⏺ Pronto."], "", "? for shortcuts")
}

/// O que sai para o pty; o `Erase(n)` aparece como n DELs, o teto do que o
/// ator apaga depois de medir.
fn writes(out: &[Effect]) -> Vec<Vec<u8>> {
    out.iter()
        .filter_map(|e| match e {
            Effect::Write(bytes) => Some(bytes.clone()),
            Effect::Erase(n) => Some(vec![0x7f; *n as usize]),
            Effect::Emit(_) => None,
        })
        .collect()
}

fn events(out: &[Effect]) -> Vec<VoiceEvent> {
    out.iter()
        .filter_map(|e| match e {
            Effect::Emit(event) => Some(event.clone()),
            Effect::Write(_) | Effect::Erase(_) => None,
        })
        .collect()
}

fn states(out: &[Effect]) -> Vec<VoiceState> {
    events(out).into_iter().map(|e| e.state).collect()
}

/// Segura até a tela dizer `listening…`, como o CLI faz no quinto Espaço.
fn recording(session: &mut Session) -> u64 {
    let out = session.settings(VoiceSetting::Hold, at(0), &idle());
    assert_eq!(writes(&out), vec![b" ".to_vec()]);
    assert_eq!(states(&out), vec![VoiceState::Warming]);
    let mut ms = 0;
    for _ in 0..4 {
        ms += 40;
        let out = session.tick(at(ms), &screen(&[], "", "keep holding…"));
        assert_eq!(
            writes(&out),
            vec![b" ".to_vec()],
            "um Espaço a cada {REPEAT:?}"
        );
    }
    ms += 40;
    let out = session.tick(at(ms), &screen(&[], "", "listening…"));
    assert_eq!(states(&out), vec![VoiceState::Recording]);
    ms
}

#[test]
fn segurar_repete_o_espaco_e_soltar_para() {
    let mut session = Session::new(&idle());
    let mut ms = recording(&mut session);
    // Antes do prazo, nada; no prazo, mais um Espaço: o CLI segue gravando.
    assert!(writes(&session.tick(at(ms + 10), &screen(&[], "", "listening…"))).is_empty());
    ms += 40;
    assert_eq!(
        writes(&session.tick(at(ms), &screen(&[], "", "listening…"))),
        vec![b" ".to_vec()]
    );

    let out = session.release(at(ms + 5));
    assert_eq!(states(&out), vec![VoiceState::Transcribing]);
    assert!(!session.held());
    for step in 1..10 {
        let out = session.tick(at(ms + step * 40), &screen(&[], "", "listening…"));
        assert!(writes(&out).is_empty(), "soltou: nenhum Espaço a mais");
    }
}

#[test]
fn enter_so_depois_do_texto_parado_no_prompt() {
    let mut session = Session::new(&idle());
    let ms = recording(&mut session);
    session.release(at(ms));
    // A transcrição parcial aparece no prompt enquanto o CLI transcreve: ainda
    // não é a hora.
    let out = session.tick(at(ms + 100), &screen(&[], "abre o", "Transcribing…"));
    assert!(writes(&out).is_empty());
    let out = session.tick(
        at(ms + 200),
        &screen(&[], "abre o arquivo", "? for shortcuts"),
    );
    assert!(writes(&out).is_empty(), "o texto acabou de chegar");
    let out = session.tick(
        at(ms + 400),
        &screen(&[], "abre o arquivo", "? for shortcuts"),
    );
    assert!(writes(&out).is_empty(), "parado há pouco");
    let out = session.tick(
        at(ms + 650),
        &screen(&[], "abre o arquivo", "? for shortcuts"),
    );
    assert_eq!(writes(&out), vec![b"\r".to_vec()]);
    assert_eq!(
        events(&out),
        vec![VoiceEvent {
            state: VoiceState::Sent,
            text: Some("abre o arquivo".into()),
            message: None,
        }]
    );
    assert!(session.is_done());
}

#[test]
fn nada_transcrito_nao_manda_enter() {
    let mut session = Session::new(&idle());
    let ms = recording(&mut session);
    session.release(at(ms));
    let mut all = Vec::new();
    for step in 1..=80 {
        all.extend(session.tick(at(ms + step * 40), &idle()));
        if session.is_done() {
            break;
        }
    }
    assert!(writes(&all).is_empty(), "sem texto, sem Enter");
    let last = events(&all).pop().expect("estado final");
    assert_eq!(last.state, VoiceState::Error);
    assert!(
        last.message
            .expect("mensagem")
            .starts_with("Nada foi transcrito")
    );
}

#[test]
fn o_erro_do_cli_vira_a_mensagem() {
    let mut session = Session::new(&idle());
    let ms = recording(&mut session);
    session.release(at(ms));
    let rows = screen(&["  No speech detected."], "", "? for shortcuts");
    let out = session.tick(at(ms + 300), &rows);
    assert_eq!(writes(&out), Vec::<Vec<u8>>::new());
    assert_eq!(
        events(&out),
        vec![VoiceEvent {
            state: VoiceState::Error,
            text: None,
            message: Some("No speech detected.".into()),
        }]
    );
}

/// O erro do aperto anterior ainda na tela não derruba o aperto novo.
#[test]
fn erro_antigo_na_tela_nao_conta() {
    let old = screen(&["  No speech detected."], "", "? for shortcuts");
    let mut session = Session::new(&old);
    session.settings(VoiceSetting::Hold, at(0), &old);
    let out = session.tick(at(40), &old);
    assert_eq!(writes(&out), vec![b" ".to_vec()]);
    assert!(!session.is_done());
}

#[test]
fn voz_desligada_liga_com_voice_hold_e_depois_segura() {
    let before = screen(
        &["⎿ Turned on voice mode (hold). Hold Space to record."],
        "",
        "",
    );
    let mut session = Session::new(&before);
    let out = session.settings(VoiceSetting::Off, at(0), &before);
    assert_eq!(writes(&out), vec![b"/voice hold".to_vec()]);
    assert_eq!(states(&out), vec![VoiceState::Enabling]);
    assert!(
        session.tick(at(100), &before).is_empty(),
        "o Enter espera o menu de /"
    );
    assert_eq!(
        writes(&session.tick(at(160), &before)),
        vec![b"\r".to_vec()]
    );
    // A linha de antes já estava lá: só uma a mais é a resposta de agora.
    assert!(session.tick(at(400), &before).is_empty());
    let after = screen(
        &[
            "⎿ Turned on voice mode (hold). Hold Space to record.",
            "⎿ Turned on voice mode (hold). Hold Space to record.",
        ],
        "",
        "",
    );
    assert!(
        session.tick(at(500), &after).is_empty(),
        "o módulo de voz ainda carrega"
    );
    let out = session.tick(at(1_200), &after);
    assert_eq!(writes(&out), vec![b" ".to_vec()]);
    assert_eq!(states(&out), vec![VoiceState::Warming]);
}

/// O modo `tap` não segura: o `/voice hold` troca o modo, e não alterna como o
/// `/voice` sem argumento faria.
#[test]
fn modo_tap_tambem_passa_pelo_voice_hold() {
    let mut session = Session::new(&idle());
    let out = session.settings(VoiceSetting::Tap, at(0), &idle());
    assert_eq!(writes(&out), vec![b"/voice hold".to_vec()]);
}

#[test]
fn voice_hold_recusado_mostra_o_motivo() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Off, at(0), &idle());
    session.tick(at(200), &idle());
    let denied = screen(
        &["⎿ Microphone access is denied. To enable it, go to System Settings."],
        "",
        "",
    );
    let out = session.tick(at(800), &denied);
    assert_eq!(states(&out), vec![VoiceState::Error]);
    assert_eq!(
        events(&out)[0].message.as_deref(),
        Some("Microphone access is denied. To enable it, go to System Settings.")
    );
    assert!(session.is_done());
}

#[test]
fn soltar_enquanto_liga_a_voz_nao_grava() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Off, at(0), &idle());
    session.tick(at(200), &idle());
    assert!(session.release(at(300)).is_empty());
    let on = screen(
        &["⎿ Turned on voice mode (hold). Hold Space to record."],
        "",
        "",
    );
    session.tick(at(400), &on);
    let out = session.tick(at(1_100), &on);
    assert!(writes(&out).is_empty(), "soltou: nada de Espaço");
    assert_eq!(states(&out), vec![VoiceState::Idle]);
}

#[test]
fn prompt_com_texto_nao_liga_a_voz() {
    let rows = screen(&[], "rascunho", "");
    let mut session = Session::new(&rows);
    let out = session.settings(VoiceSetting::Off, at(0), &rows);
    assert!(writes(&out).is_empty());
    assert_eq!(states(&out), vec![VoiceState::Error]);
}

/// Solto antes do quinto Espaço, o CLI deixa os dois primeiros no prompt: eles
/// saem depois que a contagem zera.
#[test]
fn soltar_no_aquecimento_apaga_os_espacos_escritos() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Hold, at(0), &idle());
    session.tick(at(40), &screen(&[], "", "keep holding…"));
    session.tick(at(80), &screen(&[], "", "keep holding…"));
    assert!(session.release(at(90)).is_empty());
    assert!(
        session.tick(at(150), &idle()).is_empty(),
        "a contagem do CLI ainda vale"
    );
    let out = session.tick(at(300), &idle());
    assert_eq!(writes(&out), vec![vec![0x7f, 0x7f]]);
    assert_eq!(states(&out), vec![VoiceState::Idle]);
}

/// O `settings.json` diz que liga, mas a tela não mostra aquecimento: os
/// Espaços foram para o prompt e saem todos.
#[test]
fn sem_gravacao_na_tela_desiste_e_apaga() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Hold, at(0), &idle());
    let mut ms = 0;
    let mut out = Vec::new();
    while !session.is_done() && ms < 5_000 {
        ms += 40;
        out = session.tick(at(ms), &idle());
    }
    let sent = 1 + (ms / 40 - 1) as usize;
    assert_eq!(states(&out), vec![VoiceState::Error]);
    assert_eq!(writes(&out), vec![vec![0x7f; sent]]);
}

/// O REPL do 2.1.337 grava sem escrever `listening…` no rodapé: o que diz que
/// ele está gravando é engolir os Espaços (só os dois do aquecimento ficam).
#[test]
fn grava_sem_aviso_no_rodape_quando_engole_os_espacos() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Hold, at(0), &idle());
    let mut ms = 0;
    let mut all = Vec::new();
    while ms < 5_000 {
        ms += 40;
        session.observe(Probe {
            typed: 2,
            dim: false,
        });
        all.extend(session.tick(at(ms), &idle()));
    }
    assert!(!session.is_done(), "segue segurando: {:?}", states(&all));
    assert_eq!(states(&all), vec![VoiceState::Recording]);
    let out = session.release(at(ms));
    assert_eq!(states(&out), vec![VoiceState::Transcribing]);
}

/// Sem voz, os Espaços se acumulam no prompt: aí sim desiste.
#[test]
fn espacos_acumulando_no_prompt_desiste() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Hold, at(0), &idle());
    let (mut ms, mut sent) = (0, 1u32);
    let mut out = Vec::new();
    while !session.is_done() && ms < 5_000 {
        ms += 40;
        session.observe(Probe {
            typed: sent,
            dim: false,
        });
        out = session.tick(at(ms), &idle());
        sent += writes(&out).iter().filter(|w| w.as_slice() == b" ").count() as u32;
    }
    assert_eq!(states(&out), vec![VoiceState::Error]);
}

/// A parcial no prompt também diz que está gravando.
#[test]
fn texto_parcial_no_prompt_e_gravacao() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Hold, at(0), &idle());
    let out = session.tick(at(40), &screen(&[], "abre", "? for shortcuts"));
    assert_eq!(states(&out), vec![VoiceState::Recording]);
}

/// Depois de soltar, a parcial esmaecida não leva Enter; a final, sim.
#[test]
fn parcial_esmaecida_espera_a_final() {
    let mut session = Session::new(&idle());
    let ms = recording(&mut session);
    session.release(at(ms));
    let partial = screen(&[], "abre o", "? for shortcuts");
    for step in 1..=30 {
        session.observe(Probe {
            typed: 0,
            dim: true,
        });
        let out = session.tick(at(ms + step * 40), &partial);
        assert!(writes(&out).is_empty(), "parcial ainda: sem Enter");
    }
    let done = screen(&[], "abre o arquivo", "? for shortcuts");
    let mut out = Vec::new();
    for step in 31..=50 {
        session.observe(Probe {
            typed: 0,
            dim: false,
        });
        out = session.tick(at(ms + step * 40), &done);
        if session.is_done() {
            break;
        }
    }
    assert_eq!(writes(&out), vec![b"\r".to_vec()]);
}

#[test]
fn a_caixa_do_prompt_e_o_rodape() {
    let rows: Vec<String> = [
        "⏺ Aqui cito Transcribing… e listening… na conversa.",
        RULE,
        "❯ primeira linha que quebrou",
        "  e continuou",
        RULE,
        "  ? for shortcuts",
    ]
    .iter()
    .map(|r| (*r).to_owned())
    .collect();
    let seen = VoiceScreen::read(&rows);
    assert_eq!(
        seen.prompt.as_deref(),
        Some("primeira linha que quebrou e continuou")
    );
    assert!(
        !seen.transcribing && !seen.recording,
        "a conversa não conta"
    );

    let footer = screen(&[], "", "listening…");
    assert!(VoiceScreen::read(&footer).recording);
    let dialog: Vec<String> = vec!["Do you want to proceed?".into(), "❯ 1. Yes".into()];
    assert_eq!(
        VoiceScreen::read(&dialog).prompt,
        None,
        "diálogo no lugar da caixa"
    );
}

#[test]
fn o_voice_mode_no_settings() {
    assert_eq!(VoiceSetting::of(&json!({})), VoiceSetting::Off);
    assert_eq!(
        VoiceSetting::of(&json!({"voice": {"enabled": true}})),
        VoiceSetting::Hold
    );
    assert_eq!(
        VoiceSetting::of(&json!({"voice": {"enabled": true, "mode": "tap"}})),
        VoiceSetting::Tap
    );
    assert_eq!(
        VoiceSetting::of(&json!({"voiceEnabled": true})),
        VoiceSetting::Hold
    );
    assert_eq!(
        VoiceSetting::of(&json!({"voiceEnabled": true, "voice": {"enabled": false}})),
        VoiceSetting::Off,
        "o novo vence o antigo"
    );
    let dir = tempfile::tempdir().expect("pasta");
    assert_eq!(
        VoiceSetting::read(&dir.path().join("settings.json")),
        VoiceSetting::Off
    );
}

#[test]
fn o_evento_no_fio() {
    let sent = VoiceEvent {
        state: VoiceState::Sent,
        text: Some("oi".into()),
        message: None,
    };
    assert_eq!(
        serde_json::to_value(&sent).expect("json"),
        json!({"state": "sent", "text": "oi"})
    );
}

/// O soltar que se perdeu não deixa o Espaço correndo: passados 5 min, solta
/// sozinho.
#[test]
fn segurar_tem_teto() {
    let mut session = Session::new(&idle());
    let ms = recording(&mut session);
    let out = session.tick(at(ms + 299_000), &screen(&[], "", "listening…"));
    assert_eq!(writes(&out), vec![b" ".to_vec()], "ainda dentro do teto");
    let out = session.tick(at(ms + 301_000), &screen(&[], "", "listening…"));
    assert!(writes(&out).is_empty());
    assert_eq!(states(&out), vec![VoiceState::Transcribing]);
    assert!(!session.held());
}

/// Sem a caixa do prompt na tela (um menu, um diálogo que o gancho não
/// marcou), nem Espaço nem `/voice hold`: o Enter confirmaria a opção padrão.
#[test]
fn sem_a_caixa_do_prompt_nao_escreve() {
    let menu: Vec<String> = vec![
        "Select model".into(),
        "❯ 1. Opus".into(),
        "  2. Sonnet".into(),
    ];
    for setting in [VoiceSetting::Hold, VoiceSetting::Off] {
        let mut session = Session::new(&menu);
        let out = session.settings(setting, at(0), &menu);
        assert!(writes(&out).is_empty(), "{setting:?}");
        assert_eq!(
            events(&out)[0].message.as_deref(),
            Some("A caixa do prompt do Claude não está na tela")
        );
        assert!(session.is_done());
    }
}

/// A caixa some durante o aperto (abriu um diálogo no meio do turno): para de
/// mandar Espaço na hora.
#[test]
fn a_caixa_some_no_meio_e_a_voz_para() {
    let mut session = Session::new(&idle());
    recording(&mut session);
    let dialog: Vec<String> = vec!["Do you want to proceed?".into(), "❯ 1. Yes".into()];
    let out = session.tick(at(1_000), &dialog);
    assert!(writes(&out).is_empty());
    assert_eq!(states(&out), vec![VoiceState::Error]);
    assert!(session.is_done());
    assert!(
        session.tick(at(1_040), &idle()).is_empty(),
        "acabou: nada mais"
    );
}

/// O Enter do `/voice hold` não vai se a caixa sumiu entre o texto e ele.
#[test]
fn o_enter_do_voice_hold_confere_a_caixa() {
    let mut session = Session::new(&idle());
    session.settings(VoiceSetting::Off, at(0), &idle());
    let menu: Vec<String> = vec!["❯ 1. Yes".into()];
    let out = session.tick(at(200), &menu);
    assert!(writes(&out).is_empty());
    assert_eq!(states(&out), vec![VoiceState::Error]);
}

#[test]
fn abort_para_sem_escrever() {
    let mut session = Session::new(&idle());
    recording(&mut session);
    let out = session.abort(super::session::DIALOG);
    assert!(writes(&out).is_empty());
    assert_eq!(states(&out), vec![VoiceState::Error]);
    assert!(session.abort("de novo").is_empty());
}

mod typed {
    use crate::features::voice::screen::{Probe, typed_spaces};
    use crate::protocol::screen::{Cursor, CursorShape, Frame, FrameKind, Line, Span, Style};

    fn span(col: u16, text: &str, inverse: bool) -> Span {
        Span {
            col,
            cells: text.chars().count() as u16,
            text: text.into(),
            style: Style {
                inverse,
                ..Style::default()
            },
        }
    }

    fn frame(spans: Vec<Span>) -> Frame {
        Frame {
            kind: FrameKind::Full,
            cols: 80,
            rows: 3,
            cursor: Cursor {
                row: 0,
                col: 0,
                visible: false,
                shape: CursorShape::Block,
            },
            scrollbar: None,
            lines: vec![Line {
                row: 1,
                spans,
                selection: None,
            }],
        }
    }

    /// Só os Espaços entre o texto e o cursor desenhado contam; o texto de
    /// antes nunca.
    #[test]
    fn mede_os_espacos_antes_do_cursor() {
        let typed = frame(vec![span(0, "❯ oi  ", false), span(6, " ", true)]);
        assert_eq!(typed_spaces(&typed), 2);
        let empty_two = frame(vec![span(0, "❯   ", false), span(4, " ", true)]);
        assert_eq!(typed_spaces(&empty_two), 2, "o espaço do `❯ ` é da caixa");
        let clean = frame(vec![span(0, "❯ oi", false), span(4, " ", true)]);
        assert_eq!(typed_spaces(&clean), 0, "o CLI já tirou: nada a apagar");
        let no_cursor = frame(vec![span(0, "❯ oi   ", false)]);
        assert_eq!(
            typed_spaces(&no_cursor),
            0,
            "sem cursor, na dúvida não apaga"
        );
    }

    #[test]
    fn texto_esmaecido_no_prompt() {
        let mut partial = span(2, "abre o", false);
        partial.style.dim = true;
        let dim = frame(vec![span(0, "❯ ", false), partial, span(8, " ", true)]);
        assert!(Probe::of(&dim).dim);
        let plain = frame(vec![span(0, "❯ abre o", false), span(8, " ", true)]);
        assert!(!Probe::of(&plain).dim);
    }
}
