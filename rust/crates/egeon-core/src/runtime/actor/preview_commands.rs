//! Dono: `files`. A rota `POST /preview` do `egeon preview` (decisão 100): o
//! agente abre a prévia ao lado, como o ⌥⌘-clique, com ele como quem abriu, e a
//! conversa da bancada ganha o aviso (decisão 152).
//!
//! Só olha o disco (`stat`, `canonicalize`) e responde na hora.

use std::path::Path;

use super::{Actor, HttpReply, Replier};
use crate::features::chat::notes::NoteKind;
use crate::features::files::preview::{PreviewError, tab_of};
use crate::features::workbench::model::ViewMode;
use crate::protocol::handler::RouteRequest;
use crate::protocol::route_replies::PreviewOpened;

impl Actor {
    pub(super) fn preview_route(&mut self, request: RouteRequest, reply: Replier) {
        let answer = match self.preview(&request) {
            Ok(tab) => HttpReply::ok(PreviewOpened { ok: true, tab }),
            Err(error) => HttpReply::err(error.status(), error.to_string()),
        };
        let _ = reply.send(answer);
    }

    fn preview(&mut self, request: &RouteRequest) -> Result<String, PreviewError> {
        let (bench_name, node) = request
            .origin
            .as_deref()
            .and_then(|address| address.split_once('/'))
            .ok_or(PreviewError::NoBench)?;
        let bench = self
            .org
            .state
            .workbenches
            .iter()
            .find(|b| b.name == bench_name && b.nodes.iter().any(|n| n.id == node))
            .map(|b| b.id.clone())
            .ok_or(PreviewError::NoBench)?;
        let root = self.files_root(&bench).ok_or(PreviewError::NoBench)?;
        let cwd = request.param("cwd").map(Path::new);
        let tab = tab_of(&root, cwd, &request.text())?;
        let left_editor = self.preview_leave_editor(&bench);
        let before = self.files_bench(&bench).and_then(|b| b.editor.clone());
        if !self.files_open_preview(&bench, &tab, node) {
            return Err(PreviewError::NoBench);
        }
        // `files_open_preview` só republica `workspaces` quando o layout muda; a
        // aba que já era a ativa não muda nada, e o modo novo ficaria parado.
        if self.files_bench(&bench).and_then(|b| b.editor.clone()) == before {
            if left_editor {
                self.publish_org();
            }
        } else {
            let note = NoteKind::Preview {
                node: node.to_owned(),
                tab: tab.clone(),
            };
            self.chat_note(&bench, note);
        }
        Ok(tab)
    }

