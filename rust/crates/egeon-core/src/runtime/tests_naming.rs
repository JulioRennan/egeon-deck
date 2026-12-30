//! A bancada sem nome escolhido, o nome que ela ganha pelo primeiro prompt e a
//! revisão dele,
//! com o CLI falso (`FakeRunner`): nenhum teste roda um CLI de verdade.

use std::time::Duration;

use serde_json::{Value, json};

use super::{Harness, TempHome, eventually, saved_eventually};

fn auto_bench(dir: &std::path::Path) -> Vec<(&'static str, String)> {
    auto_bench_with(dir, "claude")
}

/// A bancada sem nome com o agente `back` no CLI `agent` (o Claude fala por
/// gancho; o Codex, não).
fn auto_bench_with(dir: &std::path::Path, agent: &str) -> Vec<(&'static str, String)> {
    let benches = json!([
        {"id": "1a2b3c4d", "name": "meu-projeto", "path": dir.to_string_lossy(), "autoName": true,
         "nodes": [{"type": "shell", "id": "dev"},
                   {"type": "agent", "id": "back", "agent": agent}],
         "tabOrder": 0, "tabActive": true},
        {"id": "5e6f7a8b", "name": "outra", "path": dir.to_string_lossy(), "nodes": []}
    ]);
    vec![("workbenches.json", benches.to_string())]
}

fn first(saved: &Value) -> &Value {
    &saved[0]
}

/// Os dois terminais da bancada da frente de pé: a tecla só chega a nó vivo.
async fn terminals_up(h: &Harness) {
    let pty = h.pty.clone();
    eventually(|| {
        let pty = pty.clone();
        async move { pty.spawned.lock().unwrap().len() == 2 }
    })
    .await;
}

