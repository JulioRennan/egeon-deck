//! A thread como linhas. A tabela da UI desenha linha por linha e só o que está
//! na tela; a bolha é o conjunto de linhas com o mesmo `message_key` — a primeira
//! arredonda em cima, a última embaixo (ADR-042). O `id` é estável entre
//! montagens: é por ele que a UI sabe o que entrou, saiu ou mudou, e é o alvo de
//! rolagem de uma citação.
//!
//! O JSON de [`ChatBlock`] é o contrato do canal `/ui` (ver [`super::view`]).

use std::collections::{BTreeMap, BTreeSet};
use std::time::SystemTime;

use serde::{Deserialize, Serialize};

use super::images::{self, Attachment};
use super::markdown::{self, Block as MdBlock};
use super::model::{ChatAnswer, ChatPart, ChatStep, FileQuote, Quoted};
use super::notes::SkillsAction;
use super::syntax::{Language, Token, tokens};
use super::talk::{self, TalkMessage, Talks};
use super::thread::{ChatMessage, ChatParticipant, ChatQuote, Who};
use super::time::{iso, iso_opt};
use crate::features::dispatch::Hold;
use crate::features::usage::{PriceTable, UsageByPrice, text as usage_text, total_usage};

/// Um arquivo que o trecho editou: o caminho relativo à raiz da bancada e a
/// soma do `+a −b` das edições dele.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct ChatFile {
    pub path: String,
    pub added: usize,
    pub removed: usize,
}

/// Os arquivos que os passos editaram dentro de `root`, na ordem do primeiro
/// toque. Edição que falhou não conta.
pub fn edited_files(steps: &[&ChatStep], roots: &[String]) -> Vec<ChatFile> {
    if roots.is_empty() {
        return Vec::new();
    }
    let roots = crate::features::files::attribution::Roots(roots.to_vec());
    let mut out: Vec<ChatFile> = Vec::new();
    for step in steps.iter().filter(|s| s.glyph == "±" && !s.is_error) {
        let Some(path) = step.path.as_deref().and_then(|p| roots.relative(p)) else {
            continue;
        };
        let (added, removed) = step.diff_counts().unwrap_or((0, 0));
        match out.iter_mut().find(|f| f.path == path) {
            Some(file) => {
                file.added += added;
                file.removed += removed;
            }
            None => out.push(ChatFile {
                path,
                added,
                removed,
            }),
        }
    }
    out
}

/// O passo no canal ao vivo, em `snake_case` como o resto dele. O
/// [`ChatStep`] é o do `chat.jsonl`, que segue com os nomes de sempre.
#[derive(Serialize, Deserialize, schemars::JsonSchema)]
#[serde(remote = "ChatStep")]
#[schemars(rename = "ChatStep")]
#[allow(dead_code)]
struct StepWire {
    glyph: String,
    text: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    send_to: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    tool_id: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    detail: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    diff: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    output: Option<String>,
    #[serde(default)]
    is_error: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    skill: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    path: Option<String>,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    write: bool,
}

mod boxed_step {
    use serde::{Deserializer, Serializer};

    use super::{ChatStep, StepWire};

    #[allow(clippy::borrowed_box)]
    pub fn serialize<S: Serializer>(step: &Box<ChatStep>, s: S) -> Result<S::Ok, S::Error> {
        StepWire::serialize(step, s)
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(d: D) -> Result<Box<ChatStep>, D::Error> {
        StepWire::deserialize(d).map(Box::new)
    }
}

/// O que a bolha ao vivo diz que o agente está fazendo agora.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(tag = "state", rename_all = "snake_case")]
pub enum ChatLive {
    Working,
    Thinking,
    /// Em caixa: o passo é grande, e os outros estados não levam nada.
    Step {
        #[serde(with = "boxed_step")]
        #[schemars(with = "StepWire")]
        step: Box<ChatStep>,
    },
    /// Permissão pedida no meio do turno: laranja, sem spinner — não há trabalho
    /// andando, há o usuário para decidir.
    Asking,
}

impl ChatLive {
    pub fn label(&self) -> String {
        match self {
            ChatLive::Working => "trabalhando…".to_owned(),
            ChatLive::Thinking => "pensando…".to_owned(),
            ChatLive::Step { step } => format!("{} {}", step.glyph, step.text),
            ChatLive::Asking => "precisa de você".to_owned(),
        }
    }

