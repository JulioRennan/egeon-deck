//! Quem mexeu em quê, a partir do histórico do chat (decisão 94): os passos
//! `±` e `read` que cada agente deu na conversa atual, mais o turno ao vivo.
//!
//! As linhas de cada edição são achadas no texto atual **pelo conteúdo**, não
//! pelo número de linha (ADR-005b): o arquivo muda depois da edição, e o
//! número que o diff traz já não aponta para o mesmo lugar. Ele só desempata
//! quando o mesmo trecho aparece mais de uma vez.
//!
//! Memória pura: o ator entrega os turnos e o que o disco e o git disseram.

use std::collections::{BTreeMap, HashMap};
use std::path::{Component, Path};
use std::time::SystemTime;

use crate::commons::ids::NodeId;
use crate::features::chat::model::{ChatStep, ChatTurn};
use crate::features::chat::time::format_iso;
use crate::protocol::files::{
    FileChange, FileHistory, GitStatus, LastTouch, LineOwner, NodeChanges, NodeReads, TouchKind,
};

/// Quantos arquivos a linha "só leu" de um agente mostra.
const MAX_READS: usize = 20;

/// Os turnos de um agente na conversa atual dele.
pub struct AgentTurns<'a> {
    pub node: NodeId,
    /// Os gravados, do mais antigo ao mais novo.
    pub turns: Vec<&'a ChatTurn>,
    /// O turno em curso, ainda sem gravar.
    pub live: Option<&'a ChatTurn>,
    /// O agente está no meio de um turno agora.
    pub working: bool,
}

/// A raiz da bancada como os agentes a escrevem: o caminho dado e o real (sem
/// link), porque o CLI pode mandar qualquer um dos dois.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Roots(pub Vec<String>);

impl Roots {
    /// O caminho relativo, com `/`, de um caminho absoluto dentro da raiz.
    pub fn relative(&self, absolute: &str) -> Option<String> {
        let clean = lexical(absolute)?;
        // A raiz passa pela mesma limpeza: no Windows ela vem com `\` e a
        // letra do disco, que o caminho limpo não tem.
        self.0.iter().find_map(|root| {
            let root = lexical(root)?;
            let rest = clean.strip_prefix(root.trim_end_matches('/'))?;
            let rest = rest.strip_prefix('/')?;
            (!rest.is_empty()).then(|| rest.to_owned())
        })
    }
}

/// O caminho sem `.` e `..`, sem tocar no disco.
fn lexical(path: &str) -> Option<String> {
    let mut parts: Vec<String> = Vec::new();
    for part in Path::new(path).components() {
        match part {
            Component::Normal(name) => parts.push(name.to_string_lossy().into_owned()),
            Component::ParentDir => {
                parts.pop()?;
            }
            Component::CurDir | Component::RootDir | Component::Prefix(_) => {}
        }
    }
    Some(format!("/{}", parts.join("/")))
}

/// Um passo que tocou um arquivo da bancada.
#[derive(Debug, Clone)]
pub struct Touch<'a> {
    pub node: &'a NodeId,
    pub kind: TouchKind,
    pub path: String,
    /// A hora mostrada: a da resposta do turno, ou a do prompt no ao vivo.
    pub at: SystemTime,
    /// Do turno ao vivo, ainda sem gravar.
    pub live: bool,
    /// Do turno ao vivo de um agente que ainda trabalha nele.
    pub busy: bool,
    pub step: &'a ChatStep,
    /// A chave da mensagem no chat, para "Ver turno na conversa".
    pub message: String,
    /// A ordem: o gravado antes do ao vivo, depois pela hora.
    order: (bool, SystemTime, usize),
}

impl Touch<'_> {
    fn counts(&self) -> (usize, usize) {
        self.step.diff_counts().unwrap_or((0, 0))
    }
}

/// Os passos de todos os agentes que tocaram arquivo da bancada, do mais
/// antigo ao mais novo. Passo que falhou não conta.
pub fn touches<'a>(agents: &'a [AgentTurns<'a>], roots: &Roots) -> Vec<Touch<'a>> {
    let mut out = Vec::new();
    let mut seq = 0usize;
    for agent in agents {
        let turns = agent
            .turns
            .iter()
            .map(|t| (*t, false))
            .chain(agent.live.map(|t| (t, true)));
        for (turn, live) in turns {
            let at = if live {
                turn.prompt_at
            } else {
                turn.reply_at.unwrap_or(turn.prompt_at)
            };
            for step in &turn.steps {
                seq += 1;
                if step.is_error {
                    continue;
                }
                let Some(path) = step.path.as_deref().and_then(|p| roots.relative(p)) else {
                    continue;
                };
                let kind = if step.glyph == "±" {
                    TouchKind::Edit
                } else {
                    TouchKind::Read
                };
                out.push(Touch {
                    node: &agent.node,
                    kind,
                    path,
                    at,
                    live,
                    busy: live && agent.working,
                    step,
                    message: format!("r|{}", turn.id),
                    order: (live, at, seq),
                });
            }
        }
    }
    out.sort_by_key(|t| t.order);
    out
}

/// O que o tópico `files/<bancada>` diz dos agentes.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct BenchActivity {
    pub changes: Vec<NodeChanges>,
    pub read_only: Vec<NodeReads>,
    pub touched: BTreeMap<String, Vec<NodeId>>,
}

