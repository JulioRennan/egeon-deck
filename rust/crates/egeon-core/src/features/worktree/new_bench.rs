//! A janela "Nova bancada" (decisão 112): uma bancada de um projeto, numa
//! worktree nova de cada repositório dele, todas na mesma branch.
//!
//! A branch que já existe é usada como está, e a worktree dela que ficou no
//! disco é reaberta; a que não existe nasce da base.
//! Diferente de duplicar uma bancada ([`super::duplicate`]), é tudo ou nada: o
//! repositório que recusa desfaz as worktrees já criadas nos outros, para a
//! segunda tentativa partir do mesmo lugar.
//!
//! BLOQUEANTE, como [`super::routes::worktree`]: o git leva de segundos a
//! minutos, e o ator aplica o [`WorktreeEffect`] que sai daqui.

use std::collections::BTreeMap;
use std::io;
use std::path::{Path, PathBuf};

use super::duplicate;
use super::git::Git;
use super::model::{BranchIndex, BranchPlan, Failure, exists, lines};
use super::routes::{OrgSnapshot, WorktreeEffect};
use super::service::{self, BranchStart};
use crate::commons::ids::{BranchName, WorkbenchName};
use crate::commons::paths;
use crate::features::path_text;
use crate::features::workbench::model::{WorkbenchConfig, WorkbenchTemplate};
use crate::features::workbench::service::colored_among;
use crate::features::workspace::links;
use crate::features::workspace::model::{ProjectConfig, WorkspaceConfig};
use crate::features::workspace::multi::{common_parent, link_names, worktree_root};
use crate::protocol::handler::RouteReply;
use crate::protocol::org::{
    NewBenchBranch, NewBenchFailure, NewBenchInfo, NewBenchReopen, NewBenchRepo,
};
use crate::protocol::route_replies::{self, WorktreeMade};

/// Um repositório do projeto.
#[derive(Debug, Clone)]
struct Repo {
    /// Como a pasta dele se chama dentro da bancada, e na tela.
    name: String,
    /// A pasta do projeto: é dela a branch de partida e o que está alterado.
    folder: String,
    /// O checkout principal. A worktree sai dele mesmo que a pasta já seja uma:
    /// senão uma nasceria dentro da outra.
    root: String,
    /// A branch em que a pasta está.
    branch: String,
}

/// Uma pasta do projeto que é repositório, e a branch em que ela está.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Folder {
    /// Como ela se chama dentro da bancada de um multi-projeto.
    pub name: String,
    pub folder: String,
    pub branch: String,
}

/// Os repositórios do projeto, e se ele é multi-projeto.
pub fn folders(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    home: &str,
) -> Result<(bool, Vec<Folder>), String> {
    let (space, project) = find(&org.workspaces, project)?;
    let folders = repos(git, space, project, home)?
        .git
        .into_iter()
        .map(|r| Folder {
            name: r.name,
            folder: r.folder,
            branch: r.branch,
        })
        .collect();
    Ok((project.is_multi(), folders))
}

/// Os repositórios de um projeto.
struct Repos {
    git: Vec<Repo>,
    /// Pastas do projeto que não são repositório: ficam de fora da worktree.
    skipped: Vec<String>,
}

fn find<'a>(
    spaces: &'a [WorkspaceConfig],
    id: &str,
) -> Result<(&'a WorkspaceConfig, &'a ProjectConfig), String> {
    spaces
        .iter()
        .find_map(|w| w.project_with_id(id).map(|p| (w, p)))
        .ok_or_else(|| format!("projeto desconhecido '{id}'"))
}

fn repos(
    git: &Git,
    space: &WorkspaceConfig,
    project: &ProjectConfig,
    home: &str,
) -> Result<Repos, String> {
    let folders: Vec<(Option<String>, String)> = if project.is_multi() {
        let members = space.members_of(project);
        if members.is_empty() {
            return Err(format!("\"{}\" não junta pasta nenhuma", project.name));
        }
        link_names(&members, home)
            .into_iter()
            .map(|link| (Some(link.name), link.target))
            .collect()
    } else {
        vec![(None, project.url_path(home))]
    };
    let mut out = Repos {
        git: Vec::new(),
        skipped: Vec::new(),
    };
    for (name, folder) in folders {
        let Ok(status) = service::status(git, &folder) else {
            out.skipped
                .push(name.unwrap_or_else(|| path_text::last_component(&folder)));
            continue;
        };
        let root = service::main_worktree(git, &folder).unwrap_or(status.repo_root);
        out.git.push(Repo {
            name: name.unwrap_or_else(|| path_text::last_component(&root)),
            folder,
            root,
            branch: status.branch,
        });
    }
    Ok(out)
}