    /// O que ele faz agora, no gerúndio, para a linha de "digitando" do fim da
    /// conversa: "pensando…", "executando cargo test…", "consultando o rev…".
    pub fn doing(&self) -> String {
        let ChatLive::Step { step } = self else {
            return self.label();
        };
        let text = step.text.trim();
        let tail = |prefix: &str| text.strip_prefix(prefix).unwrap_or(text).trim().to_owned();
        match step.glyph.as_str() {
            ChatStep::THINKING => "pensando…".to_owned(),
            "⇄" => {
                let to = step.send_to.as_deref().unwrap_or(text);
                format!("consultando o {}…", to.rsplit('/').next().unwrap_or(to))
            }
            "$" if text.is_empty() || text == "bash" => "executando um comando…".to_owned(),
            "$" => format!("executando {text}…"),
            "±" => format!("editando {text}…"),
            _ if text.starts_with("read ") => format!("lendo {}…", tail("read ")),
            _ => match text {
                "Grep" | "Glob" | "LS" => "procurando no código…".to_owned(),
                "WebFetch" | "WebSearch" => "pesquisando na web…".to_owned(),
                "Task" | "Agent" => "delegando a um subagente…".to_owned(),
                "TodoWrite" => "organizando as tarefas…".to_owned(),
                "" => "trabalhando…".to_owned(),
                name => format!("usando {name}…"),
            },
        }
    }
}

/// Quanto de uma sequência de passos está à vista. O clique na capa abre os
/// títulos ou fecha (decisão 71, no lugar do ciclo de três do ADR-049).
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize, schemars::JsonSchema,
)]
#[serde(rename_all = "snake_case")]
pub enum ChatGroupLevel {
    /// Só a capa: "3 passos · echo três".
    Summary,
    /// A capa e os títulos dos passos.
    Titles,
    /// Tudo aberto: cada passo com comando e saída.
    Details,
}

impl ChatGroupLevel {
    pub fn raw(self) -> u8 {
        match self {
            ChatGroupLevel::Summary => 0,
            ChatGroupLevel::Titles => 1,
            ChatGroupLevel::Details => 2,
        }
    }

    /// Para onde o clique na capa leva: abre os títulos ou fecha. Aprofundar até
    /// os detalhes pela capa obrigava a abrir tudo para conseguir fechar
    /// (decisão 71); cada passo abre no clique dele.
    pub fn next(self) -> ChatGroupLevel {
        match self {
            ChatGroupLevel::Summary => ChatGroupLevel::Titles,
            ChatGroupLevel::Titles | ChatGroupLevel::Details => ChatGroupLevel::Summary,
        }
    }

    pub fn shows_steps(self) -> bool {
        self != ChatGroupLevel::Summary
    }
}

/// O custo de um turno, pronto para o cabeçalho da bolha (ADR-085).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct ChatCost {
    pub text: String,
    pub detail: String,
}