/// `commits`: a hora do último commit de cada arquivo; edição antes dela já
/// foi para o histórico e não soma.
pub fn bench(
    touches: &[Touch<'_>],
    status: &BTreeMap<String, GitStatus>,
    commits: &HashMap<String, SystemTime>,
) -> BenchActivity {
    let mut touched: BTreeMap<String, Vec<NodeId>> = BTreeMap::new();
    for touch in touches.iter().rev() {
        let nodes = touched.entry(touch.path.clone()).or_default();
        if !nodes.contains(touch.node) {
            nodes.push(touch.node.clone());
        }
    }

    // (nó, arquivo) → a soma e a última edição, na ordem da mais recente.
    let mut pending: Vec<(&NodeId, FileChange, (bool, SystemTime, usize))> = Vec::new();
    for touch in touches.iter().rev() {
        if touch.kind != TouchKind::Edit || !status.contains_key(&touch.path) {
            continue;
        }
        if commits.get(&touch.path).is_some_and(|c| touch.at <= *c) {
            continue;
        }
        let (added, removed) = touch.counts();
        match pending
            .iter_mut()
            .find(|(n, f, _)| *n == touch.node && f.path == touch.path)
        {
            Some((_, file, _)) => {
                file.added += added;
                file.removed += removed;
            }
            None => pending.push((
                touch.node,
                FileChange {
                    path: touch.path.clone(),
                    added,
                    removed,
                    at: format_iso(touch.at),
                },
                touch.order,
            )),
        }
    }
    let mut changes: Vec<NodeChanges> = Vec::new();
    for (node, file, _) in pending {
        match changes.iter_mut().find(|c| &c.node == node) {
            Some(entry) => entry.files.push(file),
            None => changes.push(NodeChanges {
                node: node.clone(),
                files: vec![file],
            }),
        }
    }

    let mut read_only: Vec<NodeReads> = Vec::new();
    for touch in touches.iter().rev() {
        if touch.kind != TouchKind::Read || changes.iter().any(|c| &c.node == touch.node) {
            continue;
        }
        let entry = match read_only.iter().position(|r| &r.node == touch.node) {
            Some(i) => &mut read_only[i],
            None => {
                read_only.push(NodeReads {
                    node: touch.node.clone(),
                    files: Vec::new(),
                });
                let last = read_only.len() - 1;
                &mut read_only[last]
            }
        };
        if entry.files.len() < MAX_READS && !entry.files.contains(&touch.path) {
            entry.files.push(touch.path.clone());
        }
    }

    BenchActivity {
        changes,
        read_only,
        touched,
    }
}

/// O que o tópico `file/<bancada>/<caminho>` diz dos agentes.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct FileActivity {
    pub lines: Vec<LineOwner>,
    pub last: Option<LastTouch>,
    pub locked_by: Option<NodeId>,
    /// As edições e leituras, do mais novo ao mais antigo, com a hora para
    /// misturar com os commits.
    pub history: Vec<(SystemTime, FileHistory)>,
}

