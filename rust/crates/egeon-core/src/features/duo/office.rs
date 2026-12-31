//! O Duo de pé: recebe o que aconteceu (você falou, a bancada respondeu, um
//! prazo venceu) e devolve ao runtime o que fazer ([`Order`]). Não espera nem
//! chama ninguém; a hora vem de fora.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

mod benches;
mod clearing;
mod errands;
mod finish;
mod junction;
mod landing;
mod reach;
mod result;
mod routines;

use jiff::tz::TimeZone;

use super::bench;
use super::book::{Book, Duo, Owner, Wait};
use super::decider::{self, Action, Decision, ProjectLine, Request};
use super::errand::Errand;
use super::git::Inspection;
pub use super::look::Ask;
use super::look::Bench;
use super::model::{
    Author, Bond, Delivery, DuoId, Item, ItemState, Landing, Letter, Outcome, Profile, Proof,
    Review, Role, Site, Step, StepState, Task, Wake,
};
use super::notice::{self, DuoNotice, Said};
use super::routine::{Routine, Source};
use super::step::{Effect, Event, STALL_MS};
use super::store::LogEntry;
use super::talk::{Card, Fact, Line, Speaker, is_stop};
use super::task::Status;

use crate::protocol::duo::DuoPause;

pub use reach::Change;
use reach::{MAX_LOOKS, To};
pub use result::{ShowState, Showing};
pub use routines::RoutineMove;

/// Permissão que nenhuma regra cobre é negada depois disto (D13).
pub const PERMISSION_WAIT_MS: u64 = 2 * 60 * 1000;
/// Pergunta da bancada sem resposta do Duo.
pub const QUESTION_WAIT_MS: u64 = 5 * 60 * 1000;
/// Paradas seguidas sem avanço antes de a etapa ficar impedida.
pub const MAX_NUDGES: u32 = 6;
/// A mesma ação negada tantas vezes impede a etapa.
const MAX_REFUSALS: u32 = 3;
/// Entre tiques, mais que isto é a máquina dormindo: não conta como espera.
const ASLEEP_MS: u64 = 60 * 1000;
/// A segunda falha do modelo espera isto antes da terceira tentativa.
const RETRY_MS: u64 = 10 * 60 * 1000;
/// Bancada parada por erro do serviço: de quanto em quanto se tenta de novo.
const FAILURE_WAIT_MS: u64 = 60 * 60 * 1000;
/// Reaberto o app, quem trabalhava volta sozinho (decisão 129). Quem não volta
/// neste tempo é chamado, sem esperar o prazo inteiro.
const REOPENED_MS: u64 = 2 * 60 * 1000;
/// Falas que ficam na memória e na tela; o arquivo guarda todas.
pub const LINES: usize = 200;
const MAX_ITEMS: usize = 12;
/// Decisões de bancadas diferentes que o modelo toma ao mesmo tempo (D2).
const WORK_CALLS: usize = 3;
const MAX_FACT: usize = 280;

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

#[derive(Debug, Clone, PartialEq, Eq)]
enum What {
    Talk {
        /// As fotos que ele viu, na ordem dos números.
        photos: Vec<String>,
    },
    Work {
        task: DuoId,
        step: String,
        wake: Wake,
    },
    Errand {
        errand: u32,
        /// A primeira chamada falhou: outra falha, e a resposta vai como veio.
        retried: bool,
    },
    Routine {
        key: String,
        since: u64,
    },
}

#[derive(Debug, Clone)]
struct Call {
    duo: DuoId,
    what: What,
}

/// A conversa e a memória de um Duo.
#[derive(Debug, Clone, Default)]
pub struct Room {
    pub lines: Vec<Line>,
    pub facts: Vec<Fact>,
    /// Há fala sua sem resposta.
    pending: bool,
    /// A resposta falhou uma vez e está sendo refeita.
    retried: bool,
    /// O que ele foi olhar para responder a esta fala.
    seen: Option<Seen>,
}

#[derive(Debug, Clone, Default)]
struct Seen {
    rounds: u32,
    text: String,
    /// O runtime ainda está lendo.
    reading: bool,
}

impl Room {
    /// Como estava no disco. A fala sua que ficou sem resposta com o app
    /// fechado ainda pede uma.
    pub fn remembering(lines: Vec<Line>, facts: Vec<Fact>) -> Self {
        let pending = lines.last().is_some_and(|l| l.by == Speaker::You);
        Room {
            lines,
            facts,
            pending,
            retried: false,
            seen: None,
        }
    }
}

/// As falhas seguidas de uma decisão, e quando tentar de novo.
#[derive(Debug, Clone, Default)]
struct Failures {
    count: u32,
    until: u64,
    why: String,
}

#[derive(Debug)]
pub struct Office {
    zone: TimeZone,
    book: Book,
    rooms: BTreeMap<DuoId, Room>,
    projects: Vec<ProjectLine>,
    scene: Vec<Bench>,
    calls: BTreeMap<u64, Call>,
    next_call: u64,
    opening: BTreeSet<DuoId>,
    failures: BTreeMap<(DuoId, String), Failures>,
    /// Os recados cuja resposta o modelo falhou em ler uma vez.
    retried: BTreeSet<(DuoId, u32)>,
    refusals: BTreeMap<(DuoId, String), u32>,
    /// Quando cada bancada parou por erro do serviço.
    down_since: BTreeMap<String, u64>,
    /// Quando se olhou se cada tarefa pronta já entrou na principal.
    compared: BTreeMap<(DuoId, DuoId), u64>,
    /// As bancadas que estão sendo apagadas agora.
    clearing: BTreeSet<(DuoId, DuoId)>,
    showing: BTreeMap<DuoId, Showing>,
    /// Desde quando ninguém trabalha em cada bancada dele que devia andar.
    quiet: BTreeMap<String, u64>,
    /// As que estão paradas, e o que as segura.
    pauses: BTreeMap<String, DuoPause>,
    last_tick: Option<u64>,
    orders: Vec<Order>,
    /// O que ele falou desde a última entrega de ordens.
    said: Vec<Said>,
    changed: bool,
}

type Done = Result<(), String>;

/// Uma tarefa nova, como o modelo a pediu.
struct Wanted<'a> {
    title: &'a str,
    project: &'a str,
    brief: &'a str,
    items: &'a [String],
    photos: Vec<String>,
    /// As tarefas de cujo resultado ela precisa.
    after: &'a [String],
    /// O pedido da rotina que a abriu; sem ele, o pedido é a sua última fala.
    asked: Option<&'a str>,
}

impl Office {
    pub fn load(book: Book, rooms: BTreeMap<DuoId, Room>) -> Self {
        Office {
            zone: TimeZone::UTC,
            book,
            rooms,
            projects: Vec::new(),
            scene: Vec::new(),
            calls: BTreeMap::new(),
            next_call: 0,
            opening: BTreeSet::new(),
            failures: BTreeMap::new(),
            retried: BTreeSet::new(),
            refusals: BTreeMap::new(),
            down_since: BTreeMap::new(),
            compared: BTreeMap::new(),
            clearing: BTreeSet::new(),
            showing: BTreeMap::new(),
            quiet: BTreeMap::new(),
            pauses: BTreeMap::new(),
            last_tick: None,
            orders: Vec::new(),
            said: Vec::new(),
            changed: true,
        }
    }

    pub fn duos(&self) -> &[Duo] {
        &self.book.duos
    }

    pub fn room(&self, duo: &DuoId) -> Option<&Room> {
        self.rooms.get(duo)
    }

    /// Está pensando agora numa resposta para você.
    pub fn is_answering(&self, duo: &DuoId) -> bool {
        let room = self.rooms.get(duo);
        let reading = room.is_some_and(|r| r.seen.as_ref().is_some_and(|s| s.reading));
        reading
            || self
                .calls
                .values()
                .any(|c| c.duo == *duo && matches!(c.what, What::Talk { .. }))
    }

    pub fn is_opening(&self, task: &DuoId) -> bool {
        self.opening.contains(task)
    }

    /// O que fazer agora, na ordem.
    pub fn take(&mut self) -> Vec<Order> {
        let said = std::mem::take(&mut self.said);
        let notices = notice::gather(said).into_iter().map(Order::Notify);
        self.orders.extend(notices);
        std::mem::take(&mut self.orders)
    }

    /// Mudou algo que se vê desde a última pergunta.
    pub fn take_changed(&mut self) -> bool {
        std::mem::take(&mut self.changed)
    }

    /// Os nomes dos projetos, para o modelo e para reconhecer o que ele pede.
    pub fn set_projects(&mut self, projects: Vec<ProjectLine>) {
        self.projects = projects;
        if self.projects.is_empty() {
            return;
        }
        for duo in &mut self.book.duos {
            if duo.profile.workspaces.is_none() {
                duo.profile.workspaces = Some(whole(&self.projects, &duo.profile.projects));
                let write = Write::Profile(duo.profile.clone());
                self.orders.push(Order::Write(write));
            }
        }
    }

    /// Os que você deu um a um e todos os dos workspaces que deu inteiros,
    /// menos os que já são de outro Duo (D45).
    pub fn projects_of(&self, profile: &Profile) -> Vec<ProjectLine> {
        let mine = |p: &&ProjectLine| match self.keeper(p) {
            Some(keeper) => keeper.id == profile.id,
            // Quem está nascendo ainda não está na lista.
            None => holds(profile, p),
        };
        self.projects.iter().filter(mine).cloned().collect()
    }

    /// De quem é o projeto. O que foi dado um a um vale mais do que o workspace
    /// inteiro: assim um Duo fica com o resto, e com o que entrar depois.
    fn keeper(&self, project: &ProjectLine) -> Option<&Profile> {
        let profiles = || self.book.duos.iter().map(|d| &d.profile);
        profiles()
            .find(|p| p.projects.contains(&project.id))
            .or_else(|| profiles().find(|p| holds(p, project)))
    }

    /// Cada projeto tem um Duo só (D45): o que a ficha pede e já é de outro.
    pub fn taken_by_other(&self, profile: &Profile) -> Option<(&ProjectLine, &Profile)> {
        let wanted = |p: &&ProjectLine| profile.projects.contains(&p.id);
        self.projects.iter().filter(wanted).find_map(|project| {
            let keeper = self.keeper(project)?;
            (keeper.id != profile.id).then_some((project, keeper))
        })
    }

