//! O git da tarefa: o que foi entregue e o merge na principal.
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use std::path::Path;

use super::model::{Place, Site};
use crate::features::path_text;
use crate::features::worktree::git::Git;
use crate::features::worktree::model::Failure;
use crate::features::worktree::routes::OrgSnapshot;
use crate::features::worktree::{new_bench, service};

/// O que o core viu na entrega, sem depender da palavra de quem fez.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Inspection {
    pub commit: String,
    pub files: u32,
    pub touches_code: bool,
}

/// Por que o merge não saiu, e com quem fica resolver.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Refused {
    /// A bancada resolve: conflito, ou commit novo depois da conferência.
    Bench(String),
    /// A pasta do projeto está de um jeito que só você muda.
    You(String),
}

/// Os repositórios do projeto e onde cada um ficou na bancada aberta em `root`.
/// Chamado antes de abrir: a base é a branch em que a pasta está agora.
pub fn places(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    root: &str,
    home: &str,
) -> Result<Vec<Place>, String> {
    let (multi, folders) = new_bench::folders(git, org, project, home)?;
    Ok(folders
        .into_iter()
        .map(|f| Place {
            path: if multi {
                path_text::join(root, &f.name)
            } else {
                root.to_owned()
            },
            root: f.folder,
            base: f.branch,
        })
        .collect())
}

/// Uma branch que nenhum repositório do projeto tem.
pub fn free_branch(
    git: &Git,
    org: &OrgSnapshot,
    project: &str,
    wanted: &str,
    home: &str,
) -> Result<String, String> {
    let found = new_bench::check(git, org, project, wanted, home)?;
    Ok(found.available.unwrap_or_else(|| wanted.to_owned()))
}

fn said(failure: &Failure) -> String {
    match failure {
        Failure::Git { output, .. } => output.trim().to_owned(),
        other => other.to_string(),
    }
}

fn run(git: &Git, args: &[&str], dir: &str) -> Result<String, String> {
    git.run(args, Path::new(dir))
        .map(|out| out.trim().to_owned())
        .map_err(|e| said(&e))
}

fn dirty(git: &Git, dir: &str) -> Result<bool, String> {
    // Os não versionados ficam de fora: a worktree já nasce com os que foram
    // copiados da pasta do projeto.
    run(git, &["status", "--porcelain", "--untracked-files=no"], dir).map(|out| !out.is_empty())
}

/// O commit de agora em cada repositório, junto num nome só.
fn head(git: &Git, site: &Site) -> Result<String, String> {
    let heads: Result<Vec<String>, String> = site
        .places
        .iter()
        .map(|p| run(git, &["rev-parse", "--short=10", "HEAD"], &p.path))
        .collect();
    Ok(heads?.join("+"))
}

const PROSE: &[&str] = &["md", "markdown", "txt", "rst", "adoc"];

fn is_code(file: &str) -> bool {
    Path::new(file)
        .extension()
        .and_then(|e| e.to_str())
        .is_none_or(|e| !PROSE.contains(&e.to_lowercase().as_str()))
}

pub fn inspect(git: &Git, site: &Site) -> Result<Inspection, String> {
    let mut files: Vec<String> = Vec::new();
    let mut commits = 0;
    for place in &site.places {
        if dirty(git, &place.path)? {
            return Err(format!(
                "há mudança sem commit em {}: faça o commit e entregue de novo",
                place.path
            ));
        }
        let ahead = format!("{}..HEAD", place.base);
        commits += run(git, &["rev-list", "--count", &ahead], &place.path)?
            .parse::<u32>()
            .unwrap_or(0);
        let since = format!("{}...HEAD", place.base);
        let changed = run(git, &["diff", "--name-only", &since], &place.path)?;
        files.extend(changed.lines().map(str::to_owned));
    }
    if commits == 0 {
        return Err("não há commit novo nesta branch: faça o commit e entregue de novo".to_owned());
    }
    Ok(Inspection {
        commit: head(git, site)?,
        files: u32::try_from(files.len()).unwrap_or(u32::MAX),
        touches_code: files.iter().any(|f| is_code(f)),
    })
}

/// Leva a branch da tarefa para a de onde ela saiu, em todos os repositórios ou
/// em nenhum: tudo o que dá para recusar é visto antes do primeiro merge.
pub fn merge(git: &Git, site: &Site, commit: &str, title: &str) -> Result<(), Refused> {
    let you = Refused::You;
    if head(git, site).map_err(you)? != commit {
        return Err(Refused::Bench(
            "a branch mudou depois da conferência; entregue de novo".to_owned(),
        ));
    }
    for place in &site.places {
        let (folder, base) = (&place.root, &place.base);
        let now = service::current_branch(git, folder).unwrap_or_default();
        if now != *base {
            return Err(you(format!(
                "a pasta {folder} está na branch {now}; volte para {base} e tente de novo"
            )));
        }
        if dirty(git, folder).map_err(you)? {
            return Err(you(format!(
                "há mudança sem commit em {folder}; guarde e tente de novo"
            )));
        }
        if let Some(files) = conflicts(git, folder, base, &site.branch) {
            return Err(Refused::Bench(format!(
                "conflito com {base} em {files}; traga {base} para a sua branch, resolva e \
                 entregue de novo"
            )));
        }
    }
    let message = format!("Merge da tarefa: {title}");
    let mut done: Vec<&str> = Vec::new();
    for place in &site.places {
        let merged = run(
            git,
            &["merge", "--no-ff", "-m", &message, &site.branch],
            &place.root,
        );
        if let Err(why) = merged {
            let _ = run(git, &["merge", "--abort"], &place.root);
            let before = if done.is_empty() {
                String::new()
            } else {
                format!(" (já entrou em {})", done.join(", "))
            };
            return Err(you(format!(
                "o merge não saiu em {}: {why}{before}",
                place.root
            )));
        }
        done.push(&place.root);
    }
    Ok(())
}