/// A rota só entrega a alvo que o dispatch já registrou (no tique): tenta até
/// ele aceitar.
async fn post_until_ok(h: &Harness, path: &str, body: &str) {
    for _ in 0..100 {
        if h.post(path, body).await.1["ok"] == true {
            return;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    panic!("{path} não foi aceito");
}

#[tokio::test]
async fn bancada_criada_sem_nome_fica_com_o_da_pasta_marcado_automatico() {
    let dir = TempHome::new();
    let folder = dir.0.join("meu-projeto");
    std::fs::create_dir_all(&folder).unwrap();
    let h = Harness::start().await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    ui.reply(1).await;

    ui.send(json!({"id": 2, "cmd": "create_workbench", "path": folder.to_string_lossy()}))
        .await;
    let created = ui.reply(2).await;
    assert_eq!(created["ok"], true, "{created}");
    let id = created["workbench"].as_str().unwrap().to_owned();
    ui.send(
        json!({"id": 3, "cmd": "create_workbench", "path": folder.to_string_lossy(),
                   "name": "escolhido"}),
    )
    .await;
    assert_eq!(ui.reply(3).await["ok"], true);

    let saved = saved_eventually(&h, |v| v.as_array().is_some_and(|l| l.len() == 2)).await;
    assert_eq!(saved[0]["name"], "meu-projeto");
    assert_eq!(saved[0]["autoName"], true);
    assert_eq!(saved[1]["name"], "escolhido");
    assert!(
        saved[1].get("autoName").is_none(),
        "nome dado não é automático"
    );

    // O evento da criação pode ter passado antes da resposta: assinar de novo
    // traz o retrato.
    ui.send(json!({"id": 9, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    let tree = ui
        .until(|v| {
            v["topic"] == "workspaces" && v["workbenches"].as_array().is_some_and(|l| l.len() == 2)
        })
        .await;
    let view = |name: &str| {
        tree["workbenches"]
            .as_array()
            .unwrap()
            .iter()
            .find(|b| b["name"] == name)
            .cloned()
            .unwrap()
    };
    assert_eq!(view("meu-projeto")["auto_name"], true);
    assert!(view("escolhido").get("auto_name").is_none());

    // Renomear à mão desliga o automático, mesmo repetindo o nome.
    ui.send(json!({"id": 4, "cmd": "set_workbench", "workbench": id, "name": "meu-projeto"}))
        .await;
    assert_eq!(ui.reply(4).await["ok"], true);
    let saved = saved_eventually(&h, |v| v[0].get("autoName").is_none()).await;
    assert_eq!(saved[0]["name"], "meu-projeto");
    h.stop().await.unwrap();
}

/// No CLI sem gancho, o Enter da primeira linha digitada no agente: a IA do
/// Egeon resume o pedido, a bancada troca de nome e o endereço dos
/// terminais acompanha.
#[tokio::test]
async fn primeiro_prompt_digitado_da_nome_e_o_seguinte_nao_renomeia() {
    let dir = TempHome::new();
    let h = Harness::start_with_files(&auto_bench_with(&dir.0, "codex")).await;
    *h.runner.answer.lock().unwrap() = Some("Login com Google\n".to_owned());
    terminals_up(&h).await;
    let mut ui = h.ui().await;

    // O shell não nomeia: só agente.
    ui.send(json!({"id": 1, "cmd": "input", "node": "1a2b3c4d.dev", "text": "ls\r"}))
        .await;
    ui.reply(1).await;
    // Resposta de menu e comando de barra não são o pedido.
    ui.send(json!({"id": 6, "cmd": "input", "node": "1a2b3c4d.back", "text": "1\r"}))
        .await;
    ui.reply(6).await;
    ui.send(json!({"id": 7, "cmd": "input", "node": "1a2b3c4d.back",
                   "text": "/login sk-segredo\r"}))
        .await;
    ui.reply(7).await;
    ui.send(json!({"id": 2, "cmd": "input", "node": "1a2b3c4d.back",
                   "text": "adiciona login com googlee"}))
        .await;
    ui.reply(2).await;
    ui.send(json!({"id": 3, "cmd": "key", "node": "1a2b3c4d.back",
                   "key": "backspace", "mods": {}}))
        .await;
    ui.reply(3).await;
    ui.send(json!({"id": 4, "cmd": "input", "node": "1a2b3c4d.back", "text": "\r"}))
        .await;
    ui.reply(4).await;

    let saved = saved_eventually(&h, |v| first(v)["name"] == "Login com Google").await;
    assert_eq!(first(&saved)["autoName"], true, "segue se revendo");
    assert_eq!(first(&saved)["autoNamed"], true);
    assert_eq!(first(&saved)["formerNames"], json!(["meu-projeto"]));
    {
        let ran = h.runner.ran.lock().unwrap();
        assert_eq!(ran.len(), 1, "{ran:?}");
        assert_eq!(ran[0].line[..2], ["codex".to_owned(), "exec".to_owned()]);
        let last = ran[0].line.last().cloned().unwrap_or_default();
        assert!(
            last.ends_with("Pedido: adiciona login com google"),
            "{last}"
        );
        assert_eq!(ran[0].cwd, h._home.0.join("data"), "fora do projeto");
        assert!(ran[0].env.iter().all(|(k, _)| k != "EGEON_TARGET"));
    }

    // Nomeada uma vez: o próximo prompt não chama o CLI de novo.
    ui.send(json!({"id": 5, "cmd": "input", "node": "1a2b3c4d.back", "text": "outra coisa\r"}))
        .await;
    ui.reply(5).await;
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert_eq!(h.runner.ran.lock().unwrap().len(), 1);
    h.stop().await.unwrap();
}

/// O Claude fala por gancho: o prompt de verdade chega no corpo do
/// `/conversation`, e as teclas não são lidas. Comando de barra espera o
/// próximo prompt.
#[tokio::test]
async fn no_claude_o_prompt_vem_do_gancho_e_nao_das_teclas() {
    let dir = TempHome::new();
    let h = Harness::start_with_files(&auto_bench(&dir.0)).await;
    *h.runner.answer.lock().unwrap() = Some("Login com Google".to_owned());
    terminals_up(&h).await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "input", "node": "1a2b3c4d.back", "text": "texto digitado\r"}))
        .await;
    ui.reply(1).await;
    post_until_ok(
        &h,
        "/conversation?target=meu-projeto/back&id=abc",
        "/model opus",
    )
    .await;
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert!(h.runner.ran.lock().unwrap().is_empty());

    post_until_ok(
        &h,
        "/conversation?target=meu-projeto/back&id=abc",
        "adiciona login com google",
    )
    .await;
    saved_eventually(&h, |v| first(v)["name"] == "Login com Google").await;
    let ran = h.runner.ran.lock().unwrap().clone();
    assert_eq!(ran.len(), 1, "{ran:?}");
    let last = ran[0].line.last().cloned().unwrap_or_default();
    assert!(
        last.ends_with("Pedido: adiciona login com google"),
        "{last}"
    );
    h.stop().await.unwrap();
}

/// `egeon send` (rota `/message`) também é prompt; o CLI falhando, a bancada
/// fica com o nome de antes e o pedido seguinte tenta de novo.
#[tokio::test]
async fn cli_que_falha_deixa_o_nome_e_tenta_de_novo() {
    let dir = TempHome::new();
    let h = Harness::start_with_files(&auto_bench(&dir.0)).await;
    terminals_up(&h).await;
    post_until_ok(&h, "/message?target=meu-projeto/back", "revisa o core").await;
    ran(&h, 1).await;
    *h.runner.answer.lock().unwrap() = Some("Revisão do core".to_owned());
    // O job da primeira pergunta pode ainda não ter voltado ao ator.
    for n in 0..50 {
        post_until_ok(
            &h,
            "/message?target=meu-projeto/back",
            &format!("revisa o core {n}"),
        )
        .await;
        if h.runner.ran.lock().unwrap().len() > 1 {
            break;
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    saved_eventually(&h, |v| first(v)["name"] == "Revisão do core").await;
    h.stop().await.unwrap();
}

async fn ran(h: &Harness, count: usize) {
    let runner = h.runner.clone();
    eventually(|| {
        let runner = runner.clone();
        async move { runner.ran.lock().unwrap().len() == count }
    })
    .await;
}

/// O gancho que avisa do prompt sem dizer qual não dá nome a nada.
#[tokio::test]
async fn prompt_sem_texto_espera_o_proximo() {
    let dir = TempHome::new();
    let h = Harness::start_with_files(&auto_bench(&dir.0)).await;
    *h.runner.answer.lock().unwrap() = Some("Nome Bom".to_owned());
    terminals_up(&h).await;
    post_until_ok(&h, "/conversation?target=meu-projeto/back&id=abc", "").await;
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert!(h.runner.ran.lock().unwrap().is_empty());
    h.stop().await.unwrap();
}

/// "Nomear automaticamente" numa bancada de nome dado: a trilha dá o nome na
/// hora, e o nome de antes segue valendo como endereço.
#[tokio::test]
async fn ligar_o_automatico_nomeia_pela_trilha_e_o_nome_antigo_ainda_atende() {
    let dir = TempHome::new();
    let mut files = auto_bench(&dir.0);
    files[0].1 = files[0].1.replace("\"autoName\":true,", "");
    let h = Harness::start_with_files(&files).await;
    *h.runner.answer.lock().unwrap() = Some("Fila de e-mails".to_owned());
    let trace = h._home.0.join("data/workbenches/1a2b3c4d");
    std::fs::create_dir_all(&trace).unwrap();
    std::fs::write(
        trace.join("trace.md"),
        "# trilha\n\n## 2026-12-25 10:00 · back\n\npedido: fila de e-mails\n\n",
    )
    .unwrap();
    terminals_up(&h).await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "set_workbench", "workbench": "1a2b3c4d", "auto_name": true}))
        .await;
    assert_eq!(ui.reply(1).await["ok"], true);
    saved_eventually(&h, |v| first(v)["name"] == "Fila de e-mails").await;
    let line = h.runner.ran.lock().unwrap()[0].line.clone();
    assert!(
        line.last().unwrap().contains("pedido: fila de e-mails"),
        "{line:?}"
    );
    assert!(line.contains(&"haiku".to_owned()), "modelo leve: {line:?}");

    post_until_ok(&h, "/message?target=meu-projeto/back", "ainda me ouve?").await;
    // Sem aspas no shell, o nome vai com hífen.
    post_until_ok(&h, "/message?target=fila-de-e-mails/back", "e com hífen?").await;
    post_until_ok(
        &h,
        "/dispatch",
        r#"{"target":"meu-projeto/back","text":"e assim?"}"#,
    )
    .await;

    // Nome dado à mão trava de novo.
    ui.send(json!({"id": 2, "cmd": "set_workbench", "workbench": "1a2b3c4d", "name": "meu"}))
        .await;
    assert_eq!(ui.reply(2).await["ok"], true);
    let saved = saved_eventually(&h, |v| first(v)["name"] == "meu").await;
    assert!(first(&saved).get("autoName").is_none());
    h.stop().await.unwrap();
}

/// De cinco em cinco turnos o nome é revisto, com o nome atual no pedido.
#[tokio::test]
async fn a_cada_cinco_turnos_o_nome_e_revisto() {
    let dir = TempHome::new();
    let h = Harness::start_with_files(&auto_bench(&dir.0)).await;
    *h.runner.answer.lock().unwrap() = Some("Login".to_owned());
    terminals_up(&h).await;
    post_until_ok(
        &h,
        "/conversation?target=meu-projeto/back&id=abc",
        "conserta o login",
    )
    .await;
    saved_eventually(&h, |v| first(v)["name"] == "Login").await;
    *h.runner.answer.lock().unwrap() = Some("Fila de e-mails".to_owned());
    for turn in 0..5 {
        assert_eq!(h.runner.ran.lock().unwrap().len(), 1, "turno {turn}");
        post_until_ok(&h, "/activity?target=login/back&event=prompt", "").await;
        post_until_ok(
            &h,
            "/activity?target=login/back&event=stop",
            r#"{"last_assistant_message":"feito [[ED:ok]]"}"#,
        )
        .await;
        tokio::time::sleep(Duration::from_millis(700)).await;
    }
    saved_eventually(&h, |v| first(v)["name"] == "Fila de e-mails").await;
    let line = h.runner.ran.lock().unwrap()[1].line.clone();
    assert!(
        line.last().unwrap().contains("responda exatamente Login"),
        "{line:?}"
    );
    h.stop().await.unwrap();
}

/// A escolha da IA do Egeon: o formulário traz a automática, e a gravada vale
/// na pergunta seguinte.
#[tokio::test]
async fn a_ia_do_egeon_escolhida_e_quem_nomeia() {
    let dir = TempHome::new();
    let h = Harness::start_with_files(&auto_bench(&dir.0)).await;
    *h.runner.answer.lock().unwrap() = Some("Login".to_owned());
    terminals_up(&h).await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "assistant_settings"})).await;
    let view = ui.reply(1).await;
    assert_eq!(
        (&view["agent"], &view["model"]),
        (&json!("claude"), &json!("haiku"))
    );
    ui.send(json!({"id": 2, "cmd": "set_assistant", "agent": "antigravity"}))
        .await;
    assert_eq!(ui.reply(2).await["ok"], false);
    ui.send(json!({"id": 3, "cmd": "set_assistant", "agent": "codex", "model": "mini"}))
        .await;
    assert_eq!(ui.reply(3).await["ok"], true);

    post_until_ok(&h, "/message?target=meu-projeto/back", "conserta o login").await;
    saved_eventually(&h, |v| first(v)["name"] == "Login").await;
    let line = h.runner.ran.lock().unwrap()[0].line.clone();
    assert_eq!(line[0], "codex");
    assert!(line.contains(&"mini".to_owned()));
    h.stop().await.unwrap();
}

