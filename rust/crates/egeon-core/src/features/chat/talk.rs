//! A conversa entre agentes (decisão 83). Na linha do tempo fica a entrega de
//! cada agente — o turno de quem trabalhava para outro e fechou com
//! `[[ED:ok]]` —; o resto da troca (as mensagens de agente para agente, os
//! recibos, os turnos que pararam no meio) vai para um bloco recolhido na bolha
//! de quem acionou.

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::time::SystemTime;

use serde::{Deserialize, Serialize};

use super::blocks::{ChatLive, LiveStatus, send_titled, summary};
use super::images;
use super::model::{ChatStep, ChatTurn};
use super::thread::{ChatMessage, ChatParticipant, Who};
use super::time::iso;
use crate::features::dispatch::marker::Marker;

/// Uma mensagem da troca, como o bloco aberto a lista.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "snake_case")]
pub struct TalkMessage {
    /// O alvo do "ver mais": `cm|` + [`TalkMessage::key`].
    pub id: String,
    /// A `message_key` da mensagem — o alvo de uma citação.
    pub key: String,
    pub from: String,
    pub to: String,
    #[serde(with = "iso")]
    #[schemars(with = "String")]
    pub at: SystemTime,
    pub text: String,
    pub live: Option<ChatLive>,
    /// O texto inteiro, sem o corte de duas linhas da bolha.
    pub full: bool,
    /// Quantas imagens a mensagem levava: o `text` vem sem elas, e a mensagem
    /// só de imagem ficaria vazia.
    #[serde(default, skip_serializing_if = "is_zero")]
    pub images: usize,
    /// A resposta com passos: o que o agente fez, recolhido numa linha ("Pensou
    /// e executou 3 comandos") que abre o rastro inteiro.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub track: Option<TalkTrack>,
}

/// O rastro de uma resposta da troca: a linha recolhida e, aberto, os passos.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "snake_case")]
pub struct TalkTrack {
    /// O alvo do clique: `ct|` + a chave da mensagem.
    pub id: String,
    pub summary: String,
    pub open: bool,
    /// Vazio fechado.
    pub steps: Vec<TalkStep>,
}

/// Um passo do rastro, como a linha do passo na bolha.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "snake_case")]
pub struct TalkStep {
    pub glyph: String,
    pub text: String,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub error: bool,
}

#[allow(clippy::trivially_copy_pass_by_ref)]
fn is_zero(n: &usize) -> bool {
    *n == 0
}

/// Uma troca: o bloco recolhido e o que entra nele.
#[derive(Debug, Clone)]
pub struct Talk {
    /// O id do bloco (`c|` + a chave da bolha que acolhe, ou da primeira
    /// mensagem quando não há bolha). Sem bolha, é também a chave do balão dele.
    pub id: String,
    /// A bolha de quem acionou (`r|…`); `None` quando ninguém da janela acionou.
    pub host: Option<String>,
    /// Quem acionou.
    pub agent: String,
    pub from: Who,
    /// Índices das mensagens recolhidas, na ordem da thread.
    pub members: Vec<usize>,
    /// Alguém da troca ainda não entregou.
    pub ongoing: bool,
    /// O que o agente ao vivo da troca faz agora.
    pub live: Option<ChatLive>,
    /// Quem é esse agente.
    pub live_by: Option<String>,
}

/// As trocas da thread.
#[derive(Debug, Clone, Default)]
pub struct Talks {
    pub talks: Vec<Talk>,
    /// A troca de cada mensagem recolhida, pelo índice da mensagem.
    pub member_of: BTreeMap<usize, usize>,
    /// As entregas: chave da resposta → para quem foi.
    pub delivered: BTreeMap<String, String>,
    /// O que sai da linha do tempo sem entrar na troca: a volta de quem acionou
    /// que só mandou a rodada seguinte, e a resposta cujo `egeon send` já está
    /// na troca como a mensagem que o outro recebeu.
    pub hidden: BTreeSet<usize>,
}

