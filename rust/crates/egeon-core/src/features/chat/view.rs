//! A visão do chat de uma bancada: o que o ator guarda para montar a thread, o
//! diff de linhas que vai para a UI e as ações que a UI manda (abrir um passo,
//! carregar mais histórico, limpar).
//!
//! # O contrato do canal `/ui`
//!
//! A cada mudança o ator chama [`ChatView::rebuild`] com o que leu (histórico,
//! cauda do transcript, atividade dos terminais); quando algo mudou ele devolve um
//! [`ChatUpdate`], que serializa numa linha NDJSON:
//!
//! ```json
//! {"topic":"chat/w1","workbench":"w1","rev":7,"ops":[
//!   {"op":"remove","id":"b|u1|2"},
//!   {"op":"insert","index":7,"block":{…}},
//!   {"op":"update","block":{…}}]}
//! ```
//!
//! O tópico é por bancada: `chat/<id da bancada>` (decisão 29). Além dos blocos há
//! dois ops de estado, que sempre levam o valor inteiro: `participants`, a barra
//! de quem está na conversa com o estado de cada um, `queues`, as filas da
//! bancada (`{"op":"queues","list":[{id,summary,asking}]}`) e `permissions`, a
//! bandeja com os pedidos abertos, empilhados como no Swift
//! (`{"op":"permissions","list":[{…}]}`).
//!
//! `reset` leva a lista inteira e vale na primeira entrega, quando a ordem dos
//! ids comuns muda (a resposta ao vivo muda de hora e pode trocar de lugar), na
//! limpeza e quando a janela de histórico cresce. Fora isso: `remove` por id,
//! `insert` com o índice na lista FINAL (em ordem crescente, depois dos
//! `remove`) e `update` do mesmo id com o conteúdo novo — o mesmo critério do
//! `ChatThreadController.apply` do Swift. `rev` sobe um por evento; quem perder um
//! `rev` pede o [`ChatView::snapshot`].

use std::collections::{BTreeMap, BTreeSet};
use std::time::SystemTime;

use serde::{Deserialize, Serialize};

use super::blocks::{
    BlockKind, BuildInput, ChatBlock, ChatGroupLevel, ChatLive, LiveStatus, build as build_blocks,
};
use super::model::{ChatPart, ChatRecord, ChatSendMark, ChatTurn, Quoted};
use super::notes::{self, ChatNote};
use super::thread::{
    ChatMessage, ChatParticipant, ParticipantInfo, Pending, QueueInfo, build_with_pending,
};
use crate::features::activity::model::Activity;
use crate::features::agent::claude::transcript::{LastBlock, LiveTurn};
use crate::features::dispatch::Hold;
use crate::features::usage::PriceTable;
use crate::protocol::replies::{ChatState, PermissionCard};
use crate::protocol::route_replies::{ChatBlockRow, ChatMessageRow, ChatQuoteRow};

/// Conversa longa tem milhares de turnos; a UI só desenha o visível, mas medir
/// todos na primeira montagem pesa e ninguém rola até lá. Entra o fim, e a janela
/// cresce quando o usuário rola até o começo do que há — como o WhatsApp
/// carregando mensagens antigas.
pub const WINDOW_STEP: usize = 60;

/// Quantos envios recentes por agente decidem o canal de um turno ainda não
/// gravado (decisão 63).
pub const SEND_MARKS: usize = 20;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum BlockOp {
    Reset {
        blocks: Vec<ChatBlock>,
    },
    /// A barra de quem está na conversa.
    Participants {
        list: Vec<ParticipantInfo>,
    },
    /// As filas da bancada, para a seção FILAS da coluna.
    Queues {
        list: Vec<QueueInfo>,
    },
    /// Os pedidos de permissão em aberto, na ordem do `PermissionDesk`; vazia,
    /// a bandeja some.
    Permissions {
        list: Vec<PermissionCard>,
    },
    Remove {
        id: String,
    },
    Insert {
        index: usize,
        block: ChatBlock,
    },
    Update {
        block: ChatBlock,
    },
}

/// Uma linha do canal `/ui`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, schemars::JsonSchema)]
pub struct ChatUpdate {
    pub topic: String,
    pub workbench: String,
    pub rev: u64,
    pub ops: Vec<BlockOp>,
}