impl ChatCost {
    pub fn new(usage: &UsageByPrice, prices: &PriceTable) -> Option<ChatCost> {
        if usage.is_empty() {
            return None;
        }
        Some(ChatCost {
            text: usage_text::cost(usage, prices),
            detail: format!("Este turno: {}", usage_text::breakdown(&total_usage(usage))),
        })
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum BlockKind {
    /// Prompt do usuário — bolha de uma linha. A mensagem de outro agente não
    /// chega solta: vai para o bloco da troca (decisão 83), e `from` aqui é
    /// sempre `None`. `mention` é a marca `@destinatário` no começo do texto: só quando a
    /// mensagem não é contínua — consecutivo é limpo, intercalado é marcado, como
    /// no WhatsApp.
    #[serde(rename_all = "snake_case")]
    Prompt {
        to: Who,
        from: Option<String>,
        text: String,
        #[serde(with = "iso")]
        #[schemars(with = "String")]
        at: SystemTime,
        quote: Option<ChatQuote>,
        pending: bool,
        /// Ainda não pôde ir ao agente: o que ela espera. Sai sozinha.
        #[serde(default, skip_serializing_if = "Option::is_none")]
        waits: Option<Hold>,
        mention: bool,
        /// Quantas imagens o prompt levava. O `text` vem sem elas — sem o
        /// caminho colado e sem o `[Image #N]` do Claude —, e a bolha mostra o
        /// chip.
        #[serde(default, skip_serializing_if = "is_zero_count")]
        images: usize,
        /// As imagens com arquivo para a prévia, na ordem. Pode ter menos que
        /// `images`: a grande demais, ou de turno antigo, não tem arquivo.
        #[serde(default, skip_serializing_if = "Vec::is_empty")]
        attachments: Vec<Attachment>,
        /// Os trechos de arquivo citados (decisão 98): a bolha mostra um chip
        /// por citação, e o `text` vem sem os blocos de código delas.
        #[serde(default, skip_serializing_if = "Vec::is_empty")]
        quotes: Vec<FileQuote>,
    },
    /// Cabeçalho da resposta: nome, endereço, hora (`None` é "agora"), a citação e
    /// o custo do turno (ADR-085).
    #[serde(rename_all = "snake_case")]
    Header {
        from: Who,
        #[serde(with = "iso_opt")]
        #[schemars(with = "Option<String>")]
        at: Option<SystemTime>,
        quote: Option<ChatQuote>,
        cost: Option<ChatCost>,
        /// A entrega de quem trabalhava para outro agente: o id de para quem
        /// (decisão 83).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        to: Option<String>,
    },
    /// Um trecho de prosa: parágrafos, títulos e listas seguidos.
    Prose { from: Who, blocks: Vec<MdBlock> },
    /// Bloco de código da prosa (```), na sua caixa.
    Code {
        from: Who,
        language: Option<String>,
        code: String,
        /// Os trechos coloridos de cada linha de `code` (decisão 29): o realce é
        /// do core, a cor é da UI. Linguagem sem realce vem com um trecho só,
        /// `plain`, por linha.
        spans: Vec<Vec<Token>>,
    },
    /// Um passo na sua caixa. Recolhido é só o título (com `+a −b` e o tamanho da
    /// saída); aberto mostra comando e saída. O diff aberto é `diff`; recolhido,
    /// é um `step` como os outros.
    Step {
        from: Who,
        #[serde(with = "StepWire")]
        #[schemars(with = "StepWire")]
        step: ChatStep,
        expanded: bool,
    },
    /// A capa de uma sequência de passos, recolhida numa linha como no Claude
    /// desktop: "Pensou e executou 3 comandos". O clique aprofunda — resumo,
    /// títulos, tudo aberto (ADR-049).
    Group {
        from: Who,
        count: usize,
        /// O que o trecho fez, por tipo de passo ([`summary`]).
        summary: String,
        /// Título do último passo. No JSON é `last_step`: o `last` do bloco (a
        /// última linha da bolha) mora no mesmo objeto e os dois colidiam.
        #[serde(rename = "last_step")]
        last: String,
        level: ChatGroupLevel,
        /// Os arquivos da bancada que o trecho editou, os chips embaixo da
        /// resposta (decisão 94).
        #[serde(default, skip_serializing_if = "Vec::is_empty")]
        files: Vec<ChatFile>,
    },
    Diff {
        from: Who,
        file: String,
        diff: Vec<String>,
    },
    /// A conversa entre agentes recolhida na bolha de quem acionou, como o
    /// pensamento: "conversa com revisor, chat-ui · 7 mensagens". Aberta, todas
    /// as mensagens em ordem; a entrega de cada um fica fora, na linha do tempo
    /// (decisão 83).
    #[serde(rename_all = "snake_case")]
    Conversation {
        /// Quem acionou.
        from: Who,
        /// Os outros da troca, na ordem em que entraram.
        peers: Vec<String>,
        count: usize,
        summary: String,
        /// Alguém da troca ainda não entregou.
        ongoing: bool,
        live: Option<ChatLive>,
        /// O id de quem faz o `live`.
        live_by: Option<String>,
        /// As `message_key` de dentro: a citação acha o bloco por elas.
        keys: Vec<String>,
        open: bool,
        /// Vazio fechado.
        messages: Vec<TalkMessage>,
    },
    /// O que você respondeu a uma pergunta do agente: bolha sua, à direita,
    /// no meio do turno dele. `to` é o agente que perguntou.
    #[serde(rename_all = "snake_case")]
    Answer {
        to: Who,
        #[serde(with = "iso")]
        #[schemars(with = "String")]
        at: SystemTime,
        refused: bool,
        items: Vec<ChatAnswer>,
    },
    /// O agente usou uma skill: passo próprio, fora da capa dos outros.
    Skill { from: Who, name: String },
    /// Uma mudança de skills que você fez, como linha discreta na conversa
    /// (`skills_note`). `node` é o agente de que se trata; sem ele, a bancada.
    #[serde(rename_all = "snake_case")]
    SkillsNote {
        text: String,
        action: SkillsAction,
        skills: Vec<String>,
        node: Option<String>,
        #[serde(with = "iso")]
        #[schemars(with = "String")]
        at: SystemTime,
    },
    /// O nó abriu algo na prévia: um aviso depois do turno dele, que leva à aba
    /// (decisão 152). `tab` é a aba como a janela de prévia a guarda. Só o
    /// celular o desenha.
    #[serde(rename_all = "snake_case")]
    Preview {
        node: String,
        tab: String,
        #[serde(with = "iso")]
        #[schemars(with = "String")]
        at: SystemTime,
    },
    /// A linha de status no fim da bolha ao vivo.
    Status { from: Who, live: ChatLive },
    /// O agente trabalha e ainda não gravou nada: bolha só de status.
    Typing { from: Who },
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "snake_case")]
pub struct ChatBlock {
    pub id: String,
    pub message_key: String,
    #[serde(flatten)]
    pub kind: BlockKind,
    pub first: bool,
    pub last: bool,
    /// Um degrau de recuo por nível: o passo que pertence a uma capa entra um tab,
    /// e cada um fica na SUA caixinha, separadas por um respiro (ADR-050).
    pub depth: u8,
    /// Da conversa privada com o agente, fora da Geral (decisão 63).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub private: bool,
    /// Qual balão do turno: cada vez que o agente volta a falar depois de
    /// trabalhar, a fala chega como mensagem nova, não como mais um pedaço do
    /// mesmo balão (decisão 70). O 0 leva o cabeçalho; os outros, não.
    #[serde(default, skip_serializing_if = "is_zero")]
    pub bubble: u16,
}

#[allow(clippy::trivially_copy_pass_by_ref)]
fn is_zero(n: &u16) -> bool {
    *n == 0
}

#[allow(clippy::trivially_copy_pass_by_ref)]
fn is_zero_count(n: &usize) -> bool {
    *n == 0
}

impl ChatBlock {
    fn new(id: String, message_key: &str, kind: BlockKind, depth: u8) -> ChatBlock {
        ChatBlock {
            id,
            message_key: message_key.to_owned(),
            kind,
            first: true,
            last: true,
            depth,
            private: false,
            bubble: 0,
        }
    }

