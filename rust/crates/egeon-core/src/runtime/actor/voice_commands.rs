//! O botão de voz do chat (`voice_hold` e `voice_release`): cada aperto vira
//! uma [`Session`] de `features::voice` no terminal, e um relógio rápido roda
//! só enquanto houver sessão — a repetição do Espaço não cabe no tique de
//! 250 ms, e o CLI zera a contagem passados ~120 ms.

use std::collections::BTreeMap;
use std::time::{Duration, SystemTime};

use tokio::sync::mpsc;
use tokio::task::JoinHandle;

use super::{Actor, ClientId, Msg};
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::voice::{self, Effect, Session, VoiceEvent, VoiceSetting, VoiceState};
use crate::protocol::chat::{VoiceNotice, VoiceTarget};
use crate::protocol::message::{CommandKind, Event, EventBody, Reply, Topic};

/// Metade da repetição: o Espaço sai no primeiro pulso depois do prazo, e
/// assim o intervalo real fica perto dos 40 ms, longe dos 120 ms.
const PULSE: Duration = Duration::from_millis(20);

#[derive(Default)]
pub(super) struct VoiceDesk {
    /// Por tela de terminal.
    sessions: BTreeMap<NodeId, Live>,
    pulse: Option<JoinHandle<()>>,
}

impl Drop for VoiceDesk {
    fn drop(&mut self) {
        if let Some(pulse) = self.pulse.take() {
            pulse.abort();
        }
    }
}

struct Live {
    workbench: WorkbenchId,
    node: String,
    address: String,
    /// Quem apertou: se a conexão cair segurando, o botão solta sozinho.
    client: ClientId,
    /// Do soltar: o eco vai para o chat privado do agente.
    private: bool,
    session: Session,
}

impl Actor {
    pub(super) fn voice_command(&mut self, client: ClientId, re: u64, kind: CommandKind) -> Reply {
        let now = SystemTime::now();
        match kind {
            CommandKind::VoiceHold(target) => match self.voice_hold(client, &target, now) {
                Ok(()) => Reply::ok(re),
                Err(error) => Reply::err(re, error),
            },
            CommandKind::VoiceRelease(target) => {
                self.voice_release(&target, now);
                Reply::ok(re)
            }
            _ => Reply::err(re, "comando de voz desconhecido"),
        }
    }

    fn voice_hold(
        &mut self,
        client: ClientId,
        target: &VoiceTarget,
        now: SystemTime,
    ) -> Result<(), String> {
        let (address, config) = self
            .config_of(&target.workbench, &target.to)
            .ok_or_else(|| format!("nó desconhecido '{}'", target.to))?;
        let profile = config
            .agent
            .as_ref()
            .and_then(|a| self.org.profiles.get(a))
            .cloned()
            .ok_or_else(|| "Só agente tem voz".to_owned())?;
        match profile.voice.as_deref() {
            Some(voice::HOLD_SPACE) => {}
            Some(other) => {
                return Err(format!(
                    "O app não sabe gravar a voz do {} ({other})",
                    profile.display_name
                ));
            }
            None => return Err(format!("O {} não tem voz", profile.display_name)),
        }
        let id = crate::runtime::org::screen_id(target.workbench.as_str(), target.to.as_str())
            .ok_or_else(|| format!("nó desconhecido '{}'", target.to))?;
        let alive = self
            .nodes
            .get(&id)
            .is_some_and(|n| n.session.is_some() && n.info.alive);
        if !alive {
            return Err("O terminal está parado".to_owned());
        }
        // Com o `[[ED:ask]]` escrito o prompt está livre e a voz responde, como o
        // chat; num diálogo o Espaço escolheria opção.
        let dialog = self
            .dispatch
            .coordination
            .dispatcher
            .target(&address)
            .is_some_and(|t| t.dialog_open());
        if dialog {
            return Err("Há um diálogo aberto no terminal: responda por ele".to_owned());
        }
        if let Some(live) = self.voice.sessions.get(&id) {
            return if live.session.held() {
                Ok(())
            } else {
                Err("Ainda transcrevendo o áudio anterior".to_owned())
            };
        }
        // Lido na hora, no ator: um arquivo pequeno, e assim o primeiro Espaço
        // sai no mesmo aperto.
        let setting = profile
            .settings_file(config.config.as_deref(), &self.config.default_cwd)
            .map_or(VoiceSetting::Off, |file| VoiceSetting::read(&file));
        let rows = self.voice_rows(&id).unwrap_or_default();
        let mut session = Session::new(&rows);
        let effects = session.settings(setting, now, &rows);
        if setting != VoiceSetting::Hold {
            crate::log!("voz[{address}]: voice mode {setting:?}, ligando com /voice hold");
        }
        self.dispatch
            .coordination
            .dispatcher
            .voice_busy(&address, true);
        self.voice.sessions.insert(
            id.clone(),
            Live {
                workbench: target.workbench.clone(),
                node: target.to.to_string(),
                address,
                client,
                private: false,
                session,
            },
        );
        self.voice_apply(&id, effects);
        self.voice_settle(&id);
        self.voice_pulse();
        Ok(())
    }