/// O id do participante num endereço `bancada/id`, ou o que veio.
pub fn id_of(address: &str) -> &str {
    address.rsplit('/').next().unwrap_or(address)
}

/// O turno de quem trabalhou para outro agente.
struct Work {
    talk: usize,
    agent: String,
    to: String,
    prompt: Option<usize>,
    reply: Option<usize>,
    end: Option<Marker>,
    live: Option<ChatLive>,
}

struct Builder<'a> {
    messages: &'a [ChatMessage],
    live: &'a BTreeMap<String, LiveStatus>,
    talks: Vec<Talk>,
    by_host: BTreeMap<String, usize>,
    /// Por par (quem mandou, para quem): a troca do envio mais recente.
    routes: BTreeMap<(String, String), (usize, usize)>,
    seq: usize,
    work: Vec<Work>,
    /// As mensagens do turno que não é trabalho (a volta), já na troca.
    loose: Vec<(usize, usize)>,
    hidden: BTreeSet<usize>,
    /// As respostas cujo `egeon send` está na janela como a mensagem que o outro
    /// recebeu, calculadas uma vez (ver [`echoes`]).
    echoed: BTreeSet<usize>,
    /// Onde cada agente estava no turno mais recente: a mensagem dele sem
    /// envio registrado cai ali, e não solta na linha do tempo.
    latest: HashMap<String, Latest>,
}

/// O turno mais recente de um agente, para a mensagem dele que chega sem o
/// `egeon send` de origem — o comando com vários envios gravado como um só, o
/// passo perdido. A conversa é desse turno: se ele vinha de você, a bolha
/// dele acolhe.
#[derive(Clone)]
enum Latest {
    Host {
        key: String,
        agent: Box<ChatParticipant>,
    },
    Talk(usize),
}