    /// Uma linha solta, que é a sua própria mensagem.
    pub(super) fn note(id: String, kind: BlockKind) -> ChatBlock {
        let key = id.clone();
        ChatBlock::new(id, &key, kind, 0)
    }

    /// De quem é a linha; aviso não é fala de ninguém.
    pub fn participant(&self) -> Option<&Who> {
        match &self.kind {
            BlockKind::Prompt { to, .. } | BlockKind::Answer { to, .. } => Some(to),
            BlockKind::Header { from, .. }
            | BlockKind::Prose { from, .. }
            | BlockKind::Code { from, .. }
            | BlockKind::Step { from, .. }
            | BlockKind::Group { from, .. }
            | BlockKind::Diff { from, .. }
            | BlockKind::Conversation { from, .. }
            | BlockKind::Skill { from, .. }
            | BlockKind::Status { from, .. }
            | BlockKind::Typing { from } => Some(from),
            BlockKind::SkillsNote { .. } | BlockKind::Preview { .. } => None,
        }
    }

    /// Bolha do usuário fica à direita; a de qualquer agente, à esquerda.
    pub fn aligns_right(&self) -> bool {
        matches!(
            &self.kind,
            BlockKind::Prompt { from: None, .. } | BlockKind::Answer { .. }
        )
    }
}

/// O turno em curso de um agente: o id e o que ele diz estar fazendo.
#[derive(Debug, Clone, PartialEq)]
pub struct LiveStatus {
    pub turn_id: String,
    pub status: ChatLive,
}

/// O que a montagem das linhas precisa.
pub struct BuildInput<'a> {
    pub messages: &'a [ChatMessage],
    /// O turno em curso de cada agente, por id do agente.
    pub live: &'a BTreeMap<String, LiveStatus>,
    /// Quem trabalha sem turno gravado.
    pub typing: &'a [ChatParticipant],
    /// Os ids dos passos que o usuário abriu — todo o resto fica só no título.
    /// Passo sem nada além do título é sempre inteiro, e passo com diff nunca
    /// recolhe.
    pub expanded: &'a BTreeSet<String>,
    pub groups: &'a BTreeMap<String, ChatGroupLevel>,
    pub prices: &'a PriceTable,
    /// As `message_key` da conversa privada com algum agente (decisão 63).
    pub private: &'a BTreeSet<String>,
    /// Os envios que ainda não puderam ir, por `message_key`.
    pub held: &'a BTreeMap<String, Hold>,
    /// Recolher a conversa entre agentes na bolha de quem acionou (decisão
    /// 83). A conversa de um nó só não recolhe: lá o pedido do outro agente e
    /// o turno inteiro dele são o assunto.
    pub talks: bool,
    /// A pasta da bancada, a dada e a real: a capa diz os arquivos dela que
    /// o trecho editou. Vazia, não diz nenhum.
    pub roots: &'a [String],
}

/// A troca entra na bolha de quem acionou, um degrau para dentro, e logo depois
/// dela: com duas conversas em paralelo, a ordem do relógio intercalaria as duas
/// trocas e cada uma viraria um pedaço de trilho solto, longe da sua bolha.
/// Bolha fora da janela carregada: a troca fica onde estava, como linha solta.
fn nest_exchanges(blocks: Vec<ChatBlock>, hosts: &BTreeMap<String, String>) -> Vec<ChatBlock> {
    let present: BTreeSet<&str> = blocks
        .iter()
        .filter(|b| !hosts.contains_key(&b.message_key))
        .map(|b| b.message_key.as_str())
        .collect();
    let host_of = |block: &ChatBlock| {
        hosts
            .get(&block.message_key)
            .filter(|h| present.contains(h.as_str()))
            .cloned()
    };
    let mut children: BTreeMap<String, Vec<ChatBlock>> = BTreeMap::new();
    let mut base: Vec<ChatBlock> = Vec::new();
    for mut block in blocks.iter().cloned() {
        match host_of(&block) {
            Some(host) => {
                block.message_key.clone_from(&host);
                block.depth = block.depth.max(1);
                children.entry(host).or_default().push(block);
            }
            None => base.push(block),
        }
    }
    let mut out = Vec::with_capacity(blocks.len());
    for (index, block) in base.iter().enumerate() {
        out.push(block.clone());
        let ends_run = base
            .get(index + 1)
            .is_none_or(|next| next.message_key != block.message_key);
        if ends_run && let Some(mine) = children.remove(&block.message_key) {
            // A linha de status fecha a bolha ao vivo: a troca entra antes dela.
            let status = out.pop_if(|b| matches!(b.kind, BlockKind::Status { .. }));
            let bubble = block.bubble;
            out.extend(mine.into_iter().map(|mut child| {
                child.bubble = bubble;
                child
            }));
            out.extend(status);
        }
    }
    out
}