/// O que um refresh lê de fora.
pub struct ThreadInput<'a> {
    pub participants: &'a [ChatParticipant],
    pub records: &'a [ChatRecord],
    /// O turno em curso de cada agente, lido da cauda do transcript.
    pub live: &'a BTreeMap<String, LiveTurn>,
    pub prices: &'a PriceTable,
    /// Os avisos soltos da bancada (mudança de skills), por hora.
    pub notes: &'a [ChatNote],
    /// A pasta da bancada (a dada e a real); vazia, a capa não lista
    /// arquivos.
    pub roots: &'a [String],
}

pub struct ChatView {
    workbench: String,
    /// A conversa de um nó só (o card do agente sem terminal): os turnos dele,
    /// de quem quer que tenha pedido, sem recolher a troca entre agentes. O
    /// tópico é `chat/<bancada>/<nó>`.
    solo: Option<String>,
    rev: u64,
    loaded_messages: usize,
    /// A janela que o usuário pediu, rolando ou indo a uma mensagem. A que as
    /// mensagens novas alargam passa dela no máximo um [`WINDOW_STEP`].
    requested: usize,
    loading_more: bool,
    expanded: BTreeSet<String>,
    groups: BTreeMap<String, ChatGroupLevel>,
    pending: Vec<Pending>,
    /// Os envios, por `(agente, texto)`, que esperam o turno dele acabar.
    held: BTreeMap<(String, String), Hold>,
    messages: Vec<ChatMessage>,
    blocks: Vec<ChatBlock>,
    participants: Vec<ParticipantInfo>,
    /// A lista como veio, antes de o turno ao vivo trocar o "trabalhando…" de
    /// quem trabalha pelo que ele faz agora ([`ChatView::doing`]).
    given: Vec<ParticipantInfo>,
    /// O que cada agente que trabalha faz agora: "pensando…", "executando…".
    doing: BTreeMap<String, String>,
    queues: Vec<QueueInfo>,
    permissions: Vec<PermissionCard>,
    /// Os envios recentes pelo chat, por agente: o canal do turno ao vivo.
    sends: BTreeMap<String, Vec<ChatSendMark>>,
    /// As citações dos envios que vão sair, pelo texto: a entrega diz só o
    /// texto, e o eco e a marca as pegam daqui.
    quoted: Vec<(String, Quoted)>,
}

impl ChatView {
    pub fn new(workbench: &str) -> ChatView {
        ChatView {
            workbench: workbench.to_owned(),
            solo: None,
            rev: 0,
            loaded_messages: WINDOW_STEP,
            requested: WINDOW_STEP,
            loading_more: false,
            expanded: BTreeSet::new(),
            groups: BTreeMap::new(),
            pending: Vec::new(),
            held: BTreeMap::new(),
            messages: Vec::new(),
            blocks: Vec::new(),
            participants: Vec::new(),
            given: Vec::new(),
            doing: BTreeMap::new(),
            queues: Vec::new(),
            permissions: Vec::new(),
            sends: BTreeMap::new(),
            quoted: Vec::new(),
        }
    }

    /// A conversa do nó `node`, para o card dele.
    pub fn for_node(workbench: &str, node: &str) -> ChatView {
        ChatView {
            solo: Some(node.to_owned()),
            ..ChatView::new(workbench)
        }
    }

    /// O tópico do canal desta bancada, ou do nó.
    pub fn topic(&self) -> String {
        match &self.solo {
            Some(node) => format!("chat/{}/{node}", self.workbench),
            None => format!("chat/{}", self.workbench),
        }
    }

    fn update(&mut self, ops: Vec<BlockOp>) -> ChatUpdate {
        self.rev += 1;
        ChatUpdate {
            topic: self.topic(),
            workbench: self.workbench.clone(),
            rev: self.rev,
            ops,
        }
    }

    pub fn participants(&self) -> &[ParticipantInfo] {
        &self.participants
    }

    pub fn queues(&self) -> &[QueueInfo] {
        &self.queues
    }

    pub fn permissions(&self) -> &[PermissionCard] {
        &self.permissions
    }

    /// A barra de quem está na conversa mudou? Só sai evento quando a lista (ou o
    /// estado de alguém) é outra.
    pub fn set_participants(&mut self, list: Vec<ParticipantInfo>) -> Option<ChatUpdate> {
        self.given = list;
        let op = self.participants_op()?;
        Some(self.update(vec![op]))
    }

