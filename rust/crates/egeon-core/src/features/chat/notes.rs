//! As linhas discretas da conversa que não são fala de ninguém: a mudança de
//! skills que você fez ("você adicionou X a codex · vale na próxima mensagem
//! dele") e o que um agente abriu na prévia. Ficam na memória do core, por
//! bancada, até a conversa ser limpa.

use std::collections::{BTreeMap, HashMap};
use std::time::SystemTime;

use serde::{Deserialize, Serialize};

use super::blocks::{BlockKind, ChatBlock};
use super::thread::ChatMessage;

/// O que mudou nas skills.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, schemars::JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum SkillsAction {
    Added,
    Removed,
    On,
    Off,
}

/// O que o aviso conta.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum NoteKind {
    Skills {
        text: String,
        action: SkillsAction,
        skills: Vec<String>,
        /// O agente de que se trata; `None` é a bancada inteira.
        node: Option<String>,
    },
    /// O nó abriu `tab` na prévia (decisão 152).
    Preview { node: String, tab: String },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChatNote {
    pub id: u64,
    pub at: SystemTime,
    pub kind: NoteKind,
}

impl ChatNote {
    /// O aviso como quem o dá o escreve: `id` e `at` o runtime põe.
    pub fn new(kind: NoteKind) -> Self {
        Self {
            id: 0,
            at: SystemTime::UNIX_EPOCH,
            kind,
        }
    }

    fn node(&self) -> Option<&str> {
        match &self.kind {
            NoteKind::Skills { node, .. } => node.as_deref(),
            NoteKind::Preview { node, .. } => Some(node),
        }
    }

    fn block(&self) -> ChatBlock {
        let id = format!("n|{}", self.id);
        let kind = match &self.kind {
            NoteKind::Skills {
                text,
                action,
                skills,
                node,
            } => BlockKind::SkillsNote {
                text: text.clone(),
                action: *action,
                skills: skills.clone(),
                node: node.clone(),
                at: self.at,
            },
            NoteKind::Preview { node, tab } => BlockKind::Preview {
                node: node.clone(),
                tab: tab.clone(),
                at: self.at,
            },
        };
        ChatBlock::note(id, kind)
    }

    /// A mensagem que o aviso fecha. O da prévia é parte do turno de quem a
    /// abriu, e a hora da resposta anda enquanto o agente escreve: posto só
    /// pela hora, ele subiria para antes da resposta a cada fala nova.
    fn closes(&self, messages: &[ChatMessage]) -> Option<String> {
        let NoteKind::Preview { node, .. } = &self.kind else {
            return None;
        };
        messages
            .iter()
            .filter(|m| m.participant_id() == node && m.asked_at() <= self.at)
            .max_by_key(|m| m.asked_at())
            .map(ChatMessage::key)
    }
}

/// Põe cada aviso no lugar: o da prévia logo depois do turno em que ela foi
/// aberta; os outros, e o de turno que não está solto na conversa, antes da
/// primeira mensagem mais nova que ele. Aviso mais velho que a janela carregada
/// fica de fora; na conversa de um nó, só os avisos dele e os da bancada.
pub fn place(
    blocks: Vec<ChatBlock>,
    messages: &[ChatMessage],
    notes: &[ChatNote],
    solo: Option<&str>,
) -> Vec<ChatBlock> {
    let notes: Vec<&ChatNote> = notes
        .iter()
        .filter(|n| solo.is_none_or(|s| n.node().is_none_or(|node| node == s)))
        .filter(|n| messages.first().is_none_or(|m| m.at() <= n.at))
        .collect();
    if notes.is_empty() {
        return blocks;
    }
    // A última linha de cada mensagem: é depois dela que a mensagem se fecha.
    let ends: HashMap<&str, usize> = blocks
        .iter()
        .enumerate()
        .map(|(i, b)| (b.message_key.as_str(), i))
        .collect();
    let mut closing: BTreeMap<usize, Vec<ChatBlock>> = BTreeMap::new();
    let mut loose: Vec<&ChatNote> = Vec::new();
    for note in notes {
        match note.closes(messages).and_then(|key| ends.get(&*key)) {
            Some(&end) => closing.entry(end).or_default().push(note.block()),
            None => loose.push(note),
        }
    }
    let times: HashMap<String, SystemTime> = messages.iter().map(|m| (m.key(), m.at())).collect();
    let mut out = Vec::with_capacity(blocks.len() + closing.len() + loose.len());
    let mut next = 0;
    for (i, block) in blocks.into_iter().enumerate() {
        if let Some(&at) = times.get(&block.message_key) {
            while next < loose.len() && loose[next].at < at {
                out.push(loose[next].block());
                next += 1;
            }
        }
        out.push(block);
        out.extend(closing.remove(&i).unwrap_or_default());
    }
    out.extend(loose[next..].iter().map(|n| n.block()));
    out
}