impl Builder<'_> {
    fn who(&self, id: &str, fallback: &ChatParticipant) -> Who {
        self.messages
            .iter()
            .find_map(|m| match m {
                ChatMessage::Prompt { to: p, .. }
                | ChatMessage::Reply { from: p, .. }
                | ChatMessage::Pending { to: p, .. }
                    if p.id == id =>
                {
                    Some(p.who())
                }
                _ => None,
            })
            .unwrap_or_else(|| fallback.who())
    }

    /// A troca acolhida pela bolha de uma resposta: nasce no primeiro envio.
    fn hosted(&mut self, key: &str, agent: &ChatParticipant) -> usize {
        if let Some(&at) = self.by_host.get(key) {
            return at;
        }
        self.talks.push(Talk {
            id: format!("c|{key}"),
            host: Some(key.to_owned()),
            agent: agent.id.clone(),
            from: agent.who(),
            members: Vec::new(),
            ongoing: false,
            live: None,
            live_by: None,
        });
        let at = self.talks.len() - 1;
        self.by_host.insert(key.to_owned(), at);
        at
    }

    fn route(&mut self, from: &str, to: &str, talk: usize) {
        self.seq += 1;
        self.routes
            .insert((from.to_owned(), to.to_owned()), (self.seq, talk));
    }

    /// Os `egeon send` do turno passam a ser desta troca.
    fn sends(&mut self, agent: &str, turn: &ChatTurn, talk: usize) {
        for to in turn.steps.iter().filter_map(|s| s.send_to.as_deref()) {
            self.route(agent, id_of(to), talk);
        }
    }

    /// A troca em que cai uma mensagem entre os dois: a do envio mais recente
    /// entre eles, num sentido ou no outro.
    fn find(&self, a: &str, b: &str) -> Option<usize> {
        let pair = |x: &str, y: &str| self.routes.get(&(x.to_owned(), y.to_owned())).copied();
        match (pair(a, b), pair(b, a)) {
            (Some(x), Some(y)) => Some(if x.0 >= y.0 { x.1 } else { y.1 }),
            (x, y) => x.or(y).map(|(_, talk)| talk),
        }
    }

    /// Um turno: o prompt e a resposta, quando estão na janela.
    fn turn(&mut self, prompt: Option<usize>, reply: Option<usize>) {
        let Some((to, turn_id, sender)) = self.head(prompt, reply) else {
            return;
        };
        let messages = self.messages;
        let reply_turn = reply.and_then(|r| match &messages[r] {
            ChatMessage::Reply { turn, .. } => Some((r, turn.as_ref())),
            _ => None,
        });
        let Some(sender) = sender else {
            // Do usuário: a bolha acolhe a troca que os envios dela abrirem.
            if let Some((r, turn)) = reply_turn {
                self.latest.insert(
                    to.id.clone(),
                    Latest::Host {
                        key: messages[r].key(),
                        agent: Box::new(to.clone()),
                    },
                );
                let host = self.hosted(&messages[r].key(), &to);
                self.sends(&to.id, turn, host);
            }
            return;
        };
        let found = self.find(&sender, &to.id).or_else(|| {
            let talk = match self.latest.get(&sender).cloned()? {
                Latest::Talk(talk) => talk,
                Latest::Host { key, agent } => self.hosted(&key, &agent),
            };
            self.route(&sender, &to.id, talk);
            Some(talk)
        });
        let talk = match found {
            Some(talk) => talk,
            None => {
                // Ninguém da janela acionou: a troca vira bloco solto, no lugar
                // da primeira mensagem.
                let first = prompt.or(reply).unwrap_or_default();
                let from = self.who(&sender, &to);
                self.talks.push(Talk {
                    id: format!("c|{}", self.messages[first].key()),
                    host: None,
                    agent: sender.clone(),
                    from,
                    members: Vec::new(),
                    ongoing: false,
                    live: None,
                    live_by: None,
                });
                let talk = self.talks.len() - 1;
                self.route(&sender, &to.id, talk);
                talk
            }
        };
        self.latest.insert(to.id.clone(), Latest::Talk(talk));
        if self.talks[talk].agent == to.id {
            // A volta: quem acionou recebe a resposta do que pediu. A mensagem é
            // da troca e o turno dele é bolha; o que ele mandar de novo continua
            // a mesma troca — um bloco por delegação, senão o primeiro ficaria
            // "em andamento" para sempre, à espera de uma entrega que caiu no
            // segundo.
            if let Some(p) = prompt {
                self.loose.push((p, talk));
            }
            if let Some((r, turn)) = reply_turn {
                self.sends(&to.id, turn, talk);
                // Quem acionou e só mandou a próxima rodada (`[[ED:wait]]`)
                // não fala com você: o que ele mandou já está na troca, com o
                // rastro. Bolha continua o fim (`ok`), a pergunta (`ask`) e o
                // histórico sem marcador.
                if self.talks[talk].host.is_some()
                    && turn.end == Some(Marker::Wait)
                    && !self.live.get(&to.id).is_some_and(|l| l.turn_id == turn.id)
                {
                    self.hidden.insert(r);
                }
            }
            return;
        }
        if let Some((_, turn)) = reply_turn {
            self.sends(&to.id, turn, talk);
        }
        let live = self
            .live
            .get(&to.id)
            .filter(|l| l.turn_id == turn_id)
            .map(|l| l.status.clone());
        self.work.push(Work {
            talk,
            agent: to.id.clone(),
            to: sender,
            prompt,
            reply,
            end: reply_turn.and_then(|(_, t)| t.end),
            live,
        });
    }

    /// Para quem foi o turno, o id dele e quem mandou (`None` é o usuário).
    fn head(
        &self,
        prompt: Option<usize>,
        reply: Option<usize>,
    ) -> Option<(ChatParticipant, String, Option<String>)> {
        if let Some(ChatMessage::Prompt {
            to, turn_id, from, ..
        }) = prompt.map(|p| &self.messages[p])
        {
            return Some((
                to.clone(),
                turn_id.clone(),
                from.as_deref().map(|f| id_of(f).to_owned()),
            ));
        }
        match reply.map(|r| &self.messages[r]) {
            Some(ChatMessage::Reply { from, turn, .. }) => Some((
                from.clone(),
                turn.id.clone(),
                turn.from.as_deref().map(|f| id_of(f).to_owned()),
            )),
            _ => None,
        }
    }

    fn finish(mut self) -> Talks {
        let mut out = Talks::default();
        for (index, talk) in std::mem::take(&mut self.loose) {
            self.talks[talk].members.push(index);
        }
        // O último turno de cada agente em cada troca: o que diz se ele já
        // entregou.
        let mut last: BTreeMap<(usize, &str), usize> = BTreeMap::new();
        // Para quem ele trabalha na troca: quem pediu primeiro. O prompt do turno
        // que entrega pode ser a resposta de um vizinho que ele consultou no
        // meio (o back que perguntou ao rev entrega ao front, não ao rev).
        let mut client: BTreeMap<(usize, &str), &str> = BTreeMap::new();
        for (at, work) in self.work.iter().enumerate() {
            last.insert((work.talk, work.agent.as_str()), at);
            client
                .entry((work.talk, work.agent.as_str()))
                .or_insert(work.to.as_str());
        }
        let mut done: BTreeMap<usize, bool> = BTreeMap::new();
        for (at, work) in self.work.iter().enumerate() {
            let is_last = last.get(&(work.talk, work.agent.as_str())) == Some(&at);
            // Turno gravado antes do marcador (ou que fechou sem ele): o último
            // da troca é a entrega, para o histórico não ficar todo recolhido.
            // O `[[ED:ask]]` de quem trabalha para outro agente recolhe como o
            // `[[ED:wait]]`: a pergunta é para quem acionou, que responde por
            // `egeon send`; a que é para você chega pelo estado do agente
            // ("precisa de você"), não pela bolha (decisão 83).
            let delivers = work.reply.is_some()
                && work.live.is_none()
                && match work.end {
                    Some(end) => end == Marker::Ok,
                    None => is_last,
                };
            if let Some(p) = work.prompt {
                self.talks[work.talk].members.push(p);
            }
            let hosted = self.talks[work.talk].host.is_some();
            match (work.reply, delivers) {
                // Entrega a outro agente, numa troca que tem bolha: é mensagem
                // da troca, não fala com você.
                (Some(r), true) if hosted => {
                    if self.echoed(r) {
                        self.hidden.insert(r);
                    } else {
                        self.talks[work.talk].members.push(r);
                    }
                }
                (Some(r), true) => {
                    let to = client
                        .get(&(work.talk, work.agent.as_str()))
                        .map_or_else(|| work.to.clone(), |c| (*c).to_owned());
                    out.delivered.insert(self.messages[r].key(), to);
                }
                (Some(r), false) if work.live.is_none() && self.echoed(r) => {
                    self.hidden.insert(r);
                }
                (Some(r), false) => self.talks[work.talk].members.push(r),
                (None, _) => {}
            }
            if is_last {
                done.insert(at, delivers);
            }
            if work.live.is_some() {
                self.talks[work.talk].live.clone_from(&work.live);
                self.talks[work.talk].live_by = Some(work.agent.clone());
            }
        }
        for (at, delivered) in done {
            if !delivered {
                self.talks[self.work[at].talk].ongoing = true;
            }
        }
        // A troca sem mensagem nenhuma (o envio cujo destino não está na janela)
        // não vira bloco.
        let mut talks: Vec<Talk> = Vec::new();
        for mut talk in self.talks {
            if talk.members.is_empty() {
                continue;
            }
            talk.members.sort_unstable();
            talk.members.dedup();
            let at = talks.len();
            for &index in &talk.members {
                out.member_of.insert(index, at);
            }
            talks.push(talk);
        }
        out.talks = talks;
        out.hidden = self.hidden;
        out
    }

    fn echoed(&self, reply: usize) -> bool {
        self.echoed.contains(&reply)
    }
}

