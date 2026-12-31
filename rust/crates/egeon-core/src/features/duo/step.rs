//! Os estados de uma etapa e o que faz passar de um para outro. A tabela está
//! em `docs/duo/maquina.md`, "Os estados".

use super::error::DuoError;
use super::model::{
    Author, Check, Delivery, Item, ItemState, Proof, Review, Role, Step, StepState,
};

/// Sem avanço por este tempo, o core age. Ponto de partida, não medida.
pub const STALL_MS: u64 = 15 * 60 * 1000;
/// Reinícios seguidos sem avanço antes de a etapa ficar impedida (D4).
pub const MAX_RESTARTS: u32 = 2;
/// Voltas da revisão; a última é com outro agente.
pub const MAX_ROUNDS: u32 = 3;
/// O que entrou na principal quando não foi outra tarefa dele.
pub const ELSEWHERE: &str = "trabalho feito fora desta tarefa";

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Event {
    /// Itens novos, do Duo ou do maestro; os que já estão ficam como estão (D20).
    Propose {
        items: Vec<(String, String)>,
        by: Author,
        note: Option<String>,
    },
    ApproveList,
    /// A bancada está nestes itens agora. `only`: em nenhum outro, e o que ela
    /// largou volta a ficar por fazer.
    Begin {
        items: Vec<String>,
        only: bool,
    },
    Claim {
        item: String,
        how: Option<String>,
    },
    Deliver {
        delivery: Delivery,
        /// O que abrir para ver o resultado (D41). Sem isto, vale o da entrega
        /// anterior.
        show: Option<String>,
    },
    Verify {
        item: String,
        proof: Proof,
    },
    Refute {
        item: String,
        why: String,
    },
    Remove {
        item: String,
        by: Author,
        why: String,
    },
    Reviewed(Review),
    Accept,
    SendBack {
        why: String,
    },
    /// Você pediu algo a uma bancada que já está com ele: em espera, ela
    /// começa; trabalhando ou pronta, o pedido soma (D34).
    Request {
        items: Vec<(String, String)>,
    },
    /// Estava aceita, mas o merge pediu mais trabalho da bancada.
    Reopen {
        why: String,
    },
    /// A base andou depois da conferência: trazer o que entrou e conferir de
    /// novo (D32). `entered` é o que entrou.
    CatchUp {
        entered: String,
    },
    /// Você deu o resultado por bom como está, com item por conferir ou não
    /// (D40).
    Settle(Good),
    /// Houve avanço que não mexe na lista, como um commit.
    Progress,
    /// Só você sabe responder: a etapa espera sem segurar a fila (D1).
    AskYou {
        text: String,
    },
    Answered,
    TakeOver,
    HandBack,
    /// "Terminei, pode conferir".
    HandBackDone,
    Block {
        why: String,
    },
    Retry,
    Abandon,
}

/// Em que pé está no git o que você deu por bom.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Good {
    /// Em commit e em dia com a principal: é isto que entra.
    Delivered(Delivery),
    /// Falta a bancada pôr em commit o que já fez.
    Loose,
    /// Falta trazer o que entrou na principal, e isso é conferido.
    Behind,
}

/// O que o core tem de fazer. Este módulo só decide; quem executa é o runtime.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Effect {
    /// Dependências aceitas: pode criar a bancada.
    Ready {
        step: String,
    },
    StartWork {
        step: String,
    },
    /// Juntar as provas da entrega e pedir a leitura do código.
    Check {
        step: String,
    },
    Correct {
        step: String,
        why: String,
        other_agent: bool,
    },
    CatchUp {
        step: String,
        entered: String,
    },
    /// Parar quem estiver no meio de algo: você já deu por bom.
    Halt {
        step: String,
    },
    /// Pôr em commit o que já existe, sem mudar mais nada.
    Commit {
        step: String,
    },
    /// Levar a etapa aceita para a branch da tarefa.
    Join {
        step: String,
    },
    Interrupt {
        step: String,
    },
    Restart {
        step: String,
    },
    StopWriting {
        step: String,
    },
    /// Ler o que mudou enquanto a bancada estava com você.
    Reread {
        step: String,
    },
    TellYou {
        step: String,
        why: String,
    },
    Replan {
        step: String,
    },
    AskMerge,
    /// Aceita, e não vai para a principal (D50).
    Conclude,
}

