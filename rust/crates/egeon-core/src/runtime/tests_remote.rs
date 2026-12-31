//! O acesso remoto pelo core inteiro: um celular de mentira, sobre um relay em
//! memória. O relay de verdade é ensaiado em `egeon-relay-client`.

use std::collections::VecDeque;
use std::io::Read;

use ed25519_dalek::SigningKey;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use super::*;
use crate::features::remote::model::{decode, encode};
use crate::features::remote::noise::{self, Cipher, PAIR, SESSION};
use crate::features::remote::web;
use crate::ports::relay::RelayLine;
use crate::runtime::fakes::FakeRelay;

const ADDRESS: &str = "wss://relay.teste";

struct Phone {
    line: RelayLine,
    seal: Cipher,
    open: Cipher,
    text: String,
    /// O que chegou das páginas, à parte da conversa.
    frames: VecDeque<Vec<u8>>,
}

struct Code {
    room: String,
    key: Vec<u8>,
    secret: Vec<u8>,
}

fn read_code(link: &str) -> Code {
    let field = |name: &str| {
        link.split(['?', '&'])
            .find_map(|part| part.strip_prefix(&format!("{name}=")))
            .unwrap()
            .to_owned()
    };
    Code {
        room: field("h"),
        key: decode(&field("k")).unwrap(),
        secret: decode(&field("s")).unwrap(),
    }
}

impl Phone {
    /// `None` quando o relay ou o computador recusam.
    async fn dial(relay: &FakeRelay, code: &Code, seed: u8, pairing: bool) -> Option<Self> {
        Self::dial_as(relay, code, seed, pairing, None).await
    }

    /// `unit` é o identificador fixo do celular; as chaves saem de `seed`.
    async fn dial_as(
        relay: &FakeRelay,
        code: &Code,
        seed: u8,
        pairing: bool,
        unit: Option<&str>,
    ) -> Option<Self> {
        let identity = SigningKey::from_bytes(&[seed; 32]);
        let device = encode(identity.verifying_key().as_bytes());
        let secret: [u8; 32] = code.secret.clone().try_into().unwrap();
        let mut line = relay.phone(&device, pairing.then_some(secret))?;

        let private = [seed + 100; 32];
        let prologue = noise::prologue(&code.room, &device);
        let name = if pairing { PAIR } else { SESSION };
        let builder = snow::Builder::new(name.parse().unwrap())
            .local_private_key(&private)
            .unwrap()
            .remote_public_key(&code.key)
            .unwrap()
            .prologue(&prologue)
            .unwrap();
        let builder = if pairing {
            builder.psk(2, &secret).unwrap()
        } else {
            builder
        };
        let mut handshake = builder.build_initiator().unwrap();
        let mut buffer = vec![0u8; 1024];
        let size = handshake.write_message(&[], &mut buffer).unwrap();
        let first = buffer[..size].to_vec();
        line.sender.send(first).await.ok()?;
        let answer = line.receiver.next().await?;
        handshake.read_message(&answer, &mut buffer).ok()?;
        let (seal, open) = noise::split(handshake).unwrap();
        let mut phone = Self {
            line,
            seal,
            open,
            text: String::new(),
            frames: VecDeque::new(),
        };
        phone
            .raw(&json!({"version": 1, "name": "iPhone", "unit": unit}).to_string())
            .await;
        let hello = phone.message().await?;
        assert!(hello.contains("Mesa de teste"), "{hello}");
        Some(phone)
    }

    async fn raw(&mut self, text: &str) {
        self.bytes(text.as_bytes()).await;
    }

    async fn bytes(&mut self, plain: &[u8]) {
        let sealed = self.seal.seal(plain).unwrap();
        let _ = self.line.sender.send(sealed).await;
    }

    async fn plain(&mut self) -> Option<Vec<u8>> {
        let next = tokio::time::timeout(Duration::from_secs(5), self.line.receiver.next());
        let sealed = next.await.expect("nada chegou no celular")?;
        Some(self.open.open(&sealed).unwrap())
    }

    async fn message(&mut self) -> Option<String> {
        loop {
            let plain = self.plain().await?;
            if plain[0] != web::MARK {
                return Some(String::from_utf8(plain).unwrap());
            }
            self.frames.push_back(plain);
        }
    }

    /// O próximo quadro do fluxo `id`: o tipo e o corpo.
    async fn frame(&mut self, id: u32) -> (u8, Vec<u8>) {
        loop {
            let mine = |f: &Vec<u8>| f[2..6] == id.to_be_bytes();
            if let Some(at) = self.frames.iter().position(mine) {
                let frame = self.frames.remove(at).unwrap();
                return (frame[1], frame[6..].to_vec());
            }
            let plain = self.plain().await.expect("a conexão acabou");
            if plain[0] == web::MARK {
                self.frames.push_back(plain);
            } else {
                self.text.push_str(&String::from_utf8(plain).unwrap());
            }
        }
    }

