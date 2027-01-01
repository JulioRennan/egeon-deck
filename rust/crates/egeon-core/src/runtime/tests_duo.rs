//! O Duo do pedido ao merge, dentro do core inteiro: o modelo é o CLI falso, e
//! o teste faz o papel dos dois agentes da bancada. O git é de verdade.

use std::net::TcpListener;
use std::path::{Path, PathBuf};
use std::time::Duration;

use serde_json::{Value, json};

use super::{Harness, TempHome, Ui, env_of, eventually, git_in, repo_with_env, saved_eventually};
use crate::ports::notifier::{Notice, NoticeClick};
use crate::ports::pty::PtyEvent;
use crate::runtime::fakes::process;

/// A resposta do CLI a uma chamada com `--json-schema`.
fn says(reply: &str, actions: Value) -> String {
    json!({"type": "result", "is_error": false, "result": "",
           "structured_output": {"reply": reply, "actions": actions}})
    .to_string()
}

struct Desk {
    h: Harness,
    ui: Ui,
    repo: PathBuf,
    next: u64,
    _dir: TempHome,
}

impl Desk {
    async fn start() -> Self {
        let dir = TempHome::new();
        let repo = repo_with_env(&dir);
        let spaces = json!([{"id": "9f8e7d6c", "name": "Jotabyte", "projects": [
            {"id": "aaaa0001", "name": "app", "path": repo.to_string_lossy()}
        ]}]);
        let front = json!([{"id": "1a2b3c4d", "name": "minha", "path": dir.0.to_string_lossy(),
                            "nodes": [], "tabOrder": 0, "tabActive": true}]);
        // O Claude de fábrica, sem a espera do arranque: o teste é a TUI.
        let mut agents = crate::features::agent::store::default_profiles();
        if let Some(claude) = agents.get_mut("claude") {
            claude.idle = serde_json::from_value(json!({"ms": 50, "warmupMs": 0})).unwrap();
        }
        let h = Harness::start_with_files(&[
            ("workspaces.json", spaces.to_string()),
            ("workbenches.json", front.to_string()),
            ("agents.json", serde_json::to_string(&agents).unwrap()),
        ])
        .await;
        let mut ui = h.ui().await;
        ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "duos"}))
            .await;
        ui.reply(1).await;
        Desk {
            h,
            ui,
            repo,
            next: 2,
            _dir: dir,
        }
    }

    fn answers(&self, answers: &[String]) {
        let mut queue = self.h.runner.answers.lock().unwrap();
        queue.extend(answers.iter().cloned());
    }

    async fn command(&mut self, mut command: Value) -> Value {
        let id = self.next;
        self.next += 1;
        command["id"] = json!(id);
        self.ui.send(command).await;
        self.ui.reply(id).await
    }

    async fn born(&mut self) {
        self.answers(&[says("Oi, eu sou o Egeon.", json!([]))]);
        let reply = self
            .command(json!({"cmd": "duo_create", "profile": {
                "name": "Egeon", "face": "dragao", "projects": ["aaaa0001"], "model": "opus"}}))
            .await;
        assert_eq!(reply["ok"], true, "{reply}");
    }

    /// A foto dos Duos assim que ela satisfaz `wanted`.
    async fn seen(&mut self, wanted: impl Fn(&Value) -> bool) -> Value {
        let id = self.next;
        self.next += 1;
        // Assinar de novo traz a foto de agora: o que mudou pode já ter passado.
        self.ui
            .send(json!({"id": id, "cmd": "subscribe", "topic": "duos"}))
            .await;
        let event = self
            .ui
            .until(|v| v["topic"] == "duos" && wanted(&v["duos"][0]))
            .await;
        event["duos"][0].clone()
    }

    /// As bancadas que ele alcança, como a tela as desenha.
    async fn benches(&mut self) -> Value {
        let id = self.next;
        self.next += 1;
        self.ui
            .send(json!({"id": id, "cmd": "subscribe", "topic": "duos"}))
            .await;
        let event = self
            .ui
            .until(|v| v["topic"] == "duos" && v["benches"].is_array())
            .await;
        event["benches"].clone()
    }

    /// O número do ícone do app, depois de um tique.
    async fn badge(&mut self) -> Value {
        self.tree().await["badge"].clone()
    }

    /// O que a bancada dele mostra no menu: quantos esperam você e quantos
    /// terminaram.
    async fn signal(&mut self) -> (Value, Value) {
        let tree = self.tree().await;
        let benches = tree["workbenches"].as_array().unwrap().clone();
        let mine = benches.iter().find(|b| b["name"] == "Chat rápido");
        let activity = &mine.unwrap()["activity"];
        (activity["attention"].clone(), activity["done"].clone())
    }

    async fn tree(&mut self) -> Value {
        tokio::time::sleep(Duration::from_millis(400)).await;
        let id = self.next;
        self.next += 1;
        self.ui
            .send(json!({"id": id, "cmd": "subscribe", "topic": "workspaces"}))
            .await;
        // A foto que responde à assinatura é a última que chega antes do silêncio.
        self.ui.until(|v| v["topic"] == "workspaces").await
    }

    async fn task(&mut self, state: &str) -> Value {
        let duo = self.seen(|d| d["tasks"][0]["state"] == state).await;
        duo["tasks"][0].clone()
    }

    /// Sem a bancada escrita, o nó é da que ele abriu.
    fn address(node: &str) -> String {
        if node.contains('/') {
            node.to_owned()
        } else {
            format!("Chat rápido/{node}")
        }
    }

    /// O terminal do nó, assim que ele sobe.
    async fn terminal(&self, node: &str) -> usize {
        let address = Self::address(node);
        for _ in 0..500 {
            let found = {
                let spawned = self.h.pty.spawned.lock().unwrap();
                spawned
                    .iter()
                    .rposition(|s| env_of(&s.spec, "EGEON_TARGET") == Some(&address))
            };
            if let Some(index) = found {
                return index;
            }
            tokio::time::sleep(Duration::from_millis(10)).await;
        }
        panic!("{address} não subiu");
    }

    /// O CLI abriu e desenhou a tela: daqui em diante recebe recado.
    async fn boots(&self, node: &str) {
        self.hook(node, "start").await;
        let (_, events, _) = self.h.pty.child(self.terminal(node).await);
        let screen = PtyEvent::Output(b"> ".to_vec());
        events.send(screen).await.unwrap();
    }

    /// O terminal do nó recebeu um texto com `wanted`.
    async fn typed(&self, node: &str, wanted: &str) {
        let (log, _, _) = self.h.pty.child(self.terminal(node).await);
        for _ in 0..500 {
            let text = String::from_utf8_lossy(&log.writes.lock().unwrap()).into_owned();
            if text.contains(wanted) {
                return;
            }
            tokio::time::sleep(Duration::from_millis(10)).await;
        }
        let text = String::from_utf8_lossy(&log.writes.lock().unwrap()).into_owned();
        panic!("{node} não recebeu \"{wanted}\": {text}");
    }

    /// Daqui em diante, quem chama o socket é o terminal do nó.
    async fn speak_as(&self, node: &str) {
        let pid = 1000 + u32::try_from(self.terminal(node).await).unwrap();
        *self.h.procs.table.lock().unwrap() = vec![process(pid, 1, 4), process(4242, pid, 5)];
    }

    async fn hook(&self, node: &str, event: &str) {
        for _ in 0..200 {
            let target = Self::address(node)
                .replace(' ', "%20")
                .replace('á', "%C3%A1");
            let path = format!("/activity?target={target}&event={event}");
            if self.h.post(&path, "").await.1["ok"] == true {
                return;
            }
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
        panic!("o gancho {event} de {node} não foi aceito");
    }

    /// Fechou o turno com `[[ED:ask]]`.
    async fn closes_asking(&self, node: &str) {
        self.hook(node, "stop&last=%5B%5BED%3Aask%5D%5D").await;
    }

    async fn egeon(&self, path: &str, body: &str) -> String {
        let (status, reply) = self.h.post(path, body).await;
        assert_eq!(status, 200, "{path}: {reply}");
        reply["text"].as_str().unwrap().to_owned()
    }

    /// Do pedido até a lista aprovada. Devolve a pasta da bancada.
    async fn working(&mut self) -> PathBuf {
        self.born().await;
        self.answers(&[
            says(
                "Vou abrir uma bancada.",
                json!([{"do": "open_task", "title": "Chat rápido", "project": "aaaa0001",
                    "brief": "Demora para abrir", "items": ["Abre na hora"]}]),
            ),
            says("", json!([{"do": "approve_list"}])),
        ]);
        let said = self
            .command(json!({"cmd": "duo_say", "duo": "egeon", "text": "O chat demora para abrir"}))
            .await;
        assert_eq!(said["ok"], true, "{said}");
        let task = self.task("listing").await;
        assert_eq!(task["branch"], "duo/chat-rapido");
        assert_eq!(task["request"], "O chat demora para abrir");
        let saved = saved_eventually(&self.h, |v| v.as_array().is_some_and(|l| l.len() == 2)).await;
        let bench = &saved[1];
        assert_eq!(bench["id"], task["workbench"]);

        self.boots("maestro").await;
        self.typed("maestro", "O que o usuário pediu").await;
        self.hook("maestro", "prompt").await;
        self.speak_as("maestro").await;
        let (_, sheet) = self.h.get("/duo").await;
        assert!(
            sheet["text"].as_str().unwrap().contains("1. [a fazer]"),
            "{sheet}"
        );
        let early = self.h.post("/duo?do=done&item=1", "x").await;
        assert_eq!(early.0, 409, "ninguém altera antes da lista: {early:?}");
        self.egeon("/duo?do=items", "Índice novo\n").await;
        // Há quem feche a lista perguntando se pode começar.
        self.closes_asking("maestro").await;
        self.task("working").await;
        self.typed("maestro", "Lista aprovada").await;
        PathBuf::from(
            bench["path"]
                .as_str()
                .unwrap()
                .replace('~', &self.h._home.0.to_string_lossy()),
        )
    }

    async fn deliver(&mut self, folder: &Path) {
        self.hook("maestro", "prompt").await;
        self.speak_as("maestro").await;
        self.egeon("/duo?do=done&item=1", "abrir o chat").await;
        let left = self.h.post("/duo?do=deliver", "pronto").await;
        assert_eq!(left.0, 409, "falta commit: {left:?}");
        std::fs::write(folder.join("indice.rs"), "novo\n").unwrap();
        git_in(folder, &["add", "indice.rs"]);
        git_in(folder, &["commit", "-qm", "indice"]);
        let left = self.h.post("/duo?do=deliver", "pronto").await;
        assert!(
            left.1["error"].as_str().unwrap().contains('2'),
            "falta o item 2: {left:?}"
        );
        self.egeon("/duo?do=done&item=2", "").await;
        // D41: o que não abre volta antes de virar entrega.
        let show =
            |port: u16| format!("/duo?do=deliver&show=http%3A%2F%2Flocalhost%3A{port}%2Fchat");
        let dead = self.h.post(&show(1), "pronto").await;
        assert_eq!(dead.0, 409, "{dead:?}");
        assert!(dead.1["error"].as_str().unwrap().contains("nada responde"));
        let site = TcpListener::bind("127.0.0.1:0").unwrap();
        let shown = show(site.local_addr().unwrap().port());
        self.egeon(&shown, "O chat abre do índice").await;
        self.hook("maestro", "stop").await;
        self.task("checking").await;
        self.boots("revisora").await;
        self.typed("revisora", "Confira a entrega").await;
        self.hook("revisora", "prompt").await;
    }
}