impl Step {
    pub fn new(id: &str, title: &str, after: &[&str], items: Vec<Item>, now: u64) -> Self {
        Step {
            id: id.to_owned(),
            title: title.to_owned(),
            after: after.iter().map(|a| (*a).to_owned()).collect(),
            state: StepState::Queued,
            workbench: None,
            items,
            delivery: None,
            review: None,
            show: None,
            checks: vec![],
            rounds: 0,
            stalls: 0,
            progress_at: now,
            return_to: None,
            paused: false,
            blocked_by: None,
            letters: Vec::new(),
            wake: None,
            question: None,
            nudges: 0,
            behind: false,
            catching_up: false,
            waived: false,
            tries: 0,
        }
    }

    /// Alguém da bancada ou o Duo tem o próximo passo, e não você.
    pub fn is_moving(&self) -> bool {
        self.state.is_active() && self.question.is_none()
    }

    /// Com quem está o trabalho da bancada agora.
    pub fn at_work(&self) -> Role {
        if self.state == StepState::Checking {
            Role::Reviewer
        } else {
            Role::Maestro
        }
    }

    /// Aplica o acontecimento. Com erro, a etapa fica como estava.
    pub fn apply(&mut self, event: Event, now: u64) -> Result<Vec<Effect>, DuoError> {
        let mut next = self.clone();
        let effects = next.change(event)?;
        next.stalls = 0;
        next.nudges = 0;
        next.progress_at = now;
        *self = next;
        Ok(effects)
    }

    pub(super) fn start(&mut self, workbench: &str, now: u64) -> Result<(), DuoError> {
        self.expect(&[StepState::Queued])?;
        self.workbench = Some(workbench.to_owned());
        self.state = StepState::Listing;
        self.progress_at = now;
        Ok(())
    }

    /// A bancada está aberta, e nada foi pedido a ela.
    pub(super) fn park(&mut self, workbench: &str, now: u64) -> Result<(), DuoError> {
        self.expect(&[StepState::Queued])?;
        self.workbench = Some(workbench.to_owned());
        self.state = StepState::Standby;
        self.progress_at = now;
        Ok(())
    }