    /// Abre o fluxo `id` para `port`: conectou?
    async fn reach(&mut self, id: u32, port: u16) -> bool {
        self.bytes(&web::frame(web::OPEN, id, &port.to_be_bytes()))
            .await;
        let (kind, body) = self.frame(id).await;
        assert_eq!(kind, web::OPENED);
        body == [0]
    }

    async fn look(&mut self, id: u64, tab: &str) -> Value {
        self.send(json!({"id": id, "cmd": "preview_web", "workbench": "1a2b3c4d", "tab": tab}))
            .await;
        self.until(|v| v["re"] == id).await.unwrap()
    }

    async fn send(&mut self, value: Value) {
        self.raw(&format!("{value}\n")).await;
    }

    /// A próxima linha que `wanted` aceita; `None` quando a conexão acaba.
    async fn until(&mut self, wanted: impl Fn(&Value) -> bool) -> Option<Value> {
        loop {
            while let Some(end) = self.text.find('\n') {
                let line: String = self.text.drain(..=end).collect();
                if let Ok(value) = serde_json::from_str::<Value>(&line)
                    && wanted(&value)
                {
                    return Some(value);
                }
            }
            let more = self.message().await?;
            self.text.push_str(&more);
        }
    }
}

struct Rig {
    h: Harness,
    ui: Ui,
    code: Code,
}

impl Rig {
    /// O core ligado a um relay, com um código na tela.
    async fn start() -> Self {
        let dir = TempHome::new();
        let h = Harness::start_with_files(&two_benches(&dir.0)).await;
        let mut ui = h.ui().await;
        ui.send(json!({"id": 1, "cmd": "subscribe", "topic": "remote"}))
            .await;
        ui.send(json!({"id": 2, "cmd": "remote_test", "relay": ADDRESS}))
            .await;
        assert_eq!(ui.reply(2).await["ok"], true);
        ui.send(json!({"id": 3, "cmd": "remote_set", "enabled": true, "relay": ADDRESS}))
            .await;
        ui.until(|v| v["link"] == "online").await;
        let code = show_code(&mut ui).await;
        Self { h, ui, code }
    }

    async fn dial(&self, seed: u8, pairing: bool) -> Option<Phone> {
        Phone::dial(&self.h.relay, &self.code, seed, pairing).await
    }

    async fn answer(&mut self, accept: bool) {
        self.ui.until(|v| v["pairing"]["asking"] == "iPhone").await;
        self.ui
            .send(json!({"id": 5, "cmd": "remote_confirm", "accept": accept}))
            .await;
    }

    async fn paired(&mut self, seed: u8) {
        let mut phone = self.dial(seed, true).await.unwrap();
        self.answer(true).await;
        assert_eq!(phone.message().await.unwrap(), "\"paired\"");
    }
}

async fn show_code(ui: &mut Ui) -> Code {
    ui.send(json!({"id": 4, "cmd": "remote_pair", "on": true}))
        .await;
    let shown = ui.until(|v| v["pairing"]["link"].is_string()).await;
    assert!(shown["pairing"]["qr"].as_array().unwrap().len() > 20);
    read_code(shown["pairing"]["link"].as_str().unwrap())
}