/// Bancada com nome escolhido nunca é renomeada.
#[tokio::test]
async fn bancada_com_nome_escolhido_nao_chama_o_cli() {
    let dir = TempHome::new();
    let mut files = auto_bench(&dir.0);
    files[0].1 = files[0].1.replace("\"autoName\":true,", "");
    let h = Harness::start_with_files(&files).await;
    *h.runner.answer.lock().unwrap() = Some("Nome Bom".to_owned());
    terminals_up(&h).await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "input", "node": "1a2b3c4d.back", "text": "faz algo\r"}))
        .await;
    ui.reply(1).await;
    post_until_ok(&h, "/message?target=meu-projeto/back", "faz outra").await;
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert!(h.runner.ran.lock().unwrap().is_empty());
    h.stop().await.unwrap();
}

/// Pasta que não existe (o projeto cuja pasta foi apagada) não vira bancada:
/// o core recusa com o caminho no erro, e nada é gravado.
#[tokio::test]
async fn criar_bancada_em_pasta_que_nao_existe_e_recusado() {
    let dir = TempHome::new();
    let missing = dir.0.join("sumiu");
    let h = Harness::start().await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "create_workbench", "path": missing.to_string_lossy()}))
        .await;
    let reply = ui.reply(1).await;
    assert_eq!(reply["ok"], false, "{reply}");
    let error = reply["error"].as_str().unwrap_or_default();
    assert!(
        error.contains("sumiu") && error.ends_with("não existe"),
        "{error}"
    );
    let file = std::fs::read_to_string(h._home.0.join("data").join("workbenches.json"))
        .unwrap_or_default();
    assert!(!file.contains("sumiu"), "{file}");
    h.stop().await.unwrap();
}