    // ── A ficha ────────────────────────────────────────────────────────────

    /// O pedido de teste de quem está nascendo.
    pub fn hello(&self, profile: &Profile) -> Request {
        decider::hello(&Duo::new(profile.clone()), &self.projects_of(profile))
    }

    /// Nasce com a resposta do teste como primeira fala.
    pub fn born(&mut self, profile: Profile, said: &str, now: u64) {
        let id = profile.id.clone();
        self.orders
            .push(Order::Write(Write::Profile(profile.clone())));
        self.book.duos.push(Duo::new(profile));
        self.rooms.insert(id.clone(), Room::default());
        // Você está criando o Duo: a primeira fala não é novidade.
        self.write_line(&id, said, None, now);
        self.changed = true;
    }

    /// Mudar a ficha não solta o que você mandou parar (D26).
    pub fn edit(&mut self, mut profile: Profile) -> Done {
        let duo = self.duo_mut(&profile.id)?;
        profile.held = duo.profile.held;
        duo.profile = profile.clone();
        self.orders.push(Order::Write(Write::Profile(profile)));
        self.changed = true;
        Ok(())
    }

    /// Tira o Duo. As bancadas ficam, e passam a ser suas.
    pub fn remove(&mut self, id: &DuoId, now: u64) -> Done {
        self.duo_mut(id)?;
        self.orders
            .push(Order::Write(Write::Dismiss(id.clone(), now)));
        self.book.duos.retain(|d| d.profile.id != *id);
        self.rooms.remove(id);
        self.showing.remove(id);
        self.drop_talk(id);
        self.calls.retain(|_, c| c.duo != *id);
        self.changed = true;
        Ok(())
    }

    // ── A conversa ─────────────────────────────────────────────────────────

    pub fn say(&mut self, id: &DuoId, text: &str, now: u64) -> Done {
        self.say_with(id, text, vec![], now)
    }

    /// Com fotos, o texto pode vir vazio.
    pub fn say_with(&mut self, id: &DuoId, text: &str, photos: Vec<String>, now: u64) -> Done {
        let text = text.trim();
        if text.is_empty() && photos.is_empty() {
            return Err("escreva alguma coisa".to_owned());
        }
        self.duo_mut(id)?;
        self.line(
            id,
            Line {
                at: now,
                by: Speaker::You,
                text: text.to_owned(),
                card: None,
                photos,
            },
        );
        // A resposta em curso não leu isto: sai uma só, que leu tudo.
        self.drop_talk(id);
        if is_stop(text) {
            // O que ele ainda ia fazer não acontece depois do "para tudo".
            if let Some(room) = self.rooms.get_mut(id) {
                room.pending = false;
                room.retried = false;
                room.seen = None;
            }
            let stopped = self.stop_all(id, now);
            let said = match stopped {
                0 => "Parei. Nada estava andando, e nada novo começa até você mandar.".to_owned(),
                n => format!(
                    "Parei tudo. {} com você, e nada novo começa até você dizer \"pode seguir\" ou \
                     pedir outra coisa.",
                    if n == 1 {
                        "A bancada está".to_owned()
                    } else {
                        format!("As {n} bancadas estão")
                    }
                ),
            };
            self.speak(id, &said, None, now);
            return Ok(());
        }
        if let Some(room) = self.rooms.get_mut(id) {
            room.pending = true;
            room.retried = false;
            // O que ele já leu serve ainda, e a pergunta nova pode pedir mais.
            if let Some(seen) = &mut room.seen {
                seen.rounds = 0;
            }
        }
        self.pump(now);
        Ok(())
    }

    /// Descarta a resposta a você que ainda está sendo pensada, antes de ela
    /// fazer qualquer coisa.
    fn drop_talk(&mut self, id: &DuoId) {
        let talk = |c: &Call| c.duo == *id && matches!(c.what, What::Talk { .. });
        let dropped: Vec<u64> = self
            .calls
            .iter()
            .filter(|(_, c)| talk(c))
            .map(|(call, _)| *call)
            .collect();
        for call in dropped {
            self.calls.remove(&call);
            // Pode nem ter saído ainda, se as duas falas vieram juntas.
            self.orders
                .retain(|o| !matches!(o, Order::Ask { call: c, .. } if *c == call));
            self.orders.push(Order::Cancel { call });
        }
    }

    /// Só com o core (D26): interrompe e passa as bancadas para você.
    fn stop_all(&mut self, id: &DuoId, now: u64) -> usize {
        self.hold(id, true);
        self.cut_routines(id, now);
        self.cut_errands(id);
        let active: Vec<(DuoId, String)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .map(|(t, s)| (t.id.clone(), s.id.clone()))
            .collect();
        for (task, step) in &active {
            let _ = self.pause(id, task, step, now);
        }
        active.len()
    }

    /// Para uma bancada dele e a passa para você, até "pode seguir".
    fn pause(&mut self, id: &DuoId, task: &DuoId, step: &str, now: u64) -> Done {
        self.apply(id, task, step, Event::TakeOver, now)?;
        let mut workbench = None;
        if let Some(step) = self.step_mut(id, task, step) {
            step.paused = true;
            workbench = step.workbench.clone();
        }
        self.save(id, task);
        if let Some(workbench) = workbench {
            let node = None;
            self.orders.push(Order::Interrupt { workbench, node });
        }
        Ok(())
    }

    /// "Pode seguir": a fila anda, e o que o "para tudo" parou volta a trabalhar.
    fn carry_on(&mut self, id: &DuoId, now: u64) -> Done {
        self.hold(id, false);
        let paused: Vec<(DuoId, String)> = self
            .steps(id)
            .filter(|(_, s)| s.paused)
            .map(|(t, s)| (t.id.clone(), s.id.clone()))
            .collect();
        for (task, step) in &paused {
            self.apply(id, task, step, Event::HandBack, now)?;
        }
        Ok(())
    }

    /// Parado por você, ele não abre bancada nova.
    fn hold(&mut self, id: &DuoId, held: bool) {
        let Ok(duo) = self.duo_mut(id) else { return };
        if duo.profile.held != held {
            duo.profile.held = held;
            let profile = duo.profile.clone();
            self.orders.push(Order::Write(Write::Profile(profile)));
            self.changed = true;
        }
    }

    fn line(&mut self, id: &DuoId, line: Line) {
        let Some(room) = self.rooms.get_mut(id) else {
            return;
        };
        room.lines.push(line.clone());
        let extra = room.lines.len().saturating_sub(LINES);
        room.lines.drain(..extra);
        self.orders
            .push(Order::Write(Write::Line(id.clone(), line)));
        self.changed = true;
    }

    /// A fala na conversa e o aviso dela.
    fn speak(&mut self, id: &DuoId, text: &str, card: Option<Card>, now: u64) {
        self.speak_with(id, text, card, None, now);
    }

    /// `heard` é o que o aviso diz quando a fala é só o cartão.
    fn speak_with(
        &mut self,
        id: &DuoId,
        text: &str,
        card: Option<Card>,
        heard: Option<&str>,
        now: u64,
    ) {
        let spoken = Some(text.trim()).filter(|t| !t.is_empty());
        let words = spoken.or(heard).or(card.as_ref().map(notice::card_text));
        if let Some(words) = words {
            let waits = card.as_ref().is_some_and(notice::card_waits) || notice::asks(words);
            let about = card.as_ref().and_then(|c| self.subject(id, c));
            self.announce(id, about, words, waits);
        }
        self.write_line(id, text, card, now);
    }

    fn announce(&mut self, id: &DuoId, about: Option<String>, text: &str, waits: bool) {
        let Ok(duo) = self.duo(id) else { return };
        let name = duo.profile.name.clone();
        self.said.push(Said {
            duo: id.clone(),
            name,
            about,
            text: text.to_owned(),
            waits,
        });
    }

    /// O nome do que o cartão mostra.
    fn subject(&self, id: &DuoId, card: &Card) -> Option<String> {
        match card {
            Card::Status | Card::Benches { .. } | Card::Memory { .. } => None,
            Card::Errand { errand } => {
                let mut errands = self.duo(id).ok()?.errands.iter();
                errands.find(|e| e.id == *errand).map(|e| e.bench.clone())
            }
            Card::Remove { name, .. } => Some(name.clone()),
            Card::Task { task }
            | Card::Bench { task }
            | Card::Delivery { task }
            | Card::Question { task }
            | Card::Stuck { task }
            | Card::Kept { task } => self.task(id, task).map(|t| t.title.clone()),
            Card::Routine { routine, .. } => self.routine(id, routine).map(|r| r.name.clone()),
        }
    }

    fn write_line(&mut self, id: &DuoId, text: &str, card: Option<Card>, now: u64) {
        if text.trim().is_empty() && card.is_none() {
            return;
        }
        self.line(
            id,
            Line {
                at: now,
                by: Speaker::Duo,
                text: text.trim().to_owned(),
                card,
                photos: vec![],
            },
        );
    }

    fn log(&mut self, id: &DuoId, task: &DuoId, text: impl Into<String>, now: u64) {
        self.orders.push(Order::Write(Write::Log(
            id.clone(),
            LogEntry {
                at: now,
                text: text.into(),
                task: Some(task.as_str().to_owned()),
                step: None,
            },
        )));
    }

    // ── As chamadas ao modelo ──────────────────────────────────────────────

    /// Chama o modelo onde há o que decidir: uma chamada de conversa por Duo e
    /// uma por bancada que precisa de decisão, para nenhuma esperar outra (D2).
    fn pump(&mut self, now: u64) {
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter()
            .map(|d| d.profile.id.clone())
            .collect();
        for id in ids {
            if !self.is_answering(&id) {
                self.ask_talk(&id);
            }
            self.ask_work(&id, now);
            self.ask_errands(&id);
        }
    }

    fn ask_talk(&mut self, id: &DuoId) {
        let Some(room) = self.rooms.get_mut(id).filter(|r| r.pending) else {
            return;
        };
        room.pending = false;
        let Some(duo) = self.book.duos.iter().find(|d| d.profile.id == *id) else {
            return;
        };
        let room = &self.rooms[id];
        let seen = room.seen.as_ref();
        let request = decider::talk(
            duo,
            &self.projects_of(&duo.profile),
            &room.lines,
            &room.facts,
            &decider::Sight {
                benches: &self.scene_of(id),
                seen: seen.map(|s| s.text.as_str()),
                may_look: seen.is_none_or(|s| s.rounds < MAX_LOOKS),
            },
        );
        let photos = request.photos.clone();
        self.call(id, Lane::Talk, What::Talk { photos }, request);
    }