    /// A lista que a UI vê: quem trabalha diz o que faz agora, no lugar do
    /// "trabalhando…" genérico. Sai op só se mudou.
    fn participants_op(&mut self) -> Option<BlockOp> {
        let list: Vec<ParticipantInfo> = self
            .given
            .iter()
            .cloned()
            .map(|mut p| {
                if p.activity == "working"
                    && let Some(doing) = self.doing.get(&p.id)
                {
                    p.status.clone_from(doing);
                }
                p
            })
            .collect();
        if list == self.participants {
            return None;
        }
        self.participants = list.clone();
        Some(BlockOp::Participants { list })
    }

    /// As filas da bancada mudaram?
    pub fn set_queues(&mut self, list: Vec<QueueInfo>) -> Option<ChatUpdate> {
        if list == self.queues {
            return None;
        }
        self.queues = list.clone();
        Some(self.update(vec![BlockOp::Queues { list }]))
    }

    /// A bandeja de permissão mudou? Lista vazia a esvazia.
    pub fn set_permissions(&mut self, list: Vec<PermissionCard>) -> Option<ChatUpdate> {
        if list == self.permissions {
            return None;
        }
        self.permissions = list.clone();
        Some(self.update(vec![BlockOp::Permissions { list }]))
    }

    pub fn blocks(&self) -> &[ChatBlock] {
        &self.blocks
    }

    pub fn messages(&self) -> &[ChatMessage] {
        &self.messages
    }

    /// Os agentes com envio seu ainda sem confirmação.
    pub fn awaiting(&self) -> BTreeSet<String> {
        self.pending.iter().map(|p| p.target.clone()).collect()
    }

    /// O destino e o texto do envio de chave `key`, enquanto ele espera.
    pub fn pending_of(&self, key: &str) -> Option<(String, String)> {
        self.messages.iter().find_map(|m| match m {
            ChatMessage::Pending { to, text, .. } if m.key() == key => {
                Some((to.id.clone(), text.clone()))
            }
            _ => None,
        })
    }

    /// Mudou o que espera para ir, ou o motivo?
    pub fn set_held(&mut self, held: &BTreeMap<(String, String), Hold>) -> bool {
        if &self.held == held {
            return false;
        }
        self.held.clone_from(held);
        true
    }

    pub fn pending_count(&self) -> usize {
        self.pending.len()
    }

    pub fn loaded_messages(&self) -> usize {
        self.loaded_messages
    }

    pub fn expanded_steps(&self) -> &BTreeSet<String> {
        &self.expanded
    }

    pub fn group_levels(&self) -> &BTreeMap<String, ChatGroupLevel> {
        &self.groups
    }

    pub fn rev(&self) -> u64 {
        self.rev
    }

    // ---- montagem ----------------------------------------------------------

    /// Cruza transcripts, ordena, cita, monta as linhas e devolve o que mudou
    /// desde a última vez; `None` quando nada mudou — o tique de 1 s sem mudança
    /// não monta nem manda nada.
    pub fn rebuild(&mut self, input: &ThreadInput) -> Option<ChatUpdate> {
        // Só a lista de participantes é cortada: registros e turnos ao vivo
        // são lidos por agente, e cloná-los a cada remontagem pesaria com o
        // histórico longo.
        if let Some(node) = &self.solo {
            let participants: Vec<ChatParticipant> = input
                .participants
                .iter()
                .filter(|p| &p.id == node)
                .cloned()
                .collect();
            return self.assemble(&ThreadInput {
                participants: &participants,
                ..*input
            });
        }
        self.assemble(input)
    }