    /// A prévia é a janela ao lado, fora do editor: a bancada que estava com o
    /// editor em tela inteira volta ao canvas, para quem entrar nela cair no
    /// split. Na bancada ativa a UI já faz isso; aqui vale para as outras. O
    /// core não guarda o modo anterior ao editor, então é sempre o canvas.
    fn preview_leave_editor(&mut self, bench: &str) -> bool {
        let Some(config) = self
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|b| b.id == bench)
        else {
            return false;
        };
        if config.view_mode() != ViewMode::Files {
            return false;
        }
        config.view = Some(ViewMode::Canvas);
        true
    }
}

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};

    use super::super::processes_commands::support::{Rig, Ui, drain, request, send, ui};
    use crate::commons::ids::WorkbenchId;
    use crate::features::files::model::{EditorGroup, EditorLayout, EditorPane};
    use crate::features::node::model::{NodeConfig, NodeKind};
    use crate::features::workbench::model::{ViewMode, WorkbenchConfig};
    use crate::protocol::files_fixtures::{ROUTE_ROOT, preview_routes};
    use crate::protocol::handler::wire;
    use crate::protocol::routes::FeatureRoute;

    /// A bancada "deck" com o agente "claude" e o terminal "sh", numa pasta
    /// de verdade com os arquivos das fixtures.
    fn rig_with_deck() -> (Rig, String, std::path::PathBuf) {
        let mut rig = Rig::new();
        let root = rig.dir.path().join("deck");
        for (path, text) in [
            ("docs/plano.md", "# Plano\n"),
            ("site/index.html", "<h1>oi</h1>\n"),
            ("src/main.rs", "fn main() {}\n"),
        ] {
            let file = root.join(path);
            std::fs::create_dir_all(file.parent().unwrap()).unwrap();
            std::fs::write(file, text).unwrap();
        }
        std::fs::write(rig.dir.path().join("fora.md"), "fora\n").unwrap();
        let nodes = vec![
            NodeConfig::new(NodeKind::Agent, "claude"),
            NodeConfig::new(NodeKind::Shell, "sh"),
        ];
        let bench = WorkbenchConfig::new("deck", root.to_string_lossy(), nodes);
        let id = bench.id.clone();
        rig.actor.org.state.workbenches.push(bench);
        (rig, id, root)
    }

    async fn preview(
        rig: &mut Rig,
        origin: Option<&str>,
        cwd: &std::path::Path,
        body: &str,
    ) -> (u16, Value) {
        let target = format!("/preview?cwd={}", cwd.display());
        let mut req = request("POST", &target, origin);
        req.body = body.as_bytes().to_vec();
        let reply = rig.call(FeatureRoute::Preview, req).await;
        (reply.status, reply.json)
    }

    fn layout(rig: &Rig, id: &str) -> EditorLayout {
        let bench = rig.actor.org.state.workbenches.iter().find(|b| b.id == id);
        bench.and_then(|b| b.editor.clone()).unwrap_or_default()
    }

    /// Cada exemplo das fixtures, contra a rota de verdade: a UI e os guias
    /// leem as fixtures.
    #[tokio::test]
    async fn as_respostas_sao_as_das_fixtures() {
        let (mut rig, _, root) = rig_with_deck();
        for example in preview_routes() {
            let cwd = root.join(example.cwd);
            let (status, mut body) = preview(&mut rig, example.origin, &cwd, example.body).await;
            if let Some(error) = body["error"].as_str() {
                body["error"] = json!(error.replace(&*root.to_string_lossy(), ROUTE_ROOT));
            }
            assert_eq!(
                (status, &body),
                (example.status, &example.reply),
                "{}",
                example.name
            );
        }
    }

    #[tokio::test]
    async fn abre_na_janela_de_previa_sem_tocar_no_editor() {
        let (mut rig, id, root) = rig_with_deck();
        // O editor que a pessoa deixou aberto, com uma prévia dela dentro.
        let editor = vec![EditorGroup {
            tabs: vec!["src/main.rs".into(), "preview:site/index.html".into()],
            active: Some("src/main.rs".into()),
        }];
        let bench = rig
            .actor
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|b| b.id == id);
        bench.unwrap().editor = Some(EditorLayout {
            groups: editor.clone(),
            ..EditorLayout::default()
        });

        let (status, body) = preview(
            &mut rig,
            Some("deck/claude"),
            &root.join("docs"),
            "plano.md",
        )
        .await;
        assert_eq!(
            (status, &body["tab"]),
            (200, &json!("preview:docs/plano.md"))
        );
        let opened = layout(&rig, &id);
        assert!(!opened.side, "a prévia não abre o painel Arquivos");
        assert_eq!(opened.pane, EditorPane::Preview);
        assert_eq!(opened.preview.tabs, ["preview:docs/plano.md"]);
        assert_eq!(
            opened.preview.active.as_deref(),
            Some("preview:docs/plano.md")
        );
        assert_eq!(opened.opened_by["preview:docs/plano.md"], "claude");
        assert_eq!(opened.groups, editor);

        // A aba de texto, a URL do servidor de dev e a prévia que já está no
        // editor: todas entram na janela, pelo outro nó.
        preview(&mut rig, Some("deck/sh"), &root, "src/main.rs").await;
        let url = "http://localhost:5173/";
        let (status, body) = preview(&mut rig, Some("deck/sh"), &root, url).await;
        assert_eq!((status, &body["tab"]), (200, &json!(url)));
        preview(&mut rig, Some("deck/sh"), &root, "site/index.html").await;
        let opened = layout(&rig, &id);
        assert_eq!(
            opened.preview.tabs,
            [
                "preview:docs/plano.md",
                "src/main.rs",
                url,
                "preview:site/index.html"
            ]
        );
        assert_eq!(
            opened.preview.active.as_deref(),
            Some("preview:site/index.html")
        );
        assert_eq!(opened.opened_by["src/main.rs"], "sh");
        assert_eq!(opened.opened_by[url], "sh");
        assert_eq!(opened.groups, editor);

        // A aba que já está na janela só volta a ser a ativa, sem repetir, e
        // a janela volta a ser o que o painel mostra.
        let bench = rig
            .actor
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|b| b.id == id);
        if let Some(layout) = bench.and_then(|b| b.editor.as_mut()) {
            layout.pane = EditorPane::Editor;
        }
        let absolute = root.join("docs/plano.md");
        let (status, _) = preview(
            &mut rig,
            Some("deck/claude"),
            &root.join("src"),
            &absolute.to_string_lossy(),
        )
        .await;
        assert_eq!(status, 200);
        let opened = layout(&rig, &id);
        assert_eq!(opened.preview.tabs.len(), 4);
        assert_eq!(
            opened.preview.active.as_deref(),
            Some("preview:docs/plano.md")
        );
        assert_eq!(opened.pane, EditorPane::Preview);
        assert_eq!(opened.groups, editor);
    }

    /// A bancada com o editor em tela inteira volta ao canvas, e só ela: quem
    /// entrar nela cai no split com a prévia à direita.
    #[tokio::test]
    async fn tira_do_editor_em_tela_inteira_a_bancada_da_previa() {
        let (mut rig, id, root) = rig_with_deck();
        let mut other = WorkbenchConfig::new("outra", root.to_string_lossy(), vec![]);
        other.view = Some(ViewMode::Files);
        let other_id = other.id.clone();
        rig.actor.org.state.workbenches.push(other);
        let view_of = |rig: &Rig, id: &str| {
            let bench = rig.actor.org.state.workbenches.iter().find(|b| b.id == id);
            bench.map(|b| b.view_mode())
        };
        let set_files = |rig: &mut Rig| {
            let bench = rig
                .actor
                .org
                .state
                .workbenches
                .iter_mut()
                .find(|b| b.id == id);
            bench.unwrap().view = Some(ViewMode::Files);
        };
        let mut ui = ui(&mut rig).await;
        send(
            &mut rig,
            &ui,
            json!({"id": 1, "cmd": "subscribe", "topic": "workspaces"}),
        );
        set_files(&mut rig);
        drain(&mut ui);

        preview(&mut rig, Some("deck/claude"), &root, "docs/plano.md").await;
        assert_eq!(view_of(&rig, &id), Some(ViewMode::Canvas));
        assert_eq!(view_of(&rig, &other_id), Some(ViewMode::Files));
        assert!(published_view(&mut ui, &id, "canvas"));

        // A aba já era a ativa e o layout não muda: o modo novo sai assim mesmo.
        set_files(&mut rig);
        drain(&mut ui);
        preview(&mut rig, Some("deck/claude"), &root, "docs/plano.md").await;
        assert_eq!(view_of(&rig, &id), Some(ViewMode::Canvas));
        assert!(published_view(&mut ui, &id, "canvas"));

        // No chat, fica no chat.
        let bench = rig
            .actor
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|b| b.id == id);
        bench.unwrap().view = Some(ViewMode::Chat);
        preview(&mut rig, Some("deck/claude"), &root, "src/main.rs").await;
        assert_eq!(view_of(&rig, &id), Some(ViewMode::Chat));
    }

    /// Algum `workspaces` publicado traz a bancada `id` no modo `view`.
    fn published_view(ui: &mut Ui, id: &str, view: &str) -> bool {
        drain(ui).iter().any(|event| {
            event["topic"] == "workspaces"
                && find_bench(event, id).is_some_and(|b| b["view"] == view)
        })
    }

    fn find_bench<'a>(value: &'a Value, id: &str) -> Option<&'a Value> {
        match value {
            Value::Object(map)
                if map.get("id").is_some_and(|v| v == id) && map.contains_key("view") =>
            {
                Some(value)
            }
            Value::Object(map) => map.values().find_map(|v| find_bench(v, id)),
            Value::Array(items) => items.iter().find_map(|v| find_bench(v, id)),
            _ => None,
        }
    }

    /// A conversa da bancada conta cada vez que a janela mudou, e só elas: o
    /// agente que chama de novo com a mesma aba à vista não repete o aviso.
    #[tokio::test]
    async fn avisa_na_conversa_o_que_abriu() {
        let (mut rig, id, root) = rig_with_deck();
        let bench = WorkbenchId::new(&id).unwrap();
        assert!(rig.actor.chat_subscribe(&bench, None));
        for (origin, target) in [
            ("deck/claude", "docs/plano.md"),
            ("deck/claude", "docs/plano.md"),
            ("deck/sh", "http://localhost:5173/"),
            ("deck/claude", "docs/nada.md"),
            ("deck/claude", "docs/plano.md"),
        ] {
            preview(&mut rig, Some(origin), &root, target).await;
        }
        let snapshot = rig
            .actor
            .chat_with(|rt, _| rt.snapshot(&id, None).map(|s| wire(&s)))
            .expect("conversa");
        let told: Vec<(&str, &str)> = snapshot["blocks"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|b| b["kind"] == "preview")
            .map(|b| (b["node"].as_str().unwrap(), b["tab"].as_str().unwrap()))
            .collect();
        assert_eq!(
            told,
            [
                ("claude", "preview:docs/plano.md"),
                ("sh", "http://localhost:5173/"),
                ("claude", "preview:docs/plano.md"),
            ]
        );
    }

    #[tokio::test]
    async fn o_caminho_e_relativo_a_pasta_de_quem_chama() {
        let (mut rig, _, root) = rig_with_deck();
        let (_, body) = preview(
            &mut rig,
            Some("deck/claude"),
            &root.join("src"),
            "../site/index.html",
        )
        .await;
        assert_eq!(body["tab"], "preview:site/index.html");
        let (_, body) = preview(
            &mut rig,
            Some("deck/claude"),
            &root.join("site"),
            "./index.html",
        )
        .await;
        assert_eq!(body["tab"], "preview:site/index.html");

        // A pasta do shell pelo caminho real (`/private/tmp` no macOS) casa
        // com a raiz gravada por outro caminho.
        let real = std::fs::canonicalize(&root).unwrap();
        let (status, body) = preview(
            &mut rig,
            Some("deck/claude"),
            &real.join("docs"),
            "plano.md",
        )
        .await;
        assert_eq!(
            (status, &body["tab"]),
            (200, &json!("preview:docs/plano.md"))
        );
    }

    #[tokio::test]
    async fn recusa_o_que_nao_abre_sem_mexer_no_layout() {
        let (mut rig, id, root) = rig_with_deck();
        let outside = rig.dir.path().join("fora.md");
        // O link dentro da raiz que aponta para fora conta como fora.
        #[cfg(unix)]
        std::os::unix::fs::symlink(&outside, root.join("link.md")).unwrap();
        #[cfg(not(unix))]
        std::fs::write(root.join("link.md"), "").unwrap();
        let link_status = if cfg!(unix) { 400 } else { 200 };
        for (origin, body, status) in [
            (Some("deck/claude"), "../fora.md", 400),
            (Some("deck/claude"), &*outside.to_string_lossy(), 400),
            (Some("deck/claude"), "link.md", link_status),
            (Some("deck/claude"), "docs", 400),
            (Some("deck/claude"), "docs/nada.md", 404),
            (Some("deck/claude"), "", 400),
            (Some("deck/claude"), "ftp://x/y", 400),
            (None, "docs/plano.md", 403),
            (Some("deck/fantasma"), "docs/plano.md", 403),
            (Some("outra/claude"), "docs/plano.md", 403),
        ] {
            if status == 200 {
                continue;
            }
            let (got, reply) = preview(&mut rig, origin, &root, body).await;
            assert_eq!(
                (got, &reply["ok"]),
                (status, &json!(false)),
                "{body}: {reply}"
            );
            assert!(reply["error"].as_str().is_some_and(|e| !e.is_empty()));
        }
        assert_eq!(layout(&rig, &id), EditorLayout::default());
    }
}