    fn voice_release(&mut self, target: &VoiceTarget, now: SystemTime) {
        let Some(id) =
            crate::runtime::org::screen_id(target.workbench.as_str(), target.to.as_str())
        else {
            return;
        };
        let Some(live) = self.voice.sessions.get_mut(&id) else {
            return;
        };
        live.private = target.private;
        let effects = live.session.release(now);
        self.voice_apply(&id, effects);
        self.voice_settle(&id);
    }

    /// A conexão do `/ui` caiu: o que ela segurava é solto, senão o Espaço
    /// seguiria até o teto.
    pub(super) fn voice_client_gone(&mut self, client: ClientId, now: SystemTime) {
        let held: Vec<NodeId> = self
            .voice
            .sessions
            .iter()
            .filter(|(_, l)| l.client == client && l.session.held())
            .map(|(id, _)| id.clone())
            .collect();
        for id in held {
            let effects = match self.voice.sessions.get_mut(&id) {
                Some(live) => live.session.release(now),
                None => continue,
            };
            self.voice_apply(&id, effects);
            self.voice_settle(&id);
        }
    }

    /// O pulso rápido: cada sessão olha a tela e o relógio.
    pub(super) fn voice_tick(&mut self, now: SystemTime) {
        let ids: Vec<NodeId> = self.voice.sessions.keys().cloned().collect();
        for id in ids {
            let Some(rows) = self.voice_rows(&id) else {
                if let Some(live) = self.voice.sessions.remove(&id) {
                    self.dispatch
                        .coordination
                        .dispatcher
                        .voice_busy(&live.address, false);
                    let event = VoiceEvent {
                        state: VoiceState::Error,
                        text: None,
                        message: Some("O terminal parou".to_owned()),
                    };
                    self.voice_publish(&live.workbench, &live.node, &event);
                }
                continue;
            };
            let probe = self
                .nodes
                .get_mut(&id)
                .map(|n| voice::screen::Probe::of(&n.screen.full_frame()));
            let effects = match self.voice.sessions.get_mut(&id) {
                // Um diálogo que o gancho marcou: Espaço e Enter escolheriam
                // opção nele.
                Some(live)
                    if self
                        .dispatch
                        .coordination
                        .dispatcher
                        .target(&live.address)
                        .is_some_and(|t| t.dialog_open()) =>
                {
                    live.session.abort(voice::session::DIALOG)
                }
                Some(live) => {
                    if let Some(probe) = probe {
                        live.session.observe(probe);
                    }
                    live.session.tick(now, &rows)
                }
                None => continue,
            };
            self.voice_apply(&id, effects);
            self.voice_settle(&id);
        }
        if self.voice.sessions.is_empty()
            && let Some(pulse) = self.voice.pulse.take()
        {
            pulse.abort();
        }
    }