/// Os `egeon send` da thread por par (quem mandou, para quem), na ordem dela:
/// achar o turno de origem de uma mensagem olha só os envios entre os dois.
/// Buscar na thread inteira a cada mensagem fazia a remontagem crescer com o
/// quadrado das trocas entre agentes, e numa bancada de milhares delas o core
/// ficava preso nisso.
struct Sources<'a> {
    by_pair: HashMap<(&'a str, &'a str), Vec<(usize, &'a str)>>,
}

impl<'a> Sources<'a> {
    fn new(thread: &'a [ChatMessage]) -> Self {
        let mut by_pair: HashMap<(&str, &str), Vec<(usize, &str)>> = HashMap::new();
        for (index, message) in thread.iter().enumerate() {
            let ChatMessage::Reply { from, turn, .. } = message else {
                continue;
            };
            for step in &turn.steps {
                if let (Some(to), Some(detail)) = (step.send_to.as_deref(), step.detail.as_deref())
                {
                    by_pair
                        .entry((from.id.as_str(), id_of(to)))
                        .or_default()
                        .push((index, detail.trim()));
                }
            }
        }
        Sources { by_pair }
    }

    /// A resposta mais recente de [sender] com um envio a [to] deste texto.
    fn find(&self, sender: &str, to: &str, text: &str) -> Option<usize> {
        if sender.is_empty() {
            return None;
        }
        let text = text.trim();
        self.by_pair
            .get(&(sender, to))?
            .iter()
            .rev()
            .find(|(_, detail)| sent_as(detail, text))
            .map(|(index, _)| *index)
    }
}