    fn assemble(&mut self, input: &ThreadInput) -> Option<ChatUpdate> {
        let recorded: BTreeSet<String> = input.records.iter().map(ChatRecord::key).collect();
        let sends = &self.sends;
        let turns = |agent: &ChatParticipant| {
            turns_of(
                agent,
                input,
                sends.get(&agent.id).map_or(&[], Vec::as_slice),
            )
        };
        let (messages, pending) = build_with_pending(input.participants, &self.pending, turns);
        // O canal de cada mensagem: a conversa privada fica fora da Geral.
        let mut private: BTreeSet<String> = BTreeSet::new();
        for agent in input.participants.iter().filter(|p| p.is_agent) {
            for turn in turns(agent).iter().filter(|t| t.private) {
                private.insert(format!("p|{}", turn.id));
                private.insert(format!("r|{}", turn.id));
            }
        }
        for message in &messages {
            if let ChatMessage::Pending { to, at, .. } = message
                && pending
                    .iter()
                    .any(|p| p.private && p.target == to.id && p.sent_at == *at)
            {
                private.insert(message.key());
            }
        }

        let held: BTreeMap<String, Hold> = messages
            .iter()
            .filter_map(|m| match m {
                ChatMessage::Pending { to, text, .. } => {
                    let hold = self.held.get(&(to.id.clone(), text.clone()))?;
                    Some((m.key(), *hold))
                }
                _ => None,
            })
            .collect();

        // O turno ao vivo de cada agente que trabalha: o que ele faz agora vai
        // para a linha de "digitando" da UI (pelo status do participante). Quem trabalha e ainda não gravou nada do turno (ou não tem
        // transcript) ganha a bolha de "trabalhando…" solta no fim. Terminal
        // subindo não está respondendo a ninguém — a coluna já diz "preparando…",
        // e uma bolha ali era resposta a um prompt que não existe.
        let mut live_by_agent: BTreeMap<String, LiveStatus> = BTreeMap::new();
        let mut doing: BTreeMap<String, String> = BTreeMap::new();
        let mut typing: Vec<ChatParticipant> = Vec::new();
        for agent in input
            .participants
            .iter()
            .filter(|a| a.is_agent && matches!(a.activity, Activity::Working | Activity::Asking))
        {
            let fresh = |l: &&LiveTurn| !recorded.contains(&format!("{}#{}", agent.id, l.turn.id));
            if agent.activity == Activity::Working
                && let Some(live) = input.live.get(&agent.id).filter(fresh)
            {
                doing.insert(agent.id.clone(), live_status(live).doing());
            }
            let live = input
                .live
                .get(&agent.id)
                .filter(fresh)
                .filter(|l| l.turn.has_reply());
            match live {
                Some(live) => {
                    let status = if agent.activity == Activity::Asking {
                        ChatLive::Asking
                    } else {
                        live_status(live)
                    };
                    live_by_agent.insert(
                        agent.id.clone(),
                        LiveStatus {
                            turn_id: live.turn.id.clone(),
                            status,
                        },
                    );
                }
                None if agent.activity == Activity::Working => typing.push(agent.clone()),
                None => {}
            }
        }
        // Mensagem nova alarga a janela em vez de empurrá-la: o começo do que está
        // carregado não some debaixo de quem está lendo lá em cima.
        // Conta só o que entrou depois da última de antes: o histórico que chega
        // do disco por baixo dela é passado, e esse espera o usuário rolar.
        // Até um passo além do pedido: sem teto, a janela de um chat aberto o
        // dia inteiro cobria a conversa toda, e cada remontagem passava por ela.
        if let Some(last) = self.messages.last().map(ChatMessage::key)
            && let Some(at) = messages.iter().rposition(|m| m.key() == last)
        {
            self.loaded_messages =
                (self.loaded_messages + messages.len() - at - 1).min(self.requested + WINDOW_STEP);
        }
        let window_start = messages.len().saturating_sub(self.loaded_messages);
        let blocks = build_blocks(&BuildInput {
            messages: &messages[window_start..],
            live: &live_by_agent,
            typing: &typing,
            expanded: &self.expanded,
            groups: &self.groups,
            prices: input.prices,
            private: &private,
            held: &held,
            talks: self.solo.is_none(),
            roots: input.roots,
        });
        let blocks = notes::place(
            blocks,
            &messages[window_start..],
            input.notes,
            self.solo.as_deref(),
        );
        self.messages = messages;
        self.pending = pending;
        self.loading_more = false;
        self.doing = doing;
        let mut ops = diff_blocks(&self.blocks, &blocks);
        if !ops.is_empty() {
            self.blocks = blocks;
        }
        ops.extend(self.participants_op());
        if ops.is_empty() {
            return None;
        }
        Some(self.update(ops))
    }

    /// A lista inteira, para quem acabou de assinar ou perdeu um `rev`.
    pub fn snapshot(&self) -> ChatState {
        ChatState {
            rev: self.rev,
            blocks: self.blocks.clone(),
            participants: self.participants.clone(),
            queues: self.queues.clone(),
            permissions: self.permissions.clone(),
        }
    }

