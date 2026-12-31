//! O acesso remoto no ator (decisão 138): dono dos aparelhos e do código de
//! pareamento. O plantão no relay roda fora ([`host`]) e lê o plano que sai
//! daqui.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use tokio::sync::{mpsc, oneshot, watch};
use tokio::task::JoinHandle;

use super::{Actor, ClientId, Msg};
use crate::features::remote::host::{self, HostEvent, Link, Plan};
use crate::features::remote::ledger::{Ledger, Seen};
use crate::features::remote::model::{
    DEFAULT_RELAY, Device, Keys, Pairing, Settings, check_relay, clean_label, qr_rows,
};
use crate::features::remote::web::Pass;
use crate::features::remote::{noise, store};
use crate::ports::vault::VaultError;
use crate::protocol::catalog::{self, Effect};
use crate::protocol::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use crate::protocol::remote::{
    RemoteDevice, RemoteLink, RemotePairing, RemoteSet, RemoteState, RemoteTest,
};
use crate::runtime::conn;

struct Asking {
    device: Device,
    answer: oneshot::Sender<bool>,
}

struct Running {
    plan: watch::Sender<Arc<Plan>>,
    task: JoinHandle<()>,
}

/// Largado com o ator, derruba o plantão e as conversas.
impl Drop for Running {
    fn drop(&mut self) {
        self.task.abort();
    }
}

#[derive(Default)]
pub(super) struct RemoteDesk {
    settings: Option<Settings>,
    keys: Option<Arc<Keys>>,
    computer: String,
    running: Option<Running>,
    /// Sobe a cada ligar e desligar: o que volta de um plantão antigo não vale.
    term: u64,
    link: RemoteLink,
    problem: Option<String>,
    pairing: Option<Pairing>,
    asking: Option<Asking>,
    /// Conexões abertas de cada aparelho.
    online: BTreeMap<String, usize>,
    kicks: HashMap<String, u64>,
    /// Os aparelhos com uma página do computador à vista: qual é a vez e a
    /// porta dela, quando quem a serve é o Egeon.
    pages: HashMap<String, (u64, Option<u16>)>,
    page_term: u64,
    ledger: Ledger,
    awake: Option<Box<dyn Send>>,
}

