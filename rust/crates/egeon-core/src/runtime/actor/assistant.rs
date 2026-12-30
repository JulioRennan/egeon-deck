//! A IA do Egeon dentro do ator: a escolha em vigor, o formulário dela e o
//! processo pronto para um pedido.

use std::path::PathBuf;
use std::time::Duration;

use super::Actor;
use crate::features::assistant::model::{AssistantChoice, FILE};
use crate::features::assistant::service;
use crate::ports::runner::OneShot;
use crate::protocol::app::SetAssistant;
use crate::protocol::message::Reply;

impl Actor {
    fn assistant_file(&self) -> PathBuf {
        self.config.paths.config(FILE)
    }

    fn assistant_choice(&self) -> Option<AssistantChoice> {
        service::current(
            AssistantChoice::load(&self.assistant_file()),
            &self.org.profiles,
            &self.org.state.workbenches,
        )
    }

    pub(super) fn assistant_settings(&self, re: u64) -> Reply {
        let view = service::view(
            self.assistant_choice(),
            &self.org.profiles,
            &self.config.default_cwd,
        );
        Reply::with(re, &view)
    }

    pub(super) fn set_assistant(&mut self, re: u64, s: SetAssistant) -> Reply {
        let filled = |v: Option<String>| v.filter(|t| !t.trim().is_empty());
        let choice = AssistantChoice {
            agent: s.agent,
            config: filled(s.config),
            model: filled(s.model),
        };
        let able = self
            .org
            .profiles
            .get(&choice.agent)
            .is_some_and(|p| p.one_shot_line("", None).is_some());
        if !able {
            return Reply::err(re, format!("'{}' não responde sem terminal", choice.agent));
        }
        match choice.save(&self.assistant_file()) {
            Ok(()) => Reply::ok(re),
            Err(error) => Reply::err(re, format!("não gravei a escolha: {error}")),
        }
    }

    /// Quem monta o processo de um pedido, para levar para fora do ator (o
    /// pedido pode depender de arquivo). `None` sem CLI que responda. Roda na
    /// pasta de dados do app, e não na da bancada: lá o CLI carregaria as
    /// instruções e os ganchos do projeto, caros e sem uso numa tarefa miúda.
    pub(super) fn assistant_call(
        &self,
        timeout: Duration,
    ) -> Option<impl FnOnce(&str) -> Option<OneShot> + Send + 'static> {
        let choice = self.assistant_choice()?;
        let profile = self.org.profiles.get(&choice.agent)?.clone();
        let base = self.base_environment();
        let home = self.config.default_cwd.clone();
        let cwd = self.config.paths.home().to_path_buf();
        Some(move |request: &str| {
            service::command(&choice, &profile, &base, &home, cwd, request, timeout)
        })
    }
}