/// Com pergunta aberta, o "Limpar bancada" pula o agente em vez de enfileirar
/// o `clear`: enfileirado, ele sairia depois da sua resposta, no meio do turno
/// que ela retomou, e apagaria esse trabalho.
#[tokio::test]
async fn limpar_pula_o_agente_com_pergunta_aberta() {
    let dir = TempHome::new();
    let benches = json!([{
        "id": "1a2b3c4d", "name": "deck", "path": dir.0.to_string_lossy(),
        "nodes": [{"type": "agent", "id": "a", "agent": "limpo"}],
        "tabOrder": 0, "tabActive": true
    }]);
    let agents =
        json!({"limpo": {"displayName": "Limpo", "command": ["limpo-cli"], "clear": "/clear"}});
    let h = Harness::start_with_files(&[
        ("workbenches.json", benches.to_string()),
        ("agents.json", agents.to_string()),
    ])
    .await;
    let question = r#"{"tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Qual?","options":[{"label":"A"},{"label":"B"}]}]}}"#;
    post_until_ok(&h, "/permission?target=deck/a", question).await;

    let (status, body) = h.post("/workbench/clear?target=deck", "").await;
    assert_eq!(status, 200, "{body}");
    assert_eq!(body["cleared"], json!([]), "{body}");
    assert_eq!(body["skipped"], json!(["a"]), "{body}");
    h.stop().await.unwrap();
}

