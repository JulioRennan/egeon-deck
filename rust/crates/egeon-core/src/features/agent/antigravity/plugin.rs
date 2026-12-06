//! O plugin `egeon` do `agy` (proposta 77): a skill dos vizinhos e o manual
//! do maestro, as mesmas que o Claude Code recebe. O `agy` não aceita skill por
//! flag nem pelo ACP, e sem ela o agente cai no subagente do próprio CLI em vez
//! de falar com o terminal ao lado, o motivo do ADR-054.
//!
//! A exceção do ADR-054 vale aqui também: uma pasta com nome nosso em
//! `<raiz>/plugins/egeon/`, reescrita a cada arranque, e nada mais da config é
//! tocado. O plugin descoberto na pasta já vem ligado, e o `agy plugin disable`
//! do usuário fica no `config.json` dele, fora da pasta: reescrever não religa.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use serde_json::json;

use crate::features::agent::claude::skill::PublishedSkill;
use crate::features::agent::claude::write_atomic;

pub const NAME: &str = "egeon";

/// A raiz de customização global do `agy`.
pub fn global_root(user_home: &Path) -> PathBuf {
    user_home.join(".gemini").join("config")
}

/// A raiz de um nó com `--gemini-dir <dir>`: o `agy` lê a config de dentro
/// dela, e não do HOME.
pub fn node_root(gemini_dir: &Path) -> PathBuf {
    gemini_dir.join("config")
}

pub fn folder(root: &Path) -> PathBuf {
    root.join("plugins").join(NAME)
}

/// O `SKILL.md` do Claude no formato do `agy`, que só lê `name` e
/// `description`: o `when_to_use` (as frases de gatilho) entra na descrição, e
/// o `user-invocable` sai.
pub fn skill_body(claude: &str) -> String {
    let Some((front, body)) = claude
        .strip_prefix("---\n")
        .and_then(|rest| rest.split_once("\n---\n"))
    else {
        return claude.to_owned();
    };
    let mut name = "";
    let mut description: Vec<&str> = Vec::new();
    let mut key = "";
    for line in front.lines() {
        if line.starts_with(char::is_whitespace) || line.is_empty() {
            if matches!(key, "description" | "when_to_use") && !line.trim().is_empty() {
                description.push(line.trim());
            }
            continue;
        }
        let (field, value) = line.split_once(':').unwrap_or((line, ""));
        key = field.trim();
        let value = value.trim();
        match key {
            "name" => name = value,
            "description" | "when_to_use" if !matches!(value, "" | ">" | ">-" | "|" | "|-") => {
                description.push(value);
            }
            _ => {}
        }
    }
    let description: String = description
        .iter()
        .map(|line| format!("  {line}\n"))
        .collect();
    format!("---\nname: {name}\ndescription: >-\n{description}---\n{body}")
}

/// Os arquivos do plugin, pelo caminho dentro da pasta.
pub fn files(skills: &[PublishedSkill], version: &str) -> Vec<(PathBuf, String)> {
    let manifest = json!({
        "name": NAME,
        "version": version,
        "description": "Os vizinhos da bancada do Egeon Deck e o manual do maestro. \
                        Escrito pelo Egeon Deck a cada arranque: editar aqui não adianta.",
        "author": "Egeon Deck",
    });
    let mut out = vec![(
        PathBuf::from("plugin.json"),
        format!(
            "{}\n",
            serde_json::to_string_pretty(&manifest).unwrap_or_default()
        ),
    )];
    out.extend(skills.iter().map(|skill| {
        (
            Path::new("skills").join(&skill.name).join("SKILL.md"),
            skill_body(&skill.body),
        )
    }));
    out
}

/// Grava o plugin em `folder` quando o que está lá não é exatamente `files`
/// (arquivo a mais conta: é de uma versão de antes). `Ok(true)` quando gravou.
pub fn install(folder: &Path, files: &[(PathBuf, String)]) -> io::Result<bool> {
    let mut present = Vec::new();
    listed(folder, Path::new(""), &mut present);
    present.sort();
    let mut wanted: Vec<&PathBuf> = files.iter().map(|(p, _)| p).collect();
    wanted.sort();
    let same = present.iter().eq(wanted.iter().copied())
        && files
            .iter()
            .all(|(path, text)| fs::read_to_string(folder.join(path)).is_ok_and(|t| t == *text));
    if same {
        return Ok(false);
    }
    match fs::remove_dir_all(folder) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => return Err(error),
        _ => {}
    }
    for (path, text) in files {
        let file = folder.join(path);
        if let Some(parent) = file.parent() {
            fs::create_dir_all(parent)?;
        }
        write_atomic(&file, text.as_bytes())?;
    }
    Ok(true)
}

fn listed(root: &Path, relative: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = fs::read_dir(root.join(relative)) else {
        return;
    };
    for entry in entries.flatten() {
        let path = relative.join(entry.file_name());
        if entry.file_type().is_ok_and(|t| t.is_dir()) {
            listed(root, &path, out);
        } else {
            out.push(path);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::features::agent::claude::skill;
    use crate::features::terminal::shell::ShellSyntax;

    fn skills() -> Vec<PublishedSkill> {
        let maestro = PublishedSkill {
            name: crate::features::maestro::guide::SKILL_NAME.to_owned(),
            body: crate::features::maestro::guide::skill(ShellSyntax::Posix),
        };
        skill::published(&maestro, ShellSyntax::Posix)
    }

    #[test]
    fn o_gatilho_do_claude_entra_na_descricao() {
        let body = skill_body(skill::body());
        let front = body
            .strip_prefix("---\n")
            .and_then(|r| r.split_once("\n---\n"))
            .map(|(f, _)| f)
            .expect("frontmatter");
        assert!(front.starts_with("name: egeon\ndescription: >-\n"));
        assert!(front.contains("Falar com os outros terminais"));
        assert!(front.contains("\"pede pro <nome>\""));
        assert!(!front.contains("when_to_use"));
        assert!(!front.contains("user-invocable"));
        assert!(
            front.lines().skip(2).all(|l| l.starts_with("  ")),
            "{front}"
        );
        assert!(body.contains("# Os outros terminais desta bancada"));
    }

    #[test]
    fn grava_so_o_que_mudou_e_tira_o_que_sobrou() {
        let dir = tempfile::tempdir().expect("pasta");
        let folder = folder(&global_root(dir.path()));
        let files = files(&skills(), "2.0.0");
        assert!(install(&folder, &files).expect("grava"));
        assert!(folder.join("plugin.json").is_file());
        assert!(folder.join("skills/egeon/SKILL.md").is_file());
        assert!(folder.join("skills/egeon-maestro/SKILL.md").is_file());
        assert!(!install(&folder, &files).expect("igual"));

        fs::write(folder.join("hooks.json"), "{}").expect("sobra");
        assert!(install(&folder, &files).expect("regrava"));
        assert!(!folder.join("hooks.json").exists());

        let manifest: serde_json::Value = serde_json::from_str(
            &fs::read_to_string(folder.join("plugin.json")).expect("manifesto"),
        )
        .expect("json");
        assert_eq!(manifest["name"], "egeon");
        assert_eq!(manifest["version"], "2.0.0");
    }
}