fn seconds(at: SystemTime) -> u64 {
    at.duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

impl Actor {
    fn remote_settings(&mut self) -> &mut Settings {
        let path = self.config.paths.config(store::FILE);
        self.remote
            .settings
            .get_or_insert_with(|| store::load(&path))
    }

    fn remote_save(&mut self) {
        let path = self.config.paths.config(store::FILE);
        let settings = self.remote_settings().clone();
        if let Err(error) = store::save(&path, &settings) {
            crate::log!("acesso remoto: não gravei — {error}");
        }
    }

    /// Cada pasta de dados é um computador à parte para os celulares.
    fn remote_vault_name(&self) -> String {
        format!("acesso-remoto:{}", self.config.paths.home().display())
    }

    /// Na partida: liga se estava ligado.
    pub(super) fn remote_boot(&mut self) {
        if self.remote_settings().enabled {
            self.remote_start(None);
        }
    }

    pub(super) fn remote_event(&mut self) -> Event {
        let settings = self.remote_settings().clone();
        let devices = settings
            .devices
            .iter()
            .map(|d| RemoteDevice {
                id: d.id.clone(),
                name: d.shown().to_owned(),
                paired_at: d.paired_at,
                last_seen: d.last_seen,
                online: self.remote.online.contains_key(&d.id),
            })
            .collect();
        let state = RemoteState {
            enabled: settings.enabled,
            link: self.remote.link,
            problem: self.remote.problem.clone(),
            relay: settings.relay().to_owned(),
            default_relay: DEFAULT_RELAY.to_owned(),
            keep_awake: settings.keep_awake,
            devices,
            pairing: self.remote_pairing_view(&settings),
        };
        Event {
            topic: Topic::Remote,
            body: EventBody::Remote(state),
        }
    }

    fn remote_pairing_view(&self, settings: &Settings) -> Option<RemotePairing> {
        let asking = self.remote.asking.as_ref();
        let (qr, link, expires_at) = match (&self.remote.pairing, &self.remote.keys, asking) {
            (_, _, Some(_)) => (Vec::new(), String::new(), 0),
            (Some(pairing), Some(keys), None) => {
                let public = noise::public_of(&keys.noise).ok()?;
                let link = pairing.link(settings.relay(), keys, &public, &self.remote.computer);
                (qr_rows(&link), link, seconds(pairing.expires))
            }
            _ => return None,
        };
        Some(RemotePairing {
            qr,
            link,
            expires_at,
            asking: asking.map(|a| a.device.name.clone()),
            replaces: asking
                .and_then(|a| settings.twin(&a.device.id, a.device.unit.as_deref()))
                .map(|d| d.shown().to_owned()),
        })
    }

    fn publish_remote(&mut self) {
        let event = self.remote_event();
        self.publish(&event);
    }

    /// O que mudou passa a valer: para a tela e para o plantão.
    fn remote_changed(&mut self) {
        self.remote_replan();
        self.publish_remote();
    }

    fn remote_replan(&mut self) {
        if let Some(plan) = self.remote_plan()
            && let Some(running) = &self.remote.running
        {
            running.plan.send_replace(Arc::new(plan));
        }
    }

    fn remote_plan(&mut self) -> Option<Plan> {
        let settings = self.remote_settings().clone();
        Some(Plan {
            relay: settings.relay().to_owned(),
            computer: self.remote.computer.clone(),
            keys: self.remote.keys.clone()?,
            devices: settings.devices,
            pairing: self.remote.pairing.as_ref().map(|p| p.secret),
            kicks: self.remote.kicks.clone(),
            passes: self.remote_passes(),
        })
    }

    /// `access` troca a chave de acesso do relay antes de ligar.
    fn remote_start(&mut self, access: Option<String>) {
        self.remote_stop();
        self.remote.link = RemoteLink::Connecting;
        let term = self.remote.term;
        if self.remote_settings().relay().is_empty() {
            self.remote.link = RemoteLink::Failed;
            self.remote.problem = Some("falta o endereço do relay".to_owned());
            return;
        }
        let vault = self.drivers.vault.clone();
        let machine = self.drivers.machine.clone();
        let name = self.remote_vault_name();
        self.blocking(
            move || {
                let mut keys = store::keys(&*vault, &name)?;
                if let Some(access) = access {
                    keys.access = Some(access).filter(|a| !a.is_empty());
                    vault.write(&name, &keys.to_bytes())?;
                }
                Ok((keys, machine.name()))
            },
            Box::new(
                move |actor, loaded: Result<Result<(Keys, String), VaultError>, String>| {
                    if actor.remote.term != term {
                        return;
                    }
                    match loaded {
                        Ok(Ok((keys, computer))) => {
                            actor.remote.computer = computer;
                            actor.remote_run(keys);
                        }
                        Ok(Err(error)) => {
                            actor.remote.link = RemoteLink::Failed;
                            actor.remote.problem = Some(error.to_string());
                        }
                        Err(error) => {
                            actor.remote.link = RemoteLink::Failed;
                            actor.remote.problem = Some(error);
                        }
                    }
                    actor.publish_remote();
                },
            ),
        );
    }

    fn remote_run(&mut self, keys: Keys) {
        self.remote.keys = Some(Arc::new(keys));
        let Some(plan) = self.remote_plan() else {
            return;
        };
        let (plan, reading) = watch::channel(Arc::new(plan));
        let (events, inbox) = mpsc::channel(64);
        let to_actor = self.inbox.clone();
        let term = self.remote.term;
        let relay = self.drivers.relay.clone();
        let task = tokio::spawn(async move {
            // Juntos: abortar a tarefa larga os dois.
            tokio::join!(
                host::run(relay, reading, events),
                relay_events(inbox, to_actor, term)
            );
        });
        self.remote.running = Some(Running { plan, task });
        self.remote_awake();
    }

    fn remote_stop(&mut self) {
        let desk = &mut self.remote;
        desk.term += 1;
        desk.running = None;
        desk.link = RemoteLink::Off;
        desk.problem = None;
        desk.pairing = None;
        desk.asking = None;
        desk.online.clear();
        desk.pages.clear();
        desk.awake = None;
    }

    fn remote_awake(&mut self) {
        let wanted = self.remote_settings().keep_awake && self.remote.running.is_some();
        if !wanted {
            self.remote.awake = None;
        } else if self.remote.awake.is_none() {
            match self.drivers.machine.keep_awake() {
                Ok(guard) => self.remote.awake = Some(guard),
                Err(error) => crate::log!("acesso remoto: o sistema pode dormir — {error}"),
            }
        }
    }

    pub(super) fn remote_tick(&mut self, now: SystemTime) {
        if self
            .remote
            .pairing
            .as_ref()
            .is_some_and(|p| now >= p.expires)
        {
            self.remote.pairing = None;
            self.remote_changed();
        }
    }

    pub(super) fn remote_command(
        &mut self,
        client: ClientId,
        re: u64,
        kind: CommandKind,
    ) -> Option<Reply> {
        match kind {
            CommandKind::RemoteSet(set) => Some(self.remote_set(re, set)),
            CommandKind::RemoteTest(test) => self.remote_test(client, re, test),
            CommandKind::RemotePair(pair) => Some(self.remote_pair(re, pair.on)),
            CommandKind::RemoteConfirm(confirm) => Some(self.remote_confirm(re, confirm.accept)),
            CommandKind::RemoteRevoke(which) => {
                let devices = &mut self.remote_settings().devices;
                let before = devices.len();
                devices.retain(|d| d.id != which.device);
                if devices.len() == before {
                    return Some(Reply::err(re, "este aparelho já não está na lista"));
                }
                self.remote_save();
                self.remote_changed();
                Some(Reply::ok(re))
            }
            CommandKind::RemoteRename(rename) => {
                let devices = &mut self.remote_settings().devices;
                let Some(device) = devices.iter_mut().find(|d| d.id == rename.device) else {
                    return Some(Reply::err(re, "este aparelho já não está na lista"));
                };
                device.label = clean_label(&rename.name);
                self.remote_save();
                self.publish_remote();
                Some(Reply::ok(re))
            }
            CommandKind::RemoteDisconnect(which) => {
                *self.remote.kicks.entry(which.device).or_default() += 1;
                self.remote_changed();
                Some(Reply::ok(re))
            }
            _ => Some(Reply::err(re, "não é do acesso remoto")),
        }
    }

    fn remote_set(&mut self, re: u64, set: RemoteSet) -> Reply {
        // Colada, a chave costuma vir com um espaço ou uma quebra de linha.
        let access = set.access_key.map(|key| key.trim().to_owned());
        let relay = match set.relay.as_deref().filter(|r| !r.trim().is_empty()) {
            Some(relay) => match check_relay(relay) {
                Ok(relay) => Some(relay),
                Err(error) => return Reply::err(re, error),
            },
            None => set.relay.map(|_| String::new()),
        };
        let settings = self.remote_settings();
        let before = settings.clone();
        if let Some(relay) = relay {
            settings.relay = relay;
        }
        settings.enabled = set.enabled.unwrap_or(settings.enabled);
        settings.keep_awake = set.keep_awake.unwrap_or(settings.keep_awake);
        let after = settings.clone();
        self.remote_save();
        if !after.enabled {
            self.remote_stop();
        } else if !before.enabled || before.relay() != after.relay() || access.is_some() {
            self.remote_start(access);
        }
        self.remote_awake();
        self.publish_remote();
        Reply::ok(re)
    }

    fn remote_test(&mut self, client: ClientId, re: u64, test: RemoteTest) -> Option<Reply> {
        let relay = match test.relay.trim() {
            "" if DEFAULT_RELAY.is_empty() => {
                return Some(Reply::err(re, "falta o endereço do relay"));
            }
            "" => DEFAULT_RELAY.to_owned(),
            relay => match check_relay(relay) {
                Ok(relay) => relay,
                Err(error) => return Some(Reply::err(re, error)),
            },
        };
        // Uma chave qualquer serve: o teste para no desafio do relay.
        let Some(mut keys) = Keys::generate() else {
            return Some(Reply::err(re, "sem fonte de acaso"));
        };
        let current = self.remote.keys.as_ref().and_then(|k| k.access.clone());
        keys.access = test
            .access_key
            .map(|k| k.trim().to_owned())
            .filter(|k| !k.is_empty())
            .or(current);
        let account = keys.account(&relay);
        let relay = self.drivers.relay.clone();
        let inbox = self.inbox.clone();
        tokio::spawn(async move {
            let reply = match relay.test(&account).await {
                Ok(()) => Reply::ok(re),
                Err(error) => Reply::err(re, error.to_string()),
            };
            let _ = inbox.send(Msg::UiReply { client, reply }).await;
        });
        None
    }

    fn remote_pair(&mut self, re: u64, on: bool) -> Reply {
        self.remote.asking = None;
        if !on {
            self.remote.pairing = None;
            self.remote_changed();
            return Reply::ok(re);
        }
        if self.remote.link != RemoteLink::Online {
            return Reply::err(re, "o Egeon ainda não está conectado ao relay");
        }
        self.remote.pairing = Pairing::new(SystemTime::now());
        self.remote_changed();
        Reply::ok(re)
    }

    fn remote_confirm(&mut self, re: u64, accept: bool) -> Reply {
        let Some(Asking { mut device, answer }) = self.remote.asking.take() else {
            return Reply::err(re, "este aparelho já não está esperando");
        };
        if accept {
            device.paired_at = seconds(SystemTime::now());
            let settings = self.remote_settings();
            let before = settings
                .twin(&device.id, device.unit.as_deref())
                .or_else(|| settings.devices.iter().find(|d| d.id == device.id));
            device.label = before.and_then(|d| d.label.clone());
            settings
                .devices
                .retain(|d| d.id != device.id && (d.unit.is_none() || d.unit != device.unit));
            settings.devices.push(device);
            self.remote_save();
        }
        // O plano antes da resposta: o celular volta assim que a ouve, e já
        // tem de estar na lista.
        self.remote_changed();
        let _ = answer.send(accept);
        Reply::ok(re)
    }

    fn remote_cut_off(&mut self, link: RemoteLink, reason: String) {
        crate::log!("acesso remoto: sem relay — {reason}");
        self.remote.link = link;
        self.remote.problem = Some(reason);
        self.remote.online.clear();
        self.remote.pages.clear();
    }

    fn remote_host_event(&mut self, event: HostEvent) {
        match event {
            HostEvent::Link(Link::Connecting) => {
                if self.remote.problem.is_none() {
                    self.remote.link = RemoteLink::Connecting;
                }
            }
            HostEvent::Link(Link::Online) => {
                self.remote.link = RemoteLink::Online;
                self.remote.problem = None;
            }
            HostEvent::Link(Link::Lost(reason)) => {
                self.remote_cut_off(RemoteLink::Reconnecting, reason);
            }
            HostEvent::Link(Link::Locked(reason)) => {
                self.remote_cut_off(RemoteLink::Failed, reason);
            }
            HostEvent::Asking { device, answer } => {
                // O código vale uma vez: o segundo que chegar já não o encontra,
                // e largar o `answer` é recusar.
                if self.remote.pairing.take().is_some() {
                    self.remote.asking = Some(Asking { device, answer });
                }
                return self.remote_changed();
            }
            HostEvent::AskGone { device } => {
                if self
                    .remote
                    .asking
                    .as_ref()
                    .is_some_and(|a| a.device.id == device)
                {
                    self.remote.asking = None;
                }
            }
            HostEvent::Opened {
                device,
                unit,
                stream,
            } => {
                *self.remote.online.entry(device.clone()).or_default() += 1;
                // O que a conexão de antes abriu não vale para esta.
                self.remote_page_closed(&device);
                self.remote_learned(&device, unit);
                self.remote_seen(&device);
                tokio::spawn(conn::serve_remote(
                    Box::new(stream),
                    device,
                    self.inbox.clone(),
                ));
            }
            HostEvent::Closed { device } => {
                if let Some(open) = self.remote.online.get_mut(&device) {
                    *open -= 1;
                    if *open == 0 {
                        self.remote.online.remove(&device);
                        self.remote_page_closed(&device);
                    }
                }
                self.remote_seen(&device);
            }
            HostEvent::Reached { device, port } => {
                if let Some(name) = self.remote_name(&device) {
                    self.remote_write(
                        &device,
                        name,
                        "preview_web",
                        Some(format!("localhost:{port}")),
                    );
                }
                return;
            }
        }
        self.publish_remote();
    }

    /// Quem pareou antes de haver identificador o conta ao conectar. As outras
    /// conexões do mesmo celular são de chaves que ele já jogou fora.
    fn remote_learned(&mut self, device: &str, unit: Option<String>) {
        let settings = self.remote_settings();
        let known = settings.devices.iter().find(|d| d.id == device);
        if unit.is_none() || known.is_none_or(|d| d.unit == unit) {
            return;
        }
        settings
            .devices
            .retain(|d| d.id == device || d.unit != unit);
        if let Some(known) = settings.devices.iter_mut().find(|d| d.id == device) {
            known.unit = unit;
        }
        self.remote_save();
        self.remote_changed();
    }

    fn remote_seen(&mut self, device: &str) {
        let now = seconds(SystemTime::now());
        let devices = &mut self.remote_settings().devices;
        if let Some(device) = devices.iter_mut().find(|d| d.id == device) {
            device.last_seen = Some(now);
            self.remote_save();
        }
    }

    /// Um comando vindo de um celular. O canal já o trata como quem só tem o
    /// público; aqui entram o registro e o reenvio.
    pub(super) fn remote_incoming(
        &mut self,
        client: ClientId,
        device: &str,
        key: Option<String>,
        command: Command,
    ) {
        // Revogado com linhas ainda na fila do ator: nada mais dele roda.
        let Some(name) = self.remote_name(device) else {
            return self.send_reply(client, &Reply::err(command.id, "aparelho revogado"));
        };
        if let Some(key) = key {
            let seen = self.remote.ledger.check(device, &key, (client, command.id));
            match seen {
                Seen::New => {}
                Seen::Done(reply) => return self.send_reply(client, &reply),
                Seen::Running => return,
            }
        }
        self.remote_log(device, name, &command.kind);
        match &command.kind {
            CommandKind::PreviewWeb(page) => {
                let reply = match self.preview_web(command.id, page) {
                    Ok(page) => {
                        self.remote_page_opened(device, page.port);
                        Reply::with(command.id, &page.reply)
                    }
                    Err(reply) => reply,
                };
                return self.send_reply(client, &reply);
            }
            CommandKind::PreviewWebClose => self.remote_page_closed(device),
            _ => {}
        }
        self.command(client, command);
    }

    fn remote_name(&mut self, device: &str) -> Option<String> {
        let devices = &self.remote_settings().devices;
        let known = devices.iter().find(|d| d.id == device)?;
        Some(known.shown().to_owned())
    }

    /// `port` é a do servidor do Egeon que a página usa, se é ele que a serve.
    fn remote_page_opened(&mut self, device: &str, port: Option<u16>) {
        self.remote.page_term += 1;
        let page = (self.remote.page_term, port);
        self.remote.pages.insert(device.to_owned(), page);
        self.remote_replan();
    }

    fn remote_page_closed(&mut self, device: &str) {
        if self.remote.pages.remove(device).is_some() {
            self.remote_replan();
        }
    }

    /// Um servidor do Egeon subiu ou saiu: a porta dele não é de página alheia.
    pub(super) fn remote_ports_changed(&mut self) {
        if !self.remote.pages.is_empty() {
            self.remote_replan();
        }
    }

    fn remote_passes(&self) -> HashMap<String, Pass> {
        let ours: HashSet<u16> = self.files_ports().collect();
        let pages = self.remote.pages.iter();
        pages
            .map(|(device, (term, own))| {
                let mut blocked = ours.clone();
                if let Some(own) = own {
                    blocked.remove(own);
                }
                let pass = Pass {
                    term: *term,
                    blocked,
                };
                (device.clone(), pass)
            })
            .collect()
    }

    fn remote_log(&self, device: &str, name: String, kind: &CommandKind) {
        let cmd = kind.name();
        if catalog::command(&cmd).is_none_or(|spec| spec.effect == Effect::Reads) {
            return;
        }
        let value = serde_json::to_value(kind).unwrap_or_default();
        let field = |name| value.get(name).and_then(serde_json::Value::as_str);
        let target = match (field("workbench"), field("node")) {
            (Some(bench), Some(node)) => Some(format!("{bench}/{node}")),
            (one, other) => one.or(other).map(str::to_owned),
        };
        self.remote_write(device, name, &cmd, target);
    }

    fn remote_write(&self, device: &str, name: String, cmd: &str, target: Option<String>) {
        let line = store::LogLine {
            at: seconds(SystemTime::now()),
            device: device.to_owned(),
            name,
            cmd: cmd.to_owned(),
            target,
        };
        let path = self.config.paths.config(store::LOG);
        // Na hora, e não numa tarefa: duas gravações trocariam de ordem, e o
        // registro diria outra história. É uma linha curta num arquivo local.
        if let Err(error) = store::log(&path, &line) {
            crate::log!("acesso remoto: não registrei {} — {error}", line.cmd);
        }
    }

    /// A resposta que saiu para uma conexão já caída vai também à nova.
    pub(super) fn remote_answered(
        &mut self,
        client: ClientId,
        reply: &Reply,
    ) -> Option<(ClientId, Reply)> {
        self.remote.ledger.answered(client, reply)
    }
}

async fn relay_events(mut events: mpsc::Receiver<HostEvent>, inbox: mpsc::Sender<Msg>, term: u64) {
    while let Some(event) = events.recv().await {
        let job = move |actor: &mut Actor| {
            if actor.remote.term == term {
                actor.remote_host_event(event);
            }
        };
        if inbox.send(Msg::Run(Box::new(job))).await.is_err() {
            return;
        }
    }
}