    /// O mesmo que [`ChatView::snapshot`], no formato do canal: um `reset` com a
    /// lista atual e o `rev` de agora. É o que o core manda a quem acabou de
    /// assinar o tópico ou pediu de novo por ter perdido um `rev`.
    pub fn reset_update(&self) -> ChatUpdate {
        ChatUpdate {
            topic: self.topic(),
            workbench: self.workbench.clone(),
            rev: self.rev,
            ops: vec![
                BlockOp::Reset {
                    blocks: self.blocks.clone(),
                },
                BlockOp::Participants {
                    list: self.participants.clone(),
                },
                BlockOp::Queues {
                    list: self.queues.clone(),
                },
                BlockOp::Permissions {
                    list: self.permissions.clone(),
                },
            ],
        }
    }

    // ---- ações da UI -------------------------------------------------------

    /// Clique no título de um passo (ou na capa de um grupo): abre ou recolhe. É
    /// também como a rota de teste alterna um passo sem clique. Quem chama
    /// refaz o [`ChatView::rebuild`] em seguida.
    /// Devolve `false` quando não há linha com esse id (nada muda).
    pub fn toggle_step(&mut self, id: &str) -> bool {
        let Some(at) = self.blocks.iter().position(|b| b.id == id) else {
            // O "ver mais" de uma mensagem da troca não é linha: mora no bloco
            // aberto da conversa (decisão 83).
            let inside = self.blocks.iter().any(|b| {
                matches!(&b.kind, BlockKind::Conversation { messages, .. }
                    if messages.iter().any(|m| m.id == id
                        || m.track.as_ref().is_some_and(|t| t.id == id)))
            });
            if inside && !self.expanded.remove(id) {
                self.expanded.insert(id.to_owned());
            }
            return inside;
        };
        if let BlockKind::Group { level, .. } = &self.blocks[at].kind {
            let inside = self.steps_under(at);
            let next = level.next();
            self.groups.insert(id.to_owned(), next);
            match next {
                // Voltar ao resumo esquece o que o usuário tinha aberto lá dentro: a
                // capa fechada é o estado limpo.
                ChatGroupLevel::Summary => {
                    for step in &inside {
                        self.expanded.remove(step);
                    }
                }
                // Detalhar é abrir todos de uma vez, e cada um continua seu: o
                // clique num passo aberto assim o fecha como qualquer outro.
                ChatGroupLevel::Details => self.expanded.extend(inside),
                ChatGroupLevel::Titles => {}
            }
        } else if !self.expanded.remove(id) {
            self.expanded.insert(id.to_owned());
        }
        true
    }

    /// Os passos de uma capa. Não sai do id — sai da montagem: são as linhas de
    /// passo aninhadas logo abaixo dela.
    fn steps_under(&self, cover: usize) -> Vec<String> {
        self.blocks[cover + 1..]
            .iter()
            .take_while(|b| {
                matches!(b.kind, BlockKind::Step { .. } | BlockKind::Diff { .. }) && b.depth > 0
            })
            .map(|b| b.id.clone())
            .collect()
    }

    /// O usuário mandou mensagem: o eco entra na linha do tempo até o transcript
    /// confirmar. `known_turn_ids` são os turnos que o agente já tinha.
    pub fn sent(
        &mut self,
        text: &str,
        target: &str,
        at: SystemTime,
        known_turn_ids: BTreeSet<String>,
        private: bool,
    ) {
        let quoted = self
            .quoted
            .iter()
            .rev()
            .find(|(t, _)| t.trim() == text.trim())
            .map(|(_, q)| q.clone());
        self.pending.push(Pending {
            text: text.to_owned(),
            target: target.to_owned(),
            sent_at: at,
            known_turn_ids,
            private,
            quoted: quoted.clone(),
        });
        let marks = self.sends.entry(target.to_owned()).or_default();
        marks.push(ChatSendMark {
            text: text.to_owned(),
            private,
            quoted,
        });
        // Só os envios recentes decidem o canal de um turno que ainda não foi
        // gravado; o gravado leva o canal consigo.
        if marks.len() > SEND_MARKS {
            marks.remove(0);
        }
    }