    fn ask_work(&mut self, id: &DuoId, now: u64) {
        let Some(duo) = self.book.duos.iter().find(|d| d.profile.id == *id) else {
            return;
        };
        let failures = |task: &Task, step: &Step| {
            let key = (task.id.clone(), step.id.clone());
            self.failures.get(&key)
        };
        let asked: Vec<(&DuoId, &String)> = self
            .calls
            .values()
            .filter(|c| c.duo == *id)
            .filter_map(|c| match &c.what {
                What::Work { task, step, .. } => Some((task, step)),
                _ => None,
            })
            .collect();
        let facts = self.rooms.get(id).map_or(&[][..], |r| &r.facts);
        let projects = self.projects_of(&duo.profile);
        let next: Vec<(What, Request)> = duo
            .tasks
            .iter()
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
            .filter(|(t, s)| !asked.contains(&(&t.id, &s.id)))
            .filter(|(t, s)| failures(t, s).is_none_or(|f| f.until <= now))
            .filter_map(|(task, step)| {
                let wake = step.wake.clone()?;
                let refused = failures(task, step).map(|f| f.why.as_str());
                let request = decider::work(duo, &projects, task, step, &wake, facts, refused);
                let what = What::Work {
                    task: task.id.clone(),
                    step: step.id.clone(),
                    wake,
                };
                Some((what, request))
            })
            .take(WORK_CALLS.saturating_sub(self.work_calls(id)))
            .collect();
        for (what, request) in next {
            self.call(id, Lane::Work, what, request);
        }
    }

    /// As decisões de bancada em curso.
    fn work_calls(&self, id: &DuoId) -> usize {
        let work = |c: &&Call| matches!(c.what, What::Work { .. } | What::Errand { .. });
        let mine = self.calls.values().filter(|c| c.duo == *id);
        mine.filter(work).count()
    }

    fn call(&mut self, id: &DuoId, lane: Lane, what: What, request: Request) {
        self.next_call += 1;
        let call = self.next_call;
        self.calls.insert(
            call,
            Call {
                duo: id.clone(),
                what,
            },
        );
        self.orders.push(Order::Ask {
            call,
            duo: id.clone(),
            lane,
            request,
        });
        self.changed = true;
    }

    /// O modelo respondeu, ou o processo dele falhou.
    pub fn answered(&mut self, call: u64, answer: Result<String, String>, now: u64) {
        let Some(Call { duo, what }) = self.calls.remove(&call) else {
            return;
        };
        self.changed = true;
        let decision = answer.and_then(|out| decider::read(&out));
        match what {
            What::Talk { photos } => {
                let retried = self.rooms.get(&duo).is_some_and(|r| r.retried);
                let mut looking = false;
                let again = match decision {
                    Ok(decision) => {
                        let wanted = decision.looks();
                        looking = !wanted.is_empty();
                        if looking {
                            self.look_closer(&duo, wanted);
                        } else {
                            self.talked(&duo, decision, &photos, now);
                        }
                        false
                    }
                    Err(why) if retried || is_limit(&why) => {
                        let text = format!(
                            "Não consegui responder agora: {why}. Mande de novo quando quiser."
                        );
                        self.speak(&duo, &text, None, now);
                        false
                    }
                    Err(_) => true,
                };
                if let Some(room) = self.rooms.get_mut(&duo) {
                    room.retried = again;
                    room.pending |= again;
                    // O que ele leu serve a esta resposta, e envelhece logo.
                    if !looking && !again {
                        room.seen = None;
                    }
                }
            }
            What::Work { task, step, wake } => {
                // A etapa andou enquanto o modelo pensava: a resposta é de
                // outra situação.
                let still = self
                    .step(&duo, &task, &step)
                    .is_some_and(|s| s.wake.as_ref() == Some(&wake));
                if still {
                    self.decided(&duo, &task, &step, &wake, decision, now);
                }
            }
            What::Errand { errand, retried } => {
                self.errand_answered(&duo, errand, retried, decision, now);
            }
            What::Routine { key, since } => {
                self.routine_answered(&duo, &key, since, decision, now);
            }
        }
        self.pump(now);
    }

    /// `photos` são as que ele viu: é por elas que os números dele valem.
    fn talked(&mut self, id: &DuoId, decision: Decision, photos: &[String], now: u64) {
        let mut cards = Vec::new();
        let mut refused = decision.broken;
        for action in decision.actions {
            match self.talk_action(id, action, photos, now) {
                Ok(card) => cards.extend(card),
                Err(why) => refused.push(why),
            }
        }
        let mut cards = cards.into_iter();
        self.speak(id, &decision.reply, cards.next(), now);
        for card in cards {
            self.speak(id, "", Some(card), now);
        }
        if !refused.is_empty() {
            let text = format!("Isto eu não consegui fazer: {}.", refused.join("; "));
            self.speak(id, &text, None, now);
        }
    }

    fn talk_action(
        &mut self,
        id: &DuoId,
        action: Action,
        photos: &[String],
        now: u64,
    ) -> Result<Option<Card>, String> {
        match action {
            Action::OpenTask {
                title,
                project,
                brief,
                items,
                photos: chosen,
                after,
                bench,
            } => {
                let wanted = Wanted {
                    title: &title,
                    project: &project,
                    brief: &brief,
                    items: &items,
                    photos: self.pictured(id, photos, &chosen),
                    after: &after,
                    asked: None,
                };
                let task = match bench.as_deref().filter(|b| !b.trim().is_empty()) {
                    Some(bench) => self.request(id, bench, wanted, now)?,
                    None => self.open_task(id, wanted, now)?,
                };
                self.hold(id, false);
                Ok(Some(Card::Task { task }))
            }
            Action::OpenBench { title, project } => {
                let task = self.open_bench(id, &title, &project, now)?;
                self.hold(id, false);
                Ok(Some(Card::Task { task }))
            }
            Action::Adopt { bench } => {
                let task = self.adopt(id, &bench, now)?;
                Ok(Some(Card::Bench { task }))
            }
            Action::Routine(spoken) => {
                let form = spoken.form()?;
                // O mesmo nome é a mesma rotina: ela muda, e não se repete.
                let wanted = form.name.to_lowercase();
                let before = self
                    .duo(id)?
                    .routines
                    .iter()
                    .find(|r| r.name.to_lowercase() == wanted)
                    .map(|r| r.id.clone());
                let routine = self.save_routine(id, before.as_deref(), form, now)?;
                Ok(Some(Card::Routine {
                    routine,
                    suggests: false,
                }))
            }
            Action::DropRoutine { name } => {
                let wanted = name.trim().to_lowercase();
                let key = self
                    .duo(id)?
                    .routines
                    .iter()
                    .find(|r| r.id == wanted || r.name.to_lowercase() == wanted)
                    .map(|r| r.id.clone())
                    .ok_or_else(|| format!("não achei a rotina \"{name}\""))?;
                self.act_routine(id, &key, RoutineMove::Remove, now)?;
                Ok(None)
            }
            Action::Tell {
                text,
                task,
                bench,
                agent,
                photos: chosen,
            } => {
                let photos = self.pictured(id, photos, &chosen);
                let to = To {
                    task: task.as_deref(),
                    bench: bench.as_deref(),
                    agent: agent.as_deref(),
                };
                self.tell(id, &to, &text, photos, now)
            }
            Action::DropTask { task } => {
                let task = self.find_task(id, &task)?;
                self.act(id, &task, Move::Drop, now)?;
                Ok(None)
            }
            Action::Done { task } => self.finish(id, &task).map(|()| None),
            Action::OpenResult { task } => {
                self.open_result(id, task.as_deref(), now).map(|()| None)
            }
            Action::HideTask { task } => {
                let task = self.task_named(id, &task)?.id.clone();
                self.hide(id, &task, true).map(|()| None)
            }
            Action::Status => Ok(Some(Card::Status)),
            Action::Resume => {
                self.carry_on(id, now)?;
                Ok(None)
            }
            Action::Remember { text } => {
                let text: String = text.trim().chars().take(MAX_FACT).collect();
                if text.is_empty() {
                    return Err("o que guardar veio vazio".to_owned());
                }
                let room = self.rooms.entry(id.clone()).or_default();
                if room.facts.iter().any(|f| !f.gone && f.text == text) {
                    return Ok(None);
                }
                let number = room.facts.iter().map(|f| f.number).max().unwrap_or(0) + 1;
                let card = Card::Memory {
                    fact: number,
                    text: text.clone(),
                };
                room.facts.push(Fact {
                    number,
                    at: now,
                    text,
                    gone: false,
                });
                self.save_facts(id);
                Ok(Some(card))
            }
            Action::Forget { fact } => {
                self.forget(id, fact, false)?;
                let room = self.rooms.get(id);
                let text = room
                    .and_then(|r| r.facts.iter().find(|f| f.number == fact))
                    .map(|f| f.text.clone());
                Ok(text.map(|text| Card::Memory { fact, text }))
            }
            other => self.bench_action(id, other, now),
        }
    }

    /// Tira da memória ou, com `back`, põe de novo o que saiu.
    pub fn forget(&mut self, id: &DuoId, number: u32, back: bool) -> Done {
        let fact = self
            .rooms
            .get_mut(id)
            .and_then(|r| {
                r.facts
                    .iter_mut()
                    .find(|f| f.number == number && f.gone == back)
            })
            .ok_or_else(|| format!("isto não está na memória: {number}"))?;
        fact.gone = !back;
        self.save_facts(id);
        Ok(())
    }

    fn save_facts(&mut self, id: &DuoId) {
        if let Some(room) = self.rooms.get(id) {
            let facts = room.facts.clone();
            self.orders
                .push(Order::Write(Write::Facts(id.clone(), facts)));
        }
        self.changed = true;
    }

