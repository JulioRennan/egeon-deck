//! Dono: `chat-rs`. A confiança que a pasta do nó herda do repositório, gravada
//! antes de o Claude subir (ADR-071), e o diálogo respondido pela tela quando
//! a herança não bastou.

use std::path::PathBuf;

use super::{Actor, Msg};
use crate::commons::ids::NodeId;
use crate::features::agent::claude::trust_dialog;
use crate::features::agent::claude::trust_seeder::{self, GitCli};

impl Actor {
    /// Grava a herança fora do laço do ator — o `git` é processo filho — e só
    /// então roda `then`, que sobe o terminal: o Claude lê o arquivo ao
    /// começar, então a gravação tem de vir antes. Se o job morrer, `then`
    /// roda assim mesmo: um terminal que pergunta de novo é melhor que um que
    /// não sobe.
    pub(super) fn seed_trust_then(
        &self,
        cwd: PathBuf,
        config_dir: Option<String>,
        then: impl FnOnce(&mut Actor) + Send + 'static,
    ) {
        let inbox = self.inbox.clone();
        let user_home = PathBuf::from(&self.org.home);
        tokio::spawn(async move {
            let seeded = tokio::task::spawn_blocking(move || {
                trust_seeder::prepare_for_launch(&cwd, config_dir.as_deref(), &user_home, &GitCli)
            })
            .await;
            if seeded.is_err() {
                crate::log!("confiança[claude]: a gravação não terminou");
            }
            let _ = inbox.send(Msg::Run(Box::new(then))).await;
        });
    }

    /// Lê a tela do agente Claude que acabou de mudar e, com o diálogo de
    /// confiança aberto, escolhe o "sim". Roda a cada pedaço de saída, mas só
    /// nos nós que rodam o `claude`.
    pub(super) fn answer_trust(&mut self, id: &NodeId) {
        let Some(node) = self.nodes.get_mut(id) else {
            return;
        };
        let Some(state) = node.trust else {
            return;
        };
        let rows = node.screen.rows_text();
        let (next, keys) = trust_dialog::step(state, &rows);
        node.trust = Some(next);
        let Some(keys) = keys else {
            return;
        };
        let target = node.address.clone().unwrap_or_else(|| id.to_string());
        match self.write_raw(id, &keys) {
            Ok(()) if next == trust_dialog::TrustDialog::Answered => {
                crate::log!("confiança[claude]: diálogo aceito em {target}");
            }
            Ok(()) => {}
            Err(err) => crate::log!("confiança[claude]: resposta perdida em {target}: {err}"),
        }
    }
}