/// A resposta cujo `egeon send` está na janela como a mensagem que o outro
/// recebeu: na troca, ela só repetiria o que ele mandou, com o texto de fecho
/// para você no lugar.
fn echoes(messages: &[ChatMessage]) -> BTreeSet<usize> {
    let sources = Sources::new(messages);
    let mut out = BTreeSet::new();
    for message in messages {
        let ChatMessage::Prompt {
            to,
            from: Some(from),
            text,
            ..
        } = message
        else {
            continue;
        };
        let (text, _) = images::split(text);
        let Some(reply) = sources.find(id_of(from), &to.id, &text) else {
            continue;
        };
        if let ChatMessage::Reply { turn, .. } = &messages[reply]
            && turn.from.as_deref().map(id_of) == Some(to.id.as_str())
        {
            out.insert(reply);
        }
    }
    out
}

/// Quem acolhe cada troca, o que é entrega e o que fica recolhido. Os turnos
/// andam na ordem dos prompts — a da thread —, e cada um é visto no prompt; o
/// turno cujo prompt ficou fora da janela, na resposta.
pub fn talks(messages: &[ChatMessage], live: &BTreeMap<String, LiveStatus>) -> Talks {
    let mut prompts: BTreeMap<&str, usize> = BTreeMap::new();
    let mut replies: BTreeMap<&str, usize> = BTreeMap::new();
    for (index, message) in messages.iter().enumerate() {
        match message {
            ChatMessage::Prompt { turn_id, .. } => {
                prompts.insert(turn_id, index);
            }
            ChatMessage::Reply { turn, .. } => {
                replies.insert(&turn.id, index);
            }
            ChatMessage::Pending { .. } => {}
        }
    }
    let mut builder = Builder {
        messages,
        live,
        talks: Vec::new(),
        by_host: BTreeMap::new(),
        routes: BTreeMap::new(),
        seq: 0,
        work: Vec::new(),
        loose: Vec::new(),
        hidden: BTreeSet::new(),
        echoed: echoes(messages),
        latest: HashMap::new(),
    };
    for (index, message) in messages.iter().enumerate() {
        match message {
            ChatMessage::Prompt { turn_id, .. } => {
                builder.turn(Some(index), replies.get(turn_id.as_str()).copied());
            }
            ChatMessage::Reply { turn, .. } if !prompts.contains_key(turn.id.as_str()) => {
                builder.turn(None, Some(index));
            }
            _ => {}
        }
    }
    builder.finish()
}