    /// As fotos que ele escolheu pelo número. Sem escolher, vão as da sua
    /// última fala: melhor uma a mais que a bancada sem ver o que você mostrou.
    fn pictured(&self, id: &DuoId, seen: &[String], chosen: &[usize]) -> Vec<String> {
        let chosen: Vec<String> = chosen
            .iter()
            .filter_map(|n| seen.get(n.checked_sub(1)?).cloned())
            .collect();
        if !chosen.is_empty() {
            return chosen;
        }
        self.last_said(id)
            .map(|l| l.photos.clone())
            .unwrap_or_default()
    }

    fn last_said(&self, id: &DuoId) -> Option<&Line> {
        let room = self.rooms.get(id)?;
        room.lines.iter().rev().find(|l| l.by == Speaker::You)
    }

    fn open_task(&mut self, id: &DuoId, wanted: Wanted<'_>, now: u64) -> Result<DuoId, String> {
        let Wanted {
            title,
            project,
            brief,
            items,
            photos,
            after,
            asked,
        } = wanted;
        let after = pending_among(self.duo(id)?, after)?;
        let project = self.project_named(id, project)?;
        let items: Vec<Item> = items_of(items)
            .enumerate()
            .map(|(i, text)| Item::new(&(i + 1).to_string(), &text, Author::Duo))
            .collect();
        if items.is_empty() {
            return Err("a tarefa veio sem o que conferir".to_owned());
        }
        let request = self.asked(id, asked, title);
        let key = self.new_task(id, title, &request, items, &project, now)?;
        if let Some(task) = self.task_mut(id, &key) {
            brief.trim().clone_into(&mut task.brief);
            task.photos = photos;
            task.after = after;
        }
        self.log(id, &key, format!("Tarefa aberta: {}", short(title)), now);
        self.save(id, &key);
        Ok(key)
    }

    /// O pedido com as palavras de quem pediu: a rotina, ou a sua última fala.
    fn asked(&self, id: &DuoId, routine: Option<&str>, title: &str) -> String {
        let said = || self.last_said(id).map(|l| l.text.clone());
        routine
            .map(str::to_owned)
            .or_else(said)
            .filter(|t| !t.is_empty())
            .unwrap_or_else(|| short(title))
    }

    /// Recado do Duo ao maestro. O que você pediu na conversa passa por aqui.
    fn tell(
        &mut self,
        id: &DuoId,
        to: &To<'_>,
        text: &str,
        photos: Vec<String>,
        now: u64,
    ) -> Result<Option<Card>, String> {
        if text.trim().is_empty() {
            return Err("o recado veio vazio".to_owned());
        }
        if to.bench.is_some_and(|b| !b.trim().is_empty()) {
            return self.tell_bench(id, to, text, photos, now);
        }
        let task = match to.task.filter(|t| !t.trim().is_empty()) {
            Some(task) => self.find_task(id, task)?,
            None => {
                let mut with_me = self
                    .steps(id)
                    .filter(|(_, s)| s.state.is_active() && s.workbench.is_some());
                let (first, _) = with_me
                    .next()
                    .ok_or("faltou dizer para qual bancada é o recado")?;
                if with_me.next().is_some() {
                    return Err("há mais de uma bancada andando: faltou dizer qual".to_owned());
                }
                first.id.clone()
            }
        };
        let working = self
            .steps(id)
            .find(|(t, s)| t.id == task && s.state.is_active() && s.workbench.is_some())
            .map(|(_, s)| s.id.clone());
        let Some(step) = working else {
            // Parada, pronta ou com você, a bancada dela ainda ouve.
            let site = self.task(id, &task).and_then(|t| t.site.as_ref());
            let bench = site.map(|s| s.workbench.clone());
            let bench = bench.ok_or("essa tarefa ainda não tem bancada")?;
            let to = To {
                bench: Some(&bench),
                agent: to.agent,
                task: None,
            };
            return self.tell_bench(id, &to, text, photos, now);
        };
        self.apply(id, &task, &step, Event::Answered, now)?;
        self.letter_with(id, &task, &step, Role::Maestro, text.trim(), photos);
        Ok(None)
    }

    // ── As decisões do trabalho ────────────────────────────────────────────

    fn decided(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        decision: Result<Decision, String>,
        now: u64,
    ) {
        let decision = match decision {
            Ok(decision) => decision,
            Err(why) => return self.undecided(id, task, step, wake, &why, now),
        };
        let mut moved = false;
        let mut why = decision.broken.join("; ");
        for action in decision.actions {
            match self.work_action(id, task, step, wake, action, now) {
                Ok(decisive) => moved |= decisive,
                Err(refused) => why = refused,
            }
        }
        if !moved {
            if why.is_empty() {
                why = "ele não disse o que fazer".to_owned();
            }
            return self.undecided(id, task, step, wake, &why, now);
        }
        self.failures.remove(&(task.clone(), step.to_owned()));
        if let Some(step) = self.step_mut(id, task, step)
            && step.wake.as_ref() == Some(wake)
        {
            step.wake = None;
        }
        self.save(id, task);
        self.speak(id, &decision.reply, None, now);
    }

