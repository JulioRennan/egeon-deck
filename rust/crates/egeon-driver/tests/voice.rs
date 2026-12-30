//! A voz com um processo de mentira no lugar do `speaker.py`: sem microfone e
//! sem som. Nada aqui toca `~/.egeon`.

#![cfg(unix)]
// Auxiliares de teste: falhar no preparo ou na espera reprova o teste.
#![allow(clippy::unwrap_used, clippy::expect_used)]

use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::time::Duration;

use egeon_core::ports::voice::{VoiceDriver, VoiceError, VoiceEvent, VoiceLink, VoiceOrder};
use egeon_driver::SystemVoice;
use tokio::time::timeout;

/// Instala um "python" que roda `script` no shell.
fn install(home: &Path, script: &str) -> SystemVoice {
    let python = home.join(".venv/bin/python");
    std::fs::create_dir_all(python.parent().unwrap()).unwrap();
    std::fs::write(&python, format!("#!/bin/sh\n{script}\n")).unwrap();
    std::fs::set_permissions(&python, std::fs::Permissions::from_mode(0o755)).unwrap();
    std::fs::write(home.join("speaker.py"), "").unwrap();
    SystemVoice::new(home.to_owned())
}

fn open(voice: &SystemVoice) -> VoiceLink {
    voice
        .open(vec![("PATH".into(), "/usr/bin:/bin".into())])
        .unwrap()
}

async fn next(link: &mut VoiceLink) -> Option<VoiceEvent> {
    timeout(Duration::from_secs(10), link.events.recv())
        .await
        .expect("a voz não respondeu no prazo")
}

#[tokio::test]
async fn sem_instalar_nao_abre() {
    let home = tempfile::tempdir().unwrap();
    let voice = SystemVoice::new(home.path().to_owned());
    assert!(!voice.installed());
    assert_eq!(voice.open(vec![]).err(), Some(VoiceError::NotInstalled));
}

#[tokio::test]
async fn os_eventos_chegam_traduzidos_e_o_resto_se_ignora() {
    let home = tempfile::tempdir().unwrap();
    let voice = install(
        home.path(),
        r#"echo 'aviso de biblioteca'
printf '{"event":"rea'; sleep 0.05; echo 'dy"}'
echo '{"event":"playing","id":1}'
echo '{"event":"hearing"}'
echo '{"event":"heard","text":"Está aí?","late_ms":1200}'
echo '{"event":"finished"}'
echo '{"event":"end","id":1}'
echo '{"event":"silent","on":true}'
echo '{"event":"error","id":2,"message":"sem saída"}'
echo '{"event":"error","message":"sem microfone"}'
echo 'o motivo' >&2
exit 3"#,
    );
    assert!(voice.installed());
    let mut link = open(&voice);
    for expected in [
        VoiceEvent::Ready,
        VoiceEvent::Playing(1),
        VoiceEvent::Hearing,
        VoiceEvent::Heard {
            text: "Está aí?".into(),
            late: Duration::from_millis(1200),
        },
        VoiceEvent::Finished,
        VoiceEvent::Said(1),
        VoiceEvent::Silent(true),
        VoiceEvent::SayFailed {
            id: 2,
            reason: "sem saída".into(),
        },
        VoiceEvent::Failed("sem microfone".into()),
    ] {
        assert_eq!(next(&mut link).await, Some(expected));
    }
    let Some(VoiceEvent::Closed(why)) = next(&mut link).await else {
        panic!("sem o aviso de que fechou");
    };
    assert!(why.contains('3') && why.contains("o motivo"), "{why}");
    assert_eq!(next(&mut link).await, None);
}

#[tokio::test]
async fn os_pedidos_viram_linhas_e_largar_encerra() {
    let home = tempfile::tempdir().unwrap();
    let voice = install(home.path(), "cat > pedidos; echo fim >> pedidos");
    let mut link = open(&voice);
    for order in [
        VoiceOrder::Listen(true),
        VoiceOrder::Say {
            id: 7,
            voice: "male".into(),
            pieces: vec!["Olá.".into()],
            more: true,
        },
        VoiceOrder::Hush,
        VoiceOrder::Dictate,
        VoiceOrder::Finish,
    ] {
        link.session.order(order).unwrap();
    }
    drop(link.session);
    let closed = timeout(Duration::from_secs(10), link.events.recv()).await;
    assert!(matches!(closed, Ok(Some(VoiceEvent::Closed(_)))));
    let lines = std::fs::read_to_string(home.path().join("pedidos")).unwrap();
    let lines: Vec<&str> = lines.lines().collect();
    assert_eq!(lines[0], r#"{"mic":true}"#);
    let say: serde_json::Value = serde_json::from_str(lines[1]).unwrap();
    assert_eq!(
        say,
        serde_json::json!({"id": 7, "voice": "male", "pieces": ["Olá."], "more": true})
    );
    assert_eq!(
        lines[2..],
        [
            r#"{"stop":true}"#,
            r#"{"mic":true,"talk":false}"#,
            r#"{"finish":true}"#,
            "fim"
        ]
    );
}
