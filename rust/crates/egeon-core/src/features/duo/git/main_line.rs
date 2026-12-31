//! A principal de um repositório: de onde a tarefa sai e para onde ela volta
//! (D39). A pasta do projeto pode estar em outra branch, ou meses atrás.

use std::path::PathBuf;
use std::time::Duration;

use super::super::model::Place;
use super::run;
use crate::features::worktree::git::Git;
use crate::ports::runner::{CommandRunner, OneShot};

/// Sem internet, vale o que já está aqui.
const FETCH_LIMIT: Duration = Duration::from_secs(30);
/// Com a pasta do projeto numa destas, a tarefa sai dela: há projeto em que se
/// trabalha na `develop`, e não na `main`.
const LONG_LIVED: &[&str] = &["main", "master", "develop", "dev", "trunk"];

/// Ninguém está ali para digitar uma senha, e o app não abre janela por isso.
const SILENT: [(&str, &str); 3] = [
    ("GIT_TERMINAL_PROMPT", "0"),
    ("GIT_ASKPASS", ""),
    ("SSH_ASKPASS_REQUIRE", "never"),
];

/// O nome dela, e se a que vale é a do servidor. `current` é a branch da pasta,
/// ou a que a tarefa já tinha como principal.
pub fn find(git: &Git, folder: &str, current: &str) -> (String, bool) {
    let has = |name: &str| run(git, &["show-ref", "--verify", "-q", name], folder).is_ok();
    let here = |name: &str| format!("refs/heads/{name}");
    let there = |name: &str| format!("refs/remotes/origin/{name}");
    let pointer = ["symbolic-ref", "--short", "-q", "refs/remotes/origin/HEAD"];
    let default = run(git, &pointer, folder).unwrap_or_default();
    let default = default.strip_prefix("origin/").unwrap_or_default();
    let name = if current == default || LONG_LIVED.contains(&current) {
        current
    } else {
        [default, "main", "master"]
            .into_iter()
            .find(|b| !b.is_empty() && (has(&here(b)) || has(&there(b))))
            .unwrap_or(current)
    };
    // Commit seu na principal daqui que ainda não subiu: você junta por aqui, e
    // mandar a tarefa ao servidor levaria os seus junto.
    let unsent = || {
        let range = format!("{}..{}", there(name), here(name));
        has(&here(name))
            && run(git, &["rev-list", "--count", &range], folder).is_ok_and(|n| n != "0")
    };
    let remote = has(&there(name)) && !unsent();
    (name.to_owned(), remote)
}

/// A que diz o que falta subir: a do servidor sempre que houver, mesmo com
/// commit seu só aqui.
pub fn published(git: &Git, folder: &str, current: &str) -> String {
    let (name, _) = find(git, folder, current);
    let there = format!("origin/{name}");
    let reference = format!("refs/remotes/{there}");
    let known = run(git, &["show-ref", "--verify", "-q", &reference], folder);
    known.map_or(name, |_| there)
}

/// Traz do servidor o que entrou nela, se houver um.
pub fn fetch(git: &Git, runner: &dyn CommandRunner, folder: &str, current: &str) {
    if run(git, &["remote", "get-url", "origin"], folder).is_err() {
        return;
    }
    let (name, _) = find(git, folder, current);
    let text = |s: &std::ffi::OsString| s.to_str().map(str::to_owned);
    let mut env: Vec<(String, String)> = git
        .env()
        .iter()
        .filter_map(|(k, v)| Some((text(k)?, text(v)?)))
        .filter(|(k, _)| SILENT.iter().all(|(silent, _)| k != silent))
        .collect();
    env.extend(SILENT.map(|(k, v)| (k.to_owned(), v.to_owned())));
    let line = ["git", "fetch", "--quiet", "--no-tags", "origin", &name];
    let fetched = runner.run(&OneShot {
        line: line.map(str::to_owned).to_vec(),
        cwd: PathBuf::from(folder),
        env,
        input: None,
        timeout: FETCH_LIMIT,
    });
    if let Err(error) = fetched {
        crate::log!("duo: a {name} de {folder} ficou como estava — {error}");
    }
}

/// O que `mine` traz já está na principal. Vale também para o pull request que
/// entrou como um commit só, com outro id.
pub fn has_all_of(git: &Git, place: &Place, mine: &str) -> bool {
    let (main, folder) = (place.tip(), place.root.as_str());
    if run(git, &["merge-base", "--is-ancestor", mine, &main], folder).is_ok() {
        return true;
    }
    let both = run(git, &["merge-tree", "--write-tree", &main, mine], folder);
    let tree = run(git, &["rev-parse", &format!("{main}^{{tree}}")], folder);
    match (both, tree) {
        (Ok(both), Ok(tree)) => both.lines().next() == Some(tree.as_str()),
        _ => false,
    }
}
