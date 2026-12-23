//! Dono: `chat-rs`. A confiança que a pasta do nó herda do repositório, gravada
//! antes de o Claude subir (ADR-071), e o diálogo respondido pela tela quando
//! a herança não bastou.

use std::path::PathBuf;
use std::time::Duration;

use super::{Actor, Msg};
use crate::commons::ids::NodeId;
use crate::features::agent::claude::trust_dialog::{self, TrustDialog, TrustKey};
use crate::features::agent::claude::trust_seeder::{self, GitCli};
use crate::protocol::screen::{Key, KeyPress, Mods, NamedKey};

const TRUST_RETRY: Duration = Duration::from_millis(1500);
const TRUST_RETRIES: u8 = 5;

impl Actor {
    /// Grava a herança e aceita as pastas de `--add-dir` em `extra` fora do
    /// laço do ator (o `git` é processo filho), e só então roda `then`, que sobe o terminal: o Claude lê o arquivo ao
    /// começar, então a gravação tem de vir antes. Se o job morrer, `then`
    /// roda assim mesmo: um terminal que pergunta de novo é melhor que um que
    /// não sobe.
    pub(super) fn seed_trust_then(
        &self,
        cwd: PathBuf,
        extra: Vec<PathBuf>,
        config_dir: Option<String>,
        then: impl FnOnce(&mut Actor) + Send + 'static,
    ) {
        let inbox = self.inbox.clone();
        let user_home = PathBuf::from(&self.org.home);
        tokio::spawn(async move {
            let seeded = tokio::task::spawn_blocking(move || {
                trust_seeder::prepare_for_launch(&cwd, config_dir.as_deref(), &user_home, &GitCli);
                trust_seeder::accept_extra_dirs(&extra, config_dir.as_deref(), &user_home);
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
        if next == TrustDialog::Idle {
            node.trust_retries = 0;
        }
        let Some(keys) = keys else {
            return;
        };
        let keys: Vec<u8> = keys
            .iter()
            .flat_map(|key| {
                let named = match key {
                    TrustKey::Up => NamedKey::Up,
                    TrustKey::Down => NamedKey::Down,
                    TrustKey::Enter => NamedKey::Enter,
                };
                node.screen.encode_key(&KeyPress {
                    key: Key::Named(named),
                    mods: Mods::default(),
                    text: None,
                })
            })
            .collect();
        let target = node.address.clone().unwrap_or_else(|| id.to_string());
        let generation = node.generation;
        match self.write_raw(id, &keys) {
            Ok(()) if next == TrustDialog::Answered => {
                crate::log!("confiança[claude]: diálogo aceito em {target}");
            }
            Ok(()) => {}
            Err(err) => crate::log!("confiança[claude]: resposta perdida em {target}: {err}"),
        }
        self.recheck_trust(id.clone(), generation);
    }

    /// A tecla que chega enquanto o Claude ainda monta a tela se perde: ele
    /// desenha o diálogo antes de ler o teclado, e sem saída nova a tela não
    /// é relida. Passado um instante, com o diálogo ainda aberto, responde de
    /// novo — poucas vezes, para não martelar um diálogo que não cede.
    fn recheck_trust(&self, id: crate::commons::ids::NodeId, generation: u64) {
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            tokio::time::sleep(TRUST_RETRY).await;
            let _ = inbox
                .send(Msg::Run(Box::new(move |actor: &mut Actor| {
                    actor.retry_trust(&id, generation);
                })))
                .await;
        });
    }

    pub(super) fn retry_trust(&mut self, id: &crate::commons::ids::NodeId, generation: u64) {
        let Some(node) = self.live(id, generation) else {
            return;
        };
        let pending = matches!(node.trust, Some(TrustDialog::Moved | TrustDialog::Answered));
        if !pending
            || node.trust_retries >= TRUST_RETRIES
            || trust_dialog::dialog_keys(&node.screen.rows_text()).is_none()
        {
            return;
        }
        node.trust_retries += 1;
        node.trust = Some(TrustDialog::Idle);
        self.answer_trust(id);
    }
}
