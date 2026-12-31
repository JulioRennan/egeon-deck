//! O que uma rotina pode olhar. Quem lê é o core (D8): ela recebe só o texto.
//!
//! BLOQUEANTE: o runtime chama de fora do ator.

use std::path::PathBuf;
use std::time::Duration;

use super::routine::Source;
use crate::features::activity::model::Activity;
use crate::features::trace::store::recent_entries;
use crate::features::worktree::git::Git;
use crate::features::worktree::new_bench;
use crate::features::worktree::routes::OrgSnapshot;
use crate::ports::runner::{CommandRunner, OneShot, RunError};

/// Uma leitura do GitHub que passa disto conta como falha.
const READ_LIMIT: Duration = Duration::from_secs(20);
/// As últimas anotações de cada bancada.
const ENTRIES: usize = 6;

/// Uma bancada dos projetos do Duo, como o ator a vê agora.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Bench {
    pub id: String,
    pub name: String,
    pub project: String,
    /// Cada terminal e o que ele faz.
    pub nodes: Vec<(String, String)>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Folder {
    pub project: String,
    pub path: String,
}

pub struct Sight {
    pub sources: Vec<Source>,
    pub benches: Vec<Bench>,
    pub folders: Vec<Folder>,
    /// A pasta que guarda as trilhas.
    pub workbenches: PathBuf,
    pub env: Vec<(String, String)>,
}

/// Os repositórios dos projetos, sem repetir o que dois deles têm em comum.
pub fn folders(git: &Git, org: &OrgSnapshot, projects: &[String], home: &str) -> Vec<Folder> {
    let mut found: Vec<Folder> = Vec::new();
    for project in projects {
        // Projeto sem repositório não tem issue.
        let Ok((_, repos)) = new_bench::folders(git, org, project, home) else {
            continue;
        };
        for repo in repos {
            if !found.iter().any(|f| f.path == repo.folder) {
                found.push(Folder {
                    project: repo.name,
                    path: repo.folder,
                });
            }
        }
    }
    found
}

pub fn doing(activity: &Activity) -> String {
    match activity {
        Activity::Starting => "abrindo".to_owned(),
        Activity::Ready => "parado".to_owned(),
        Activity::Working => "trabalhando".to_owned(),
        Activity::Waiting => "terminou o turno".to_owned(),
        Activity::Asking => "parou com uma pergunta".to_owned(),
        Activity::Background => "com trabalho em segundo plano".to_owned(),
        Activity::Awaiting(who) => format!("espera {}", who.join(", ")),
        Activity::Retrying { .. } => "parado por erro do serviço, vai tentar de novo".to_owned(),
        Activity::Failed(why) => format!("parou com erro: {why}"),
        Activity::Dead => "encerrado".to_owned(),
    }
}

/// O que ela lê, por escrito. Só falha se nada pôde ser lido: uma parte que
/// falta vai dita no texto.
pub fn read(runner: &dyn CommandRunner, sight: &Sight) -> Result<String, String> {
    let mut parts = Vec::new();
    let mut failed = Vec::new();
    for source in &sight.sources {
        match source {
            Source::Workbenches => parts.push(benches(sight)),
            Source::IssuesAndPrs => {
                for folder in &sight.folders {
                    for (title, args) in GITHUB {
                        let heading = format!("### {title} de {}", folder.project);
                        match github(runner, sight, folder, args) {
                            Ok(text) => parts.push(format!("{heading}\n{text}")),
                            Err(why) => {
                                parts.push(format!("{heading}\nNão deu para ler: {why}"));
                                failed.push(why);
                            }
                        }
                    }
                }
            }
        }
    }
    if parts.is_empty() || parts.len() == failed.len() {
        return Err(failed
            .into_iter()
            .next()
            .unwrap_or_else(|| "não há o que olhar nos projetos dele".to_owned()));
    }
    Ok(parts.join("\n\n"))
}

fn benches(sight: &Sight) -> String {
    let lines: Vec<String> = sight
        .benches
        .iter()
        .map(|bench| {
            let nodes: Vec<String> = bench
                .nodes
                .iter()
                .map(|(node, state)| format!("{node}: {state}"))
                .collect();
            let notes = recent_entries(&sight.workbenches, &bench.id, ENTRIES);
            let notes = if notes.is_empty() {
                "nada anotado".to_owned()
            } else {
                notes.join("\n  ")
            };
            format!(
                "- {} ({}). Terminais: {}. Últimas anotações:\n  {notes}",
                bench.name,
                bench.project,
                if nodes.is_empty() {
                    "nenhum".to_owned()
                } else {
                    nodes.join(", ")
                },
            )
        })
        .collect();
    let list = if lines.is_empty() {
        "Nenhuma bancada nos projetos dele.".to_owned()
    } else {
        lines.join("\n")
    };
    format!("### Bancadas\n{list}")
}