fn indexes(git: &Git, repos: &[Repo]) -> Vec<BranchIndex> {
    repos.iter().map(|r| service::index(git, &r.root)).collect()
}

/// Local ou no remoto: uma branch nova com o nome de uma remota brigaria com
/// ela no primeiro push, e a sugestão não a oferece. `Main` conta como `main`:
/// num disco que não diferencia maiúsculas, como o do Mac, as duas são o mesmo
/// arquivo para o git.
fn has(index: &BranchIndex, branch: &str) -> bool {
    let wanted = branch.to_lowercase();
    index
        .local
        .iter()
        .chain(index.remote.keys())
        .any(|name| name.to_lowercase() == wanted)
}

/// `nome`, ou `nome-2`, `nome-3`…: o primeiro que nenhum repositório tem.
fn available(indexes: &[BranchIndex], branch: &str) -> String {
    let taken = |name: &str| indexes.iter().any(|i| has(i, name));
    if !taken(branch) {
        return branch.to_owned();
    }
    let mut n = 2;
    while taken(&format!("{branch}-{n}")) {
        n += 1;
    }
    format!("{branch}-{n}")
}

/// De onde a branch pode sair: as que todos os repositórios têm. Remota sem
/// local entra como o git a chama (`origin/x`).
fn common_bases(indexes: &[BranchIndex]) -> Vec<String> {
    let bases = |index: &BranchIndex| -> Vec<String> {
        index
            .local
            .iter()
            .cloned()
            .chain(
                index
                    .remote
                    .iter()
                    .filter(|(name, _)| !index.local.contains(*name))
                    .map(|(_, reference)| reference.clone()),
            )
            .collect()
    };
    let Some((first, others)) = indexes.split_first() else {
        return Vec::new();
    };
    let others: Vec<Vec<String>> = others.iter().map(bases).collect();
    bases(first)
        .into_iter()
        .filter(|b| others.iter().all(|o| o.contains(b)))
        .collect()
}

const MONTHS: [&str; 12] = [
    "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez",
];

/// O que o passo da worktree mostra ao abrir. `today` é `(mês, dia)` local.
pub fn info(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    home: &str,
    today: (u8, u8),
) -> Result<NewBenchInfo, String> {
    let (space, project) = find(&org.workspaces, project)?;
    let repos = repos(git, space, project, home)?;
    let indexes = indexes(git, &repos.git);
    let (month, day) = today;
    let month = MONTHS[usize::from(month.clamp(1, 12)) - 1];
    // Só há um ponto de partida para mostrar se todos estão na mesma branch.
    let base = repos
        .git
        .first()
        .map(|r| r.branch.clone())
        .filter(|b| repos.git.iter().all(|r| r.branch == *b));
    let mut bases = common_bases(&indexes);
    if let Some(base) = &base {
        bases.retain(|b| b != base);
        bases.insert(0, base.clone());
    }
    let folder = if project.is_multi() {
        let members = space.members_of(project);
        let folders: Vec<String> = members.iter().map(|m| m.url_path(home)).collect();
        common_parent(&folders, home)
    } else {
        project.url_path(home)
    };
    let here = org
        .workbenches
        .iter()
        .filter(|w| w.url_path(home) == folder)
        .count();
    Ok(NewBenchInfo {
        here: u32::try_from(here).unwrap_or(u32::MAX),
        folder: path_text::abbreviate_tilde(&folder, home),
        suggested_branch: available(&indexes, &format!("nova-bancada-{day}{month}")),
        bases,
        base,
        repos: repos
            .git
            .iter()
            .map(|repo| NewBenchRepo {
                name: repo.name.clone(),
                branch: repo.branch.clone(),
                modified: modified(git, &repo.folder),
            })
            .collect(),
        skipped: repos.skipped,
    })
}

/// Quantos arquivos rastreados estão alterados. Os novos ficam de fora da conta:
/// a cópia do que o git não versiona os leva para a worktree.
fn modified(git: &Git, folder: &str) -> u32 {
    git.run(
        &["status", "--porcelain", "--untracked-files=no"],
        Path::new(folder),
    )
    .map_or(0, |out| {
        u32::try_from(lines(&out).len()).unwrap_or(u32::MAX)
    })
}