#[tokio::test]
async fn pareia_ve_as_bancadas_e_nao_vira_a_janela() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let mut phone = rig.dial(1, false).await.unwrap();
    phone
        .send(json!({"id": 1, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    let tree = phone.until(|v| v["topic"] == "workspaces").await.unwrap();
    assert!(tree.to_string().contains("1a2b3c4d"));
    for internal in ["remote", "app"] {
        phone
            .send(json!({"id": 2, "cmd": "subscribe", "topic": internal}))
            .await;
        assert_eq!(phone.until(|v| v["re"] == 2).await.unwrap()["ok"], false);
    }
    rig.ui.until(|v| v["devices"][0]["online"] == true).await;

    let settings = std::fs::read_to_string(rig.h._home.0.join("data").join("remote.json")).unwrap();
    assert!(settings.contains("iPhone") && !settings.contains("sign"));
}

/// O × da prévia no celular (decisão 152): fecha a aba na janela, sem poder
/// mandar o layout inteiro, que é dela.
#[tokio::test]
async fn fecha_uma_aba_da_previa_e_nao_mexe_no_layout() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let bench = "1a2b3c4d";
    let layout = |tabs: &[&str]| {
        json!({"side": true, "groups": [{"tabs": ["a.md"], "active": "a.md"}],
               "pane": "preview", "preview": {"tabs": tabs, "active": tabs[0]}})
    };
    rig.ui
        .send(json!({"id": 20, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    rig.ui
        .send(json!({"id": 21, "cmd": "files_layout", "workbench": bench,
                     "layout": layout(&["b.md", "a.md"])}))
        .await;
    assert_eq!(rig.ui.until(|v| v["re"] == 21).await["ok"], true);

    let mut phone = rig.dial(1, false).await.unwrap();
    phone
        .send(json!({"id": 1, "cmd": "files_layout", "workbench": bench,
                     "layout": layout(&["c.md"])}))
        .await;
    assert_eq!(phone.until(|v| v["re"] == 1).await.unwrap()["ok"], false);
    phone
        .send(json!({"id": 2, "cmd": "preview_close", "workbench": bench, "tab": "b.md"}))
        .await;
    assert_eq!(phone.until(|v| v["re"] == 2).await.unwrap()["ok"], true);

    let told = rig
        .ui
        .until(|v| {
            v["topic"] == "workspaces"
                && v["workbenches"][0]["editor"]["preview"]["active"] != "b.md"
        })
        .await;
    let editor = &told["workbenches"][0]["editor"];
    assert_eq!(
        editor["preview"],
        json!({"tabs": ["a.md"], "active": "a.md"})
    );
    assert_eq!(editor["groups"][0]["tabs"], json!(["a.md"]));
    assert_eq!(editor["side"], true);
}

/// Um servidor de desenvolvimento que responde `answer` ao que chega e deixa a
/// conexão aberta.
async fn dev_server(answer: Vec<u8>) -> u16 {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    tokio::spawn(async move {
        while let Ok((mut stream, _)) = listener.accept().await {
            let answer = answer.clone();
            tokio::spawn(async move {
                let mut asked = [0u8; 1024];
                while let Ok(1..) = stream.read(&mut asked).await {
                    if stream.write_all(&answer).await.is_err() {
                        return;
                    }
                }
            });
        }
    });
    port
}

/// A página do computador no celular (decisão 165): com ela à vista ele alcança
/// as portas que ela chama, cada uma no registro; fechada, nenhuma.
#[tokio::test]
async fn a_pagina_a_vista_alcanca_as_portas_e_so_enquanto_aberta() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let mut phone = rig.dial(1, false).await.unwrap();
    let text = "vitrine ".repeat(1000);
    let site = dev_server(text.clone().into_bytes()).await;
    let api = dev_server(b"[1,2]".to_vec()).await;

    assert!(!phone.reach(1, site).await, "sem página, nenhuma porta");
    let url = format!("http://localhost:{site}/");
    let opened = phone.look(10, &url).await;
    assert_eq!((&opened["ok"], &opened["url"]), (&json!(true), &json!(url)));

    assert!(phone.reach(2, site).await);
    phone
        .bytes(&web::frame(web::DATA, 2, b"GET / HTTP/1.1\r\n\r\n"))
        .await;
    let mut got = Vec::new();
    while got.len() < text.len() {
        match phone.frame(2).await {
            (web::PACKED, body) => {
                assert!(body.len() * 4 < text.len(), "texto vai comprimido");
                flate2::read::DeflateDecoder::new(&body[..])
                    .read_to_end(&mut got)
                    .unwrap();
            }
            (web::DATA, body) => got.extend(body),
            (web::CREDIT, body) => assert_eq!(body, 18u32.to_be_bytes()),
            (kind, _) => panic!("quadro {kind}"),
        }
    }
    assert_eq!(String::from_utf8(got).unwrap(), text);
    assert!(phone.reach(3, api).await, "a API em outra porta");
    assert!(phone.reach(4, site).await);
    // Porta em que ninguém atende.
    let gone = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let nobody = gone.local_addr().unwrap().port();
    drop(gone);
    assert!(!phone.reach(5, nobody).await);

    phone
        .send(json!({"id": 11, "cmd": "preview_web_close"}))
        .await;
    for id in [2, 3, 4] {
        while phone.frame(id).await.0 != web::CLOSE {}
    }
    assert!(!phone.reach(6, site).await, "fechada, nenhuma porta");

    let log = std::fs::read_to_string(rig.h._home.0.join("data").join("remote-log.jsonl")).unwrap();
    let ports: Vec<String> = log
        .lines()
        .map(|line| serde_json::from_str::<Value>(line).unwrap())
        .filter(|line| line["cmd"] == "preview_web")
        .filter_map(|line| {
            line["target"]
                .as_str()?
                .strip_prefix("localhost:")
                .map(str::to_owned)
        })
        .collect();
    assert_eq!(ports, [site, api, nobody].map(|p| p.to_string()));
}

/// O servidor de arquivos do Egeon só se alcança pela página que ele serve, e a
/// conexão nova não herda a página da antiga.
#[tokio::test]
async fn a_pagina_nao_alcanca_o_egeon_nem_sobrevive_a_conexao() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let mut phone = rig.dial(1, false).await.unwrap();
    rig.ui
        .send(json!({"id": 30, "cmd": "subscribe", "topic": "workspaces"}))
        .await;
    let tree = rig.ui.until(|v| v["topic"] == "workspaces").await;
    let root = tree["workbenches"][0]["path"].as_str().unwrap().to_owned();
    std::fs::create_dir_all(&root).unwrap();
    let page = std::path::Path::new(&root).join("index.html");
    std::fs::write(&page, "<h1>oi</h1>").unwrap();

    let served = phone.look(10, "preview:index.html").await;
    let url = served["url"].as_str().unwrap_or_else(|| panic!("{served}"));
    let port: u16 = url.split([':', '/']).nth(4).unwrap().parse().unwrap();
    assert!(phone.reach(1, port).await);

    let site = dev_server(b"ok".to_vec()).await;
    phone.look(11, &format!("http://localhost:{site}/")).await;
    while phone.frame(1).await.0 != web::CLOSE {}
    assert!(
        !phone.reach(2, port).await,
        "outra página não chega ao Egeon"
    );
    assert!(phone.reach(3, site).await);
    for tab in ["preview:docs/plano.md", "preview:../fora.html", "ftp://x"] {
        assert_eq!(phone.look(12, tab).await["ok"], false, "{tab}");
    }

    drop(phone);
    rig.ui.until(|v| v["devices"][0]["online"] == false).await;
    let mut again = rig.dial(1, false).await.unwrap();
    assert!(!again.reach(1, site).await);
}

const UNIT: &str = "celular-0123456789";

impl Rig {
    async fn dial_unit(&self, seed: u8, pairing: bool) -> Option<Phone> {
        Phone::dial_as(&self.h.relay, &self.code, seed, pairing, Some(UNIT)).await
    }

    async fn rename(&mut self, device: &Value, name: &str, shown: &str) {
        self.ui
            .send(json!({"id": 8, "cmd": "remote_rename", "device": device, "name": name}))
            .await;
        self.ui.until(|v| v["devices"][0]["name"] == shown).await;
    }
}

#[tokio::test]
async fn o_mesmo_celular_pareado_de_novo_troca_a_conexao_e_guarda_o_nome() {
    let mut rig = Rig::start().await;
    let mut phone = rig.dial_unit(1, true).await.unwrap();
    rig.answer(true).await;
    assert_eq!(phone.message().await.unwrap(), "\"paired\"");
    let shown = rig.ui.until(|v| v["devices"][0]["id"].is_string()).await;
    let first = shown["devices"][0]["id"].clone();
    rig.rename(&first, "  Meu iPhone ", "Meu iPhone").await;

    // Esqueceu o computador: chaves novas, o mesmo aparelho.
    rig.code = show_code(&mut rig.ui).await;
    let mut phone = rig.dial_unit(2, true).await.unwrap();
    let asked = rig.ui.until(|v| v["pairing"]["asking"].is_string()).await;
    assert_eq!(asked["pairing"]["replaces"], "Meu iPhone");
    rig.ui
        .send(json!({"id": 5, "cmd": "remote_confirm", "accept": true}))
        .await;
    assert_eq!(phone.message().await.unwrap(), "\"paired\"");
    let shown = rig
        .ui
        .until(|v| v["devices"].is_array() && v["pairing"].is_null())
        .await;
    assert_eq!(shown["devices"].as_array().unwrap().len(), 1, "{shown}");
    assert_ne!(shown["devices"][0]["id"], first);
    assert_eq!(shown["devices"][0]["name"], "Meu iPhone");
    assert!(rig.dial_unit(1, false).await.is_none(), "as chaves velhas");
    assert!(rig.dial_unit(2, false).await.is_some());

    let id = shown["devices"][0]["id"].clone();
    rig.rename(&id, " ", "iPhone").await;
}

#[tokio::test]
async fn quem_pareou_antes_do_identificador_o_conta_ao_conectar() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    rig.code = show_code(&mut rig.ui).await;
    rig.paired(2).await;
    let shown = rig
        .ui
        .until(|v| v["devices"].as_array().is_some_and(|d| d.len() == 2))
        .await;
    assert_eq!(
        shown["devices"][1]["name"], "iPhone",
        "sem identificador, são dois"
    );

    let _old = rig.dial_unit(1, false).await.unwrap();
    rig.ui.until(|v| v["devices"][0]["online"] == true).await;
    let _new = rig.dial_unit(2, false).await.unwrap();
    rig.ui
        .until(|v| v["devices"].as_array().is_some_and(|d| d.len() == 1))
        .await;
    assert!(rig.dial_unit(1, false).await.is_none());
}

#[tokio::test]
async fn o_codigo_vale_uma_vez_e_sem_aceite_nao_ha_acesso() {
    let mut rig = Rig::start().await;
    let mut phone = rig.dial(1, true).await.unwrap();
    rig.answer(false).await;
    assert!(phone.message().await.unwrap().contains("refused"));
    assert!(rig.dial(1, false).await.is_none());
    assert!(rig.dial(2, true).await.is_none());

    rig.code = show_code(&mut rig.ui).await;
    rig.code.secret = vec![9; 32];
    assert!(rig.dial(2, true).await.is_none());
}

#[tokio::test]
async fn revogar_derruba_e_nao_deixa_voltar() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let mut phone = rig.dial(1, false).await.unwrap();
    let shown = rig.ui.until(|v| v["devices"][0]["online"] == true).await;
    let device = shown["devices"][0]["id"].clone();
    rig.ui
        .send(json!({"id": 6, "cmd": "remote_revoke", "device": device}))
        .await;
    // O aviso é cortesia: o relay também derruba, e pode chegar antes.
    while let Some(line) = phone.until(|_| true).await {
        assert!(line["verdict"]["refused"].is_string());
    }
    assert!(rig.dial(1, false).await.is_none());
}