    /// `Ok(true)` quando a ação resolve o que o acordou.
    fn work_action(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        action: Action,
        now: u64,
    ) -> Result<bool, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let event = match (wake, action) {
            (Wake::Listed, Action::ApproveList) => Event::ApproveList,
            (Wake::Listed, Action::AddItem { text }) => {
                let text = text.trim();
                if text.is_empty() {
                    return Err("o item veio vazio".to_owned());
                }
                let items = vec![(next_item(current), text.to_owned())];
                let by = Author::Duo;
                let event = Event::Propose {
                    items,
                    by,
                    note: None,
                };
                self.apply(id, task, step, event, now)?;
                return Ok(false);
            }
            (Wake::Listed, Action::RemoveItem { item, why }) => {
                let by = Author::Duo;
                self.apply(id, task, step, Event::Remove { item, by, why }, now)?;
                return Ok(false);
            }
            (Wake::Reviewed, Action::Accept { check }) => {
                self.apply(id, task, step, Event::Accept, now)?;
                if let Some(step) = self.step_mut(id, task, step) {
                    step.set_checks(result::points(&check));
                }
                self.save(id, task);
                return Ok(true);
            }
            (Wake::Reviewed, Action::SendBack { why }) => Event::SendBack { why },
            (Wake::Asked { ask, options, .. }, Action::Tell { text, .. }) => {
                self.reply_ask(ask, options, &text);
                return Ok(true);
            }
            (_, Action::Tell { text, .. }) => {
                if text.trim().is_empty() {
                    return Err("o recado veio vazio".to_owned());
                }
                self.letter(id, task, step, Role::Maestro, text.trim());
                return Ok(true);
            }
            (_, Action::AskYou { text }) => {
                let text = text.trim().to_owned();
                if text.is_empty() {
                    return Err("a pergunta veio vazia".to_owned());
                }
                if let Wake::Asked { ask, .. } = wake {
                    self.orders.push(Order::Refuse {
                        ask: ask.clone(),
                        why:
                            "Perguntei ao usuário. Pare aqui e termine com [[ED:ask]]; a resposta \
                              chega por mensagem."
                                .to_owned(),
                    });
                }
                self.apply(id, task, step, Event::AskYou { text: text.clone() }, now)?;
                let card = Card::Question { task: task.clone() };
                self.speak(id, &text, Some(card), now);
                return Ok(true);
            }
            _ => return Err("essa decisão não cabe agora".to_owned()),
        };
        self.apply(id, task, step, event, now)?;
        Ok(true)
    }

    fn reply_ask(&mut self, ask: &str, options: &[String], text: &str) {
        let wanted = text.trim().to_lowercase();
        let ask = ask.to_owned();
        self.orders.push(
            match options.iter().find(|o| o.trim().to_lowercase() == wanted) {
                Some(choice) => Order::Choose {
                    ask,
                    choice: choice.clone(),
                },
                None => Order::Refuse {
                    ask,
                    why: format!("Resposta do Duo: {}", text.trim()),
                },
            },
        );
    }

    /// A chamada falhou ou não decidiu: outra logo, outra em dez minutos, e aí
    /// a etapa fica impedida. O limite do plano só adia (D6).
    fn undecided(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wake: &Wake,
        why: &str,
        now: u64,
    ) {
        let key = (task.clone(), step.to_owned());
        let failures = self.failures.entry(key.clone()).or_default();
        why.clone_into(&mut failures.why);
        if is_limit(why) {
            failures.until = now + RETRY_MS;
            return;
        }
        failures.count += 1;
        match failures.count {
            1 => failures.until = now,
            2 => failures.until = now + RETRY_MS,
            _ => {
                self.failures.remove(&key);
                if let Wake::Asked { ask, .. } = wake {
                    self.orders.push(Order::Refuse {
                        ask: ask.clone(),
                        why: UNANSWERED.to_owned(),
                    });
                }
                let why = format!("Não consegui decidir o próximo passo: {why}");
                let _ = self.apply(id, task, step, Event::Block { why }, now);
            }
        }
    }

    // ── O que vem da bancada ───────────────────────────────────────────────

    /// De quem é a bancada e a etapa aberta nela.
    fn holder(&self, workbench: &str) -> Option<(DuoId, DuoId, String)> {
        self.book.duos.iter().find_map(|duo| {
            duo.tasks
                .iter()
                .filter(|t| t.outcome.is_none())
                .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
                .find(|(_, s)| s.workbench.as_deref() == Some(workbench) && !s.state.is_over())
                .map(|(t, s)| (duo.profile.id.clone(), t.id.clone(), s.id.clone()))
        })
    }

    /// O Duo que está tocando a bancada, se for um.
    pub fn owner(&self, workbench: &str) -> Option<&Profile> {
        match self.book.owner(workbench) {
            Owner::You => None,
            Owner::Duo(id) => self.duo(&id).ok().map(|d| &d.profile),
        }
    }

    /// O que os agentes dela fazem interessa a um Duo: ele a toca, ou espera
    /// resposta de um recado.
    pub fn attends(&self, workbench: &str) -> bool {
        self.owner(workbench).is_some() || self.is_expected(workbench)
    }

    /// As bancadas que algum Duo está tocando.
    pub fn benches(&self) -> BTreeSet<String> {
        self.benches_where(StepState::is_active)
    }

    /// Também as que só esperam o seu merge: quem mostra isso é o Duo, e não
    /// os terminais parados delas. A que leva a tarefa ao servidor pode pedir a
    /// sua permissão, e aí ela mesma chama.
    pub fn quiet_benches(&self) -> BTreeSet<String> {
        let mut quiet = self.benches_where(|s| s.is_active() || s == StepState::Accepted);
        let tasks = self.book.duos.iter().flat_map(|d| &d.tasks);
        for task in tasks.filter(|t| t.landing.as_ref().is_some_and(Landing::is_going)) {
            if let Some(site) = &task.site {
                quiet.remove(&site.workbench);
            }
        }
        quiet
    }

    fn benches_where(&self, wanted: fn(StepState) -> bool) -> BTreeSet<String> {
        self.book
            .duos
            .iter()
            .flat_map(|d| &d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| &t.steps)
            .filter(|s| wanted(s.state))
            .filter_map(|s| s.workbench.clone())
            .collect()
    }

    /// A tarefa por escrito, para o `egeon duo`.
    pub fn sheet(&self, workbench: &str) -> Option<String> {
        let (id, task, step) = self.holder(workbench)?;
        let task = self.duo(&id).ok()?.tasks.iter().find(|t| t.id == task)?;
        Some(bench::sheet(task, task.step(&step).ok()?))
    }

    /// A tarefa aberta da bancada, para o runtime olhar o git.
    pub fn work(&self, workbench: &str) -> Option<Work> {
        let (id, task, _) = self.holder(workbench)?;
        self.work_of(&id, self.task(&id, &task)?)
    }

    /// A tarefa pelo nome dela, para o runtime olhar o git.
    pub fn work_on(&self, id: &DuoId, task: &DuoId) -> Option<Work> {
        self.work_of(id, self.task(id, task)?)
    }

    /// O git foi olhado: a principal de cada repositório da tarefa é esta agora.
    pub fn refreshed(&mut self, id: &DuoId, task: &DuoId, site: Site) {
        let Some(found) = self.task_mut(id, task) else {
            return;
        };
        let changed = |s: &Site| s.workbench == site.workbench && *s != site;
        if found.outcome.is_none() && found.site.as_ref().is_some_and(changed) {
            found.site = Some(site);
            self.save(id, task);
        }
    }

    /// O que a bancada mandou pelo `egeon duo`. O texto da resposta é o que o
    /// agente lê no terminal dele.
    pub fn report(
        &mut self,
        workbench: &str,
        node: &str,
        report: Report,
        now: u64,
    ) -> Result<String, String> {
        let (id, task, step) = self
            .holder(workbench)
            .ok_or("esta bancada não tem tarefa de um Duo")?;
        let state = self.step(&id, &task, &step).map(|s| s.state);
        if state == Some(StepState::WithYou) {
            return Err("a bancada está com o usuário; o Duo volta quando ele devolver".to_owned());
        }
        if state == Some(StepState::Standby) || state == Some(StepState::Queued) {
            return Err("não há tarefa em andamento nesta bancada".to_owned());
        }
        let from_reviewer = self.cast(workbench).role(node) == Some(Role::Reviewer);
        if from_reviewer != matches!(report, Report::Review(_)) {
            return Err(if from_reviewer {
                "a revisora só manda o veredito, com `egeon duo review`"
            } else {
                "quem escreveu não revisa: o veredito é da revisora"
            }
            .to_owned());
        }
        let said = match report {
            Report::Items(texts) => self.listed(&id, &task, &step, texts, now)?,
            Report::Start { items, only } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                if items.is_empty() {
                    return Err("diga o número do item: `egeon duo start 2`".into());
                }
                self.apply(&id, &task, &step, Event::Begin { items, only }, now)?;
                let doing = self.ids_in(&id, &task, &step, |s| s == ItemState::Doing);
                format!("Em andamento agora: {}.", doing.join(", "))
            }
            Report::Done { item, how } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                let event = Event::Claim {
                    item: item.clone(),
                    how,
                };
                self.apply(&id, &task, &step, event, now)?;
                let left = self.undone(&id, &task, &step);
                if left.is_empty() {
                    format!("Item {item} marcado. Era o último: falta o `egeon duo deliver`.")
                } else {
                    format!("Item {item} marcado. Falta: {}.", left.join(", "))
                }
            }
            Report::Deliver {
                seen,
                summary,
                show,
            } => {
                if state == Some(StepState::Listing) {
                    return Err("a lista ainda não foi aprovada: ninguém altera nada antes".into());
                }
                let commit = seen.commit.clone();
                let delivery = delivery(seen, node, summary);
                let event = Event::Deliver { delivery, show };
                self.apply(&id, &task, &step, event, now)?;
                let state = self.step(&id, &task, &step).map(|s| s.state);
                let next = if state == Some(StepState::Accepted) {
                    "O usuário já a aceitou"
                } else {
                    "A revisora vai conferir"
                };
                format!("Entrega recebida, commit {commit}. {next}; encerre o turno.")
            }
            Report::Review(text) => self.reviewed(&id, &task, &step, node, &text, now)?,
        };
        self.pump(now);
        Ok(said)
    }

    fn undone(&self, id: &DuoId, task: &DuoId, step: &str) -> Vec<String> {
        self.ids_in(id, task, step, |s| {
            matches!(s, ItemState::Pending | ItemState::Doing)
        })
    }

    fn ids_in(
        &self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        wanted: fn(ItemState) -> bool,
    ) -> Vec<String> {
        self.step(id, task, step)
            .into_iter()
            .flat_map(Step::live_items)
            .filter(|i| wanted(i.state))
            .map(|i| i.id.clone())
            .collect()
    }

    fn listed(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        texts: Vec<String>,
        now: u64,
    ) -> Result<String, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let first: usize = next_item(current).parse().unwrap_or(1);
        let listing = current.state == StepState::Listing;
        let items: Vec<(String, String)> = texts
            .iter()
            .map(|t| t.trim().trim_start_matches(['-', '*', ' ']))
            .filter(|t| !t.is_empty())
            .enumerate()
            .map(|(i, text)| ((first + i).to_string(), text.to_owned()))
            .collect();
        if current.live_items().count() + items.len() > 3 * MAX_ITEMS {
            return Err("a lista ficou grande demais: junte os itens parecidos".to_owned());
        }
        let numbers: Vec<String> = items.iter().map(|(id, _)| id.clone()).collect();
        let note = (!listing).then(|| "entrou com o trabalho andando".to_owned());
        let by = Author::Maestro;
        self.apply(id, task, step, Event::Propose { items, by, note }, now)?;
        if !listing {
            return Ok(format!("Na lista: {}.", numbers.join(", ")));
        }
        self.wake(id, task, step, Wake::Listed);
        Ok(
            "Recebi. Encerre o turno sem alterar nada: eu confiro a lista e aviso para começar."
                .to_owned(),
        )
    }

    fn reviewed(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        node: &str,
        text: &str,
        now: u64,
    ) -> Result<String, String> {
        let current = self.step(id, task, step).ok_or("a etapa sumiu")?;
        let commit = current
            .delivery
            .as_ref()
            .filter(|_| current.state == StepState::Checking)
            .map(|d| d.commit.clone())
            .ok_or("não há entrega para conferir agora")?;
        let verdict = bench::verdict(current, text)?;
        let approved = verdict.approved();
        for (item, ok, what) in verdict.items {
            let event = if ok {
                let commit = commit.clone();
                Event::Verify {
                    item,
                    proof: Proof { what, commit },
                }
            } else {
                Event::Refute { item, why: what }
            };
            self.apply(id, task, step, event, now)?;
        }
        let review = Review {
            by: node.to_owned(),
            commit,
            approved,
            note: verdict.note,
        };
        self.apply(id, task, step, Event::Reviewed(review), now)?;
        self.wake(id, task, step, Wake::Reviewed);
        Ok("Veredito recebido. Encerre o turno.".to_owned())
    }

    fn wake(&mut self, id: &DuoId, task: &DuoId, step: &str, wake: Wake) {
        self.failures.remove(&(task.clone(), step.to_owned()));
        if let Some(step) = self.step_mut(id, task, step) {
            step.wake = Some(wake);
        }
        self.save(id, task);
    }

    /// Um agente da bancada fechou o turno. `said` é a última fala dele;
    /// `asking`, se ele parou com uma pergunta.
    pub fn stopped(&mut self, workbench: &str, node: &str, asking: bool, said: &str, now: u64) {
        if self.errand_back(workbench, node, said, now) {
            return self.pump(now);
        }
        let Some(role) = self.cast(workbench).role(node) else {
            return;
        };
        let Some((id, task, step_id)) = self.holder(workbench) else {
            return;
        };
        let Some(step) = self.step(&id, &task, &step_id) else {
            return;
        };
        let theirs = match role {
            Role::Maestro => matches!(
                step.state,
                StepState::Listing | StepState::Working | StepState::Fixing
            ),
            Role::Reviewer => step.state == StepState::Checking && step.review.is_none(),
        };
        // Com recado por ler, pergunta aberta ou decisão a caminho, o próximo
        // passo não é de quem parou.
        let busy = step.wake.is_some()
            || step.question.is_some()
            || step.letters.iter().any(|l| l.to == role);
        if !theirs || busy {
            return;
        }
        let reminder = if step.waived {
            bench::AS_IT_IS
        } else {
            bench::nudge(step.state, role)
        };
        let nudges = step.nudges + 1;
        if nudges > MAX_NUDGES {
            let why = format!(
                "A bancada parou {MAX_NUDGES} vezes sem avançar. A última fala: {}",
                said.chars().take(300).collect::<String>()
            );
            let _ = self.apply(&id, &task, &step_id, Event::Block { why }, now);
            return self.pump(now);
        }
        if let Some(step) = self.step_mut(&id, &task, &step_id) {
            step.nudges = nudges;
        }
        // A primeira parada calada costuma ser esquecimento: o lembrete é do
        // core, sem gastar uma chamada.
        if role == Role::Reviewer || (!asking && nudges == 1) {
            self.letter(&id, &task, &step_id, role, reminder);
        } else {
            let said = said.trim().to_owned();
            self.wake(&id, &task, &step_id, Wake::Stopped { said });
        }
        self.pump(now);
    }

    /// Houve trabalho de verdade na bancada: a conversa de um agente andou.
    pub fn moved(&mut self, workbench: &str, now: u64) {
        let Some((id, task, step)) = self.holder(workbench) else {
            return;
        };
        if let Some(step) = self.step_mut(&id, &task, &step)
            && step.state.is_active()
        {
            step.progress_at = now;
            step.stalls = 0;
        }
    }

    /// O agente começou um turno. `queued` é o que ainda está na fila do
    /// terminal dele: recado que está lá não foi lido, e o turno é de outra
    /// coisa.
    pub fn read(&mut self, workbench: &str, node: &str, queued: &[String]) {
        self.errand_read(workbench, node, queued);
        let role = self.cast(workbench).role(node);
        let (Some(role), Some((id, task, step))) = (role, self.holder(workbench)) else {
            return;
        };
        let Some(step) = self.step_mut(&id, &task, &step) else {
            return;
        };
        let read = |l: &Letter| l.to == role && l.sent && !is_queued(queued, &l.text);
        let Some(at) = step.letters.iter().position(read) else {
            return;
        };
        step.letters.remove(at);
        self.save(&id, &task);
    }

    // ── A bancada ──────────────────────────────────────────────────────────

    pub fn opened(&mut self, id: &DuoId, task: &DuoId, site: Result<Site, String>, now: u64) {
        self.opening.remove(task);
        self.changed = true;
        let Some(step) = self
            .task(id, task)
            .filter(|t| t.outcome.is_none())
            .and_then(|t| t.steps.iter().find(|s| s.state == StepState::Queued))
            .map(|s| s.id.clone())
        else {
            return;
        };
        let site = match site {
            Ok(site) => site,
            Err(why) => {
                let why = format!("Não consegui abrir a bancada: {why}");
                return self.block_queued(id, task, &step, why, now);
            }
        };
        let (known, idle) = self
            .task(id, task)
            .map_or((false, false), |t| (t.site.is_some(), t.is_idle()));
        // Você mandou parar enquanto ela abria: fica pronta, esperando.
        if self.is_held(id) {
            if let Some(task) = self.task_mut(id, task) {
                task.site = Some(site);
            }
            return self.save(id, task);
        }
        let bench = site.workbench.as_str();
        let started = if idle {
            self.book.park(id, task, &step, bench, now)
        } else {
            self.book.start(id, task, &step, bench, now)
        };
        if let Err(error) = started {
            let why = format!("Não consegui abrir a bancada: {error}");
            return self.block_queued(id, task, &step, why, now);
        }
        if let Some(task) = self.task_mut(id, task) {
            task.site = Some(site);
        }
        let brief = self
            .duo(id)
            .ok()
            .zip(self.task(id, task).filter(|_| !idle))
            .and_then(|(duo, t)| {
                let text = bench::brief(&duo.profile, t, t.step(&step).ok()?);
                Some((text, t.photos.clone()))
            });
        if let Some((brief, photos)) = brief {
            self.letter_with(id, task, &step, Role::Maestro, &brief, photos);
        }
        if !known {
            let card = Card::Bench { task: task.clone() };
            self.speak(id, "", Some(card), now);
        }
        let logged = if idle {
            "Bancada aberta, em espera"
        } else {
            "Bancada começou o pedido"
        };
        self.log(id, task, logged, now);
        self.save(id, task);
    }

    /// A etapa nem começou, então o bloqueio não passa pelos acontecimentos de
    /// quem já trabalha.
    fn block_queued(&mut self, id: &DuoId, task: &DuoId, step: &str, why: String, now: u64) {
        if let Some(step) = self.step_mut(id, task, step) {
            step.state = StepState::Blocked;
            step.blocked_by = Some(why.clone());
        }
        self.save(id, task);
        let card = Card::Stuck { task: task.clone() };
        self.speak_with(id, "", Some(card), Some(&why), now);
        self.log(id, task, format!("Impedida: {why}"), now);
    }

    fn is_held(&self, id: &DuoId) -> bool {
        self.duo(id).is_ok_and(|d| d.profile.held)
    }

    fn letter(&mut self, id: &DuoId, task: &DuoId, step: &str, to: Role, text: &str) {
        self.letter_with(id, task, step, to, text, vec![]);
    }

    fn letter_with(
        &mut self,
        id: &DuoId,
        task: &DuoId,
        step: &str,
        to: Role,
        text: &str,
        photos: Vec<String>,
    ) {
        if let Some(step) = self.step_mut(id, task, step) {
            step.letters.push(Letter {
                to,
                text: text.to_owned(),
                photos,
                sent: false,
            });
        }
        self.save(id, task);
    }

    // ── O relógio ──────────────────────────────────────────────────────────

    pub fn tick(&mut self, now: u64, world: &World) {
        let before = self.last_tick.replace(now);
        if before.is_none() {
            self.reopened(now);
        }
        let gap = now.saturating_sub(before.unwrap_or(now));
        let asleep = if gap > ASLEEP_MS { gap } else { 0 };
        self.answer_asks(now, world);
        let ids: Vec<DuoId> = self
            .book
            .duos
            .iter()
            .map(|d| d.profile.id.clone())
            .collect();
        for id in ids {
            self.missing_benches(&id, now, world);
            self.tick_failures(&id, now, world);
            self.tick_tasks(&id, now, gap, asleep, world);
            self.tick_routines(&id, now);
            self.send_letters(&id);
            self.watch_errands(&id, now, world);
            self.send_errands(&id);
            self.watch_landings(&id, now);
            self.clear_benches(&id, now, world);
            self.watch_showing(&id, now);
        }
        self.note_pauses(now);
        self.pump(now);
    }

    /// O tempo com o app fechado não é falta de avanço (D5, D6).
    fn reopened(&mut self, now: u64) {
        self.routines_reopened(now);
        let since = now.saturating_sub(STALL_MS - REOPENED_MS);
        let tasks = self.book.duos.iter_mut().flat_map(|d| &mut d.tasks);
        for step in tasks.flat_map(|t| &mut t.steps) {
            step.progress_at = step.progress_at.max(since).min(now);
        }
    }

    /// A bancada foi removida no meio do trabalho.
    fn missing_benches(&mut self, id: &DuoId, now: u64, world: &World) {
        let gone: Vec<(DuoId, String, StepState)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active() || s.state == StepState::Standby)
            .filter(|(_, s)| {
                s.workbench
                    .as_ref()
                    .is_some_and(|w| !world.benches.contains(w))
            })
            .map(|(t, s)| (t.id.clone(), s.id.clone(), s.state))
            .collect();
        for (task, step, state) in gone {
            if state == StepState::Standby {
                self.close_standby(id, &task, now);
                continue;
            }
            let why = "A bancada foi removida.".to_owned();
            let _ = self.apply(id, &task, &step, Event::Block { why }, now);
        }
    }

    /// Erro do serviço na bancada: espera uma hora e manda continuar, sem
    /// contar como parada (D6).
    fn tick_failures(&mut self, id: &DuoId, now: u64, world: &World) {
        let benches: Vec<(DuoId, String, String)> = self
            .steps(id)
            .filter(|(_, s)| s.state.is_active())
            .filter_map(|(t, s)| Some((t.id.clone(), s.id.clone(), s.workbench.clone()?)))
            .collect();
        for (task, step, workbench) in benches {
            if !world.failed.contains_key(&workbench) {
                self.down_since.remove(&workbench);
                continue;
            }
            let since = *self.down_since.entry(workbench.clone()).or_insert(now);
            if now.saturating_sub(since) >= FAILURE_WAIT_MS {
                self.down_since.insert(workbench, now);
                self.letter(id, &task, &step, Role::Maestro, bench::AFTER_FAILURE);
            }
        }
    }

    fn tick_tasks(&mut self, id: &DuoId, now: u64, gap: u64, asleep: u64, world: &World) {
        let tasks: Vec<DuoId> = self
            .duo(id)
            .map(|d| {
                d.tasks
                    .iter()
                    .filter(|t| t.outcome.is_none())
                    .map(|t| t.id.clone())
                    .collect()
            })
            .unwrap_or_default();
        for task_id in tasks {
            let Some(task) = self.task_mut(id, &task_id) else {
                continue;
            };
            let down = task
                .steps
                .iter()
                .filter_map(|s| s.workbench.as_ref())
                .any(|w| world.failed.contains_key(w));
            let before: Vec<(StepState, u32)> =
                task.steps.iter().map(|s| (s.state, s.stalls)).collect();
            let effects = task.tick(now, if down { gap } else { asleep });
            let after: Vec<(StepState, u32)> =
                task.steps.iter().map(|s| (s.state, s.stalls)).collect();
            for effect in effects {
                match effect {
                    Effect::Ready { step } => self.next_up(id, &task_id, &step, world, now),
                    // O plano de um passo só não tem o que refazer.
                    Effect::Replan { .. } => {}
                    other => self.execute(id, &task_id, other, now),
                }
            }
            if before != after {
                self.save(id, &task_id);
            }
        }
    }

    /// A tarefa está pronta para começar: abre, se nada a segura (D31).
    fn next_up(&mut self, id: &DuoId, task_id: &DuoId, step: &str, world: &World, now: u64) {
        let Ok(duo) = self.duo(id) else { return };
        let Some(task) = duo.tasks.iter().find(|t| t.id == *task_id) else {
            return;
        };
        if let Some(lost) = duo.lost_dependency(task) {
            let why = format!(
                "Ela precisava de \"{}\", que foi encerrada sem entrar na principal. \"Tentar de \
                 novo\" começa assim mesmo.",
                lost.title
            );
            return self.block_queued(id, task_id, step, why, now);
        }
        // Uma abre por vez: criar a worktree trava o repositório, e a vaga só
        // conta depois de aberta.
        if duo.wait_of(task).is_none() && self.opening.is_empty() {
            self.open(id, task_id, world, now);
        }
    }

    /// Por que a tarefa ainda não começou, para a tela e para o modelo.
    pub fn wait_of(&self, duo: &Duo, task: &Task) -> Option<Wait> {
        duo.wait_of(task).filter(|_| !self.is_opening(&task.id))
    }

    fn open(&mut self, id: &DuoId, task_id: &DuoId, world: &World, now: u64) {
        let Some(task) = self.task(id, task_id) else {
            return;
        };
        // "Tentar de novo" volta para a mesma bancada, com o que já foi feito.
        if let Some(site) = task
            .site
            .clone()
            .filter(|s| world.benches.contains(&s.workbench))
        {
            let task = task.clone();
            if task.bond.stays()
                && let Some(order) = self.survey(id, &task)
            {
                self.opening.insert(task_id.clone());
                self.orders.push(order);
                self.changed = true;
                return;
            }
            return self.opened(id, task_id, Ok(site), now);
        }
        // A bancada foi removida, mas a branch guarda o que já foi feito. A que
        // trabalhava direto na pasta do projeto não tinha branch: começa outra.
        let gone = task.site.is_some();
        let before = task
            .site
            .as_ref()
            .filter(|s| !s.in_place() && !s.branch.is_empty())
            .map(|s| s.branch.clone());
        let again = before.is_some();
        let order = Order::Open {
            duo: id.clone(),
            task: task_id.clone(),
            project: task.project.clone(),
            again,
            branch: before.unwrap_or_else(|| format!("duo/{}", task_id.as_str())),
            name: task.title.clone(),
        };
        // A nova é da tarefa, e não a que você tinha deixado com ele.
        if gone && let Some(task) = self.task_mut(id, task_id) {
            task.bond = Bond::Task;
            if !again {
                task.site = None;
            }
        }
        self.opening.insert(task_id.clone());
        self.orders.push(order);
        self.changed = true;
    }

    /// Um recado por vez para cada um: o seguinte sai quando este for lido.
    fn send_letters(&mut self, id: &DuoId) {
        let mut out = Vec::new();
        for (cast, step) in self
            .book
            .duos
            .iter_mut()
            .filter(|d| d.profile.id == *id)
            .flat_map(|d| &mut d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| {
                let cast = t.site.as_ref().map(|s| s.cast.clone()).unwrap_or_default();
                t.steps.iter_mut().map(move |s| (cast.clone(), s))
            })
        {
            let Some(workbench) = step.workbench.clone() else {
                continue;
            };
            for role in [Role::Maestro, Role::Reviewer] {
                if let Some(letter) = step.letters.iter_mut().find(|l| l.to == role)
                    && !letter.sent
                {
                    letter.sent = true;
                    out.push(Order::Send {
                        duo: id.clone(),
                        workbench: workbench.clone(),
                        node: cast.node(role).to_owned(),
                        text: letter.text.clone(),
                        photos: letter.photos.clone(),
                    });
                }
            }
        }
        self.orders.append(&mut out);
    }

    /// O terminal ainda não estava pronto para receber: tenta de novo.
    pub fn unsent(&mut self, workbench: &str, node: &str) {
        self.errand_unsent(workbench, node);
        let role = self.cast(workbench).role(node);
        let (Some(to), Some((id, task, step))) = (role, self.holder(workbench)) else {
            return;
        };
        if let Some(letter) = self
            .step_mut(&id, &task, &step)
            .and_then(|s| s.letters.iter_mut().find(|l| l.to == to))
        {
            letter.sent = false;
        }
    }

    /// Os pedidos abertos nas bancadas dele: pergunta vai ao modelo, permissão
    /// sem regra é negada com o motivo (D13).
    fn answer_asks(&mut self, now: u64, world: &World) {
        for ask in &world.asks {
            let Some((id, task, step_id)) = self.holder(&ask.workbench) else {
                continue;
            };
            if ask.ours {
                self.orders.push(Order::Allow {
                    ask: ask.id.clone(),
                });
                continue;
            }
            let Some(step) = self.step(&id, &task, &step_id) else {
                continue;
            };
            if !step.state.is_active() {
                continue;
            }
            let waited = now.saturating_sub(ask.opened_at);
            if let Some((question, options)) = &ask.question {
                let mine = matches!(&step.wake, Some(Wake::Asked { ask: id, .. }) if *id == ask.id);
                if waited >= QUESTION_WAIT_MS {
                    self.orders.push(Order::Refuse {
                        ask: ask.id.clone(),
                        why: UNANSWERED.to_owned(),
                    });
                    if mine && let Some(step) = self.step_mut(&id, &task, &step_id) {
                        step.wake = None;
                    }
                } else if !mine && step.wake.is_none() {
                    let wake = Wake::Asked {
                        ask: ask.id.clone(),
                        question: question.clone(),
                        options: options.clone(),
                    };
                    self.wake(&id, &task, &step_id, wake);
                }
                continue;
            }
            if waited < PERMISSION_WAIT_MS {
                continue;
            }
            self.orders.push(Order::Refuse {
                ask: ask.id.clone(),
                why: "Nenhuma regra libera isto nesta bancada. Siga por outro caminho; se não \
                      houver, explique o que falta e termine com [[ED:ask]]."
                    .to_owned(),
            });
            self.log(&id, &task, format!("Negado: {}", ask.what), now);
            let count = self
                .refusals
                .entry((task.clone(), ask.what.clone()))
                .or_default();
            *count += 1;
            if *count >= MAX_REFUSALS {
                self.refusals.remove(&(task.clone(), ask.what.clone()));
                let why = format!("A bancada precisa de uma permissão sua: {}", ask.what);
                let _ = self.apply(&id, &task, &step_id, Event::Block { why }, now);
            }
        }
    }

    // ── Os seus botões ─────────────────────────────────────────────────────

    pub fn act(&mut self, id: &DuoId, task: &DuoId, what: Move, now: u64) -> Done {
        let found = self.task(id, task).ok_or("tarefa desconhecida")?;
        let step = found
            .steps
            .iter()
            .find(|s| !s.state.is_over())
            .or(found.steps.last())
            .map(|s| s.id.clone())
            .ok_or("a tarefa não tem etapa")?;
        match what {
            Move::TakeOver => self.apply(id, task, &step, Event::TakeOver, now)?,
            Move::HandBack => {
                self.apply(id, task, &step, Event::HandBack, now)?;
                self.hold(id, false);
            }
            Move::HandBackDone(seen) => {
                self.apply(id, task, &step, Event::HandBackDone, now)?;
                let delivery = delivery(seen, "você", None);
                let event = Event::Deliver {
                    delivery,
                    show: None,
                };
                self.apply(id, task, &step, event, now)?;
                self.hold(id, false);
            }
            Move::Retry => {
                self.apply(id, task, &step, Event::Retry, now)?;
                // A que foi encerrada não vai entrar: esperar por ela de novo
                // seria nunca começar.
                let duo = self.duo_mut(id)?;
                let gone: Vec<DuoId> = duo
                    .tasks
                    .iter()
                    .filter(|t| t.outcome == Some(Outcome::Abandoned))
                    .map(|t| t.id.clone())
                    .collect();
                if let Some(found) = duo.tasks.iter_mut().find(|t| t.id == *task) {
                    found.after.retain(|a| !gone.contains(a));
                }
                self.save(id, task);
                self.hold(id, false);
            }
            Move::Answer(text) => {
                let to = To {
                    task: Some(task.as_str()),
                    ..To::default()
                };
                self.tell(id, &to, &text, vec![], now)?;
            }
            Move::Drop => {
                let found = self.task(id, task).ok_or("tarefa desconhecida")?;
                let waiting = found.status() == Status::Standby || found.is_idle();
                self.cut_bench(id, task);
                self.task_mut(id, task)
                    .ok_or("tarefa desconhecida")?
                    .abandon(now)
                    .map_err(|e| e.to_string())?;
                self.log(id, task, "Tarefa encerrada sem merge", now);
                self.save(id, task);
                // Desistir do pedido não tira a bancada dele; tirar é encerrar
                // a que está em espera.
                if !waiting {
                    self.stand_by(id, task, None, now);
                }
            }
            Move::Merged => self.merged(id, task, now)?,
            Move::Clear => self.clear(id, task)?,
            Move::Hide(hidden) => self.hide(id, task, hidden)?,
        }
        self.pump(now);
        Ok(())
    }

    // ── As regras da etapa ─────────────────────────────────────────────────

    /// Aplica o acontecimento e executa o que ele pede.
    fn apply(&mut self, id: &DuoId, task: &DuoId, step: &str, event: Event, now: u64) -> Done {
        let sent = |step: Option<&Step>| -> Vec<Letter> {
            step.into_iter()
                .flat_map(|s| s.letters.iter().filter(|l| l.sent).cloned())
                .collect()
        };
        let before = sent(self.step(id, task, step));
        let effects = self
            .task_mut(id, task)
            .ok_or("tarefa desconhecida")?
            .apply(step, event, now)
            .map_err(|e| e.to_string())?;
        // O que ele deixou de querer dizer ainda pode estar na fila do terminal.
        let after = self.step(id, task, step);
        let kept = sent(after);
        if let Some(workbench) = after.and_then(|s| s.workbench.clone()) {
            let gone = before.into_iter().filter(|l| !kept.contains(l)).collect();
            self.withdraw(id, &workbench, gone);
        }
        for effect in effects {
            self.execute(id, task, effect, now);
        }
        self.save(id, task);
        Ok(())
    }

    /// A tarefa vai fechar: quem trabalha nela para, e o recado que ainda não
    /// foi lido sai da fila. Lido depois, ele poria a bancada para trabalhar no
    /// que já acabou.
    fn cut_bench(&mut self, id: &DuoId, task: &DuoId) {
        let Some(found) = self.task(id, task).filter(|t| t.outcome.is_none()) else {
            return;
        };
        let working = found.steps.iter().find(|s| s.state.is_active());
        let Some(workbench) = working.and_then(|s| s.workbench.clone()) else {
            return;
        };
        let sent = found.steps.iter().flat_map(|s| &s.letters);
        let sent = sent.filter(|l| l.sent).cloned().collect();
        self.withdraw(id, &workbench, sent);
        let node = None;
        self.orders.push(Order::Interrupt { workbench, node });
    }

    fn withdraw(&mut self, id: &DuoId, workbench: &str, letters: Vec<Letter>) {
        let cast = self.cast(workbench);
        for letter in letters {
            self.orders.push(Order::Withdraw {
                duo: id.clone(),
                workbench: workbench.to_owned(),
                node: cast.node(letter.to).to_owned(),
                text: letter.text,
            });
        }
    }

    fn execute(&mut self, id: &DuoId, task_id: &DuoId, effect: Effect, now: u64) {
        let Some(task) = self.task(id, task_id) else {
            return;
        };
        match effect {
            Effect::StartWork { step } => {
                if let Ok(s) = task.step(&step) {
                    let text = bench::start(task, s);
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, "Lista aprovada", now);
            }
            Effect::Check { step } => {
                let text = task.step(&step).ok().and_then(|s| {
                    let (site, delivery) = (task.site.as_ref()?, s.delivery.as_ref()?);
                    Some(bench::check(task, s, site, delivery))
                });
                let photos = task.photos.clone();
                if let Some(text) = text {
                    self.letter_with(id, task_id, &step, Role::Reviewer, &text, photos);
                    self.log(id, task_id, "Entrega recebida, em conferência", now);
                }
            }
            Effect::Correct {
                step,
                why,
                other_agent,
            } => {
                if let Ok(s) = task.step(&step) {
                    let text = bench::correct(s, &why, other_agent);
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, format!("Devolvida: {why}"), now);
            }
            Effect::CatchUp { step, entered } => {
                let text = task.site.as_ref().map(|s| bench::catch_up(s, &entered));
                if let Some(text) = text {
                    self.letter(id, task_id, &step, Role::Maestro, &text);
                }
                self.log(id, task_id, format!("Traz o que entrou: {entered}"), now);
            }
            Effect::Halt { .. } => self.halt(id, task_id),
            Effect::Commit { step } => self.commit_as_it_is(id, task_id, &step, now),
            Effect::Interrupt { step } => {
                let Some((workbench, node)) = at_work(task, &step) else {
                    return;
                };
                let node = Some(node);
                self.orders.push(Order::Interrupt { workbench, node });
                self.push(id, task_id, &step, bench::INTERRUPTED);
                self.log(id, task_id, "Sem avanço: interrompi o agente", now);
            }
            Effect::Restart { step } => {
                let Some((workbench, node)) = at_work(task, &step) else {
                    return;
                };
                self.orders.push(Order::Restart { workbench, node });
                self.push(id, task_id, &step, bench::RESTARTED);
                self.log(id, task_id, "Sem avanço: reiniciei o agente", now);
            }
            Effect::Reread { step } => {
                self.letter(id, task_id, &step, Role::Maestro, bench::HANDED_BACK);
                self.log(id, task_id, "Bancada devolvida ao Duo", now);
            }
            Effect::StopWriting { .. } => self.log(id, task_id, "A bancada ficou com você", now),
            Effect::TellYou { why, .. } => {
                let card = Card::Stuck {
                    task: task_id.clone(),
                };
                self.speak_with(id, "", Some(card), Some(&why), now);
                self.log(id, task_id, format!("Impedida: {why}"), now);
            }
            Effect::AskMerge => {
                let card = Card::Delivery {
                    task: task_id.clone(),
                };
                let body = format!(
                    "Está pronta: falta o seu sim para entrar na {}.",
                    task.base()
                );
                self.speak_with(id, "", Some(card), Some(&body), now);
                self.log(id, task_id, "Pronta, falta o seu sim", now);
            }
            // Uma etapa só: a branch da bancada já é a da tarefa.
            Effect::Join { .. } | Effect::Ready { .. } | Effect::Replan { .. } => {}
        }
    }

    /// Sacode quem não avança. O recado que ele ainda não leu vale mais que
    /// outro novo, e no terminal reiniciado a fila de antes não existe.
    fn push(&mut self, id: &DuoId, task: &DuoId, step: &str, text: &str) {
        let Some(found) = self.step_mut(id, task, step) else {
            return;
        };
        let to = found.at_work();
        let mut waiting = false;
        for letter in found.letters.iter_mut().filter(|l| l.to == to) {
            letter.sent = false;
            waiting = true;
        }
        if !waiting {
            self.letter(id, task, step, to, text);
        }
    }

    // ── Achar e guardar ────────────────────────────────────────────────────

    fn save(&mut self, id: &DuoId, task: &DuoId) {
        if let Some(task) = self.task(id, task) {
            let write = Write::Task(id.clone(), Box::new(task.clone()));
            self.orders.push(Order::Write(write));
        }
        self.changed = true;
    }

    fn duo(&self, id: &DuoId) -> Result<&Duo, String> {
        self.book
            .duos
            .iter()
            .find(|d| d.profile.id == *id)
            .ok_or_else(|| format!("Duo desconhecido: {}", id.as_str()))
    }

    fn duo_mut(&mut self, id: &DuoId) -> Result<&mut Duo, String> {
        self.book.duo_mut(id)
    }

    fn task(&self, id: &DuoId, task: &DuoId) -> Option<&Task> {
        self.duo(id).ok()?.tasks.iter().find(|t| t.id == *task)
    }

    fn task_mut(&mut self, id: &DuoId, task: &DuoId) -> Option<&mut Task> {
        self.duo_mut(id)
            .ok()?
            .tasks
            .iter_mut()
            .find(|t| t.id == *task)
    }

    fn step(&self, id: &DuoId, task: &DuoId, step: &str) -> Option<&Step> {
        self.task(id, task)?.step(step).ok()
    }

    fn step_mut(&mut self, id: &DuoId, task: &DuoId, step: &str) -> Option<&mut Step> {
        self.task_mut(id, task)?.step_mut(step).ok()
    }

    /// As etapas das tarefas abertas.
    fn steps(&self, id: &DuoId) -> impl Iterator<Item = (&Task, &Step)> {
        self.duo(id)
            .into_iter()
            .flat_map(|d| &d.tasks)
            .filter(|t| t.outcome.is_none())
            .flat_map(|t| t.steps.iter().map(move |s| (t, s)))
    }

    /// Pelo id ou pelo título, como o modelo a chamou.
    fn find_task(&self, id: &DuoId, wanted: &str) -> Result<DuoId, String> {
        self.task_named(id, wanted)
            .ok()
            .filter(|t| t.outcome != Some(Outcome::Merged))
            .map(|t| t.id.clone())
            .ok_or_else(|| format!("não achei a tarefa \"{}\"", wanted.trim()))
    }

    /// Com o mesmo título, vale a que ainda está aberta.
    fn task_named(&self, id: &DuoId, wanted: &str) -> Result<&Task, String> {
        let name = wanted.trim().to_lowercase();
        let named = |t: &&Task| t.id.as_str() == name || t.title.to_lowercase() == name;
        let tasks = &self.duo(id)?.tasks;
        let mut open = tasks.iter().filter(|t| t.outcome.is_none());
        open.find(named)
            .or_else(|| tasks.iter().rev().find(named))
            .ok_or_else(|| format!("não achei a tarefa \"{}\"", wanted.trim()))
    }
}