#[tokio::test]
async fn do_pedido_ao_merge_com_git_de_verdade() {
    let mut desk = Desk::start().await;
    let folder = desk.working().await;
    // A tela desenha a bancada com quem está nela.
    let seen = desk.benches().await;
    let cards = seen[0]["cards"].as_array().unwrap();
    assert_eq!(cards.len(), 2, "{seen}");
    assert_eq!(cards[0]["maestro"], true);
    desk.deliver(&folder).await;

    // Quem escreveu não revisa.
    let own = desk.h.post("/duo?do=review", "1 ok x\n2 ok y").await;
    assert_eq!(own.0, 409, "{own:?}");
    desk.answers(&[says(
        "Tudo certo.",
        json!([{"do": "accept", "check": ["Abra o chat"]}]),
    )]);
    desk.speak_as("revisora").await;
    desk.egeon("/duo?do=review", "1 ok abriu em 80 ms\n2 ok teste passou")
        .await;
    let task = desk.task("ready").await;
    assert_eq!((&task["done"], &task["total"]), (&json!(2), &json!(2)));
    assert_eq!(task["result"]["web"], true, "{task}");
    assert_eq!(task["checks"][0]["text"], "Abra o chat");
    let seen = json!({"cmd": "duo_check", "duo": "egeon", "task": "chat-rapido",
                      "check": 0, "seen": true});
    assert_eq!(desk.command(seen).await["ok"], true);
    // O ícone conta a tarefa que espera você, e não os dois agentes parados.
    desk.hook("revisora", "stop").await;
    desk.speak_as("maestro").await;
    desk.hook("maestro", "stop").await;
    assert_eq!(desk.badge().await, 1);
    assert_eq!(desk.signal().await, (json!(1), json!(0)));
    let last = desk.h.notifier.posted.lock().unwrap().last().cloned();
    let last = last.unwrap();
    assert_eq!(last.title, "Egeon precisa de você · Chat rápido");
    assert_eq!(last.click, NoticeClick::Duo("egeon".into()));
    assert!(!desk.repo.join("indice.rs").exists(), "só com o seu sim");

    let merged = desk
        .command(
            json!({"cmd": "duo_task", "duo": "egeon", "task": "chat-rapido",
                        "action": "merge"}),
        )
        .await;
    assert_eq!(merged["ok"], true, "{merged}");
    desk.task("merged").await;
    assert_eq!(desk.badge().await, 0);
    assert!(desk.repo.join("indice.rs").exists());

    // D43: a bancada saiu com a pasta e a branch, e o registro ficou.
    let saved = saved_eventually(&desk.h, |v| v.as_array().is_some_and(|l| l.len() == 1)).await;
    let gone = desk
        .seen(|d| d["tasks"][0]["state"] == "merged" && d["tasks"][0].get("workbench").is_none())
        .await;
    assert!(gone["tasks"][0]["closed_at"].is_number(), "{gone}");
    assert!(!folder.exists());
    let history = json!({"cmd": "duo_history", "duo": "egeon", "task": "chat-rapido"});
    let mut read = String::new();
    // O registro é gravado fora do ator, logo depois da foto.
    for _ in 0..50 {
        read = desk.command(history.clone()).await["entries"].to_string();
        if read.contains("Bancada apagada") {
            break;
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    for wanted in [
        "Você conferiu 1 de 1 e aprovou",
        "Entrou na main",
        "Bancada apagada",
    ] {
        assert!(read.contains(wanted), "falta {wanted}: {read}");
    }
    // Nada disso tirou você da sua bancada.
    assert_eq!(saved[0]["tabActive"], true, "{saved}");
    // O modelo nunca recebe ferramenta nem o endereço de um terminal.
    let ran = desk.h.runner.ran.lock().unwrap().clone();
    assert_eq!(ran.len(), 4, "apresentação, pedido, lista e aceite");
    for call in &ran {
        let tools = call.line.iter().position(|a| a == "--tools").unwrap();
        assert_eq!(call.line[tools + 1], "");
        assert!(call.input.as_deref().is_some_and(|i| !i.is_empty()));
        assert!(call.env.iter().all(|(k, _)| k != "EGEON_TARGET"));
    }
    desk.h.stop().await.unwrap();
}

/// A foto vai dentro da chamada, copiada antes: ele não abre arquivo (D8).
#[tokio::test]
async fn a_foto_chega_ao_modelo_e_volta_para_a_tela() {
    let mut desk = Desk::start().await;
    desk.born().await;
    let photo = desk.repo.join("print.png");
    std::fs::write(&photo, b"\x89PNG\r\n\x1a\nresto").unwrap();
    let mut say = json!({"cmd": "duo_say", "duo": "egeon", "text": "",
                         "images": [desk.repo.join("README.md").to_string_lossy()]});
    std::fs::write(desk.repo.join("README.md"), "oi").unwrap();
    let refused = desk.command(say.clone()).await;
    assert!(
        refused["error"]
            .as_str()
            .unwrap()
            .contains("não é uma foto"),
        "{refused}"
    );
    desk.answers(&[says("Vi o print.", json!([]))]);
    say["images"] = json!([photo.to_string_lossy()]);
    assert_eq!(desk.command(say).await["ok"], true);
    std::fs::remove_file(&photo).unwrap();
    let said = |d: &Value| d["lines"].as_array().is_some_and(|l| l.len() == 3);
    let duo = desk.seen(said).await;
    assert_eq!(duo["lines"][2]["text"], "Vi o print.");
    let kept = duo["lines"][1]["images"][0].as_str().unwrap();
    assert!(Path::new(kept).is_absolute() && Path::new(kept).exists());
    let call = desk.h.runner.ran.lock().unwrap().last().cloned().unwrap();
    let sent: Value = serde_json::from_str(call.input.as_deref().unwrap().trim()).unwrap();
    assert_eq!(sent["message"]["content"][1]["type"], "image");
    let tools = call.line.iter().position(|a| a == "--tools").unwrap();
    assert_eq!(call.line[tools + 1], "");
    let blind = ("CLAUDE_CODE_DISABLE_ATTACHMENTS".to_owned(), "1".to_owned());
    assert!(call.env.contains(&blind));
    desk.h.stop().await.unwrap();
}

/// D26: o "para tudo" não passa pelo modelo, e a bancada fica com você.
#[tokio::test]
async fn para_tudo_interrompe_na_hora_e_devolver_continua() {
    let mut desk = Desk::start().await;
    desk.working().await;
    desk.hook("maestro", "prompt").await;
    let before = desk.h.runner.ran.lock().unwrap().len();
    let (log, _, _) = desk.h.pty.child(desk.terminal("maestro").await);
    log.writes.lock().unwrap().clear();
    let said = desk
        .command(json!({"cmd": "duo_say", "duo": "egeon", "text": "para tudo!"}))
        .await;
    assert_eq!(said["ok"], true, "{said}");
    desk.typed("maestro", "\u{1b}").await;
    let duo = desk.seen(|d| d["held"] == true).await;
    assert_eq!(duo["tasks"][0]["state"], "with_you");
    assert_eq!(desk.h.runner.ran.lock().unwrap().len(), before);
    desk.speak_as("maestro").await;
    let refused = desk.h.post("/duo?do=done&item=1", "x").await;
    assert_eq!(refused.0, 409, "{refused:?}");

    let back = desk
        .command(
            json!({"cmd": "duo_task", "duo": "egeon", "task": "chat-rapido",
                        "action": "hand_back"}),
        )
        .await;
    assert_eq!(back["ok"], true, "{back}");
    let duo = desk.seen(|d| d["tasks"][0]["state"] == "working").await;
    assert_eq!(duo["held"], false);
    desk.hook("maestro", "stop").await;
    desk.typed("maestro", "devolveu a bancada").await;
    desk.h.stop().await.unwrap();
}

/// D5: fechou e abriu, a tarefa e a conversa estão lá, e o que já foi lido não
/// sai de novo.
#[tokio::test]
async fn reabrir_o_app_retoma_do_disco() {
    let mut desk = Desk::start().await;
    desk.working().await;
    desk.hook("maestro", "prompt").await;
    desk.seen(|d| d["thinking"] == false).await;
    // A pasta de dados fica para a segunda partida.
    let home = std::mem::replace(&mut desk.h._home, TempHome::new());
    desk.h.stop().await.unwrap();

    let h = Harness::start_over(home).await;
    let mut ui = h.ui().await;
    ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "duos"}))
        .await;
    let event = ui
        .until(|v| v["topic"] == "duos" && v["duos"][0]["name"] == "Egeon")
        .await;
    let duo = &event["duos"][0];
    assert_eq!(duo["tasks"][0]["state"], "working", "{duo}");
    assert_eq!(duo["tasks"][0]["items"].as_array().unwrap().len(), 2);
    let lines = duo["lines"].as_array().unwrap();
    assert!(
        lines
            .iter()
            .any(|l| l["text"] == "O chat demora para abrir")
    );
    // Interrompido no meio do turno, ele sobe de novo por trás da sua bancada.
    let pty = h.pty.clone();
    eventually(|| {
        let pty = pty.clone();
        async move {
            let spawned = pty.spawned.lock().unwrap();
            spawned
                .iter()
                .any(|s| env_of(&s.spec, "EGEON_TARGET") == Some("Chat rápido/maestro"))
        }
    })
    .await;
    h.stop().await.unwrap();
}