    /// A tela do terminal, se ele ainda roda.
    fn voice_rows(&mut self, id: &NodeId) -> Option<Vec<String>> {
        let node = self.nodes.get_mut(id)?;
        if node.session.is_none() || !node.info.alive {
            return None;
        }
        Some(node.screen.rows_text())
    }

    fn voice_apply(&mut self, id: &NodeId, effects: Vec<Effect>) {
        for effect in effects {
            match effect {
                Effect::Write(bytes) => {
                    if let Err(error) = self.write(id, &bytes) {
                        crate::log!("voz[{id}]: escrita falhou — {error}");
                    }
                }
                Effect::Erase(max) => {
                    let typed = self
                        .nodes
                        .get_mut(id)
                        .map_or(0, |n| voice::screen::typed_spaces(&n.screen.full_frame()));
                    let count = max.min(typed) as usize;
                    if count > 0
                        && let Err(error) = self.write(id, &vec![0x7f; count])
                    {
                        crate::log!("voz[{id}]: escrita falhou — {error}");
                    }
                }
                Effect::Emit(event) => {
                    let Some(live) = self.voice.sessions.get(id) else {
                        continue;
                    };
                    let (workbench, node) = (live.workbench.clone(), live.node.clone());
                    let (address, private) = (live.address.clone(), live.private);
                    match (&event.state, &event.message) {
                        (VoiceState::Error, Some(message)) => {
                            crate::log!("voz[{address}]: {message}");
                        }
                        (VoiceState::Sent, _) => {
                            crate::log!("voz[{address}]: transcrito e enviado")
                        }
                        _ => {}
                    }
                    self.voice_publish(&workbench, &node, &event);
                    if let (VoiceState::Sent, Some(text)) = (&event.state, &event.text) {
                        self.chat_echo(workbench.as_str(), &node, text, private);
                        self.bench_prompted(&address, Some(text));
                    }
                }
            }
        }
    }

    /// A bancada mudou de nome no meio de um aperto: o fim da sessão desliga a
    /// espera da fila pelo endereço, e no velho não acharia o alvo.
    pub(super) fn voice_rename(&mut self, old: &str, new: &str) {
        for live in self.voice.sessions.values_mut() {
            if live.address == old {
                live.address = new.to_owned();
            }
        }
    }

    /// A sessão que acabou sai da mesa.
    fn voice_settle(&mut self, id: &NodeId) {
        if !self
            .voice
            .sessions
            .get(id)
            .is_some_and(|l| l.session.is_done())
        {
            return;
        }
        if let Some(live) = self.voice.sessions.remove(id) {
            self.dispatch
                .coordination
                .dispatcher
                .voice_busy(&live.address, false);
        }
    }

    /// `{"topic":"chat/<wb>","voice":{"node",…}}` a quem assina o chat da
    /// bancada: o botão é do composer, que já assina esse tópico.
    fn voice_publish(&mut self, workbench: &WorkbenchId, node: &str, event: &VoiceEvent) {
        let Ok(node) = NodeId::new(node) else {
            return;
        };
        let event = Event {
            topic: Topic::Chat(workbench.clone()),
            body: EventBody::Voice {
                voice: VoiceNotice {
                    node,
                    event: event.clone(),
                },
            },
        };
        self.publish(&event);
    }

    fn voice_pulse(&mut self) {
        if self.voice.pulse.is_some() {
            return;
        }
        let inbox = self.inbox.clone();
        self.voice.pulse = Some(tokio::spawn(async move {
            let mut every = tokio::time::interval(PULSE);
            every.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
            loop {
                every.tick().await;
                let tick: Box<dyn FnOnce(&mut Actor) + Send> =
                    Box::new(|actor| actor.voice_tick(SystemTime::now()));
                // Fila cheia perde um pulso; o próximo vem em 20 ms.
                if let Err(mpsc::error::TrySendError::Closed(_)) = inbox.try_send(Msg::Run(tick)) {
                    return;
                }
            }
        }));
    }
}

#[cfg(test)]
#[path = "voice_tests.rs"]
mod tests;