type Listing = (&'static str, &'static [&'static str]);

const GITHUB: [Listing; 2] = [
    (
        "Issues abertas",
        &[
            "issue",
            "list",
            "--state",
            "open",
            "--limit",
            "30",
            "--json",
            "number,title,author,createdAt,updatedAt,labels",
            "--jq",
            r#".[] | "- #\(.number) \(.title) (de \(.author.login), criada \(.createdAt), mudou \(.updatedAt)) \([.labels[].name] | join(", "))""#,
        ],
    ),
    (
        "PRs abertos",
        &[
            "pr",
            "list",
            "--state",
            "open",
            "--limit",
            "30",
            "--json",
            "number,title,author,createdAt,updatedAt,isDraft,reviewDecision,statusCheckRollup",
            "--jq",
            r#".[] | "- #\(.number) \(.title) (de \(.author.login), criado \(.createdAt), mudou \(.updatedAt)\(if .isDraft then ", rascunho" else "" end)). Revisão: \(.reviewDecision // "" | if . == "" then "nenhuma" else . end). Verificações: \([.statusCheckRollup[]? | .conclusion // .state // empty] | unique | if length == 0 then "nenhuma" else join(", ") end)""#,
        ],
    ),
];

fn github(
    runner: &dyn CommandRunner,
    sight: &Sight,
    folder: &Folder,
    args: &[&str],
) -> Result<String, String> {
    let mut env = sight.env.clone();
    // Ninguém está ali para responder a uma pergunta dele.
    env.push(("GH_PROMPT_DISABLED".to_owned(), "1".to_owned()));
    env.push(("GH_NO_UPDATE_NOTIFIER".to_owned(), "1".to_owned()));
    let command = OneShot {
        line: std::iter::once("gh")
            .chain(args.iter().copied())
            .map(str::to_owned)
            .collect(),
        cwd: PathBuf::from(&folder.path),
        env,
        input: None,
        timeout: READ_LIMIT,
    };
    let out = runner
        .run(&command)
        .map_err(|e| reason(&folder.project, &e))?;
    let out = out.trim();
    Ok(if out.is_empty() {
        "Nenhum aberto.".to_owned()
    } else {
        out.to_owned()
    })
}

/// O `gh` se explica em inglês, para quem está no terminal; aqui quem lê é você.
fn reason(project: &str, error: &RunError) -> String {
    let said = match error {
        RunError::Failed { stderr, .. } => stderr.trim(),
        RunError::Timeout(_) => return "o GitHub demorou demais para responder".to_owned(),
        RunError::Spawn(_) => return "falta o `gh`, o comando do GitHub, nesta máquina".to_owned(),
        RunError::Empty => return error.to_string(),
    };
    if said.contains("no git remotes found") || said.contains("none of the git remotes") {
        format!("o projeto {project} não está no GitHub")
    } else if said.contains("gh auth login") {
        "falta entrar no GitHub: rode `gh auth login` num terminal".to_owned()
    } else if said.contains("has disabled issues") {
        format!("as issues de {project} estão desligadas no GitHub")
    } else if said.contains("error connecting to") {
        "sem conexão com o GitHub".to_owned()
    } else {
        format!("o GitHub recusou: {said}")
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Mutex;

    use super::*;

    struct Said(Mutex<Vec<(String, String)>>, Result<&'static str, i32>);

    impl CommandRunner for Said {
        fn run(&self, command: &OneShot) -> Result<String, RunError> {
            let asked = (
                command.line[..2].join(" "),
                command.cwd.display().to_string(),
            );
            self.0.lock().unwrap().push(asked);
            self.1.map(str::to_owned).map_err(|code| RunError::Failed {
                code: Some(code),
                stderr: match code {
                    4 => "To get started with GitHub CLI, please run:  gh auth login",
                    1 => "no git remotes found",
                    _ => "sem acesso ao repositório",
                }
                .to_owned(),
                stdout: String::new(),
            })
        }
    }

    fn sight(sources: Vec<Source>) -> Sight {
        Sight {
            sources,
            benches: vec![Bench {
                id: "aaaa1111".into(),
                name: "Chat".into(),
                project: "deck".into(),
                nodes: vec![("maestro".into(), "trabalhando".into())],
            }],
            folders: vec![Folder {
                project: "deck".into(),
                path: "/tmp/deck".into(),
            }],
            workbenches: PathBuf::from("/nada"),
            env: vec![],
        }
    }

    #[test]
    fn junta_as_bancadas_e_o_github_de_cada_projeto() {
        let runner = Said(Mutex::default(), Ok("- #7 Trava ao abrir"));
        let text = read(
            &runner,
            &sight(vec![Source::Workbenches, Source::IssuesAndPrs]),
        )
        .unwrap();
        assert!(text.contains("- Chat (deck). Terminais: maestro: trabalhando."));
        assert!(text.contains("### Issues abertas de deck\n- #7 Trava ao abrir"));
        assert_eq!(
            *runner.0.lock().unwrap(),
            [
                ("gh issue".to_owned(), "/tmp/deck".to_owned()),
                ("gh pr".to_owned(), "/tmp/deck".to_owned()),
            ]
        );
    }

    #[test]
    fn sem_conseguir_ler_nada_a_rodada_falha_com_o_motivo() {
        let runner = |code| Said(Mutex::default(), Err(code));
        let why = |code| read(&runner(code), &sight(vec![Source::IssuesAndPrs])).unwrap_err();
        assert_eq!(why(1), "o projeto deck não está no GitHub");
        assert!(why(4).contains("falta entrar no GitHub"));
        assert!(why(2).contains("sem acesso ao repositório"));
        // Com as bancadas lidas, o que faltou vai dito no texto.
        let text = read(
            &runner(1),
            &sight(vec![Source::IssuesAndPrs, Source::Workbenches]),
        )
        .unwrap();
        assert!(text.contains("Não deu para ler"), "{text}");
    }
}