/// O bloco de uma troca, no lugar da primeira mensagem dela; o
/// [`nest_exchanges`] o leva para a bolha de quem acionou.
fn talk_block(input: &BuildInput, talks: &Talks, at: usize) -> ChatBlock {
    let talk = &talks.talks[at];
    let open = input.expanded.contains(&talk.id);
    let members: Vec<&ChatMessage> = talk.members.iter().map(|&i| &input.messages[i]).collect();
    let mut peers: Vec<String> = Vec::new();
    for message in &members {
        let ids = match message {
            ChatMessage::Prompt { to, from, .. } => {
                vec![
                    to.id.clone(),
                    from.as_deref()
                        .map(talk::id_of)
                        .unwrap_or_default()
                        .to_owned(),
                ]
            }
            ChatMessage::Reply { from, turn, .. } => vec![
                from.id.clone(),
                turn.from
                    .as_deref()
                    .map(talk::id_of)
                    .unwrap_or_default()
                    .to_owned(),
            ],
            ChatMessage::Pending { .. } => Vec::new(),
        };
        for id in ids {
            if !id.is_empty() && id != talk.from.id && !peers.contains(&id) {
                peers.push(id);
            }
        }
    }
    let messages = if open {
        members
            .iter()
            .filter_map(|m| {
                talk::message(m, input.messages, input.live, |id| {
                    input.expanded.contains(id)
                })
            })
            .collect()
    } else {
        Vec::new()
    };
    ChatBlock::new(
        talk.id.clone(),
        &talk.id,
        BlockKind::Conversation {
            from: talk.from.clone(),
            summary: talk::line(&peers, members.len()),
            peers,
            count: members.len(),
            ongoing: talk.ongoing,
            live: talk.live.clone(),
            live_by: talk.live_by.clone(),
            keys: members.iter().map(|m| m.key()).collect(),
            open,
            messages,
        },
        // Solto (ninguém da janela acionou) é item próprio; na bolha de quem
        // acionou, o `nest_exchanges` põe o degrau.
        0,
    )
}

/// A thread inteira em linhas.
pub fn build(input: &BuildInput) -> Vec<ChatBlock> {
    let mut out: Vec<ChatBlock> = Vec::new();
    let talks = if input.talks {
        talk::talks(input.messages, input.live)
    } else {
        talk::Talks::default()
    };
    for (index, message) in input.messages.iter().enumerate() {
        if talks.hidden.contains(&index) {
            continue;
        }
        if let Some(&at) = talks.member_of.get(&index) {
            if talks.talks[at].members.first() == Some(&index) {
                out.push(talk_block(input, &talks, at));
            }
            continue;
        }
        let key = message.key();
        // Contínua é a que vem logo depois de uma fala do mesmo destinatário (ou é
        // a primeira): não precisa de marca.
        let previous = index.checked_sub(1).map(|i| &input.messages[i]);
        let mention = previous.is_some_and(|p| p.participant_id() != message.participant_id());
        match message {
            ChatMessage::Prompt {
                to,
                text,
                at,
                quote,
                from,
                attachments: cached,
                quoted,
                ..
            } => {
                let attachments = images::attachments(text, cached);
                let (text, quotes) = shown(text, quoted.as_ref());
                let (text, images) = images::split(&text);
                out.push(ChatBlock::new(
                    key.clone(),
                    &key,
                    BlockKind::Prompt {
                        to: to.who(),
                        from: from.clone(),
                        text,
                        at: *at,
                        quote: quote.clone(),
                        pending: false,
                        waits: None,
                        mention,
                        images: images.max(attachments.len()),
                        attachments,
                        quotes,
                    },
                    0,
                ));
            }
            ChatMessage::Pending {
                to,
                text,
                at,
                quote,
                quoted,
            } => {
                let attachments = images::attachments(text, &[]);
                let (text, quotes) = shown(text, quoted.as_ref());
                let (text, images) = images::split(&text);
                out.push(ChatBlock::new(
                    key.clone(),
                    &key,
                    BlockKind::Prompt {
                        to: to.who(),
                        from: None,
                        text,
                        at: *at,
                        quote: quote.clone(),
                        pending: true,
                        waits: input.held.get(&key).copied(),
                        mention,
                        images,
                        attachments,
                        quotes,
                    },
                    0,
                ));
            }
            ChatMessage::Reply { from, turn, quote } => {
                let to = talks.delivered.get(&key).cloned();
                reply_rows(&mut out, input, &key, from, turn, quote.clone(), to);
            }
        }
    }
    let hosts: BTreeMap<String, String> = talks
        .talks
        .iter()
        .filter_map(|t| t.host.clone().map(|host| (t.id.clone(), host)))
        .collect();
    let mut out = nest_exchanges(out, &hosts);
    for agent in input.typing {
        let key = format!("t|{}", agent.id);
        out.push(ChatBlock::new(
            key.clone(),
            &key,
            BlockKind::Typing { from: agent.who() },
            0,
        ));
    }
    // A troca que mora numa bolha privada é privada com ela: o canal vai pela
    // chave da bolha, depois de a troca entrar nela.
    for block in &mut out {
        block.private = input.private.contains(&block.message_key);
    }
    positioned(&mut out);
    out
}