/// A mensagem recolhida como o bloco aberto a mostra.
pub fn message(
    message: &ChatMessage,
    thread: &[ChatMessage],
    live: &BTreeMap<String, LiveStatus>,
    full: impl Fn(&str) -> bool,
) -> Option<TalkMessage> {
    let key = message.key();
    let id = format!("cm|{key}");
    let track_id = format!("ct|{key}");
    let track_open = full(&track_id);
    let full = full(&id);
    match message {
        ChatMessage::Prompt {
            to,
            from,
            text,
            at,
            attachments,
            ..
        } => {
            let (text, count) = images::split(text);
            let sender = from.as_deref().map(id_of).unwrap_or_default();
            let track = source_turn(thread, sender, &to.id, &text)
                .and_then(|turn| track_of(turn, &to.id, track_id, track_open));
            Some(TalkMessage {
                id,
                key,
                from: from.as_deref().map(id_of).unwrap_or_default().to_owned(),
                to: to.id.clone(),
                at: *at,
                text,
                live: None,
                full,
                images: count.max(attachments.len()),
                track,
            })
        }
        ChatMessage::Reply { from, turn, .. } => {
            let to = turn.from.as_deref().map(id_of).unwrap_or_default();
            let track = track_of(turn, to, track_id, track_open);
            let text = turn.reply_text.clone();
            Some(TalkMessage {
                id,
                key,
                from: from.id.clone(),
                to: turn
                    .from
                    .as_deref()
                    .map(id_of)
                    .unwrap_or_default()
                    .to_owned(),
                at: message.at(),
                text,
                live: live
                    .get(&from.id)
                    .filter(|l| l.turn_id == turn.id)
                    .map(|l| l.status.clone()),
                full,
                images: 0,
                track,
            })
        }
        ChatMessage::Pending { .. } => None,
    }
}

/// O turno em que [sender] escreveu a mensagem a [to]: o dele com um `egeon
/// send` para ele e o mesmo texto. É de lá que vem o que ele fez até mandar.
fn source_turn<'a>(
    thread: &'a [ChatMessage],
    sender: &str,
    to: &str,
    text: &str,
) -> Option<&'a ChatTurn> {
    if sender.is_empty() {
        return None;
    }
    let text = text.trim();
    thread.iter().rev().find_map(|m| match m {
        ChatMessage::Reply { from, turn, .. } if from.id == sender => turn
            .steps
            .iter()
            .any(|s| {
                s.send_to.as_deref().map(id_of) == Some(to)
                    && s.detail
                        .as_deref()
                        .map(str::trim)
                        .is_some_and(|d| sent_as(d, text))
            })
            .then_some(&**turn),
        _ => None,
    })
}

/// O detalhe de um envio é a mensagem [text]. O detalhe gravado antes da
/// correção do heredoc traz o `egeon trace` colado depois do texto.
fn sent_as(detail: &str, text: &str) -> bool {
    detail == text
        || detail
            .strip_prefix(text)
            .is_some_and(|r| r.starts_with('\n'))
}

/// O rastro de um turno: o resumo dos passos e, aberto, cada um.
fn track_of(turn: &ChatTurn, to: &str, id: String, open: bool) -> Option<TalkTrack> {
    // O envio a quem a mensagem se dirige é a própria mensagem: no rastro,
    // só repetiria o que está escrito logo acima.
    let steps: Vec<&ChatStep> = turn
        .steps
        .iter()
        .filter(|s| s.send_to.as_deref().map(id_of) != Some(to))
        .collect();
    if steps.is_empty() {
        return None;
    }
    Some(TalkTrack {
        id,
        summary: summary(&steps),
        open,
        steps: if open {
            steps
                .iter()
                .map(|s| {
                    let s = send_titled((*s).clone(), turn);
                    TalkStep {
                        glyph: s.glyph,
                        text: s.text,
                        error: s.is_error,
                    }
                })
                .collect()
        } else {
            Vec::new()
        },
    })
}

/// A linha do bloco fechado: "conversa com revisor, chat-ui · 7 mensagens".
pub fn line(peers: &[String], count: usize) -> String {
    let n = if count == 1 {
        "1 mensagem".to_owned()
    } else {
        format!("{count} mensagens")
    };
    if peers.is_empty() {
        return format!("conversa entre agentes · {n}");
    }
    format!("conversa com {} · {n}", peers.join(", "))
}