/// Conta deslogada ou CLI ausente aparecem na criação: ele não nasce mudo.
#[tokio::test]
async fn quem_nao_responde_nao_nasce() {
    let mut desk = Desk::start().await;
    let profile = |name: &str, projects: Value| {
        json!({"cmd": "duo_create",
               "profile": {"name": name, "face": "dragao", "projects": projects}})
    };
    let nameless = desk.command(profile(" ", json!(["aaaa0001"]))).await;
    assert_eq!(nameless["error"], "Dê um nome a ele");
    let idle = desk.command(profile("Egeon", json!(["fantasma"]))).await;
    assert_eq!(idle["error"], "Escolha pelo menos um projeto");
    desk.answers(&[
        json!({"is_error": true, "result": "Not logged in · Please run /login"}).to_string(),
    ]);
    let mute = desk.command(profile("Egeon", json!(["aaaa0001"]))).await;
    assert!(
        mute["error"].as_str().unwrap().contains("Not logged in"),
        "{mute}"
    );
    desk.born().await;
    let second = desk.command(profile("Outro", json!(["aaaa0001"]))).await;
    assert_eq!(
        second["error"], "app já é do Duo Egeon. Cada projeto tem um Duo só",
        "{second}"
    );
    desk.h.stop().await.unwrap();
}