#[tokio::test]
async fn reenviar_depois_da_queda_nao_roda_de_novo_e_o_registro_diz_quem() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let create =
        |id: u64| json!({"id": id, "cmd": "create_workspace", "name": "do celular", "once": "k1"});
    let mut phone = rig.dial(1, false).await.unwrap();
    phone.send(create(1)).await;
    let first = phone.until(|v| v["re"] == 1).await.unwrap();
    drop(phone);
    let mut phone = rig.dial(1, false).await.unwrap();
    phone.send(create(7)).await;
    let again = phone.until(|v| v["re"] == 7).await.unwrap();
    assert_eq!(first["workspace"], again["workspace"]);

    let log = std::fs::read_to_string(rig.h._home.0.join("data").join("remote-log.jsonl")).unwrap();
    assert_eq!(log.matches("create_workspace").count(), 1, "{log}");
    assert!(
        log.contains("iPhone") && !log.contains("do celular"),
        "{log}"
    );
}

#[tokio::test]
async fn com_o_relay_reiniciado_volta_sem_parear() {
    let mut rig = Rig::start().await;
    rig.paired(1).await;
    let mut phone = rig.dial(1, false).await.unwrap();
    rig.h.relay.cut();
    assert!(phone.until(|_| false).await.is_none());
    let lost = rig.ui.until(|v| v["link"] == "reconnecting").await;
    assert!(lost["problem"].as_str().unwrap().contains("caiu"));
    rig.h.relay.back();
    rig.ui.until(|v| v["link"] == "online").await;
    assert!(rig.dial(1, false).await.is_some());
}

#[tokio::test]
async fn sem_a_chave_do_relay_para_de_tentar_ate_ela_chegar() {
    let mut rig = Rig::start().await;
    rig.h.relay.cut();
    rig.ui.until(|v| v["link"] == "reconnecting").await;
    rig.h.relay.close_with("abre");
    rig.h.relay.back();
    let refused = rig.ui.until(|v| v["link"] == "failed").await;
    assert!(refused["problem"].as_str().unwrap().contains("chave"));
    let knocks = rig.h.relay.knocks();
    // Mais que o dobro da primeira espera entre duas tentativas.
    tokio::time::sleep(std::time::Duration::from_millis(2500)).await;
    assert_eq!(rig.h.relay.knocks(), knocks);

    rig.ui
        .send(json!({"id": 9, "cmd": "remote_set", "access_key": " abre\n"}))
        .await;
    rig.ui.until(|v| v["link"] == "online").await;
}

#[test]
fn a_chave_do_codigo_e_a_do_computador() {
    let public = noise::public_of(&[5; 32]).unwrap();
    assert_eq!(decode(&encode(&public)).unwrap(), public);
}