/// A branch escrita serve? Diz em que repositórios ela já existe, em quais está
/// em uso, e qual nome parecido está livre em todos.
pub fn check(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    branch: &str,
    home: &str,
) -> Result<NewBenchBranch, String> {
    let (space, project) = find(&org.workspaces, project)?;
    let repos = repos(git, space, project, home)?;
    Ok(judge(git, org, &repos.git, branch.trim(), home).0)
}

/// As pastas em que alguma bancada trabalha: a dela, a de cada terminal e, na de
/// um multi-projeto, a de cada repositório (que pode ser um link).
fn busy_folders(org: &OrgSnapshot, home: &str) -> Vec<PathBuf> {
    let mut folders = Vec::new();
    for bench in &org.workbenches {
        let root = bench.url_path(home);
        folders.extend(
            bench
                .nodes
                .iter()
                .map(|n| bench.resolved_directory(n, home)),
        );
        let multi = bench
            .project
            .as_deref()
            .and_then(|id| find(&org.workspaces, id).ok())
            .is_some_and(|(_, project)| project.is_multi());
        if multi && let Ok(entries) = std::fs::read_dir(&root) {
            folders.extend(
                entries
                    .flatten()
                    .map(|e| e.path().to_string_lossy().into_owned()),
            );
        }
        folders.push(root);
    }
    folders.into_iter().map(real).collect()
}

/// O caminho sem links no meio; o que não existe fica como veio.
fn real(path: impl AsRef<Path>) -> PathBuf {
    paths::canonicalize(path.as_ref()).unwrap_or_else(|_| path.as_ref().to_owned())
}

/// O veredito e, na ordem de `repos`, o que a branch é em cada um (vazio se o
/// git não aceita o nome).
fn judge(
    git: &Git,
    org: &OrgSnapshot,
    repos: &[Repo],
    branch: &str,
    home: &str,
) -> (NewBenchBranch, Vec<BranchPlan>) {
    let valid = repos.first().is_none_or(|repo| {
        !branch.starts_with('-')
            && git
                .run(
                    &["check-ref-format", &format!("refs/heads/{branch}")],
                    Path::new(&repo.root),
                )
                .is_ok()
    });
    let mut verdict = NewBenchBranch {
        invalid: !valid,
        exists: Vec::new(),
        reopens: Vec::new(),
        in_use: Vec::new(),
        clash: None,
        available: None,
    };
    if !valid {
        return (verdict, Vec::new());
    }
    let indexes = indexes(git, repos);
    let busy = busy_folders(org, home);
    let mut plans = Vec::new();
    for (repo, index) in repos.iter().zip(&indexes) {
        let plan = index.plan(branch);
        match &plan {
            BranchPlan::AlreadyCheckedOut(path) => {
                let there = real(path);
                // A pasta do projeto não é uma worktree que sobrou: nela se
                // abre com o interruptor desligado.
                let project = [&repo.root, &repo.folder].map(real);
                if busy.iter().chain(&project).any(|f| f.starts_with(&there)) {
                    verdict.in_use.push(repo.name.clone());
                } else {
                    verdict.reopens.push(NewBenchReopen {
                        repo: repo.name.clone(),
                        path: path_text::abbreviate_tilde(path, home),
                    });
                }
            }
            BranchPlan::ExistingLocal | BranchPlan::Remote(_) => {
                verdict.exists.push(repo.name.clone());
            }
            BranchPlan::New => {
                let wanted = branch.to_lowercase();
                let same = index.local.iter().find(|n| n.to_lowercase() == wanted);
                verdict.clash = verdict.clash.or_else(|| same.cloned());
            }
        }
        plans.push(plan);
    }
    if plans.iter().any(|p| *p != BranchPlan::New) || verdict.clash.is_some() {
        verdict.available = Some(available(&indexes, branch));
    }
    (verdict, plans)
}

/// De onde a branch nova sai.
#[derive(Debug, Clone, Copy, Default)]
pub enum Base<'a> {
    /// Da branch em que cada repositório está.
    #[default]
    Current,
    /// Da mesma em todos.
    Same(&'a str),
    /// De uma em cada repositório, pela pasta dele.
    Each(&'a BTreeMap<String, String>),
}

impl<'a> Base<'a> {
    fn of(self, repo: &'a Repo) -> &'a str {
        match self {
            Base::Current => &repo.branch,
            Base::Same(base) => base,
            Base::Each(bases) => bases.get(&repo.folder).unwrap_or(&repo.branch),
        }
    }
}

/// O que a janela pediu.
#[derive(Debug, Clone, Copy)]
pub struct Request<'a> {
    pub project: &'a str,
    pub branch: &'a str,
    pub base: Base<'a>,
    /// Em branco, a bancada leva o nome da branch até o primeiro prompt dar um
    /// a ela (decisão 77).
    pub name: Option<&'a str>,
    pub template: Option<&'a (String, WorkbenchTemplate)>,
}

/// Uma worktree que esta criação abriu, para saber desfazê-la.
struct Opened<'a> {
    repo: &'a Repo,
    path: String,
    start: BranchStart,
}

