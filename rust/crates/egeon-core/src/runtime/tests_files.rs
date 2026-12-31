//! O editor de arquivos (decisão 94) pelo socket da UI: os dois tópicos, o
//! vigia do disco, a gravação com versão, a árvore, o layout e as citações.

use std::path::Path;
use std::time::{Duration, UNIX_EPOCH};

use serde_json::{Value, json};

use super::{Harness, saved_eventually};
use crate::features::chat::model::{ChatRecord, ChatStep, ChatTurn};

const WB: &str = "1a2b3c4d";

fn record(node: &str, id: &str, secs: u64, step: ChatStep) -> String {
    let at = UNIX_EPOCH + Duration::from_secs(1_800_000_000 + secs);
    let mut turn = ChatTurn::new(id, "faz", at, None);
    turn.reply_at = Some(at);
    turn.steps = vec![step];
    let mut record = ChatRecord::new(node, turn);
    record.conversation = Some(format!("conv-{node}"));
    serde_json::to_string(&record).unwrap()
}

fn step(glyph: &str, path: &Path, diff: &[&str]) -> ChatStep {
    let mut step = ChatStep::new(glyph, "x");
    step.path = Some(path.to_string_lossy().into_owned());
    step.diff = (!diff.is_empty()).then(|| diff.iter().map(|l| (*l).to_owned()).collect());
    step
}

/// O primeiro trecho do `syntax` do tópico.
fn first_span(state: &Value) -> Vec<u64> {
    state["syntax"]["spans"].as_array().unwrap()[..4]
        .iter()
        .map(|n| n.as_u64().unwrap())
        .collect()
}