impl Desk {
    /// O gancho de permissão do terminal: abre o pedido e espera a resposta.
    async fn asks(&self, tool: &str, input: Value) -> Value {
        let body = json!({"tool_name": tool, "tool_input": input}).to_string();
        let (status, opened) = self.h.post("/permission", &body).await;
        assert_eq!(status, 200, "{opened}");
        let path = format!("/permission?id={}", opened["id"].as_str().unwrap());
        for _ in 0..500 {
            let (_, answer) = self.h.get(&path).await;
            if answer["state"] != "pending" {
                return answer;
            }
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
        panic!("ninguém respondeu a {tool}");
    }
}

/// Pergunta e permissão da bancada dele não esperam você.
#[tokio::test]
async fn o_duo_responde_as_perguntas_da_bancada() {
    let mut desk = Desk::start().await;
    desk.working().await;
    desk.hook("maestro", "prompt").await;
    desk.speak_as("maestro").await;

    // O `egeon duo` é o canal da própria bancada: ninguém precisa aprovar.
    let ours = desk.asks("Bash", json!({"command": "egeon duo"})).await;
    assert!(ours.to_string().contains("allow"), "{ours}");

    desk.answers(&[says("", json!([{"do": "tell", "text": "Só os novos"}]))]);
    let question = json!({"questions": [{
        "question": "Migro os índices antigos?", "header": "Índice", "multiSelect": false,
        "options": [{"label": "Migrar"}, {"label": "Só os novos"}]}]});
    let chosen = desk.asks("AskUserQuestion", question).await;
    assert!(chosen.to_string().contains("Só os novos"), "{chosen}");
    let last = desk.h.runner.ran.lock().unwrap().last().cloned().unwrap();
    let asked = last.line.join("\n");
    assert!(asked.contains("Migro os índices antigos?"), "{asked}");
    // Nada disso chegou a você.
    assert_eq!(desk.badge().await, 0);
    desk.h.stop().await.unwrap();
}

/// Pergunta escrita no fim do turno: a resposta dele não fica presa atrás dela.
#[tokio::test]
async fn o_duo_responde_a_pergunta_escrita() {
    let mut desk = Desk::start().await;
    desk.working().await;
    desk.hook("maestro", "prompt").await;
    desk.answers(&[says("", json!([{"do": "tell", "text": "Só os novos"}]))]);
    desk.closes_asking("maestro").await;
    desk.typed("maestro", "Só os novos").await;
    assert_eq!(desk.badge().await, 0);
    desk.h.stop().await.unwrap();
}

/// A rotina lê as bancadas pelo core e fala na conversa; o teste não deixa rastro.
#[tokio::test]
async fn a_rotina_olha_as_bancadas_e_avisa() {
    let mut desk = Desk::start().await;
    desk.working().await;
    let form = json!({"name": "", "request": "Vê se algo travou",
                      "when": {"kind": "every", "minutes": 60},
                      "looks_at": ["workbenches"], "on_find": "tell"});
    let lines = desk.seen(|d| d["thinking"] == false).await["lines"].clone();
    desk.answers(&[says("O chat anda.", json!([{"do": "found"}]))]);
    let tried = desk
        .command(json!({"cmd": "duo_routine_try", "duo": "egeon", "form": form}))
        .await;
    assert_eq!(
        (&tried["found"], &tried["text"]),
        (&json!(true), &json!("O chat anda.")),
        "{tried}"
    );
    let duo = desk.seen(|_| true).await;
    assert_eq!((&duo["routines"], &duo["lines"]), (&json!([]), &lines));

    let made = desk
        .command(json!({"cmd": "duo_routine_save", "duo": "egeon", "form": form}))
        .await;
    assert_eq!(made["ok"], true, "{made}");
    desk.answers(&[says("Travou.", json!([{"do": "found"}]))]);
    let ran = desk
        .command(json!({"cmd": "duo_routine", "duo": "egeon",
                        "routine": "ve-se-algo-travou", "action": "run"}))
        .await;
    assert_eq!(ran["ok"], true, "{ran}");
    let duo = desk
        .seen(|d| d["routines"][0]["history"][0]["result"] == "found")
        .await;
    let said = duo["lines"].as_array().unwrap().last().unwrap();
    assert_eq!(said["text"], "Travou.");
    assert_eq!(said["card"]["kind"], "routine");
    let last = desk.h.runner.ran.lock().unwrap().last().cloned().unwrap();
    let read = last.input.unwrap();
    assert!(read.contains("- Chat rápido (app)."), "{read}");
    // Fora do ar ou recusada, o motivo chega a quem pediu.
    let empty = desk
        .command(json!({"cmd": "duo_routine_save", "duo": "egeon", "form": {
            "request": "", "when": {"kind": "daily", "at": "08:00"},
            "looks_at": ["workbenches"], "on_find": "tell"}}))
        .await;
    assert_eq!(empty["error"], "diga o que ela faz");
    desk.h.stop().await.unwrap();
}

// ── Fechar, ir para a main e as outras bancadas ────────────────────────────

impl Desk {
    /// A `main` mora num servidor, e a pasta do projeto está em outra branch.
    fn serve(&self) -> PathBuf {
        let server = self.repo.with_file_name("servidor");
        let to = server.to_string_lossy().into_owned();
        git_in(&self.repo, &["clone", "-q", "--bare", ".", &to]);
        git_in(&self.repo, &["remote", "add", "origin", &to]);
        git_in(&self.repo, &["fetch", "-q", "origin"]);
        git_in(&self.repo, &["remote", "set-head", "origin", "main"]);
        git_in(&self.repo, &["checkout", "-q", "-b", "feature/sua"]);
        server
    }

