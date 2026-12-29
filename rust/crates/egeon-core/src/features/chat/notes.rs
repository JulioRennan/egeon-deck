//! As linhas discretas da conversa que não são de ninguém: hoje, a mudança de
//! skills que você fez ("você adicionou X a codex · vale na próxima mensagem
//! dele"). Ficam na memória do core, por bancada, até a conversa ser limpa.

use std::collections::HashMap;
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

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChatNote {
    pub id: u64,
    pub at: SystemTime,
    pub text: String,
    pub action: SkillsAction,
    pub skills: Vec<String>,
    /// O agente de que se trata; `None` é a bancada inteira.
    pub node: Option<String>,
}

impl ChatNote {
    fn block(&self) -> ChatBlock {
        let id = format!("n|{}", self.id);
        ChatBlock::note(
            id,
            BlockKind::SkillsNote {
                text: self.text.clone(),
                action: self.action,
                skills: self.skills.clone(),
                node: self.node.clone(),
                at: self.at,
            },
        )
    }
}

/// Põe cada aviso antes da primeira mensagem mais nova que ele. Aviso mais
/// velho que a janela carregada fica de fora; na conversa de um nó, só os
/// avisos dele e os da bancada.
pub fn place(
    blocks: Vec<ChatBlock>,
    messages: &[ChatMessage],
    notes: &[ChatNote],
    solo: Option<&str>,
) -> Vec<ChatBlock> {
    let notes: Vec<&ChatNote> = notes
        .iter()
        .filter(|n| solo.is_none_or(|s| n.node.as_deref().is_none_or(|node| node == s)))
        .filter(|n| messages.first().is_none_or(|m| m.at() <= n.at))
        .collect();
    if notes.is_empty() {
        return blocks;
    }
    let times: HashMap<String, SystemTime> = messages.iter().map(|m| (m.key(), m.at())).collect();
    let mut out = Vec::with_capacity(blocks.len() + notes.len());
    let mut next = 0;
    for block in blocks {
        if let Some(&at) = times.get(&block.message_key) {
            while next < notes.len() && notes[next].at < at {
                out.push(notes[next].block());
                next += 1;
            }
        }
        out.push(block);
    }
    out.extend(notes[next..].iter().map(|n| n.block()));
    out
}