/// O agente que ficou com o nome do CLI ganha um pelo primeiro pedido. O id
/// segue sendo a chave; o nome vale como endereço, e desligar volta ao id.
#[tokio::test]
async fn o_agente_com_nome_de_cli_ganha_nome_e_atende_por_ele() {
    let dir = TempHome::new();
    let benches = json!([
        {"id": "1a2b3c4d", "name": "deck", "path": dir.0.to_string_lossy(),
         "nodes": [{"type": "agent", "id": "claude", "agent": "claude", "name": "Revisor de PR"},
                   {"type": "agent", "id": "claude-2", "agent": "claude"}],
         "tabOrder": 0, "tabActive": true}
    ]);
    let h = Harness::start_with_files(&[("workbenches.json", benches.to_string())]).await;
    *h.runner.answer.lock().unwrap() = Some("Revisor de PR".to_owned());
    terminals_up(&h).await;
    post_until_ok(
        &h,
        "/conversation?target=deck/claude-2&id=abc",
        "revisa o PR 18",
    )
    .await;
    let saved = saved_eventually(&h, |v| first(v)["nodes"][1]["name"].is_string()).await;
    assert_eq!(
        first(&saved)["name"],
        "deck",
        "a bancada tem nome escolhido"
    );
    assert_eq!(first(&saved)["nodes"][1]["id"], "claude-2");
    assert_eq!(
        first(&saved)["nodes"][1]["name"],
        "Revisor de PR 2",
        "dois com o mesmo nome não se distinguem"
    );
    let line = h.runner.ran.lock().unwrap()[0].line.clone();
    let asked = line.last().unwrap();
    assert!(
        asked.contains("agente de IA") && asked.contains("de 1 a 3 palavras"),
        "{asked}"
    );

    post_until_ok(&h, "/message?target=deck/revisor-de-pr-2", "me ouve?").await;
    post_until_ok(
        &h,
        "/dispatch",
        r#"{"target":"deck/Revisor de PR 2","text":"e assim?"}"#,
    )
    .await;

    let mut ui = h.ui().await;
    ui.send(
        json!({"id": 1, "cmd": "set_node", "workbench": "1a2b3c4d", "node": "claude-2",
                   "auto_name": false}),
    )
    .await;
    assert_eq!(ui.reply(1).await["ok"], true);
    let saved = saved_eventually(&h, |v| first(v)["nodes"][1].get("name").is_none()).await;
    assert_eq!(first(&saved)["nodes"][1]["autoName"], false);
    h.stop().await.unwrap();
}