    /// Uma bancada sua no projeto, com um agente, e o CLI dele na máquina.
    async fn yours(&mut self, name: &str) -> String {
        let bin = crate::commons::paths::Paths::new(self.h._home.0.join("data")).cli_dir();
        std::fs::create_dir_all(&bin).unwrap();
        std::fs::write(bin.join("claude"), "").unwrap();
        let path = self.repo.to_string_lossy().into_owned();
        let made = self
            .command(json!({"cmd": "create_workbench", "path": path, "name": name}))
            .await;
        assert_eq!(made["ok"], true, "{made}");
        let two = |v: &Value| v.as_array().is_some_and(|l| l.len() == 2);
        let saved = saved_eventually(&self.h, two).await;
        let bench = saved[1]["id"].as_str().unwrap().to_owned();
        let made = self
            .command(
                json!({"cmd": "create_node", "workbench": bench, "type": "agent",
                            "agent": "claude"}),
            )
            .await;
        assert_eq!(made["ok"], true, "{made}");
        self.boots(&format!("{name}/claude")).await;
        bench
    }

    async fn says(&mut self, text: &str, answers: &[String]) {
        self.answers(answers);
        let said = self
            .command(json!({"cmd": "duo_say", "duo": "egeon", "text": text}))
            .await;
        assert_eq!(said["ok"], true, "{said}");
    }

    async fn last_line(&mut self, wanted: &str) -> Value {
        let has = |d: &Value| {
            let last = d["lines"].as_array().and_then(|l| l.last());
            last.is_some_and(|l| l["text"].as_str().is_some_and(|t| t.contains(wanted)))
        };
        self.seen(has).await["lines"]
            .as_array()
            .unwrap()
            .last()
            .unwrap()
            .clone()
    }

