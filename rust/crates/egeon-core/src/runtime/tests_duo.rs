//! O Duo do pedido ao merge, dentro do core inteiro: o modelo é o CLI falso, e
//! o teste faz o papel dos dois agentes da bancada. O git é de verdade.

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

    /// O terminal do nó, assim que ele sobe.
    async fn terminal(&self, node: &str) -> usize {
        let address = format!("Chat rápido/{node}");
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
            let path = format!("/activity?target=Chat%20r%C3%A1pido/{node}&event={event}");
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
        self.egeon("/duo?do=deliver", "O chat abre do índice").await;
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
    desk.deliver(&folder).await;

    // Quem escreveu não revisa.
    let own = desk.h.post("/duo?do=review", "1 ok x\n2 ok y").await;
    assert_eq!(own.0, 409, "{own:?}");
    desk.answers(&[says("Tudo certo.", json!([{"do": "accept"}]))]);
    desk.speak_as("revisora").await;
    desk.egeon("/duo?do=review", "1 ok abriu em 80 ms\n2 ok teste passou")
        .await;
    let task = desk.task("ready").await;
    assert_eq!((&task["done"], &task["total"]), (&json!(2), &json!(2)));
    // O ícone conta a tarefa que espera você, e não os dois agentes parados.
    desk.hook("revisora", "stop").await;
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

    // Nada disso tirou você da sua bancada, e a dele não está na sua frente.
    let saved = saved_eventually(&desk.h, |v| v.as_array().is_some_and(|l| l.len() == 2)).await;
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
    assert_eq!(second["ok"], false, "um por enquanto: {second}");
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