    fn change(&mut self, event: Event) -> Result<Vec<Effect>, DuoError> {
        use StepState::{
            Abandoned, Accepted, Blocked, Checking, Fixing, Listing, Queued, Standby, Working,
        };
        let step = self.id.clone();
        match event {
            Event::Propose { items, by, note } => {
                self.expect(&[Listing, Working, Checking, Fixing])?;
                self.add(items, by, note.as_deref())?;
                Ok(vec![])
            }
            Event::Request { items } => {
                if self.state == StepState::WithYou {
                    return Err(DuoError::WithYou);
                }
                self.expect(&[
                    Standby, Queued, Listing, Working, Checking, Fixing, Accepted, Blocked,
                ])?;
                self.add(items, Author::Duo, None)?;
                self.catching_up = false;
                self.waived = false;
                match self.state {
                    // Quem confere não tem a entrega com o que entrou agora.
                    Checking | Accepted => {
                        self.letters.retain(|l| l.to == Role::Maestro);
                        self.rounds = 0;
                        self.delivery = None;
                        self.review = None;
                        self.wake = None;
                        self.state = Fixing;
                    }
                    Standby => {
                        self.wake = None;
                        self.state = Queued;
                    }
                    Blocked => return self.change(Event::Retry),
                    _ => {}
                }
                Ok(vec![])
            }
            Event::ApproveList => {
                self.expect(&[Listing])?;
                if self.live_items().next().is_none() {
                    return Err(DuoError::EmptyList);
                }
                self.state = Working;
                Ok(vec![Effect::StartWork { step }])
            }
            Event::Begin { items, only } => {
                self.expect(&[Working, Fixing])?;
                if only {
                    for item in &mut self.items {
                        if item.state == ItemState::Doing {
                            item.state = ItemState::Pending;
                        }
                    }
                }
                for id in items {
                    let item = self.item(&id)?;
                    if item.state.is_done() {
                        return Err(DuoError::AlreadyDone(id));
                    }
                    item.state = ItemState::Doing;
                }
                Ok(vec![])
            }
            Event::Claim { item, how } => {
                self.expect(&[Working, Fixing])?;
                let item = self.item(&item)?;
                // O que você aceitou não volta a pedir prova.
                if item.state != ItemState::Waived {
                    item.state = ItemState::Claimed;
                    item.claim = how.or(item.claim.take());
                }
                Ok(vec![])
            }
            Event::Deliver { delivery, show } => {
                // Em conferência, só quando você devolveu dizendo que terminou:
                // ali a entrega ainda não tem commit.
                if self.state != Checking || self.delivery.is_some() {
                    self.expect(&[Working, Fixing])?;
                }
                let undone = self.ids(|i| matches!(i.state, ItemState::Pending | ItemState::Doing));
                if !undone.is_empty() {
                    return Err(DuoError::Undone(undone));
                }
                self.delivery = Some(delivery);
                self.show = show.or(self.show.take());
                self.review = None;
                self.behind = false;
                if std::mem::take(&mut self.waived) {
                    self.state = Accepted;
                    return Ok(vec![Effect::Join { step }]);
                }
                self.state = Checking;
                Ok(vec![Effect::Check { step }])
            }
            Event::Verify { item, proof } => {
                self.expect(&[Working, Checking, Fixing])?;
                let item = self.item(&item)?;
                if !matches!(item.state, ItemState::Claimed | ItemState::Verified) {
                    return Err(DuoError::Undone(vec![item.id.clone()]));
                }
                item.state = ItemState::Verified;
                item.proof = Some(proof);
                Ok(vec![])
            }
            Event::Refute { item, why } => {
                self.expect(&[Working, Checking, Fixing])?;
                let item = self.item(&item)?;
                item.state = ItemState::Pending;
                item.proof = None;
                item.note = Some(why);
                Ok(vec![])
            }
            Event::Remove { item, by, why } => {
                self.expect(&[Listing, Working, Checking, Fixing])?;
                let item = self.item(&item)?;
                if item.by == Author::Duo && by == Author::Maestro {
                    return Err(DuoError::NotYourItem);
                }
                item.state = ItemState::Removed;
                item.note = Some(why);
                Ok(vec![])
            }
            Event::Reviewed(review) => {
                self.expect(&[Checking])?;
                let delivery = self.delivery.as_ref().ok_or(DuoError::NoDelivery)?;
                if delivery.authors.contains(&review.by) {
                    return Err(DuoError::ReviewerIsAuthor(review.by));
                }
                self.review = Some(review);
                Ok(vec![])
            }
            Event::Accept => {
                self.expect(&[Checking])?;
                self.provable()?;
                self.state = Accepted;
                self.catching_up = false;
                if self.behind {
                    let entered = "outra tarefa, enquanto esta era conferida".to_owned();
                    return self.change(Event::CatchUp { entered });
                }
                Ok(vec![Effect::Join { step }])
            }
            Event::SendBack { why } => {
                self.expect(&[Checking])?;
                self.rounds += 1;
                if self.rounds > MAX_ROUNDS {
                    return Ok(self.block(why));
                }
                self.state = Fixing;
                Ok(vec![Effect::Correct {
                    step,
                    why,
                    other_agent: self.rounds == MAX_ROUNDS,
                }])
            }
            Event::Reopen { why } => {
                self.expect(&[Accepted])?;
                self.rounds = 0;
                self.state = Fixing;
                Ok(vec![Effect::Correct {
                    step,
                    why,
                    other_agent: false,
                }])
            }
            Event::CatchUp { entered } => {
                self.expect(&[Accepted])?;
                self.rounds = 0;
                self.behind = false;
                self.catching_up = true;
                self.state = Fixing;
                Ok(vec![Effect::CatchUp { step, entered }])
            }
            Event::Settle(good) => {
                self.expect(&[
                    Listing,
                    Working,
                    Checking,
                    Fixing,
                    Blocked,
                    StepState::WithYou,
                ])?;
                // A que está com você só para quando você mandar.
                let halt = self.state.is_active().then(|| step.clone());
                let mut effects: Vec<Effect> =
                    halt.map(|step| Effect::Halt { step }).into_iter().collect();
                for item in &mut self.items {
                    item.waive();
                }
                self.settle();
                self.paused = false;
                self.return_to = None;
                self.blocked_by = None;
                self.review = None;
                self.rounds = 0;
                self.behind = false;
                self.checks.clear();
                self.catching_up = matches!(good, Good::Behind);
                self.waived = matches!(good, Good::Loose);
                self.state = Fixing;
                effects.push(match good {
                    Good::Delivered(delivery) => {
                        self.delivery = Some(delivery);
                        self.state = Accepted;
                        Effect::Join { step }
                    }
                    Good::Loose => {
                        self.delivery = None;
                        Effect::Commit { step }
                    }
                    Good::Behind => {
                        self.delivery = None;
                        let entered = ELSEWHERE.to_owned();
                        Effect::CatchUp { step, entered }
                    }
                });
                Ok(effects)
            }
            Event::Progress => {
                self.expect(&[Listing, Working, Checking, Fixing])?;
                Ok(vec![])
            }
            Event::AskYou { text } => {
                self.expect(&[Listing, Working, Checking, Fixing])?;
                self.question = Some(text);
                Ok(vec![])
            }
            Event::Answered => {
                self.question = None;
                Ok(vec![])
            }
            Event::TakeOver => {
                self.expect(&[Listing, Working, Checking, Fixing])?;
                self.return_to = Some(self.state);
                self.state = StepState::WithYou;
                self.settle();
                Ok(vec![Effect::StopWriting { step }])
            }
            Event::HandBack => {
                self.expect(&[StepState::WithYou])?;
                self.paused = false;
                // Em conferência, a entrega era de antes de você mexer: ele
                // entrega de novo.
                self.state = match self.return_to.take() {
                    Some(Checking) => Fixing,
                    before => before.unwrap_or(Working),
                };
                Ok(vec![Effect::Reread { step }])
            }
            Event::HandBackDone => {
                self.expect(&[StepState::WithYou])?;
                self.paused = false;
                self.return_to = None;
                self.delivery = None;
                self.review = None;
                for item in &mut self.items {
                    if matches!(item.state, ItemState::Pending | ItemState::Doing) {
                        item.state = ItemState::Claimed;
                    }
                }
                self.state = Checking;
                Ok(vec![Effect::Check { step }])
            }
            Event::Block { why } => {
                self.expect(&[Listing, Working, Checking, Fixing])?;
                Ok(self.block(why))
            }
            Event::Retry => {
                self.expect(&[Blocked])?;
                self.state = Queued;
                self.blocked_by = None;
                self.workbench = None;
                self.delivery = None;
                self.review = None;
                self.rounds = 0;
                self.behind = false;
                self.catching_up = false;
                self.waived = false;
                self.tries += 1;
                Ok(vec![])
            }
            Event::Abandon => {
                if self.state.is_over() {
                    return Err(DuoError::WrongState { from: self.state });
                }
                self.state = Abandoned;
                self.paused = false;
                self.settle();
                Ok(vec![Effect::StopWriting { step }])
            }
        }
    }