    /// O envio de `text` leva estas citações (decisão 98).
    pub fn will_send(&mut self, text: &str, quoted: Quoted) {
        self.quoted.push((text.to_owned(), quoted));
        if self.quoted.len() > SEND_MARKS {
            self.quoted.remove(0);
        }
    }

    /// Os envios recentes a um agente: o [`RecordJob`] decide com eles o canal
    /// do turno que grava.
    ///
    /// [`RecordJob`]: super::runtime::RecordJob
    pub fn sends_to(&self, node: &str) -> Vec<ChatSendMark> {
        self.sends.get(node).cloned().unwrap_or_default()
    }

    /// Topo é o usuário rolando até o começo do que há — não a descida animada
    /// passando por ele. Ao abrir o chat a thread nasce no topo e desce até o fim
    /// com movimento; contar aqueles quadros carregava duas janelas a mais sem
    /// ninguém ter pedido, e quanto mais lenta a máquina, mais quadros.
    pub fn should_load_more(
        near_top: bool,
        descending: bool,
        loading: bool,
        total: usize,
        loaded: usize,
        has_rows: bool,
    ) -> bool {
        near_top && !descending && !loading && total > loaded && has_rows
    }

    /// A UI rolou até o topo (`POST /chat/scroll?edge=top`): a janela cresce. Devolve
    /// `true` quando cresceu — quem chama refaz o [`ChatView::rebuild`].
    pub fn load_more(&mut self, near_top: bool, descending: bool) -> bool {
        if !Self::should_load_more(
            near_top,
            descending,
            self.loading_more,
            self.messages.len(),
            self.loaded_messages,
            !self.blocks.is_empty(),
        ) {
            return false;
        }
        self.loading_more = true;
        self.loaded_messages += WINDOW_STEP;
        self.requested = self.loaded_messages;
        true
    }

    /// Alarga a janela até a mensagem `key`, em passos de [`WINDOW_STEP`] para
    /// sobrar contexto acima dela. `Some(true)` quando cresceu; `None` quando
    /// a conversa não a tem.
    pub fn reveal(&mut self, key: &str) -> Option<bool> {
        let at = self.messages.iter().position(|m| m.key() == key)?;
        let needed = self.messages.len() - at;
        if needed <= self.loaded_messages {
            return Some(false);
        }
        self.loaded_messages = needed.div_ceil(WINDOW_STEP) * WINDOW_STEP;
        self.requested = self.loaded_messages;
        Some(true)
    }

    /// A conversa foi arquivada: o que a thread guardava em memória vai junto.
    ///
    /// Arquivar move o `chat.jsonl` e nada mais — o eco local de um envio que o
    /// transcript nunca confirmou continuava aqui dentro e voltava a desenhar
    /// sozinho numa thread vazia. Era a mensagem órfã que sobrava depois de limpar
    /// a bancada (ADR-059). O que estava aberto era daquela conversa: a nova nasce
    /// fechada, e a janela de rolagem volta ao começo.
    pub fn cleared_history(&mut self) -> Option<ChatUpdate> {
        self.pending.clear();
        self.messages.clear();
        self.expanded.clear();
        self.groups.clear();
        self.loaded_messages = WINDOW_STEP;
        self.requested = WINDOW_STEP;
        self.loading_more = false;
        if self.blocks.is_empty() {
            return None;
        }
        self.blocks.clear();
        Some(self.update(vec![BlockOp::Reset { blocks: Vec::new() }]))
    }

    // ---- rota de conferência ----------------------------------------------

