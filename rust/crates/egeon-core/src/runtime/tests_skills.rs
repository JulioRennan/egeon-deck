//! As skills do Egeon (decisão 93) pelo socket da UI: o tópico, os comandos,
//! a pasta `mounts/` e o `--add-dir` na subida do agente.

use serde_json::{Value, json};

use super::{Harness, eventually, saved_eventually};

const WB: &str = "1a2b3c4d";

fn mount(h: &Harness, node: &str) -> std::path::PathBuf {
    h._home
        .0
        .join("data")
        .join("skills")
        .join("mounts")
        .join(WB)
        .join(node)
}

fn names(event: &Value, key: &str) -> Vec<String> {
    event[key]
        .as_array()
        .unwrap()
        .iter()
        .map(|s| s["name"].as_str().unwrap().to_owned())
        .collect()
}

#[tokio::test]
async fn topico_comandos_e_pastas_dos_agentes() {
    let h = Harness::start_with_data(|data| {
        let benches = json!([{
            "id": WB, "name": "deck", "path": data.to_string_lossy(),
            "nodes": [
                {"type": "agent", "id": "claude", "agent": "claude"},
                {"type": "shell", "id": "sh"}
            ],
            "tabOrder": 0, "tabActive": true
        }]);
        vec![("workbenches.json".to_owned(), benches.to_string())]
    })
    .await;
    let pty = h.pty.clone();
    eventually(|| {
        let pty = pty.clone();
        async move { pty.spawned.lock().unwrap().len() == 2 }
    })
    .await;
    let lines: Vec<String> = h
        .pty
        .spawned
        .lock()
        .unwrap()
        .iter()
        .map(|s| s.spec.args.join(" "))
        .collect();
    let dir = mount(&h, "claude").to_string_lossy().into_owned();
    assert!(
        lines
            .iter()
            .any(|l| l.contains("--add-dir") && l.contains(&dir)),
        "{lines:?}"
    );
    assert!(mount(&h, "claude").join(".claude/skills").is_dir());
    assert!(!mount(&h, "sh").exists(), "shell não tem pasta");

    let mut ui = h.ui().await;
    let topic = format!("skills/{WB}");
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": topic}))
        .await;
    assert_eq!(ui.reply(1).await["ok"], true);
    let first = ui.until(|v| v["topic"] == topic).await;
    assert!(first["library"].as_array().unwrap().is_empty());
    assert_eq!(first["nodes"][0]["node"], "claude");
    assert_eq!(first["nodes"][0]["delivery"], "live");
    assert_eq!(first["nodes"].as_array().unwrap().len(), 2);
    assert_eq!(first["nodes"][1]["node"], "sh");
    assert_eq!(first["nodes"][1]["kind"], "shell");
    assert_eq!(first["nodes"][1]["delivery"], "none");

    let save = |id: u64, name: &str, global: bool| {
        json!({"id": id, "cmd": "skill_save", "name": name, "description": "d",
               "global": global, "files": [{"path": "SKILL.md", "text": "corpo"}]})
    };
    // O estado novo sai pelo tópico antes da resposta do comando.
    ui.send(save(2, "geral", true)).await;
    let state = ui.until(|v| v["topic"] == topic).await;
    assert_eq!(ui.reply(2).await["ok"], true);
    assert_eq!(names(&state, "library"), ["geral"]);
    assert_eq!(names(&state["nodes"][0], "effective"), ["geral"]);
    assert!(
        mount(&h, "claude")
            .join(".claude/skills/geral/SKILL.md")
            .is_file()
    );

    assert!(state["library"][0]["look"].is_null(), "{state}");
    ui.send(
        json!({"id": 20, "cmd": "skill_look", "name": "geral", "item": "lupa", "color": "sand"}),
    )
    .await;
    let state = ui.until(|v| v["topic"] == topic).await;
    assert_eq!(ui.reply(20).await["ok"], true);
    assert_eq!(
        state["library"][0]["look"],
        json!({"item": "lupa", "color": "sand"})
    );

    ui.send(save(3, "local", false)).await;
    assert_eq!(ui.reply(3).await["ok"], true);
    ui.send(save(4, "local", false)).await;
    assert_eq!(ui.reply(4).await["error"], "já existe uma skill 'local'");

    ui.send(json!({"id": 5, "cmd": "skill_link", "workbench": WB, "name": "local", "node": "sh"}))
        .await;
    assert_eq!(
        ui.reply(5).await["error"],
        "terminal shell não recebe skill"
    );
    ui.send(
        json!({"id": 6, "cmd": "skill_link", "workbench": WB, "name": "local", "node": "claude"}),
    )
    .await;
    assert_eq!(ui.reply(6).await["ok"], true);
    ui.send(json!({"id": 7, "cmd": "skill_toggle", "workbench": WB, "name": "geral", "on": false}))
        .await;
    let state = ui
        .until(|v| v["topic"] == topic && v["workbench"]["off"] == json!(["geral"]))
        .await;
    assert_eq!(ui.reply(7).await["ok"], true);
    assert_eq!(names(&state["nodes"][0], "effective"), ["local"]);
    let skills = mount(&h, "claude").join(".claude/skills");
    assert!(skills.join("local").exists() && !skills.join("geral").exists());
    saved_eventually(&h, |tree| {
        tree[0]["skills"]["off"] == json!(["geral"])
            && tree[0]["nodes"][0]["skills"]["linked"] == json!(["local"])
    })
    .await;

    ui.send(json!({"id": 8, "cmd": "skill_read", "name": "local"}))
        .await;
    let read = ui.reply(8).await;
    assert_eq!(
        read["files"],
        json!([{"path": "SKILL.md", "text": "corpo"}])
    );
    assert_eq!(read["source"], "egeon");

    // Renomear leva o vínculo; apagar tira.
    ui.send(
        json!({"id": 9, "cmd": "skill_save", "name": "nova", "previous": "local",
                   "description": "d", "global": false,
                   "files": [{"path": "SKILL.md", "text": "x"}]}),
    )
    .await;
    assert_eq!(ui.reply(9).await["ok"], true);
    saved_eventually(&h, |tree| {
        tree[0]["nodes"][0]["skills"]["linked"] == json!(["nova"])
    })
    .await;
    assert!(skills.join("nova").exists() && !skills.join("local").exists());
    ui.send(json!({"id": 10, "cmd": "skill_delete", "name": "nova"}))
        .await;
    assert_eq!(ui.reply(10).await["ok"], true);
    saved_eventually(&h, |tree| tree[0]["nodes"][0].get("skills").is_none()).await;
    assert!(!skills.join("nova").exists());

    // Nó removido leva a pasta dele.
    ui.send(json!({"id": 11, "cmd": "remove_node", "workbench": WB, "node": "claude"}))
        .await;
    assert_eq!(ui.reply(11).await["ok"], true);
    let gone = mount(&h, "claude");
    eventually(|| {
        let gone = gone.clone();
        async move { !gone.exists() }
    })
    .await;
    h.stop().await.unwrap();
}