/// O que o agente recebe quando a pergunta dele venceu sem resposta.
const UNANSWERED: &str = "Sem resposta a tempo. Escolha a opção que dá para desfazer, registre com \
                          `egeon trace` e siga.";

/// As tarefas de que a nova depende, pelo id ou pelo título. A que já entrou na
/// principal não segura ninguém.
fn pending_among(duo: &Duo, wanted: &[String]) -> Result<Vec<DuoId>, String> {
    let mut found = Vec::new();
    for name in wanted.iter().map(|w| w.trim()).filter(|w| !w.is_empty()) {
        let lower = name.to_lowercase();
        let task = duo
            .tasks
            .iter()
            .rev()
            .find(|t| t.id.as_str() == lower || t.title.to_lowercase() == lower)
            .ok_or_else(|| format!("não achei a tarefa \"{name}\", de que a nova depende"))?;
        if task.outcome.is_none() && !found.contains(&task.id) {
            found.push(task.id.clone());
        }
    }
    Ok(found)
}

/// O recado, com o envelope que o app põe nele, ainda está na fila.
fn is_queued(queued: &[String], text: &str) -> bool {
    !text.is_empty() && queued.iter().any(|q| q.ends_with(text))
}

/// A bancada da etapa e o agente que está com o trabalho.
fn at_work(task: &Task, step: &str) -> Option<(String, String)> {
    let step = task.step(step).ok()?;
    let cast = task
        .site
        .as_ref()
        .map(|s| s.cast.clone())
        .unwrap_or_default();
    let node = cast.node(step.at_work()).to_owned();
    Some((step.workbench.clone()?, node))
}

