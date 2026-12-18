//! Dono: `files`. A rota `POST /preview` do `egeon preview` (decisão 100): o
//! agente abre a prévia ao lado, como o ⌥⌘-clique, com ele como quem abriu.
//!
//! Só olha o disco (`stat`, `canonicalize`) e responde na hora.

use std::path::Path;

use serde_json::json;

use super::{Actor, HttpReply, Replier};
use crate::features::files::preview::{PreviewError, tab_of};
use crate::protocol::handler::RouteRequest;

impl Actor {
    pub(super) fn preview_route(&mut self, request: RouteRequest, reply: Replier) {
        let answer = match self.preview(&request) {
            Ok(tab) => HttpReply::ok(json!({"ok": true, "tab": tab})),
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
        if !self.files_open_tab(&bench, &tab, node) {
            return Err(PreviewError::NoBench);
        }
        Ok(tab)
    }
}

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};

    use super::super::processes_commands::support::{Rig, request};
    use crate::features::files::model::{EditorGroup, EditorLayout};
    use crate::features::node::model::{NodeConfig, NodeKind};
    use crate::features::workbench::model::WorkbenchConfig;
    use crate::protocol::files_fixtures::{ROUTE_ROOT, preview_routes};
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
    async fn abre_ao_lado_ativa_e_guarda_quem_abriu() {
        let (mut rig, id, root) = rig_with_deck();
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
        assert!(opened.side);
        assert_eq!(opened.groups[0].tabs, ["preview:docs/plano.md"]);
        assert_eq!(
            opened.groups[0].active.as_deref(),
            Some("preview:docs/plano.md")
        );
        assert_eq!(opened.opened_by["preview:docs/plano.md"], "claude");

        // Outra aba e a URL do servidor de dev, pelo outro nó.
        preview(&mut rig, Some("deck/sh"), &root, "src/main.rs").await;
        let url = "http://localhost:5173/";
        let (status, body) = preview(&mut rig, Some("deck/sh"), &root, url).await;
        assert_eq!((status, &body["tab"]), (200, &json!(url)));
        let opened = layout(&rig, &id);
        assert_eq!(
            opened.groups[0].tabs,
            ["preview:docs/plano.md", "src/main.rs", url]
        );
        assert_eq!(opened.opened_by["src/main.rs"], "sh");
        assert_eq!(opened.opened_by[url], "sh");

        // A aba que já está aberta só volta a ser a ativa, sem repetir.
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
        assert_eq!(opened.groups[0].tabs.len(), 3);
        assert_eq!(
            opened.groups[0].active.as_deref(),
            Some("preview:docs/plano.md")
        );

        // Aberta no grupo que não está em foco: ativa lá, e o foco vai junto.
        let mut split = opened;
        split.groups.push(EditorGroup {
            tabs: vec!["src/lib.rs".into(), "preview:site/index.html".into()],
            active: Some("src/lib.rs".into()),
        });
        split.focused = 0;
        let bench = rig
            .actor
            .org
            .state
            .workbenches
            .iter_mut()
            .find(|b| b.id == id);
        bench.unwrap().editor = Some(split);
        let (status, _) = preview(&mut rig, Some("deck/claude"), &root, "site/index.html").await;
        assert_eq!(status, 200);
        let opened = layout(&rig, &id);
        assert_eq!(opened.focused, 1);
        assert_eq!(opened.groups[0].tabs.len(), 3);
        assert_eq!(
            opened.groups[1].tabs,
            ["src/lib.rs", "preview:site/index.html"]
        );
        assert_eq!(
            opened.groups[1].active.as_deref(),
            Some("preview:site/index.html")
        );
        assert_eq!(opened.opened_by["preview:site/index.html"], "claude");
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