    /// A principal andou antes do commit do que você aceitou: o que entrar
    /// junto com ele ninguém viu, e volta a ser conferido (D32).
    pub(super) fn fell_behind(&mut self) {
        if std::mem::take(&mut self.waived) {
            self.catching_up = true;
        }
    }

    /// O que você pode conferir nesta entrega. O que já tinha marcado continua,
    /// se for o mesmo.
    pub(super) fn set_checks(&mut self, texts: Vec<String>) {
        let before = std::mem::take(&mut self.checks);
        let seen = |text: &str| before.iter().any(|c| c.seen && c.text == text);
        self.checks = texts
            .into_iter()
            .map(|text| Check {
                seen: seen(&text),
                text,
            })
            .collect();
    }

    /// O prazo de quem não avança: interrompe, reinicia e, por fim, impede.
    pub(super) fn tick(&mut self, now: u64) -> Vec<Effect> {
        // Esperando uma decisão do Duo ou sua, quem está parado não é a bancada.
        if self.wake.is_some() || self.question.is_some() {
            self.progress_at = now;
        }
        if !self.state.is_active() || now.saturating_sub(self.progress_at) < STALL_MS {
            return vec![];
        }
        self.stalls += 1;
        self.progress_at = now;
        let step = self.id.clone();
        match self.stalls {
            1 => vec![Effect::Interrupt { step }],
            n if n <= 1 + MAX_RESTARTS => vec![Effect::Restart { step }],
            _ => self.block("Parou de avançar mesmo depois de reiniciar.".to_owned()),
        }
    }