#[tokio::test]
async fn topicos_vigia_gravacao_e_layout() {
    let h = Harness::start_with_data(|data| {
        let proj = data.join("proj");
        let chat = [
            record(
                "claude",
                "u1",
                0,
                step("±", &proj.join("src/a.ts"), &["+let a = 2"]),
            ),
            record("rev", "r1", 10, step("→", &proj.join("README.md"), &[])),
        ]
        .join("\n");
        let benches = json!([{
            "id": WB, "name": "deck", "path": proj.to_string_lossy(),
            "nodes": [
                {"type": "agent", "id": "claude", "agent": "claude", "conversationId": "conv-claude"},
                {"type": "agent", "id": "rev", "agent": "claude", "conversationId": "conv-rev"},
                {"type": "shell", "id": "sh"}
            ],
            "tabOrder": 0, "tabActive": true
        }]);
        vec![
            ("workbenches.json".to_owned(), benches.to_string()),
            (format!("workbenches/{WB}/chat.jsonl"), chat + "\n"),
            (
                "proj/src/a.ts".to_owned(),
                "import x\nlet a = 2\nfim\n".to_owned(),
            ),
            ("proj/README.md".to_owned(), "# deck\n".to_owned()),
            ("proj/.gitignore".to_owned(), "dist/\n".to_owned()),
            ("proj/dist/out.js".to_owned(), "let a = 2\n".to_owned()),
        ]
    })
    .await;
    let proj = h._home.0.join("data").join("proj");
    let mut ui = h.ui().await;

    let files = format!("files/{WB}");
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": files}))
        .await;
    assert_eq!(ui.reply(1).await["ok"], true);
    // O histórico do chat chega num job: o tópico sai de novo com ele.
    let state = ui
        .until(|v| v["topic"] == files && v["touched"]["src/a.ts"] == json!(["claude"]))
        .await;
    assert_eq!(state["root"], proj.to_string_lossy().as_ref());
    assert_eq!(state["branch"], Value::Null);
    assert_eq!(state["status"], json!({}));
    // Fora do git nada está pendente.
    assert_eq!(state["changes"], json!([]));
    assert_eq!(
        state["read_only"],
        json!([{"node": "rev", "files": ["README.md"]}])
    );
    assert_eq!(state["layout"]["side_width"], 760.0);
    // Os agentes do canvas, na ordem dele; o shell não é agente.
    assert_eq!(state["agents"], json!(["claude", "rev"]));

    let file = format!("file/{WB}/src%2Fa.ts");
    ui.send(json!({"id": 2, "cmd": "subscribe", "topic": file}))
        .await;
    assert_eq!(ui.reply(2).await["ok"], true);
    let opened = ui
        .until(|v| v["topic"] == file && v["lines"] != json!([]))
        .await;
    assert_eq!(opened["text"], "import x\nlet a = 2\nfim\n");
    assert_eq!(opened["language"], "typescript");
    assert_eq!(
        opened["lines"],
        json!([{"from": 2, "to": 2, "node": "claude"}])
    );
    assert_eq!(opened["last"]["node"], "claude");
    assert_eq!(opened["last"]["kind"], "edit");
    assert_eq!(opened["locked_by"], Value::Null);
    assert_eq!(opened["history"][0]["message"], "r|u1");
    // As cores do texto do disco: `import` é palavra-chave.
    assert_eq!(first_span(&opened), [1, 0, 6, 1]);
    let version = opened["version"].as_str().unwrap().to_owned();

    // Mudou no disco: o vigia republica, e a linha do claude anda junto.
    std::fs::write(proj.join("src/a.ts"), "// topo\nimport x\nlet a = 2\nfim\n").unwrap();
    let moved = ui
        .until(|v| v["topic"] == file && v["lines"][0]["from"] == 3)
        .await;
    let fresh = moved["version"].as_str().unwrap().to_owned();
    assert_ne!(fresh, version);

    ui.send(
        json!({"id": 3, "cmd": "file_write", "workbench": WB, "path": "src/a.ts",
                   "text": "meu\n", "version": version}),
    )
    .await;
    let conflict = ui.reply(3).await;
    assert_eq!(
        conflict["error"],
        "o arquivo mudou no disco desde que você abriu"
    );
    assert_eq!(conflict["conflict"], true);
    ui.send(
        json!({"id": 4, "cmd": "file_write", "workbench": WB, "path": "src/a.ts",
                   "text": "meu\nlet a = 2\n", "version": fresh}),
    )
    .await;
    // O tópico sai com o texto novo antes da resposta, como nas skills.
    let saved = ui
        .until(|v| v["topic"] == file && v["text"] == "meu\nlet a = 2\n")
        .await;
    let written = ui.reply(4).await;
    assert_eq!(written["ok"], true, "{written}");
    assert_eq!(saved["version"], written["version"]);
    assert_eq!(first_span(&saved), [1, 0, 3, 8]);
    assert_eq!(
        std::fs::read_to_string(proj.join("src/a.ts")).unwrap(),
        "meu\nlet a = 2\n"
    );

    ui.send(json!({"id": 5, "cmd": "files_list", "workbench": WB, "dir": ""}))
        .await;
    let list = ui.reply(5).await;
    assert_eq!(
        list["entries"],
        json!([{"name": "src", "dir": true}, {"name": ".gitignore", "dir": false},
               {"name": "README.md", "dir": false}])
    );
    ui.send(json!({"id": 6, "cmd": "files_find", "workbench": WB, "query": "ats"}))
        .await;
    let found = ui.reply(6).await;
    assert_eq!(found["items"][0]["path"], "src/a.ts");
    assert_eq!(found["items"][0]["hits"], json!([4, 6, 7]));
    // A lista fica em cache: criado por fora, o arquivo só entra quando o
    // vigia vê (ou em 10 s); criado pelo editor, entra já.
    let paths = |v: &Value| -> Vec<String> {
        v["items"]
            .as_array()
            .unwrap()
            .iter()
            .map(|i| i["path"].as_str().unwrap().to_owned())
            .collect()
    };
    std::fs::write(proj.join("fora.ts"), "x\n").unwrap();
    ui.send(json!({"id": 20, "cmd": "files_find", "workbench": WB, "query": "fora"}))
        .await;
    assert!(paths(&ui.reply(20).await).is_empty());
    ui.send(
        json!({"id": 21, "cmd": "file_write", "workbench": WB, "path": "novo.ts",
                   "text": "n\n", "version": "", "force": true}),
    )
    .await;
    assert_eq!(ui.reply(21).await["ok"], true);
    ui.send(json!({"id": 22, "cmd": "files_find", "workbench": WB, "query": "ts"}))
        .await;
    let all = paths(&ui.reply(22).await);
    assert!(
        all.contains(&"novo.ts".to_owned()) && all.contains(&"fora.ts".to_owned()),
        "{all:?}"
    );
    std::fs::remove_file(proj.join("novo.ts")).unwrap();
    std::fs::remove_file(proj.join("fora.ts")).unwrap();
    ui.send(json!({"id": 7, "cmd": "files_search", "workbench": WB, "query": "let a"}))
        .await;
    let search = ui.reply(7).await;
    assert_eq!(
        search["matches"],
        json!([{"path": "src/a.ts", "line": 2, "column": 1, "text": "let a = 2"}])
    );
    assert_eq!(search["truncated"], false);
    ui.send(json!({"id": 8, "cmd": "file_symbols", "workbench": WB, "path": "src/a.ts"}))
        .await;
    assert_eq!(ui.reply(8).await["symbols"], json!([]));

    // O texto da aba ainda não gravado, num arquivo que nem existe.
    ui.send(
        json!({"id": 13, "cmd": "file_syntax", "workbench": WB, "path": "src/novo.ts",
                   "text": "const b = 'é';\n", "rev": 5}),
    )
    .await;
    let colored = ui.reply(13).await;
    assert_eq!(colored["rev"], 5);
    assert_eq!(
        colored["spans"],
        json!([
            1, 0, 5, 1, 1, 6, 1, 8, 1, 8, 1, 14, 1, 10, 3, 2, 1, 13, 1, 15
        ])
    );
    // Depois, só a edição sobre a base: volta a linha que mudou.
    ui.send(
        json!({"id": 30, "cmd": "file_syntax", "workbench": WB, "path": "src/novo.ts",
                   "base": 5, "rev": 6, "edits": [{"from": [1, 6], "to": [1, 7], "text": "TOTAL"}]}),
    )
    .await;
    let edited = ui.reply(30).await;
    assert_eq!(
        (
            edited["rev"].clone(),
            edited["from"].clone(),
            edited["to"].clone()
        ),
        (json!(6), json!(1), json!(1))
    );
    // `TOTAL` em caixa alta é constante.
    assert_eq!(
        edited["spans"].as_array().unwrap()[..8],
        json!([1, 0, 5, 1, 1, 6, 5, 5]).as_array().unwrap()[..]
    );
    // Base que o core não tem: a UI manda o texto inteiro.
    ui.send(
        json!({"id": 31, "cmd": "file_syntax", "workbench": WB, "path": "src/novo.ts",
                   "base": 5, "rev": 7, "edits": [{"from": [1, 0], "to": [1, 0], "text": "x"}]}),
    )
    .await;
    let stale = ui.reply(31).await;
    assert_eq!(
        (stale["ok"].clone(), stale["resync"].clone()),
        (json!(false), json!(true))
    );
    ui.send(json!({"id": 32, "cmd": "file_syntax_close", "workbench": WB, "path": "src/novo.ts"}))
        .await;
    assert_eq!(ui.reply(32).await["ok"], true);
    ui.send(
        json!({"id": 33, "cmd": "file_syntax", "workbench": WB, "path": "src/novo.ts",
                   "base": 6, "rev": 8, "edits": [{"from": [1, 0], "to": [1, 0], "text": "x"}]}),
    )
    .await;
    assert_eq!(ui.reply(33).await["resync"], true);
    ui.send(
        json!({"id": 14, "cmd": "file_syntax", "workbench": WB, "path": "notas.txt",
                   "text": "oi\n", "rev": 6}),
    )
    .await;
    let plain = ui.reply(14).await;
    assert_eq!(
        (plain["rev"].clone(), plain["spans"].clone()),
        (json!(6), Value::Null)
    );
    ui.send(
        json!({"id": 15, "cmd": "file_syntax", "workbench": WB, "path": "../fora.ts",
                   "text": "x\n", "rev": 7}),
    )
    .await;
    assert_eq!(
        ui.reply(15).await["error"],
        "o arquivo está fora da pasta da bancada"
    );

    ui.send(json!({"id": 9, "cmd": "subscribe", "topic": format!("file/{WB}/..%2Ffora.txt")}))
        .await;
    assert_eq!(
        ui.reply(9).await["error"],
        "o arquivo está fora da pasta da bancada"
    );

    ui.send(json!({"id": 40, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    let first = ui.until(|v| v["topic"] == "workspaces").await;
    assert!(
        first["workbenches"][0].get("editor").is_none(),
        "sem layout é o padrão"
    );
    let layout = json!({"side": true, "side_width": 900, "focused": 0, "history": false,
                        "groups": [{"tabs": ["src/a.ts", "preview:src/a.ts", "../fora.ts",
                                             "http://localhost:3000/"], "active": "src/a.ts"}]});
    ui.send(json!({"id": 10, "cmd": "files_layout", "workbench": WB, "layout": layout}))
        .await;
    let state = ui
        .until(|v| v["topic"] == files && v["layout"]["side"] == true)
        .await;
    // A casca recebe o layout pelo `workspaces` também, antes da resposta.
    let shell = ui
        .until(|v| {
            v["topic"] == "workspaces" && v["workbenches"][0]["editor"]["side_width"] == 900.0
        })
        .await;
    assert_eq!(
        shell["workbenches"][0]["editor"]["groups"][0]["active"],
        "src/a.ts"
    );
    assert_eq!(ui.reply(10).await["ok"], true);
    assert_eq!(state["layout"]["groups"][0]["active"], "src/a.ts");
    // A aba fora da raiz cai; a prévia e a URL ficam (decisão 98).
    assert_eq!(
        state["layout"]["groups"][0]["tabs"],
        json!(["src/a.ts", "preview:src/a.ts", "http://localhost:3000/"])
    );
    saved_eventually(&h, |tree| tree[0]["editor"]["sideWidth"] == 900.0).await;

    ui.send(
        json!({"id": 11, "cmd": "chat_send", "workbench": WB, "to": ["claude"],
                   "text": "olha", "quotes": [{"path": "nada.ts", "from": 1, "to": 2}]}),
    )
    .await;
    assert_eq!(ui.reply(11).await["error"], "o arquivo não existe mais");
    ui.send(
        json!({"id": 12, "cmd": "chat_send", "workbench": WB, "to": ["claude"],
                   "text": "olha", "quotes": [{"path": "src/a.ts", "from": 2, "to": 2}]}),
    )
    .await;
    assert_eq!(ui.reply(12).await["ok"], true);
    // A citação da prévia web, sem arquivo, com o comentário e o texto vazio
    // (decisão 98); sem arquivo nem trecho, recusa.
    ui.send(
        json!({"id": 50, "cmd": "chat_send", "workbench": WB, "to": ["claude"], "text": "",
                   "quotes": [{"snippet": "<b>x</b>", "language": "html", "comment": "some?",
                               "label": "b · html"}]}),
    )
    .await;
    assert_eq!(ui.reply(50).await["ok"], true);
    ui.send(
        json!({"id": 51, "cmd": "chat_send", "workbench": WB, "to": ["claude"], "text": "x",
                   "quotes": [{"label": "nada"}]}),
    )
    .await;
    assert_eq!(
        ui.reply(51).await["error"],
        "a citação não tem arquivo nem trecho"
    );
    ui.send(
        json!({"id": 52, "cmd": "chat_send", "workbench": WB, "to": ["claude"], "text": "x",
                   "quotes": [{"path": "src/a.ts"}]}),
    )
    .await;
    assert_eq!(
        ui.reply(52).await["error"],
        "a citação de src/a.ts não diz as linhas"
    );

    // Sem ninguém para receber, recusa: o texto volta ao campo.
    ui.send(json!({"id": 53, "cmd": "chat_send", "workbench": WB, "to": ["ninguem"], "text": "x"}))
        .await;
    let refused = ui.reply(53).await["error"].to_string();
    assert!(refused.contains("ninguém recebeu"), "{refused}");

    // Apagado: a aba recebe `exists: false`, sem texto.
    std::fs::remove_file(proj.join("src/a.ts")).unwrap();
    let gone = ui
        .until(|v| v["topic"] == file && v["exists"] == false)
        .await;
    assert!(gone.get("text").is_none() && gone.get("version").is_none());

    // O agente que sai do canvas sai da lista já, sem esperar o disco.
    ui.send(json!({"id": 60, "cmd": "remove_node", "workbench": WB, "node": "rev"}))
        .await;
    let left = ui
        .until(|v| v["topic"] == files && v["agents"] == json!(["claude"]))
        .await;
    assert_eq!(left["agents"], json!(["claude"]));

    h.stop().await.unwrap();
}

/// ⌥⌘-clique num link local do terminal de uma bancada (decisão 98): a URL
/// vira a aba ativa do grupo em foco, com o painel aberto e o nó como quem
/// abriu; link de fora vai ao navegador, como o ⌘-clique.
#[tokio::test]
async fn alt_cmd_clique_em_link_local_abre_a_previa() {
    let h = Harness::start_with_data(|data| {
        let benches = json!([{
            "id": WB, "name": "deck", "path": data.join("proj").to_string_lossy(),
            "nodes": [{"type": "shell", "id": "sh"}],
            "tabOrder": 0, "tabActive": true
        }]);
        vec![
            ("workbenches.json".to_owned(), benches.to_string()),
            ("proj/a.txt".to_owned(), "a\n".to_owned()),
        ]
    })
    .await;
    let pty = h.pty.clone();
    super::eventually(|| {
        let pty = pty.clone();
        async move { pty.spawned.lock().unwrap().len() == 1 }
    })
    .await;
    let (_log, events, _spec) = h.pty.child(0);
    events
        .send(crate::ports::pty::PtyEvent::Output(
            b"local http://localhost:5173/x\r\nfora https://egeon.dev/a".to_vec(),
        ))
        .await
        .unwrap();
    let mut ui = h.ui().await;
    let files = format!("files/{WB}");
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": files}))
        .await;
    assert_eq!(ui.reply(1).await["ok"], true);
    let screen = format!("{WB}.sh");
    let click = |id: u64, y: f32| {
        json!({"id": id, "cmd": "pointer", "node": screen, "kind": "release", "button": "left",
               "x": 8.5, "y": y, "mods": {"meta": true, "alt": true}, "time_ms": 0})
    };
    // A saída do pty chega por outra fila: o clique repete até o link estar
    // na tela. O tópico sai antes da resposta ao clique.
    let mut state = Value::Null;
    'clicks: for id in 2..40 {
        ui.send(click(id, 0.5)).await;
        loop {
            let line = ui.recv().await;
            if line["topic"] == files.as_str() && line["layout"]["side"] == true {
                state = line;
                break 'clicks;
            }
            if line["re"] == id {
                break;
            }
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    assert!(
        h.opener.opened.lock().unwrap().is_empty(),
        "link local não vai ao navegador"
    );
    let layout = &state["layout"];
    assert_eq!(layout["groups"][0]["active"], "http://localhost:5173/x");
    assert_eq!(
        layout["groups"][0]["tabs"],
        json!(["http://localhost:5173/x"])
    );
    assert_eq!(
        layout["opened_by"],
        json!({"http://localhost:5173/x": "sh"})
    );
    saved_eventually(&h, |tree| {
        tree[0]["editor"]["openedBy"]["http://localhost:5173/x"] == "sh"
    })
    .await;

    ui.send(click(90, 1.5)).await;
    assert_eq!(ui.reply(90).await["ok"], true);
    assert_eq!(
        *h.opener.opened.lock().unwrap(),
        vec![crate::ports::opener::OpenTarget::Url(
            "https://egeon.dev/a".into()
        )]
    );
    h.stop().await.unwrap();
}

/// Um pedido HTTP cru ao servidor da prévia: o cabeçalho e o corpo.
async fn served(port: u16, method: &str, target: &str) -> (String, Vec<u8>) {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    let mut s = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    let ask = format!("{method} {target} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n\r\n");
    s.write_all(ask.as_bytes()).await.unwrap();
    let mut out = Vec::new();
    s.read_to_end(&mut out).await.unwrap();
    let end = out.windows(4).position(|w| w == b"\r\n\r\n").unwrap();
    let head = String::from_utf8(out[..end].to_vec()).unwrap();
    (head, out[end + 4..].to_vec())
}

/// Lê da SSE até `want` aparecer; `None` se não vier dentro de `wait`.
async fn sse_until(
    s: &mut tokio::net::TcpStream,
    seen: &mut String,
    want: &str,
    wait: Duration,
) -> Option<()> {
    use tokio::io::AsyncReadExt;
    let deadline = tokio::time::Instant::now() + wait;
    while !seen.contains(want) {
        let mut buf = [0u8; 1024];
        let n = tokio::time::timeout_at(deadline, s.read(&mut buf))
            .await
            .ok()?
            .ok()?;
        if n == 0 {
            return None;
        }
        seen.push_str(&String::from_utf8_lossy(&buf[..n]));
    }
    Some(())
}

#[tokio::test]
async fn file_serve_serve_a_bancada_e_recarrega_a_pagina() {
    use tokio::io::AsyncWriteExt;
    let h = Harness::start_with_data(|data| {
        let proj = data.join("proj");
        let benches = json!([{
            "id": WB, "name": "deck", "path": proj.to_string_lossy(),
            "nodes": [], "tabOrder": 0, "tabActive": true
        }]);
        vec![
            ("workbenches.json".to_owned(), benches.to_string()),
            (
                "proj/site/index.html".to_owned(),
                "<html><body><h1>oi</h1></body></html>".to_owned(),
            ),
            (
                "proj/site/app.css".to_owned(),
                "h1 { color: red }".to_owned(),
            ),
            ("segredo.txt".to_owned(), "não".to_owned()),
        ]
    })
    .await;
    let data = h._home.0.join("data");
    let real = data.join("proj").canonicalize().unwrap();
    #[cfg(unix)]
    std::os::unix::fs::symlink(data.join("segredo.txt"), real.join("fora.txt")).unwrap();
    let mut ui = h.ui().await;

    ui.send(json!({"id": 1, "cmd": "file_serve", "workbench": WB, "path": "site/index.html"}))
        .await;
    let first = ui.reply(1).await;
    assert_eq!(first["ok"], true, "{first}");
    let url = first["url"].as_str().unwrap().to_owned();
    let port: u16 = url
        .strip_prefix("http://127.0.0.1:")
        .and_then(|rest| rest.split('/').next())
        .unwrap()
        .parse()
        .unwrap();
    assert_eq!(url, format!("http://127.0.0.1:{port}/site/index.html"));

    // O mesmo servidor para a bancada inteira.
    ui.send(json!({"id": 2, "cmd": "file_serve", "workbench": WB, "path": "./site/app.css"}))
        .await;
    assert_eq!(
        ui.reply(2).await["url"],
        format!("http://127.0.0.1:{port}/site/app.css")
    );
    for (id, path, error) in [
        (
            3,
            "../segredo.txt",
            "o arquivo está fora da pasta da bancada",
        ),
        (4, "site/nada.html", "o arquivo não existe mais"),
    ] {
        ui.send(json!({"id": id, "cmd": "file_serve", "workbench": WB, "path": path}))
            .await;
        let reply = ui.reply(id).await;
        assert_eq!(reply["ok"], false);
        assert_eq!(reply["error"], error);
    }

    let (head, body) = served(port, "GET", "/site/index.html").await;
    assert!(head.starts_with("HTTP/1.1 200 OK"), "{head}");
    assert!(
        head.contains("Content-Type: text/html; charset=utf-8"),
        "{head}"
    );
    assert!(head.contains("Cache-Control: no-store"), "{head}");
    let page = String::from_utf8(body).unwrap();
    assert_eq!(
        page,
        "<html><body><h1>oi</h1><script src=\"/__egeon/reload.js\"></script></body></html>"
    );
    let (head, body) = served(port, "HEAD", "/site/index.html").await;
    assert!(
        head.contains(&format!("Content-Length: {}", page.len())),
        "{head}"
    );
    assert!(body.is_empty());
    let (head, body) = served(port, "GET", "/site/app.css").await;
    assert!(
        head.contains("Content-Type: text/css; charset=utf-8"),
        "{head}"
    );
    assert_eq!(body, b"h1 { color: red }");
    let (head, _) = served(port, "GET", "/site").await;
    assert!(head.starts_with("HTTP/1.1 301"), "{head}");
    assert!(head.contains("Location: /site/"), "{head}");
    let (head, body) = served(port, "GET", "/site/").await;
    assert!(head.starts_with("HTTP/1.1 200"), "{head}");
    assert!(String::from_utf8(body).unwrap().contains("<h1>oi</h1>"));
    let (head, body) = served(port, "GET", "/__egeon/reload.js").await;
    assert!(head.contains("text/javascript"), "{head}");
    assert!(String::from_utf8(body).unwrap().contains("EventSource"));
    for target in ["/../segredo.txt", "/%2e%2e/segredo.txt", "/fora.txt", "/"] {
        let (head, _) = served(port, "GET", target).await;
        assert!(head.starts_with("HTTP/1.1 404"), "{target}: {head}");
    }
    let (head, _) = served(port, "POST", "/site/index.html").await;
    assert!(head.starts_with("HTTP/1.1 405"), "{head}");
    assert!(head.contains("Allow: GET, HEAD"), "{head}");

    // A SSE: gravou sob a raiz, sai um `reload`.
    let mut sse = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    let ask = format!("GET /__egeon/events HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n\r\n");
    sse.write_all(ask.as_bytes()).await.unwrap();
    let mut seen = String::new();
    let wait = Duration::from_secs(3);
    sse_until(&mut sse, &mut seen, ": egeon\n\n", wait)
        .await
        .unwrap();
    assert!(seen.contains("Content-Type: text/event-stream"), "{seen}");
    // O que mexe em `.git/` não recarrega.
    h.fs_watch.fire(&real.join(".git/index"));
    assert!(
        sse_until(
            &mut sse,
            &mut seen,
            "event: reload",
            Duration::from_millis(500)
        )
        .await
        .is_none()
    );
    std::fs::write(real.join("site/index.html"), "<p>novo</p>").unwrap();
    h.fs_watch.fire(&real.join("site/index.html"));
    h.fs_watch.fire(&real.join("site/app.css"));
    sse_until(&mut sse, &mut seen, "event: reload\ndata: reload\n\n", wait)
        .await
        .unwrap();
    // A rajada vira um `reload` só.
    assert!(
        sse_until(
            &mut sse,
            &mut seen,
            "reload\n\nevent: reload",
            Duration::from_millis(500)
        )
        .await
        .is_none()
    );

    // Fechada a bancada, o servidor para e a SSE termina.
    ui.send(json!({"id": 5, "cmd": "close_workbench", "workbench": WB}))
        .await;
    assert_eq!(ui.reply(5).await["ok"], true);
    assert!(
        sse_until(&mut sse, &mut seen, "nunca", wait)
            .await
            .is_none()
    );
    super::eventually(|| async move {
        tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .is_err()
    })
    .await;
}