    /// O estado do chat como dados para `/chat` (a rota que o teste e o curl
    /// leem): quantos ecos esperam, as linhas montadas e as mensagens. O foco, os
    /// participantes e o composer são da UI e o core os junta.
    pub fn route_rows(&self) -> (usize, Vec<ChatBlockRow>, Vec<ChatMessageRow>) {
        let blocks = self
            .blocks
            .iter()
            .map(|block| {
                let (kind, expanded) = match &block.kind {
                    BlockKind::Prompt { .. } => ("prompt".to_owned(), true),
                    BlockKind::Answer { .. } => ("answer".to_owned(), true),
                    BlockKind::Header { .. } => ("header".to_owned(), true),
                    BlockKind::Prose { .. } => ("prose".to_owned(), true),
                    BlockKind::Code { .. } => ("code".to_owned(), true),
                    BlockKind::Status { .. } => ("status".to_owned(), true),
                    BlockKind::Typing { .. } => ("typing".to_owned(), true),
                    BlockKind::Diff { .. } => ("diff".to_owned(), true),
                    BlockKind::Skill { .. } => ("skill".to_owned(), true),
                    BlockKind::SkillsNote { .. } => ("skills_note".to_owned(), true),
                    BlockKind::Preview { .. } => ("preview".to_owned(), true),
                    BlockKind::Conversation { open, .. } => ("conversation".to_owned(), *open),
                    BlockKind::Step { step, expanded, .. } => {
                        ("step".to_owned(), *expanded || !step.is_expandable())
                    }
                    BlockKind::Group { level, .. } => {
                        (format!("group:{}", level.raw()), level.shows_steps())
                    }
                };
                ChatBlockRow {
                    id: block.id.clone(),
                    kind,
                    expanded,
                }
            })
            .collect();
        let live_label = |turn_id: &str| -> String {
            let id = format!("s|{turn_id}");
            self.blocks
                .iter()
                .find_map(|b| match (&b.kind, b.id == id) {
                    (BlockKind::Status { live, .. }, true) => Some(live.label()),
                    _ => None,
                })
                .unwrap_or_default()
        };
        let messages = self
            .messages
            .iter()
            .map(|message| {
                let quote = message
                    .quote()
                    .map(|q| ChatQuoteRow {
                        author: Some(q.author_id.clone().unwrap_or_else(|| "você".to_owned())),
                        text: Some(q.text.clone()),
                    })
                    .unwrap_or_default();
                let row = |kind: &str, text: &str| ChatMessageRow {
                    kind: kind.to_owned(),
                    id: None,
                    to: None,
                    from: None,
                    text: text.to_owned(),
                    steps: None,
                    chain: None,
                    live: None,
                    quote,
                };
                match message {
                    ChatMessage::Prompt {
                        to,
                        turn_id,
                        text,
                        from,
                        ..
                    } => ChatMessageRow {
                        id: Some(turn_id.clone()),
                        to: Some(to.id.clone()),
                        from: Some(from.clone().unwrap_or_default()),
                        ..row("prompt", text)
                    },
                    ChatMessage::Pending { to, text, .. } => ChatMessageRow {
                        to: Some(to.id.clone()),
                        ..row("pending", text)
                    },
                    ChatMessage::Reply { from, turn, .. } => ChatMessageRow {
                        id: Some(turn.id.clone()),
                        from: Some(from.id.clone()),
                        steps: Some(
                            turn.steps
                                .iter()
                                .map(|s| format!("{} {}", s.glyph, s.text))
                                .collect(),
                        ),
                        chain: Some(turn.chain().iter().map(chain_line).collect()),
                        live: Some(live_label(&turn.id)),
                        ..row("reply", &turn.reply_text)
                    },
                }
            })
            .collect();
        (self.pending.len(), blocks, messages)
    }
}

fn chain_line(part: &ChatPart) -> String {
    match part {
        ChatPart::Text(text) => format!("¶ {text}"),
        ChatPart::Answer(answers) => format!(
            "↩ {}",
            answers
                .items
                .iter()
                .map(|a| format!("{} = {}", a.question, a.answer.as_deref().unwrap_or("—")))
                .collect::<Vec<_>>()
                .join("; ")
        ),
        ChatPart::Step(step) => {
            let mut line = format!("{} {}", step.glyph, step.text);
            if let Some((added, removed)) = step.diff_counts() {
                line.push_str(&format!(" (+{added} −{removed})"));
            }
            if let Some(output) = &step.output {
                let n = output.split('\n').filter(|l| !l.is_empty()).count();
                line.push_str(&format!(" ⎿ {n} linha{}", if n == 1 { "" } else { "s" }));
            }
            if step.is_error {
                line.push_str(" ✗");
            }
            line
        }
    }
}