fn failed(error: impl std::fmt::Display) -> (RouteReply, Vec<WorktreeEffect>) {
    (RouteReply::err(400, error.to_string()), Vec::new())
}

pub fn open(
    git: &Git,
    org: &OrgSnapshot,
    request: Request<'_>,
    home: &str,
    make_link: &dyn Fn(&Path, &Path) -> io::Result<()>,
) -> (RouteReply, Vec<WorktreeEffect>) {
    let (space, project) = match find(&org.workspaces, request.project) {
        Ok(found) => found,
        Err(error) => return failed(error),
    };
    let repos = match repos(git, space, project, home) {
        Ok(repos) => repos.git,
        Err(error) => return failed(error),
    };
    if repos.is_empty() {
        return failed(format!("\"{}\" não é repositório git", project.name));
    }
    let Ok(branch) = BranchName::new(request.branch) else {
        return failed("a worktree pede uma branch");
    };
    let (judged, plans) = judge(git, org, &repos, branch.as_str(), home);
    if judged.invalid {
        return failed(format!("branch inválida '{}'", branch.as_str()));
    }
    if !judged.in_use.is_empty() {
        return failed(format!(
            "A branch {} já está em uso em {}.",
            branch.as_str(),
            judged.in_use.join(", ")
        ));
    }
    if let Some(other) = judged.clash {
        return failed(format!(
            "Já existe a branch {other}, que só difere em maiúsculas."
        ));
    }

    let root = if project.is_multi() {
        worktree_root(project, &space.members_of(project), branch.as_str(), home)
    } else if let Some(BranchPlan::AlreadyCheckedOut(path)) = plans.first() {
        path.clone()
    } else {
        service::suggested_path(&repos[0].root, &branch)
    };
    let opened = match open_all(
        git,
        &repos.iter().zip(plans).collect::<Vec<_>>(),
        &branch,
        request.base,
        &root,
        project.is_multi(),
        make_link,
    ) {
        Ok(opened) => opened,
        Err(failure) => {
            let refused = route_replies::Failure {
                error: Some(format!(
                    "Não deu para criar a worktree em {}:\n{}",
                    failure.repo, failure.output
                )),
                failure: Some(failure),
                ..route_replies::Failure::default()
            };
            return (RouteReply::with_status(400, refused), Vec::new());
        }
    };

    let taken: Vec<&str> = org.workbenches.iter().map(|w| w.name.as_str()).collect();
    let chosen = request.name.map(str::trim).filter(|n| !n.is_empty());
    let suggestion = chosen.map_or_else(|| duplicate::sanitize(branch.as_str()), str::to_owned);
    let mut config = WorkbenchConfig::new(
        WorkbenchName::available(&suggestion, &taken).as_str(),
        path_text::abbreviate_tilde(&root, home),
        request
            .template
            .map_or_else(Vec::new, |(_, template)| template.instantiate()),
    );
    if let Some((name, template)) = request.template {
        config.template = Some(name.clone());
        config.view = template.view;
        config.edges = template.instantiate_edges();
    }
    config.project = Some(project.id.clone());
    config.auto_name = chosen.is_none();
    let config = colored_among(config, &org.workbenches);
    let reply = RouteReply::ok(WorktreeMade {
        ok: true,
        workbench: Some(config.name.clone()),
        path: root,
        ..WorktreeMade::default()
    });
    let copies = opened
        .into_iter()
        .map(|o| (o.repo.root.clone(), o.path))
        .collect();
    (reply, vec![WorktreeEffect::AddWorkbench { config, copies }])
}

/// Como a pasta de um repositório chega à bancada.
enum Step {
    Open(BranchStart),
    /// A worktree já está nesta pasta. Nada nela é criado, copiado nem desfeito.
    Reopen(String),
}