/// Os arquivos em conflito, sem tocar em nada. O git antigo não tem o
/// `merge-tree --write-tree`: aí quem diz é o próprio merge.
fn conflicts(git: &Git, folder: &str, base: &str, branch: &str) -> Option<String> {
    let args = ["merge-tree", "--write-tree", "--name-only", base, branch];
    let output = match git.run(&args, Path::new(folder)) {
        Err(Failure::Git { output, .. }) => output,
        _ => return None,
    };
    let listed: Vec<&str> = output
        .lines()
        .skip(1)
        .take_while(|l| !l.trim().is_empty())
        .collect();
    let refused = output.contains("usage:") || output.contains("unknown option");
    (!refused).then(|| {
        if listed.is_empty() {
            folder.to_owned()
        } else {
            listed.join(", ")
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Repo {
        dir: std::path::PathBuf,
        site: Site,
    }

    impl Drop for Repo {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.dir);
        }
    }

    /// Um repositório de verdade com a worktree da tarefa ao lado.
    fn repo(name: &str) -> (Git, Repo) {
        let git = Git::inheriting();
        let dir = std::env::temp_dir().join(format!("egeon-duo-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let root = dir.join("app");
        std::fs::create_dir_all(&root).unwrap();
        let (root, path) = (
            root.to_string_lossy().into_owned(),
            dir.join("tarefa").to_string_lossy().into_owned(),
        );
        let go = |args: &[&str]| run(&git, args, &root).unwrap();
        go(&["init", "-b", "main"]);
        go(&["config", "user.email", "teste@exemplo.com"]);
        go(&["config", "user.name", "Teste"]);
        go(&["config", "commit.gpgsign", "false"]);
        write(&root, "a.rs", "um\n");
        go(&["add", "."]);
        go(&["commit", "-m", "base"]);
        go(&["worktree", "add", "-b", "duo/chat", &path]);
        let site = Site {
            workbench: "w".into(),
            branch: "duo/chat".into(),
            base: "main".into(),
            places: vec![Place {
                root,
                path,
                base: "main".into(),
            }],
        };
        (git, Repo { dir, site })
    }

    fn write(dir: &str, file: &str, text: &str) {
        std::fs::write(Path::new(dir).join(file), text).unwrap();
    }

    fn commit(git: &Git, dir: &str, file: &str, text: &str) {
        write(dir, file, text);
        run(git, &["add", "."], dir).unwrap();
        run(git, &["commit", "-m", "mudança"], dir).unwrap();
    }

    #[test]
    fn entrega_sem_commit_ou_com_sobra_volta() {
        let (git, repo) = repo("entrega");
        let path = repo.site.places[0].path.clone();
        assert!(
            inspect(&git, &repo.site)
                .unwrap_err()
                .contains("não há commit novo")
        );
        commit(&git, &path, "LEIAME.md", "oi\n");
        let seen = inspect(&git, &repo.site).unwrap();
        assert_eq!((seen.files, seen.touches_code), (1, false));
        write(&path, "a.rs", "dois\n");
        assert!(
            inspect(&git, &repo.site)
                .unwrap_err()
                .contains("sem commit")
        );
        commit(&git, &path, "a.rs", "dois\n");
        let seen = inspect(&git, &repo.site).unwrap();
        assert_eq!((seen.files, seen.touches_code), (2, true));
    }

    #[test]
    fn merge_entra_na_principal_so_com_o_commit_conferido() {
        let (git, repo) = repo("merge");
        let place = repo.site.places[0].clone();
        commit(&git, &place.path, "a.rs", "dois\n");
        let seen = inspect(&git, &repo.site).unwrap();
        commit(&git, &place.path, "b.rs", "depois\n");
        let refused = merge(&git, &repo.site, &seen.commit, "Chat").unwrap_err();
        assert!(matches!(refused, Refused::Bench(why) if why.contains("mudou depois")));
        let seen = inspect(&git, &repo.site).unwrap();
        write(&place.root, "a.rs", "seu\n");
        let refused = merge(&git, &repo.site, &seen.commit, "Chat").unwrap_err();
        assert!(matches!(refused, Refused::You(why) if why.contains("sem commit")));
        run(&git, &["checkout", "a.rs"], &place.root).unwrap();
        merge(&git, &repo.site, &seen.commit, "Chat").unwrap();
        let text = std::fs::read_to_string(Path::new(&place.root).join("a.rs")).unwrap();
        assert_eq!(text, "dois\n");
    }

    #[test]
    fn conflito_e_visto_antes_e_nao_deixa_merge_pela_metade() {
        let (git, repo) = repo("conflito");
        let place = repo.site.places[0].clone();
        commit(&git, &place.path, "a.rs", "da tarefa\n");
        commit(&git, &place.root, "a.rs", "da principal\n");
        let seen = inspect(&git, &repo.site).unwrap();
        let refused = merge(&git, &repo.site, &seen.commit, "Chat").unwrap_err();
        assert!(
            matches!(&refused, Refused::Bench(why) if why.contains("conflito") && why.contains("a.rs")),
            "{refused:?}"
        );
        assert!(!dirty(&git, &place.root).unwrap());
    }
}
