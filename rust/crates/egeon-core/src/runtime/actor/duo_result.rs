//! O resultado de uma tarefa ao lado da conversa, o registro dela e a bancada
//! que sai depois do merge. Nenhuma regra mora aqui.

use super::duo_commands::{ids, now};
use super::node_commands::removal_failure;
use super::{Actor, ClientId};
use crate::features::duo::model::{DuoId, Site};
use crate::features::duo::office::Work;
use crate::features::duo::store::LogEntry;
use crate::features::duo::{git, show};
use crate::protocol::duo::{DuoCheckMark, DuoHappened, DuoHistory, DuoHistoryOf, DuoShow};
use crate::protocol::message::Reply;
use crate::protocol::route_replies::BenchRemoved;

impl Actor {
    pub(super) fn duo_knock(&mut self, duo: DuoId, task: DuoId, url: String) {
        self.blocking(
            move || show::answers(&url),
            Box::new(move |actor: &mut Actor, up: Result<bool, String>| {
                let up = up.unwrap_or(false);
                actor.office().knocked(&duo, &task, up, now());
                actor.duo_run();
            }),
        );
    }

    pub(super) fn duo_rouse(&mut self, duo: &DuoId, workbench: &str) {
        if self.org.live.contains(workbench) {
            self.office().already_up(duo, now());
        } else {
            self.open_terminals(workbench);
        }
    }

    /// Apaga a bancada da tarefa que entrou. Sem `force`, só se nada se perde:
    /// quem diz é o git, com a principal do servidor de agora.
    pub(super) fn duo_clear(&mut self, work: Work, force: bool) {
        let (git, runner) = (self.user_git(), self.drivers.runner.clone());
        let Work {
            duo, task, site, ..
        } = work;
        self.blocking(
            move || {
                let site = git::refresh(&git, &*runner, site);
                let clear = if force {
                    Ok(())
                } else {
                    git::clearable(&git, &site)
                };
                clear.map(|()| site)
            },
            Box::new(
                move |actor: &mut Actor, seen: Result<Result<Site, String>, String>| {
                    let site = match seen.and_then(|s| s) {
                        Ok(site) => site,
                        Err(why) => {
                            actor.office().cleared(&duo, &task, Err(why), now());
                            return actor.duo_run();
                        }
                    };
                    let bench = actor.duo_bench(&site.workbench);
                    let name = bench.map(|i| actor.org.state.workbenches[i].name.clone());
                    let leaving = actor.org.removing.contains(&site.workbench);
                    let Some(name) = name.filter(|_| !leaving) else {
                        return actor.office().clear_later(&duo, &task);
                    };
                    let git = actor.user_git();
                    let done = move |actor: &mut Actor, removed: Result<BenchRemoved, String>| {
                        let done = removed.and_then(|body| match body.ok {
                            true => Ok(()),
                            false => Err(removal_failure(&body)),
                        });
                        if done.is_ok() {
                            actor.blocking(
                                move || git::drop_branch(&git, &site),
                                Box::new(|_: &mut Actor, _| {}),
                            );
                        }
                        actor.office().cleared(&duo, &task, done, now());
                        actor.duo_run();
                    };
                    actor.start_removal(&name, true, Box::new(done));
                },
            ),
        );
    }

    pub(super) fn duo_show(&mut self, re: u64, asked: &DuoShow) -> Reply {
        let task = asked.task.as_deref();
        let done = ids(&asked.duo, task.unwrap_or("nenhuma")).and_then(|(duo, id)| {
            let wanted = task.map(|_| &id);
            // A bancada pode ter saído neste instante, e então é reaberta.
            self.duo_see();
            self.office().show(&duo, wanted, now())
        });
        self.duo_done(re, done)
    }

    pub(super) fn duo_check(&mut self, re: u64, mark: &DuoCheckMark) -> Reply {
        let done = ids(&mark.duo, &mark.task)
            .and_then(|(duo, task)| self.office().check(&duo, &task, mark.check, mark.seen));
        self.duo_done(re, done)
    }

    pub(super) fn duo_history(
        &mut self,
        client: ClientId,
        re: u64,
        asked: &DuoHistoryOf,
    ) -> Option<Reply> {
        let (duo, task) = match ids(&asked.duo, &asked.task) {
            Ok(found) => found,
            Err(why) => return Some(Reply::err(re, why)),
        };
        let store = self.duo_store();
        self.blocking(
            move || store.history(&duo, &task),
            Box::new(
                move |actor: &mut Actor, read: Result<Vec<LogEntry>, String>| {
                    let reply = match read {
                        Ok(entries) => {
                            let entries = entries.into_iter().map(|e| DuoHappened {
                                at: e.at,
                                text: e.text,
                            });
                            let entries = entries.collect();
                            Reply::with(re, &DuoHistory { entries })
                        }
                        Err(why) => Reply::err(re, why),
                    };
                    actor.send_reply(client, &reply);
                },
            ),
        );
        None
    }
}