/// Os passos seguidos, com nada entre eles: dois ou mais ganham capa, e a capa
/// decide quanto deles aparece.
struct Rows<'a> {
    rows: Vec<ChatBlock>,
    index: usize,
    key: &'a str,
    turn_id: &'a str,
    agent: Who,
    run: Vec<(ChatStep, String)>,
    bubble: u16,
    /// O balão de agora já tem fala: o próximo trabalho abre outro.
    spoke: bool,
}

impl Rows<'_> {
    fn add(&mut self, kind: BlockKind, id: Option<String>, depth: u8) {
        let fresh = id.is_none();
        let id = id.unwrap_or_else(|| format!("b|{}|{}", self.turn_id, self.index));
        let mut block = ChatBlock::new(id, self.key, kind, depth);
        block.bubble = self.bubble;
        self.rows.push(block);
        if fresh {
            self.index += 1;
        }
    }

    /// Todo trecho de passos — comando, leitura, edição, pensamento — vira uma
    /// capa recolhida, mesmo de um passo só: a bolha mostra o que o agente disse,
    /// e o que ele fez fica a um clique.
    fn flush_run(&mut self, input: &BuildInput) {
        let run = std::mem::take(&mut self.run);
        if run.is_empty() {
            return;
        }
        let group_id = format!("g|{}", &run[0].1[2..]);
        let level = input
            .groups
            .get(&group_id)
            .copied()
            .unwrap_or(ChatGroupLevel::Summary);
        let last = run.last().map(|(s, _)| s.text.clone()).unwrap_or_default();
        let steps: Vec<&ChatStep> = run.iter().map(|(s, _)| s).collect();
        self.add(
            BlockKind::Group {
                from: self.agent.clone(),
                count: run.len(),
                summary: summary(&steps),
                last,
                level,
                files: edited_files(&steps, input.roots),
            },
            Some(group_id),
            0,
        );
        if !level.shows_steps() {
            return;
        }
        // Quem manda no passo é sempre o `expanded`, mesmo em `details`: o nível
        // ABRE os passos (o `view` põe os ids lá) e sai da frente, senão fechar um
        // deles não teria efeito nenhum (ADR-053).
        for (step, id) in &run {
            let open = input.expanded.contains(id);
            let kind = match &step.diff {
                // A edição aberta é o diff dela, na caixa do diff.
                Some(diff) if open && !diff.is_empty() => BlockKind::Diff {
                    from: self.agent.clone(),
                    file: step.text.clone(),
                    diff: diff.clone(),
                },
                _ => BlockKind::Step {
                    from: self.agent.clone(),
                    step: step.clone(),
                    expanded: !step.is_expandable() || open,
                },
            };
            self.add(kind, Some(id.clone()), 1);
        }
    }
}