/// Abre as worktrees dentro de `root` (em `root` mesmo, quando não é
/// multi-projeto), ou nenhuma. Devolve só as que criou.
fn open_all<'a>(
    git: &Git,
    repos: &[(&'a Repo, BranchPlan)],
    branch: &BranchName,
    base: Base<'a>,
    root: &str,
    multi: bool,
    make_link: &dyn Fn(&Path, &Path) -> io::Result<()>,
) -> Result<Vec<Opened<'a>>, NewBenchFailure> {
    let place = |repo: &Repo| {
        if multi {
            path_text::join(root, &repo.name)
        } else {
            root.to_owned()
        }
    };
    let refused = |repo: &Repo, error: &Failure| NewBenchFailure {
        repo: repo.name.clone(),
        output: reason(error),
        undone: Vec::new(),
        left: Vec::new(),
    };
    // Tudo o que dá para recusar sem tocar no disco, antes de criar a primeira.
    let mut steps = Vec::new();
    for &(repo, ref plan) in repos {
        let path = place(repo);
        // A reaberta pode já estar no lugar, ela mesma ou um link para ela.
        let there = matches!(plan, BranchPlan::AlreadyCheckedOut(at) if real(at) == real(&path));
        if exists(&path) && !there {
            return Err(refused(repo, &Failure::DestinationExists(path)));
        }
        let commit = |reference: &str| {
            service::commit_of(git, &repo.folder, reference).map_err(|e| refused(repo, &e))
        };
        steps.push(match plan {
            BranchPlan::Remote(reference) => Step::Open(BranchStart::Remote {
                reference: reference.clone(),
                commit: commit(reference)?,
            }),
            BranchPlan::New => Step::Open(BranchStart::Commit(commit(base.of(repo))?)),
            BranchPlan::ExistingLocal => Step::Open(BranchStart::Existing),
            // A que está em uso já foi recusada antes de chegar aqui.
            BranchPlan::AlreadyCheckedOut(at) => Step::Reopen(at.clone()),
        });
    }

    let root_existed = exists(root);
    let mut opened: Vec<Opened<'a>> = Vec::new();
    let mut linked: Vec<String> = Vec::new();
    let mut link = |target: &str, path: &str| {
        if let Some(parent) = Path::new(path).parent() {
            std::fs::create_dir_all(parent)?;
        }
        make_link(Path::new(target), Path::new(path))?;
        linked.push(path.to_owned());
        Ok(())
    };
    let link_failed = |error: io::Error| Failure::Git {
        command: "ln -s".to_owned(),
        output: error.to_string(),
    };
    for (&(repo, _), step) in repos.iter().zip(steps) {
        let path = place(repo);
        let result = match step {
            Step::Reopen(at) if real(&at) == real(&path) => Ok(()),
            Step::Reopen(at) => link(&at, &path).map_err(link_failed),
            Step::Open(start) => {
                // Duas pastas do mesmo repositório: o git não abre a mesma
                // branch em dois lugares, então a segunda é um link para a
                // primeira.
                let twin = opened.iter().find(|o| o.repo.root == repo.root);
                if let Some(twin) = twin {
                    link(&twin.path, &path).map_err(link_failed)
                } else {
                    service::open_worktree(git, &repo.root, branch.as_str(), &path, &start)
                        .inspect(|()| opened.push(Opened { repo, path, start }))
                }
            }
        };
        if let Err(error) = result {
            crate::log!("nova bancada: worktree de {} falhou — {error}", repo.name);
            let mut failure = refused(repo, &error);
            for done in opened.iter().rev() {
                match service::undo_worktree(
                    git,
                    &done.repo.root,
                    branch.as_str(),
                    &done.path,
                    &done.start,
                ) {
                    Ok(()) => failure.undone.insert(0, done.repo.name.clone()),
                    Err(error) => {
                        crate::log!("nova bancada: {} ficou no disco — {error}", done.path);
                        failure.left.push(format!("{}: {error}", done.path));
                    }
                }
            }
            // Numa pasta que já existia, o `prune_root` não passa: os links que
            // esta criação pôs saem um a um.
            for path in &linked {
                // No Windows o link de pasta sai como pasta.
                if std::fs::remove_file(path).is_err() && std::fs::remove_dir(path).is_err() {
                    crate::log!("nova bancada: o link {path} ficou no disco");
                }
            }
            if multi
                && !root_existed
                && let Some(line) = links::prune_root(Path::new(root))
            {
                crate::log!("{line}");
            }
            return Err(failure);
        }
    }
    Ok(opened)
}

/// O motivo como o git o deu, sem as linhas de andamento.
fn reason(error: &Failure) -> String {
    let Failure::Git { output, .. } = error else {
        return error.to_string();
    };
    let fatal: Vec<&str> = output
        .lines()
        .filter(|l| l.starts_with("fatal:") || l.starts_with("error:"))
        .collect();
    if fatal.is_empty() {
        output.clone()
    } else {
        fatal.join("\n")
    }
}