    /// O que o modelo leu na última vez que foi chamado.
    fn read_last(&self) -> String {
        let last = self.h.runner.ran.lock().unwrap().last().cloned().unwrap();
        last.input.unwrap()
    }
}

/// D50: concluída fora da principal, o que ela fez abre mesmo com a bancada
/// removida, e o merge só vem se você pedir.
#[tokio::test]
async fn a_que_nao_vai_para_a_principal_guarda_o_que_fez_na_branch() {
    let mut desk = Desk::start().await;
    let folder = desk.working().await;
    desk.hook("maestro", "prompt").await;
    desk.speak_as("maestro").await;
    std::fs::write(folder.join("plano.md"), "# Plano\n").unwrap();
    git_in(&folder, &["add", "plano.md"]);
    git_in(&folder, &["commit", "-qm", "plano"]);
    // A principal andou, e não importa: ela não vai para lá.
    std::fs::write(desk.repo.join("outro.rs"), "x\n").unwrap();
    git_in(&desk.repo, &["add", "outro.rs"]);
    git_in(&desk.repo, &["commit", "-qm", "outro"]);
    for item in [1, 2] {
        desk.egeon(&format!("/duo?do=done&item={item}"), "ler")
            .await;
    }
    let apart = json!([{"do": "skip_merge", "task": "Chat rápido"}]);
    desk.says("Não precisa ir para a main", &[says("Certo.", apart)])
        .await;
    desk.seen(|d| d["tasks"][0]["apart"] == true).await;
    let shown = "/duo?do=deliver&show=plano.md";
    desk.egeon(shown, "O plano está em plano.md").await;
    desk.hook("maestro", "stop").await;
    desk.boots("revisora").await;
    desk.typed("revisora", "não vai para a principal").await;
    desk.hook("revisora", "prompt").await;
    desk.answers(&[says("", json!([{"do": "accept"}]))]);
    desk.speak_as("revisora").await;
    desk.egeon("/duo?do=review", "1 ok li\n2 ok li").await;
    let task = desk.task("done").await;
    assert_eq!(task["result"]["web"], false, "{task}");
    assert_eq!(desk.badge().await, 0, "não espera você");
    assert!(folder.join("plano.md").exists(), "a bancada fica");
    let duo = desk.seen(|_| true).await;
    assert!(!duo["lines"].to_string().contains("\"delivery\""), "{duo}");

    let bench = task["workbench"].clone();
    let gone = json!({"cmd": "remove_workbench", "workbench": bench, "worktrees": true});
    let gone = desk.command(gone).await;
    assert_eq!(gone["ok"], true, "{gone}");
    for _ in 0..100 {
        if !folder.exists() {
            break;
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    assert!(!folder.exists(), "a worktree saiu do disco");

    let show = json!({"cmd": "duo_show", "duo": "egeon", "task": "chat-rapido"});
    assert_eq!(desk.command(show.clone()).await["ok"], true);
    let back = desk.seen(|d| d["showing"]["state"] == "open").await;
    assert_ne!(back["tasks"][0]["workbench"], bench);
    assert_eq!(back["tasks"][0]["state"], "done");
    assert!(folder.join("plano.md").exists(), "o plano voltou da branch");

    let bring = json!([{"do": "bring_merge", "task": "Chat rápido"}]);
    desk.says("Leva para a main", &[says("Certo.", bring)])
        .await;
    let ready = desk.task("ready").await;
    assert!(ready.get("apart").is_none(), "{ready}");
    assert!(
        !desk.repo.join("plano.md").exists(),
        "o merge é no seu clique"
    );
    desk.h.stop().await.unwrap();
}

/// D39 e D40: você diz que está bom, dá o sim, e a bancada leva até o servidor.
#[tokio::test]
async fn esta_bom_fecha_e_so_conta_como_feito_quando_entra_na_main_do_servidor() {
    let mut desk = Desk::start().await;
    let server = desk.serve();
    let folder = desk.working().await;
    desk.hook("maestro", "prompt").await;
    std::fs::write(folder.join("indice.rs"), "novo\n").unwrap();
    git_in(&folder, &["add", "indice.rs"]);
    git_in(&folder, &["commit", "-qm", "indice"]);

    let done = says("Fechado.", json!([{"do": "done", "task": "Chat rápido"}]));
    desk.says("Está bom assim, pode fechar", &[done]).await;
    let task = desk.task("ready").await;
    assert_eq!((&task["done"], &task["total"]), (&json!(2), &json!(2)));
    assert_eq!(task["items"][0]["state"], "waived", "{task}");
    assert_eq!(task["base"], "main", "e não a branch em que a pasta está");
    // Quem ainda trabalhava parou.
    desk.typed("maestro", "\u{1b}").await;

    let yes = json!({"cmd": "duo_task", "duo": "egeon", "task": "chat-rapido",
                     "action": "merge"});
    assert_eq!(desk.command(yes).await["ok"], true);
    desk.task("landing").await;
    desk.typed("maestro", "para a main do servidor").await;
    assert_eq!(desk.badge().await, 0, "não espera você");
    desk.hook("maestro", "prompt").await;
    git_in(&folder, &["push", "-q", "origin", "HEAD:main"]);
    desk.hook("maestro", "stop").await;
    desk.task("merged").await;
    desk.last_line("está na main. Tarefa concluída.").await;
    git_in(&server, &["cat-file", "-e", "main:indice.rs"]);
    // A sua pasta continua como você a deixou.
    assert!(!desk.repo.join("indice.rs").exists());
    desk.h.stop().await.unwrap();
}

/// D37 e D38: uma bancada que é sua, do olhar de perto ao recado respondido.
#[tokio::test]
async fn ele_olha_muda_e_fala_com_uma_bancada_que_e_sua() {
    let mut desk = Desk::start().await;
    desk.born().await;
    let bench = desk.yours("Site").await;

    let look = says("", json!([{"do": "look", "bench": "Site"}]));
    let told = says("Está parada.", json!([{"do": "show", "benches": ["Site"]}]));
    desk.says("Como está o site?", &[look, told]).await;
    let line = desk.last_line("Está parada.").await;
    assert_eq!(line["card"]["benches"], json!([bench]));
    let read = desk.read_last();
    for part in ["### Site (bench", "main", "Agente claude"] {
        assert!(read.contains(part), "faltou {part:?} em {read}");
    }

    // O time e o nome, pela mesma porta do maestro da bancada.
    let team = says(
        "Pus um revisor.",
        json!([{"do": "agents", "bench": "Site",
                "agents": [{"name": "revisor", "cli": "claude", "model": "opus"}]}]),
    );
    desk.says("Põe um revisor em opus no site", &[team]).await;
    let has = |v: &Value| v[1]["nodes"].as_array().is_some_and(|n| n.len() == 2);
    let saved = saved_eventually(&desk.h, has).await;
    assert_eq!(saved[1]["nodes"][1]["id"], "revisor");
    assert_eq!(saved[1]["nodes"][1]["model"], "opus");

    let tell = says(
        "Perguntei a ele.",
        json!([{"do": "tell", "bench": "Site", "agent": "claude",
                "text": "Em que pé está o menu?"}]),
    );
    desk.says("Pergunta do menu", &[tell]).await;
    desk.typed("Site/claude", "Em que pé está o menu?").await;
    let sent = |d: &Value| d["errands"][0]["state"] == "waiting";
    desk.seen(sent).await;
    desk.hook("Site/claude", "prompt").await;
    desk.seen(|d| d["errands"][0]["state"] == "working").await;
    desk.answers(&[says("O menu está pronto.", json!([]))]);
    desk.hook("Site/claude", "stop").await;
    desk.last_line("O menu está pronto.").await;
    assert!(desk.read_last().contains("Em que pé está o menu?"));

    let rename = says(
        "Mudei.",
        json!([{"do": "rename_bench", "bench": "Site", "title": "Loja"}]),
    );
    desk.says("Chama de Loja", &[rename]).await;
    saved_eventually(&desk.h, |v| v[1]["name"] == "Loja").await;
    // Apagar, só com o seu clique.
    let remove = says("", json!([{"do": "remove_bench", "bench": "Loja"}]));
    desk.says("Apaga ela", &[remove]).await;
    let asks = |d: &Value| {
        let last = d["lines"].as_array().and_then(|l| l.last());
        last.is_some_and(|l| l["card"]["kind"] == "remove")
    };
    desk.seen(asks).await;
    let saved = saved_eventually(&desk.h, |v| v[1]["name"] == "Loja").await;
    assert_eq!(saved[1]["id"], bench);
    desk.h.stop().await.unwrap();
}

/// D34 a D36: deixada com ele, ela espera; o pedido chega ao agente que já
/// estava lá, e quem confere nasce na primeira entrega.
#[tokio::test]
async fn a_bancada_deixada_com_ele_recebe_o_pedido_direto_na_pasta() {
    let mut desk = Desk::start().await;
    desk.born().await;
    let bench = desk.yours("Site").await;
    let left = desk
        .command(json!({"cmd": "duo_adopt", "duo": "egeon", "workbench": bench}))
        .await;
    assert_eq!(left["ok"], true, "{left}");
    let task = desk.task("standby").await;
    assert_eq!(
        (&task["workbench"], &task["stays"]),
        (&json!(bench), &json!(true))
    );

    let ask = says(
        "Vou pedir a ela.",
        json!([{"do": "open_task", "bench": "Site", "title": "Rodapé",
                "project": "aaaa0001", "items": ["Aparece"]}]),
    );
    let approve = says("", json!([{"do": "approve_list"}]));
    desk.says("Faz o rodapé no site", &[ask, approve]).await;
    let task = |state: &'static str| {
        move |d: &Value| d["tasks"][0]["title"] == "Rodapé" && d["tasks"][0]["state"] == state
    };
    let duo = desk.seen(task("listing")).await;
    assert_eq!(duo["tasks"][0]["in_place"], true, "{duo}");
    desk.typed("Site/claude", "O usuário deixou esta bancada comigo")
        .await;
    desk.hook("Site/claude", "prompt").await;
    desk.speak_as("Site/claude").await;
    desk.egeon("/duo?do=items&none=true", "").await;
    desk.hook("Site/claude", "stop").await;
    desk.seen(task("working")).await;
    desk.typed("Site/claude", "não faça commit").await;
    desk.hook("Site/claude", "prompt").await;
    std::fs::write(desk.repo.join("rodape.rs"), "novo\n").unwrap();
    desk.speak_as("Site/claude").await;
    desk.egeon("/duo?do=done&item=1", "abrir a página").await;
    desk.egeon("/duo?do=deliver", "Rodapé novo").await;
    desk.hook("Site/claude", "stop").await;
    let duo = desk.seen(task("checking")).await;
    assert_eq!(duo["tasks"][0]["delivery"]["files"], 1, "{duo}");

    // Não havia quem conferisse: nasce agora, com o CLI de lá.
    let has = |v: &Value| v[1]["nodes"].as_array().is_some_and(|n| n.len() == 2);
    let saved = saved_eventually(&desk.h, has).await;
    let reviewer = saved[1]["nodes"][1]["id"].as_str().unwrap().to_owned();
    assert_eq!(saved[1]["nodes"][1]["agent"], "claude");
    let reviewer = format!("Site/{reviewer}");
    desk.boots(&reviewer).await;
    desk.typed(&reviewer, "Confira a entrega").await;
    desk.hook(&reviewer, "prompt").await;
    desk.answers(&[says("Pronto.", json!([{"do": "accept"}]))]);
    desk.speak_as(&reviewer).await;
    desk.egeon("/duo?do=review", "1 ok abri a página").await;
    desk.hook(&reviewer, "stop").await;
    let duo = desk.seen(task("ready")).await;

    let yes = json!({"cmd": "duo_task", "duo": "egeon", "task": duo["tasks"][0]["id"],
                     "action": "merge"});
    let merged = desk.command(yes).await;
    assert_eq!(merged["ok"], true, "{merged}");
    desk.seen(task("merged")).await;
    desk.typed("Site/claude", "Faça o commit nesta branch")
        .await;
    // Ela continua com ele, à espera do próximo.
    let duo = desk.seen(|_| true).await;
    assert_eq!(duo["tasks"][1]["state"], "standby", "{duo}");
    desk.h.stop().await.unwrap();
}

/// Você fala e ele responde `reply`; os avisos que saíram por isso.
async fn heard(desk: &mut Desk, reply: &str) -> Vec<Notice> {
    let before = desk.h.notifier.posted.lock().unwrap().len();
    desk.answers(&[says(reply, json!([]))]);
    let said = desk
        .command(json!({"cmd": "duo_say", "duo": "egeon", "text": "Oi"}))
        .await;
    assert_eq!(said["ok"], true, "{said}");
    desk.seen(|d| {
        let last = d["lines"].as_array().and_then(|l| l.last());
        last.is_some_and(|l| l["text"] == reply)
    })
    .await;
    desk.h.notifier.posted.lock().unwrap()[before..].to_vec()
}

#[tokio::test]
async fn a_fala_dele_avisa_menos_com_a_conversa_na_sua_frente() {
    let mut desk = Desk::start().await;
    desk.born().await;
    assert!(desk.h.notifier.posted.lock().unwrap().is_empty());

    // O app na frente, em outra tela.
    desk.command(json!({"cmd": "ui_focus", "app_active": true}))
        .await;
    let first = heard(&mut desk, "Terminei a **leitura**.").await;
    assert_eq!(first.len(), 1, "{first:?}");
    assert_eq!(first[0].title, "Egeon");
    assert_eq!(first[0].body, "Terminei a leitura.");
    assert_eq!(first[0].click, NoticeClick::Duo("egeon".into()));

    // Em segundo plano. O aviso novo não apaga o que você ainda não leu.
    desk.command(json!({"cmd": "ui_focus", "app_active": false}))
        .await;
    let second = heard(&mut desk, "Qual projeto?").await;
    assert_eq!(second.len(), 1, "{second:?}");
    assert_eq!(second[0].title, "Egeon precisa de você");
    assert_ne!(first[0].identifier, second[0].identifier);

    // Abrir a conversa tira os dois da central, e dali em diante ele não avisa.
    desk.command(json!({"cmd": "ui_duo", "duo": "egeon"})).await;
    let withdrawn = desk.h.notifier.withdrawn.lock().unwrap().clone();
    for old in [&first[0], &second[0]] {
        assert!(withdrawn.contains(&old.identifier), "{withdrawn:?}");
    }
    assert_eq!(heard(&mut desk, "Você está vendo.").await, []);

    // A conversa de outro Duo na frente não cala este.
    desk.command(json!({"cmd": "ui_duo", "duo": "outro"})).await;
    assert_eq!(heard(&mut desk, "Outro na frente.").await.len(), 1);
    desk.command(json!({"cmd": "ui_duo"})).await;
    assert_eq!(heard(&mut desk, "Nenhum na frente.").await.len(), 1);
    // A central toca o som dela: o de atenção cala.
    assert!(desk.h.notifier.sounds.lock().unwrap().is_empty());
    desk.h.stop().await.unwrap();
}

#[tokio::test]
async fn a_janela_que_cai_nao_deixa_a_conversa_como_lida() {
    let mut desk = Desk::start().await;
    desk.born().await;
    let mut other = desk.h.ui().await;
    other
        .send(json!({"id": 1, "cmd": "ui_duo", "duo": "egeon"}))
        .await;
    other.reply(1).await;
    assert_eq!(heard(&mut desk, "Lido.").await, []);
    drop(other);
    tokio::time::sleep(Duration::from_millis(200)).await;
    assert_eq!(heard(&mut desk, "Sem ninguém lendo.").await.len(), 1);
    desk.h.stop().await.unwrap();
}

#[tokio::test]
async fn o_clique_no_aviso_abre_a_conversa_dele() {
    let mut desk = Desk::start().await;
    desk.born().await;
    desk.command(json!({"cmd": "subscribe", "topic": "app"}))
        .await;
    let click = desk.h.notifier.clicks.lock().unwrap().clone().unwrap();
    click.send(NoticeClick::Duo("egeon".into())).await.unwrap();
    let first = desk.ui.until(|v| v["effect"].is_string()).await;
    assert_eq!(
        (&first["effect"], &first["duo"]),
        (&json!("open_duo"), &json!("egeon"))
    );
    desk.ui.until(|v| v["effect"] == "activate").await;

    // Dispensado: só a janela vem para a frente.
    desk.command(json!({"cmd": "duo_remove", "duo": "egeon"}))
        .await;
    click.send(NoticeClick::Duo("egeon".into())).await.unwrap();
    let next = desk.ui.until(|v| v["effect"].is_string()).await;
    assert_eq!(next["effect"], "activate");
    desk.h.stop().await.unwrap();
}

#[tokio::test]
async fn sem_central_so_o_que_espera_voce_toca_o_som_de_atencao() {
    let mut desk = Desk::start().await;
    desk.born().await;
    let denied = &desk.h.notifier.denied;
    denied.store(true, std::sync::atomic::Ordering::SeqCst);
    heard(&mut desk, "Terminei.").await;
    assert!(desk.h.notifier.sounds.lock().unwrap().is_empty());
    heard(&mut desk, "Qual projeto?").await;
    assert_eq!(desk.h.notifier.sounds.lock().unwrap().len(), 1);
    desk.h.stop().await.unwrap();
}