fn reply_rows(
    out: &mut Vec<ChatBlock>,
    input: &BuildInput,
    key: &str,
    from: &ChatParticipant,
    turn: &super::model::ChatTurn,
    quote: Option<ChatQuote>,
    to: Option<String>,
) {
    let agent = from.who();
    let status = input
        .live
        .get(&from.id)
        .filter(|live| live.turn_id == turn.id)
        .map(|live| live.status.clone());
    let header = ChatBlock::new(
        format!("h|{}", turn.id),
        key,
        BlockKind::Header {
            from: agent.clone(),
            at: if status.is_none() {
                Some(turn.reply_at.unwrap_or(turn.prompt_at))
            } else {
                None
            },
            quote,
            cost: ChatCost::new(&turn.usage, input.prices),
            to,
        },
        0,
    );
    let mut rows = Rows {
        rows: vec![header],
        index: 0,
        key,
        turn_id: &turn.id,
        agent: agent.clone(),
        run: Vec::new(),
        bubble: 0,
        spoke: false,
    };
    for part in turn.chain() {
        match part {
            ChatPart::Text(text) => {
                rows.flush_run(input);
                for kind in split(&text, &agent) {
                    rows.add(kind, None, 0);
                }
                rows.spoke = true;
            }
            // A sua resposta corta a bolha dele: ela entra como balão seu, e o
            // que ele disser depois abre outro.
            ChatPart::Answer(answers) => {
                rows.flush_run(input);
                // A pergunta é fala dele; a resposta, sua.
                for kind in split(&asked(&answers.items), &agent) {
                    rows.add(kind, None, 0);
                }
                rows.bubble += 1;
                rows.add(
                    BlockKind::Answer {
                        to: agent.clone(),
                        at: answers.at,
                        refused: answers.refused,
                        items: answers.items,
                    },
                    None,
                    0,
                );
                rows.bubble += 1;
                rows.spoke = false;
            }
            ChatPart::Step(step) => {
                let step = send_titled(step, turn);
                if rows.spoke {
                    rows.bubble += 1;
                    rows.spoke = false;
                }
                let id = format!("b|{}|{}", turn.id, rows.index);
                if let Some(name) = step.skill.clone() {
                    rows.flush_run(input);
                    rows.add(
                        BlockKind::Skill {
                            from: agent.clone(),
                            name,
                        },
                        Some(id),
                        0,
                    );
                    rows.index += 1;
                    continue;
                }
                rows.run.push((step, id));
                rows.index += 1;
            }
        }
    }
    // Ao vivo, o que ele está fazendo é o "digitando" do fim da conversa: o
    // trabalho depois da última fala só entra no balão junto com a fala
    // seguinte, e um turno sem fala ainda não tem balão (decisão 70).
    if status.is_some() {
        if !rows.spoke && rows.bubble == 0 {
            return;
        }
        out.extend(rows.rows);
        return;
    }
    rows.flush_run(input);
    out.extend(rows.rows);
}

/// As perguntas, como o agente as fez: uma linha cada, com o tipo da escolha.
fn asked(items: &[ChatAnswer]) -> String {
    let lines: Vec<String> = items
        .iter()
        .map(|item| {
            let header = item
                .header
                .as_deref()
                .map(|h| format!("**{h}** · "))
                .unwrap_or_default();
            let kind = if item.multi {
                "escolha uma ou mais"
            } else {
                "escolha uma"
            };
            format!("- {header}{} ({kind})", item.question)
        })
        .collect();
    let lead = if items.len() == 1 {
        "Perguntou:"
    } else {
        "Fez estas perguntas:"
    };
    format!("{lead}\n\n{}", lines.join("\n"))
}

/// O texto da bolha do prompt: com citações de arquivo, só o que foi digitado
/// (os blocos de código delas viram chips); sem, o texto como veio.
fn shown(text: &str, quoted: Option<&Quoted>) -> (String, Vec<FileQuote>) {
    let text = crate::features::speech::without_brief(text);
    match quoted {
        Some(q) => (q.text.clone(), q.quotes.clone()),
        None => (text.to_owned(), Vec::new()),
    }
}

/// O `egeon send` na bolha diz o que foi na conversa (decisão 83): "Pediu ao
/// papo", ou "Respondeu ao claude" quando vai para quem mandou o turno. O
/// comando cru fica no detalhe.
pub(super) fn send_titled(mut step: ChatStep, turn: &super::model::ChatTurn) -> ChatStep {
    let Some(to) = step.send_to.as_deref() else {
        return step;
    };
    // Alvo com crase é o `egeon send` citado num texto, gravado como envio
    // antes de a leitura do comando aprender a recusá-lo.
    if to.contains('`') {
        step.send_to = None;
        return step;
    }
    let id = talk::id_of(to).to_owned();
    let back = turn.from.as_deref().map(talk::id_of) == Some(id.as_str());
    step.text = if back {
        format!("Respondeu ao {id}")
    } else {
        format!("Pediu ao {id}")
    };
    // O que se mostra aberto é a mensagem: o detalhe gravado antes da correção
    // do heredoc traz o `egeon trace` depois da marca, e a saída de um envio
    // que deu certo é só o recibo JSON.
    if let Some(detail) = step.detail.as_mut()
        && let Some(cut) = detail.split('\n').position(|l| l.trim() == "MB")
    {
        *detail = detail.split('\n').take(cut).collect::<Vec<_>>().join("\n");
    }
    if !step.is_error {
        step.output = None;
    }
    step
}

