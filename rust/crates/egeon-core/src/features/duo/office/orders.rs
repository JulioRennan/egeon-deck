//! O contrato com o runtime: o que ele executa ([`Order`]), o que grava
//! ([`Write`]) e o que ele viu e conta ao Duo.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use super::super::decider::Request;
use super::super::errand::Errand;
use super::super::git::Inspection;
use super::super::look::Ask;
use super::super::model::{DuoId, Profile, Site, Task};
use super::super::notice::DuoNotice;
use super::super::routine::{Routine, Source};
use super::super::store::LogEntry;
use super::super::talk::{Fact, Line};
use super::reach::Change;

/// Conversa e trabalho não esperam um pelo outro (D2).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lane {
    Talk,
    Work,
    Routine,
}

impl Lane {
    /// Quanto a chamada pode durar: o relógio é do core, porque o CLI não tem
    /// teto de tempo.
    pub fn timeout(self) -> Duration {
        match self {
            Lane::Talk => Duration::from_secs(2 * 60),
            Lane::Work | Lane::Routine => Duration::from_secs(5 * 60),
        }
    }
}

/// O que gravar, na ordem.
#[derive(Debug, Clone, PartialEq)]
pub enum Write {
    Profile(Profile),
    Task(DuoId, Box<Task>),
    Line(DuoId, Line),
    Facts(DuoId, Vec<Fact>),
    Log(DuoId, LogEntry),
    Routines(DuoId, Vec<Routine>),
    Errands(DuoId, Vec<Errand>),
    /// Guardar a pasta de quem você dispensou, com a hora no nome.
    Dismiss(DuoId, u64),
}

/// O que o runtime executa.
#[derive(Debug, Clone, PartialEq)]
pub enum Order {
    /// Chamar o modelo; a resposta volta em [`Office::answered`].
    Ask {
        call: u64,
        duo: DuoId,
        lane: Lane,
        request: Request,
    },
    /// Encerrar uma chamada cuja resposta já não serve.
    Cancel {
        call: u64,
    },
    /// Abrir a bancada da tarefa; volta em [`Office::opened`].
    Open {
        duo: DuoId,
        task: DuoId,
        project: String,
        branch: String,
        /// A branch já é desta tarefa: usar como está, e não outra livre.
        again: bool,
        name: String,
    },
    /// Olhar de novo a bancada que já existe, antes de um pedido; volta em
    /// [`Office::opened`].
    Survey {
        duo: DuoId,
        task: DuoId,
        project: String,
        site: Site,
    },
    /// Entregar um recado; quando o agente o lê, volta em [`Office::read`].
    Send {
        duo: DuoId,
        workbench: String,
        node: String,
        text: String,
        photos: Vec<String>,
    },
    /// Tirar da fila do terminal um recado que ele ainda não leu.
    Withdraw {
        duo: DuoId,
        workbench: String,
        node: String,
        text: String,
    },
    /// Sem `node`, a bancada inteira.
    Interrupt {
        workbench: String,
        node: Option<String>,
    },
    Restart {
        workbench: String,
        node: String,
    },
    /// Aprovar um pedido da mesa.
    Allow {
        ask: String,
    },
    /// Negar um pedido da mesa, com o motivo.
    Refuse {
        ask: String,
        why: String,
    },
    /// Responder uma pergunta da mesa com uma das opções dela.
    Choose {
        ask: String,
        choice: String,
    },
    /// Olhar no git a tarefa que você deu por feita; volta em
    /// [`Office::settled`].
    Settle {
        work: Work,
        /// Ela foi parada no meio: ninguém conferiu se tudo está no git.
        midway: bool,
    },
    /// Ver se o que foi aceito já está na principal; volta em
    /// [`Office::compared`].
    Compare {
        work: Work,
        /// Perguntar antes ao servidor o que entrou nela.
        fetch: bool,
    },
    /// Ver se alguém atende neste endereço; volta em [`Office::knocked`].
    Knock {
        duo: DuoId,
        task: DuoId,
        url: String,
    },
    /// Acordar a bancada que dorme: os programas dela voltam junto. A que já
    /// está de pé volta em [`Office::already_up`].
    Rouse {
        duo: DuoId,
        workbench: String,
    },
    /// Apagar a bancada da tarefa que entrou na principal; volta em
    /// [`Office::cleared`].
    Clear {
        work: Work,
        /// Mesmo com algo que só existe nela.
        force: bool,
    },
    /// A tarefa acabou sem um clique seu: o "terminou" dos agentes dela não é
    /// novidade.
    Closed {
        duo: DuoId,
        task: DuoId,
    },
    /// Ler o que a rotina pode olhar; volta em [`Office::looked`].
    Look {
        duo: DuoId,
        routine: String,
        /// A rodada: a que venceu não recebe a resposta da anterior.
        since: u64,
        sources: Vec<Source>,
    },
    /// Ler bancadas de perto para responder a você; com um agente, só ele.
    /// Volta em [`Office::inspected`].
    Inspect {
        duo: DuoId,
        benches: Vec<(String, Option<String>)>,
    },
    /// Mudar uma bancada inteira; o que não der volta em [`Office::refused`].
    Change {
        duo: DuoId,
        workbench: String,
        what: Change,
    },
    /// Ele falou: o aviso do sistema, se a conversa não está na sua frente.
    Notify(DuoNotice),
    Write(Write),
}

/// O trabalho de uma tarefa, para o runtime olhar o git.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Work {
    pub duo: DuoId,
    pub task: DuoId,
    pub site: Site,
    /// O commit da última entrega aceita.
    pub accepted: Option<String>,
    /// Ela não vai para a principal.
    pub apart: bool,
}

/// O que o runtime viu desde o último tique.
#[derive(Debug, Clone, Default)]
pub struct World {
    /// Ids das bancadas que existem.
    pub benches: BTreeSet<String>,
    /// Bancadas em que o maestro parou por erro do serviço, com o erro.
    pub failed: BTreeMap<String, String>,
    pub asks: Vec<Ask>,
}

/// O que alguém da bancada mandou pelo `egeon duo`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Report {
    Items(Vec<String>),
    /// Em que itens a bancada está agora; com `only`, só neles.
    Start {
        items: Vec<String>,
        only: bool,
    },
    Done {
        item: String,
        how: Option<String>,
    },
    Deliver {
        seen: Inspection,
        summary: Option<String>,
        /// O que abrir para ver, já conferido.
        show: Option<String>,
    },
    Review(String),
}

/// O que você faz numa tarefa pelos botões.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Move {
    TakeOver,
    HandBack,
    /// "Terminei, pode conferir": a entrega é o que o core viu no git.
    HandBackDone(Inspection),
    Retry,
    Drop,
    Answer(String),
    Merged,
    /// Apagar a bancada que ficou, com o que só existe nela.
    Clear,
    /// Tirar do histórico, ou pôr de volta.
    Hide(bool),
}