    fn block(&mut self, why: String) -> Vec<Effect> {
        self.state = StepState::Blocked;
        self.settle();
        self.blocked_by = Some(why.clone());
        vec![Effect::TellYou {
            step: self.id.clone(),
            why,
        }]
    }

    /// Quem escrevia parou de escrever: nada do que esperava sair vale mais.
    fn settle(&mut self) {
        self.letters.clear();
        self.wake = None;
        self.question = None;
    }

    fn add(
        &mut self,
        items: Vec<(String, String)>,
        by: Author,
        note: Option<&str>,
    ) -> Result<(), DuoError> {
        for (id, text) in items {
            if self.items.iter().any(|i| i.id == id) {
                return Err(DuoError::DuplicateItem(id));
            }
            let mut item = Item::new(&id, &text, by);
            item.note = note.map(str::to_owned);
            self.items.push(item);
        }
        Ok(())
    }

    /// Os itens que contam: os retirados ficam só para mostrar o motivo.
    pub fn live_items(&self) -> impl Iterator<Item = &Item> {
        self.items.iter().filter(|i| i.state != ItemState::Removed)
    }

    fn provable(&self) -> Result<(), DuoError> {
        let delivery = self.delivery.as_ref().ok_or(DuoError::NoDelivery)?;
        let unproven = self.ids(|i| {
            let proof = i.proof.as_ref();
            i.state != ItemState::Waived
                && (i.state != ItemState::Verified
                    || proof.is_none_or(|p| p.commit != delivery.commit))
        });
        if !unproven.is_empty() {
            return Err(DuoError::Unproven(unproven));
        }
        let reviewed = self
            .review
            .as_ref()
            .is_some_and(|r| r.approved && r.commit == delivery.commit);
        if delivery.touches_code && !reviewed {
            return Err(DuoError::NotReviewed);
        }
        Ok(())
    }

    fn ids(&self, wanted: impl Fn(&Item) -> bool) -> Vec<String> {
        self.live_items()
            .filter(|i| wanted(i))
            .map(|i| i.id.clone())
            .collect()
    }

    fn item(&mut self, id: &str) -> Result<&mut Item, DuoError> {
        self.items
            .iter_mut()
            .find(|i| i.id == id && i.state != ItemState::Removed)
            .ok_or_else(|| DuoError::UnknownItem(id.to_owned()))
    }

    fn expect(&self, states: &[StepState]) -> Result<(), DuoError> {
        if states.contains(&self.state) {
            Ok(())
        } else {
            Err(DuoError::WrongState { from: self.state })
        }
    }
}
