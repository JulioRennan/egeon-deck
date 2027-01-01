//! A ficha de cada Duo e de que projetos ele cuida (D45).

use super::super::book::Duo;
use super::super::decider::{self, ProjectLine, Request};
use super::super::model::{DuoId, Profile};
use super::{Done, Office, Room, Write};

impl Office {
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
                self.out.write(write);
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

    /// O pedido de teste de quem está nascendo.
    pub fn hello(&self, profile: &Profile) -> Request {
        decider::hello(&Duo::new(profile.clone()), &self.projects_of(profile))
    }

    /// Nasce com a resposta do teste como primeira fala.
    pub fn born(&mut self, profile: Profile, said: &str, now: u64) {
        let id = profile.id.clone();
        self.out.write(Write::Profile(profile.clone()));
        self.book.duos.push(Duo::new(profile));
        self.rooms.insert(id.clone(), Room::default());
        // Você está criando o Duo: a primeira fala não é novidade.
        self.write_line(&id, said, None, now);
        self.out.touch();
    }

    /// Mudar a ficha não solta o que você mandou parar (D26).
    pub fn edit(&mut self, mut profile: Profile) -> Done {
        let duo = self.duo_mut(&profile.id)?;
        profile.held = duo.profile.held;
        duo.profile = profile.clone();
        self.out.write(Write::Profile(profile));
        self.out.touch();
        Ok(())
    }

    /// Tira o Duo. As bancadas ficam, e passam a ser suas.
    pub fn remove(&mut self, id: &DuoId, now: u64) -> Done {
        self.duo_mut(id)?;
        self.out.write(Write::Dismiss(id.clone(), now));
        self.book.duos.retain(|d| d.profile.id != *id);
        self.rooms.remove(id);
        self.showing.remove(id);
        self.drop_talk(id);
        self.calls.forget(id);
        self.out.touch();
        Ok(())
    }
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