/// O que um trecho de passos fez, por tipo, na ordem em que cada tipo apareceu:
/// "Pensou, executou 3 comandos e editou 2 arquivos". Arquivo conta uma vez, por
/// mais que seja lido ou editado de novo.
pub fn summary(steps: &[&ChatStep]) -> String {
    #[derive(PartialEq, Eq, Clone, Copy)]
    enum Kind {
        Think,
        Command,
        Edit,
        Read,
        Send,
        Search,
        Web,
        Agent,
        Compact,
        Slash,
        Other,
    }
    let kind_of = |step: &ChatStep| match step.glyph.as_str() {
        ChatStep::THINKING => Kind::Think,
        // O comando de barra que o agente ACP roda sem responder: não é
        // ferramenta, e "usou 1 ferramenta" esconderia o que aconteceu.
        "→" if step.text == ChatStep::COMPACTED => Kind::Compact,
        "→" if step.text.starts_with('/') && step.text.ends_with(" executado") => Kind::Slash,
        "$" => Kind::Command,
        "±" => Kind::Edit,
        "⇄" => Kind::Send,
        _ if step.text.starts_with("read ") => Kind::Read,
        _ => match step.text.as_str() {
            "Grep" | "Glob" | "LS" => Kind::Search,
            "WebSearch" | "WebFetch" => Kind::Web,
            "Task" | "Agent" => Kind::Agent,
            _ => Kind::Other,
        },
    };
    let mut order: Vec<Kind> = Vec::new();
    let mut counts: BTreeMap<u8, BTreeSet<String>> = BTreeMap::new();
    for (index, step) in steps.iter().enumerate() {
        let kind = kind_of(step);
        if !order.contains(&kind) {
            order.push(kind);
        }
        // Arquivo pelo nome; o resto, um por passo.
        let item = match kind {
            Kind::Edit | Kind::Read => step.text.clone(),
            _ => index.to_string(),
        };
        counts.entry(kind as u8).or_default().insert(item);
    }
    let plural = |n: usize, one: &str, many: &str| {
        if n == 1 {
            format!("1 {one}")
        } else {
            format!("{n} {many}")
        }
    };
    let phrases: Vec<String> = order
        .iter()
        .map(|kind| {
            let n = counts.get(&(*kind as u8)).map_or(0, BTreeSet::len);
            match kind {
                Kind::Think => "pensou".to_owned(),
                Kind::Command => format!("executou {}", plural(n, "comando", "comandos")),
                Kind::Edit => format!("editou {}", plural(n, "arquivo", "arquivos")),
                Kind::Read => format!("leu {}", plural(n, "arquivo", "arquivos")),
                Kind::Send => format!("enviou {}", plural(n, "mensagem", "mensagens")),
                Kind::Search => "buscou no código".to_owned(),
                Kind::Web => "pesquisou na web".to_owned(),
                Kind::Agent => format!("chamou {}", plural(n, "agente", "agentes")),
                Kind::Compact => "compactou a conversa".to_owned(),
                Kind::Slash => format!(
                    "rodou {}",
                    plural(n, "comando de barra", "comandos de barra")
                ),
                Kind::Other => format!("usou {}", plural(n, "ferramenta", "ferramentas")),
            }
        })
        .collect();
    let mut text = match phrases.as_slice() {
        [] => String::new(),
        [only] => only.clone(),
        [init @ .., last] => format!("{} e {last}", init.join(", ")),
    };
    if let Some(first) = text.chars().next() {
        text.replace_range(..first.len_utf8(), &first.to_uppercase().to_string());
    }
    text
}

/// A prosa em linhas: parágrafos, títulos e listas seguidos numa linha só; cada
/// bloco de código na sua.
pub fn split(text: &str, agent: &Who) -> Vec<BlockKind> {
    let mut out = Vec::new();
    let mut run: Vec<MdBlock> = Vec::new();
    for block in markdown::blocks(text) {
        if let MdBlock::Code { language, text } = block {
            if !run.is_empty() {
                out.push(BlockKind::Prose {
                    from: agent.clone(),
                    blocks: std::mem::take(&mut run),
                });
            }
            let spans = code_spans(language.as_deref(), &text);
            out.push(BlockKind::Code {
                from: agent.clone(),
                language,
                code: text,
                spans,
            });
        } else {
            run.push(block);
        }
    }
    if !run.is_empty() {
        out.push(BlockKind::Prose {
            from: agent.clone(),
            blocks: run,
        });
    }
    out
}

/// O realce de um bloco de código, uma lista de trechos por linha. A linguagem é
/// a do rótulo da cerca (` ```swift `); sem rótulo ou desconhecida, sem cor.
pub fn code_spans(language: Option<&str>, code: &str) -> Vec<Vec<Token>> {
    let language = language.map_or(Language::Plain, Language::named);
    code.split('\n')
        .map(|line| tokens(line, language))
        .collect()
}

/// Marca a primeira e a última linha de cada balão: mesma mensagem e mesmo
/// [`ChatBlock::bubble`].
pub fn positioned(blocks: &mut [ChatBlock]) {
    let keys: Vec<(String, u16)> = blocks
        .iter()
        .map(|b| (b.message_key.clone(), b.bubble))
        .collect();
    for i in 0..blocks.len() {
        blocks[i].first = i == 0 || keys[i - 1] != keys[i];
        blocks[i].last = i == blocks.len() - 1 || keys[i + 1] != keys[i];
    }
}