/// Os turnos de um agente: os gravados e, se ainda não estiver entre eles, o ao
/// vivo. O consumo sem preço congela aqui, com a tabela em vigor.
fn turns_of(agent: &ChatParticipant, input: &ThreadInput, sends: &[ChatSendMark]) -> Vec<ChatTurn> {
    let mut turns: Vec<ChatTurn> = input
        .records
        .iter()
        .filter(|r| r.node == agent.id)
        .map(|r| r.turn.clone())
        .collect();
    if let Some(live) = input.live.get(&agent.id)
        && !turns.iter().any(|t| t.id == live.turn.id)
    {
        // Ainda não gravado: o canal sai dos envios recentes.
        let mut turn = live.turn.clone();
        turn.private = turn.private_by(sends);
        turn.quoted = turn.quoted_by(sends);
        turns.push(turn);
    }
    for turn in &mut turns {
        turn.settle(input.prices);
        turn.split_sends();
    }
    turns
}

/// O que a bolha ao vivo diz no fim: o último passo se o agente está numa
/// ferramenta, "pensando…" se raciocina, "trabalhando…" no resto.
pub fn live_status(live: &LiveTurn) -> ChatLive {
    match live.last {
        Some(LastBlock::Thinking) => ChatLive::Thinking,
        Some(LastBlock::Tool) => live
            .turn
            .chain()
            .into_iter()
            .rev()
            .find_map(|part| match part {
                ChatPart::Step(step) => Some(ChatLive::Step {
                    step: Box::new(step),
                }),
                ChatPart::Text(_) | ChatPart::Answer(_) => None,
            })
            .unwrap_or(ChatLive::Working),
        _ => ChatLive::Working,
    }
}

/// O diff de duas montagens, por id: a linha que entrou é inserida, a que mudou é
/// atualizada, a que saiu é removida, o resto fica. Os ids comuns têm de estar na
/// mesma ordem para inserir/remover por índice valer; senão é recarga inteira.
pub fn diff_blocks(old: &[ChatBlock], new: &[ChatBlock]) -> Vec<BlockOp> {
    let old_ids: BTreeSet<&str> = old.iter().map(|b| b.id.as_str()).collect();
    let new_ids: BTreeSet<&str> = new.iter().map(|b| b.id.as_str()).collect();
    let common_old: Vec<&str> = old
        .iter()
        .map(|b| b.id.as_str())
        .filter(|i| new_ids.contains(i))
        .collect();
    let common_new: Vec<&str> = new
        .iter()
        .map(|b| b.id.as_str())
        .filter(|i| old_ids.contains(i))
        .collect();
    let unchanged_set = old.len() == new.len() && old.iter().zip(new).all(|(a, b)| a == b);
    if unchanged_set {
        return Vec::new();
    }
    if common_old != common_new || old.is_empty() {
        return vec![BlockOp::Reset {
            blocks: new.to_vec(),
        }];
    }
    let by_id: BTreeMap<&str, &ChatBlock> = old.iter().map(|b| (b.id.as_str(), b)).collect();
    let mut ops = Vec::new();
    for block in old.iter().filter(|b| !new_ids.contains(b.id.as_str())) {
        ops.push(BlockOp::Remove {
            id: block.id.clone(),
        });
    }
    for (index, block) in new.iter().enumerate() {
        if !old_ids.contains(block.id.as_str()) {
            ops.push(BlockOp::Insert {
                index,
                block: block.clone(),
            });
        }
    }
    for block in new {
        if by_id
            .get(block.id.as_str())
            .is_some_and(|before| *before != block)
        {
            ops.push(BlockOp::Update {
                block: block.clone(),
            });
        }
    }
    ops
}

/// Aplica as operações a uma lista — o que a UI faz do outro lado do canal, e
/// como o teste prova que o diff reconstrói a lista nova.
pub fn apply_ops(blocks: &mut Vec<ChatBlock>, ops: &[BlockOp]) {
    for op in ops {
        match op {
            BlockOp::Reset { blocks: all } => *blocks = all.clone(),
            // Estado fora da lista de blocos: quem aplica na UI guarda à parte.
            BlockOp::Participants { .. } | BlockOp::Queues { .. } | BlockOp::Permissions { .. } => {
            }
            BlockOp::Remove { id } => blocks.retain(|b| &b.id != id),
            BlockOp::Insert { index, block } => {
                let at = (*index).min(blocks.len());
                blocks.insert(at, block.clone());
            }
            BlockOp::Update { block } => {
                if let Some(slot) = blocks.iter_mut().find(|b| b.id == block.id) {
                    *slot = block.clone();
                }
            }
        }
    }
}