pub fn file(touches: &[Touch<'_>], rel: &str, text: Option<&str>) -> FileActivity {
    let lines: Vec<&str> = text.map(text_lines).unwrap_or_default();
    let mut owners: Vec<Option<&NodeId>> = vec![None; lines.len()];
    let mut history = Vec::new();
    let mut out = FileActivity::default();
    for touch in touches.iter().filter(|t| t.path == rel) {
        out.last = Some(LastTouch {
            node: touch.node.clone(),
            kind: touch.kind,
            at: format_iso(touch.at),
        });
        if touch.kind == TouchKind::Read {
            history.push((
                touch.at,
                FileHistory::Read {
                    node: touch.node.clone(),
                    at: format_iso(touch.at),
                    message: Some(touch.message.clone()),
                },
            ));
            continue;
        }
        if touch.busy {
            out.locked_by = Some(touch.node.clone());
        }
        let found = if touch.step.write {
            if lines.is_empty() {
                Vec::new()
            } else {
                vec![(0, lines.len() - 1)]
            }
        } else {
            anchor(touch.step.diff.as_deref().unwrap_or(&[]), &lines)
        };
        for (from, to) in &found {
            owners[*from..=*to]
                .iter_mut()
                .for_each(|o| *o = Some(touch.node));
        }
        let span = found.iter().fold(
            None,
            |span: Option<(usize, usize)>, (from, to)| match span {
                None => Some((*from, *to)),
                Some((a, b)) => Some((a.min(*from), b.max(*to))),
            },
        );
        let (added, removed) = touch.counts();
        history.push((
            touch.at,
            FileHistory::Edit {
                node: touch.node.clone(),
                at: format_iso(touch.at),
                from: span.map(|(a, _)| a + 1),
                to: span.map(|(_, b)| b + 1),
                added,
                removed,
                message: Some(touch.message.clone()),
            },
        ));
    }
    out.lines = ranges(&owners);
    history.reverse();
    out.history = history;
    out
}

/// As linhas do texto como o editor numera: sem o `\r` e sem a linha vazia
/// depois do último `\n`.
fn text_lines(text: &str) -> Vec<&str> {
    if text.is_empty() {
        return Vec::new();
    }
    text.strip_suffix('\n')
        .unwrap_or(text)
        .split('\n')
        .map(|l| l.strip_suffix('\r').unwrap_or(l))
        .collect()
}

/// Os trechos (0-based, `to` incluso) onde os blocos de linhas `+` do diff
/// estão hoje: um trecho contíguo igual, ignorando espaço no fim. Com mais de
/// um, vale o mais perto de onde o `@@` do diff o põe — um `}` ou um `return`
/// se repete pelo arquivo, e o primeiro quase nunca é o editado.
fn anchor(diff: &[String], lines: &[&str]) -> Vec<(usize, usize)> {
    let mut out = Vec::new();
    for (expected, block) in blocks(diff) {
        // Bloco só de pontuação e espaço (`}`, `);`, linha em branco) casa
        // com metade do arquivo: não diz nada de quem escreveu o quê.
        if block
            .iter()
            .all(|l| l.chars().all(|c| !c.is_alphanumeric()))
        {
            continue;
        }
        if let Some(at) = find(lines, &block, expected) {
            out.push((at, at + block.len() - 1));
        }
    }
    out
}

/// As sequências de linhas `+` do diff, sem o `+`, cada uma com a linha
/// (0-based) em que o `@@` diz que ela começa no arquivo novo, quando há
/// cabeçalho. Contexto, `-`, o cabeçalho e o aviso de corte as separam.
fn blocks(diff: &[String]) -> Vec<(Option<usize>, Vec<&str>)> {
    let mut out: Vec<(Option<usize>, Vec<&str>)> = Vec::new();
    let mut current: Vec<&str> = Vec::new();
    let mut start: Option<usize> = None;
    // A linha do arquivo novo em que o diff está agora.
    let mut line: Option<usize> = None;
    for raw in diff {
        if let Some(added) = raw.strip_prefix('+') {
            if current.is_empty() {
                start = line;
            }
            current.push(added.strip_suffix('\r').unwrap_or(added));
            line = line.map(|l| l + 1);
            continue;
        }
        if !current.is_empty() {
            out.push((start, std::mem::take(&mut current)));
        }
        line = match raw.as_bytes().first() {
            _ if raw.starts_with("@@") => hunk_start(raw),
            Some(b'-') => line,
            None | Some(b' ') => line.map(|l| l + 1),
            // O aviso de corte: dali em diante a posição não se sabe.
            _ => None,
        };
    }
    if !current.is_empty() {
        out.push((start, current));
    }
    out
}

/// O `+c` de `@@ -a,b +c,d @@`, 0-based.
fn hunk_start(header: &str) -> Option<usize> {
    let plus = header.split_whitespace().find(|w| w.starts_with('+'))?;
    let first = plus[1..].split(',').next()?;
    first.parse::<usize>().ok().map(|n| n.saturating_sub(1))
}

fn find(lines: &[&str], block: &[&str], expected: Option<usize>) -> Option<usize> {
    if block.is_empty() || block.len() > lines.len() {
        return None;
    }
    let mut hits = (0..=lines.len() - block.len()).filter(|start| {
        block
            .iter()
            .zip(&lines[*start..])
            .all(|(a, b)| a.trim_end() == b.trim_end())
    });
    match expected {
        Some(expected) => hits.min_by_key(|start| start.abs_diff(expected)),
        None => hits.next(),
    }
}

fn ranges(owners: &[Option<&NodeId>]) -> Vec<LineOwner> {
    let mut out: Vec<LineOwner> = Vec::new();
    for (index, owner) in owners.iter().enumerate() {
        let Some(node) = owner else { continue };
        match out.last_mut() {
            Some(last) if last.to == index && &&last.node == node => last.to = index + 1,
            _ => out.push(LineOwner {
                from: index + 1,
                to: index + 1,
                node: (*node).clone(),
            }),
        }
    }
    out
}
