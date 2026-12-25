//! A casca (decisão 102) pelo socket da UI: os painéis da bancada e a janela
//! dividida em bancadas lado a lado.

use serde_json::{Value, json};

use super::{Harness, Ui, saved_eventually};

/// A resposta `re` com `ok` e o evento que `wanted` aceita, em qualquer
/// ordem: o tópico pode sair antes da resposta.
async fn ok_then(ui: &mut Ui, re: u64, wanted: impl Fn(&Value) -> bool) -> Value {
    let (mut replied, mut event) = (false, None);
    for _ in 0..50 {
        let line = ui.recv().await;
        if line["re"] == re {
            assert_eq!(line["ok"], true, "{line}");
            replied = true;
        } else if line.get("topic").is_some() && wanted(&line) {
            event = Some(line);
        }
        if replied && let Some(e) = event.take() {
            return e;
        }
    }
    panic!("a resposta ou o evento não chegou");
}

fn bench<'a>(state: &'a Value, id: &str) -> &'a Value {
    state["workbenches"]
        .as_array()
        .and_then(|l| l.iter().find(|b| b["id"] == id))
        .unwrap()
}

async fn three_benches() -> Harness {
    Harness::start_with_data(|data| {
        let mut list = vec![];
        for (i, id) in ["aaaa0001", "bbbb0002", "cccc0003", "dddd0004"].iter().enumerate() {
            let path = data.join(id);
            std::fs::create_dir_all(&path).unwrap();
            let mut b = json!({"id": id, "name": format!("b{i}"), "path": path.to_string_lossy(), "nodes": []});
            if i < 3 {
                b["tabOrder"] = json!(i);
            }
            if i == 0 {
                b["tabActive"] = json!(true);
                b["view"] = json!("chat");
            }
            list.push(b);
        }
        vec![("workbenches.json".to_owned(), Value::Array(list).to_string())]
    })
    .await
}

#[tokio::test]
async fn paineis_saem_do_view_antigo_e_ficam_salvos_na_bancada() {
    let h = three_benches().await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    let state = ok_then(&mut ui, 1, |v| v["topic"] == "workspaces").await;
    // Sem `panels`, o `view: chat` antigo vira o chat aberto.
    assert_eq!(
        bench(&state, "aaaa0001")["panels"],
        json!({"order": ["canvas", "chat", "files"], "open": ["chat"]})
    );

    ui.send(
        json!({"id": 2, "cmd": "set_panels", "workbench": "aaaa0001",
                   "order": [], "open": []}),
    )
    .await;
    assert_eq!(ui.reply(2).await["ok"], false);

    ui.send(
        json!({"id": 3, "cmd": "set_panels", "workbench": "aaaa0001",
                   "order": ["files", "canvas"], "open": ["canvas", "files"],
                   "chat_width": 430.0, "files_width": 560.0}),
    )
    .await;
    let state = ok_then(&mut ui, 3, |v| {
        v["topic"] == "workspaces" && bench(v, "aaaa0001")["panels"]["open"][1] == "canvas"
    })
    .await;
    let b = bench(&state, "aaaa0001");
    assert_eq!(
        b["panels"],
        json!({"order": ["files", "canvas", "chat"], "open": ["files", "canvas"], "chat_width": 430.0})
    );
    // O arquivos aberto é o `side` do editor, com a largura do painel.
    assert_eq!(b["editor"]["side"], true);
    assert_eq!(b["editor"]["side_width"], 560.0);
    let disk = saved_eventually(&h, |v| v[0]["panels"].is_object()).await;
    let panels = &disk[0]["panels"];
    assert_eq!(panels["order"], json!(["files", "canvas", "chat"]));
    // No disco o arquivos aberto não se repete: é o `editor.side`.
    assert_eq!(panels["open"], json!(["canvas"]));
    assert_eq!(panels["chatWidth"].as_f64(), Some(430.0));
    h.stop().await.unwrap();
}

#[tokio::test]
async fn janela_dividida_troca_a_divisao_em_foco_e_volta_salva() {
    let h = three_benches().await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    ok_then(&mut ui, 1, |v| v["topic"] == "workspaces").await;

    // Sem bancada dada, entra a aba à direita da da frente.
    ui.send(json!({"id": 2, "cmd": "split_open"})).await;
    let state = ok_then(&mut ui, 2, |v| {
        v["topic"] == "workspaces" && v["split"] == json!(["aaaa0001", "bbbb0002"])
    })
    .await;
    assert_eq!(bench(&state, "bbbb0002")["tab_active"], true);

    // Uma bancada fora da faixa também divide, e o teto é 3.
    ui.send(json!({"id": 3, "cmd": "split_open", "workbench": "dddd0004"}))
        .await;
    assert_eq!(ui.reply(3).await["ok"], true);
    ui.send(json!({"id": 4, "cmd": "split_open"})).await;
    assert_eq!(ui.reply(4).await["ok"], false);

    // Ativar quem não está à vista troca só a divisão em foco (a 3ª).
    ui.send(json!({"id": 5, "cmd": "activate_workbench", "workbench": "cccc0003"}))
        .await;
    ok_then(&mut ui, 5, |v| {
        v["split"] == json!(["aaaa0001", "bbbb0002", "cccc0003"])
    })
    .await;

    // O tile solto na 1ª divisão: quem já está noutra troca de lugar.
    ui.send(json!({"id": 6, "cmd": "split_place", "workbench": "cccc0003", "slot": 0}))
        .await;
    ok_then(&mut ui, 6, |v| {
        v["split"] == json!(["cccc0003", "bbbb0002", "aaaa0001"])
    })
    .await;

    let disk = saved_eventually(&h, |v| v[2]["splitSlot"] == 0).await;
    assert_eq!(disk[0]["splitSlot"], 2);
    assert_eq!(disk[1]["splitSlot"], 1);

    // Fechar a divisão em foco põe a vizinha na frente; com uma só, acabou
    // a divisão.
    ui.send(json!({"id": 7, "cmd": "split_close", "workbench": "cccc0003"}))
        .await;
    let state = ok_then(&mut ui, 7, |v| {
        v["split"] == json!(["bbbb0002", "aaaa0001"])
    })
    .await;
    assert_eq!(bench(&state, "bbbb0002")["tab_active"], true);
    ui.send(json!({"id": 8, "cmd": "close_workbench", "workbench": "aaaa0001"}))
        .await;
    ok_then(&mut ui, 8, |v| {
        v["topic"] == "workspaces" && v.get("split").is_none()
    })
    .await;
    h.stop().await.unwrap();
}