fn holds(profile: &Profile, project: &ProjectLine) -> bool {
    let given = profile.workspaces.as_deref().unwrap_or_default();
    profile.projects.contains(&project.id) || given.contains(&project.space_id)
}

/// Os workspaces em que todos os projetos estão marcados.
pub fn whole(projects: &[ProjectLine], marked: &[String]) -> Vec<String> {
    let mut spaces: Vec<String> = Vec::new();
    for project in projects {
        if !spaces.contains(&project.space_id) {
            spaces.push(project.space_id.clone());
        }
    }
    spaces.retain(|space| {
        let mut inside = projects.iter().filter(|p| p.space_id == *space);
        inside.all(|p| marked.contains(&p.id))
    });
    spaces
}

fn delivery(seen: Inspection, author: &str, summary: Option<String>) -> Delivery {
    Delivery {
        commit: seen.commit,
        authors: vec![author.to_owned()],
        touches_code: seen.touches_code,
        files: seen.files,
        summary: summary.filter(|s| !s.trim().is_empty()),
    }
}

/// O número do próximo item: conta também os retirados, para nenhum número ser
/// usado duas vezes.
fn next_item(step: &Step) -> String {
    let last = step
        .items
        .iter()
        .filter_map(|i| i.id.parse::<u32>().ok())
        .max();
    (last.unwrap_or(0) + 1).to_string()
}

/// Os resultados de um pedido, limpos e até o teto.
fn items_of(raw: &[String]) -> impl Iterator<Item = String> {
    raw.iter()
        .map(|t| t.trim())
        .filter(|t| !t.is_empty())
        .take(MAX_ITEMS)
        .map(str::to_owned)
}

fn short(title: &str) -> String {
    title.trim().chars().take(60).collect()
}

fn is_limit(why: &str) -> bool {
    let why = why.to_lowercase();
    why.contains("limit") && (why.contains("hit") || why.contains("reached"))
}

/// O título como id: minúsculas, números e hífen, até 40 letras.
pub fn slug(title: &str) -> String {
    let mut out = String::new();
    for c in crate::features::workbench::model::fold(title).chars() {
        if c.is_ascii_lowercase() || c.is_ascii_digit() {
            out.push(c);
        } else if !out.is_empty() && !out.ends_with('-') {
            out.push('-');
        }
        if out.len() >= 40 {
            break;
        }
    }
    let out = out.trim_matches('-');
    if out.is_empty() {
        "tarefa".to_owned()
    } else {
        out.to_owned()
    }
}
