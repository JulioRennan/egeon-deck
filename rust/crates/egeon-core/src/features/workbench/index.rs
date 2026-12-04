//! O índice das bancadas: `workbenches/INDEX.md` e `workbenches/index.json`.
//!
//! A pasta de cada bancada leva só o id, opaco; sem o índice, saber qual é
//! qual é cruzar `workbenches.json` com `workspaces.json`. É derivado: nada o
//! lê de volta, e apagar os dois só custa até a próxima gravação.
//!
//! Funções síncronas: o core as chama de `spawn_blocking`.

use std::path::Path;

use serde::Serialize;

use super::model::WorkbenchConfig;
use crate::features::json_file::{PersistError, write_atomic, write_pretty};
use crate::features::node::model::NodeKind;
use crate::features::trace::model::cap;
use crate::features::trace::store::last_text;
use crate::features::workspace::model::WorkspaceConfig;

pub const MARKDOWN_NAME: &str = "INDEX.md";
pub const JSON_NAME: &str = "index.json";

const SUMMARY_LIMIT: usize = 160;

/// O que, mudando, pede o índice de novo; o resumo sai do disco, e quem grava
/// trilha avisa. Arrastar um nó grava as bancadas e não regrava o índice.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Row {
    pub id: String,
    pub name: String,
    pub workspace: Option<String>,
    pub project: Option<String>,
    pub path: String,
    #[serde(skip)]
    pub terminals: Vec<String>,
}

#[derive(Serialize)]
struct Entry<'a> {
    #[serde(flatten)]
    row: &'a Row,
    summary: String,
}

#[derive(Serialize)]
struct Index<'a> {
    workbenches: &'a [Entry<'a>],
}

/// Na ordem da barra lateral (workspace, projeto, bancada); a que não está em
/// projeto nenhum vai para o fim.
pub fn rows(workspaces: &[WorkspaceConfig], workbenches: &[WorkbenchConfig]) -> Vec<Row> {
    let mut rows: Vec<((usize, usize), Row)> = workbenches
        .iter()
        .map(|bench| {
            let home = workspaces.iter().enumerate().find_map(|(s, space)| {
                let id = bench.project.as_deref()?;
                let p = space.projects.iter().position(|p| p.id == id)?;
                Some(((s, p), space, &space.projects[p]))
            });
            let row = Row {
                id: bench.id.clone(),
                name: bench.name.clone(),
                workspace: home.map(|(_, space, _)| space.name.clone()),
                project: home.map(|(_, _, project)| project.name.clone()),
                path: bench.path.clone(),
                terminals: bench
                    .nodes
                    .iter()
                    .filter(|n| matches!(n.kind, NodeKind::Shell | NodeKind::Agent))
                    .map(|n| n.id.clone())
                    .collect(),
            };
            (home.map_or((usize::MAX, usize::MAX), |h| h.0), row)
        })
        .collect();
    rows.sort_by_key(|(order, _)| *order);
    rows.into_iter().map(|(_, row)| row).collect()
}

/// A última entrada da trilha; sem trilha, os terminais.
fn summary(dir: &Path, row: &Row) -> String {
    if let Some(text) = last_text(dir, &row.id) {
        return cap(&text, SUMMARY_LIMIT);
    }
    if row.terminals.is_empty() {
        return "sem terminais".to_owned();
    }
    cap(
        &format!("terminais: {}", row.terminals.join(", ")),
        SUMMARY_LIMIT,
    )
}

/// Uma célula de tabela: sem quebra de linha e sem `|` solto.
fn cell(text: &str) -> String {
    let flat = text.split_whitespace().collect::<Vec<_>>().join(" ");
    if flat.is_empty() {
        "—".to_owned()
    } else {
        flat.replace('|', "\\|")
    }
}

fn markdown(entries: &[Entry<'_>]) -> String {
    let mut out = String::from(
        "# Bancadas\n\
         \n\
         Cada bancada guarda o que é dela em `workbenches/<id>/`. Gerado pelo Egeon\n\
         Deck e regravado por cima: não edite. O resumo é o do momento da gravação.\n\
         \n\
         | id | bancada | workspace | projeto | caminho | resumo |\n\
         |---|---|---|---|---|---|\n",
    );
    for Entry { row, summary } in entries {
        out.push_str(&format!(
            "| `{}` | {} | {} | {} | {} | {} |\n",
            cell(&row.id),
            cell(&row.name),
            cell(row.workspace.as_deref().unwrap_or_default()),
            cell(row.project.as_deref().unwrap_or_default()),
            cell(&row.path),
            cell(summary),
        ));
    }
    out
}

/// Regrava os dois, cada um de uma vez só (temporário e `rename`). `dir` é a
/// pasta `workbenches/`.
pub fn write(dir: &Path, rows: &[Row]) -> Result<(), PersistError> {
    let entries: Vec<Entry<'_>> = rows
        .iter()
        .map(|row| Entry {
            row,
            summary: summary(dir, row),
        })
        .collect();
    write_pretty(
        &dir.join(JSON_NAME),
        &Index {
            workbenches: &entries,
        },
    )?;
    write_atomic(&dir.join(MARKDOWN_NAME), markdown(&entries).as_bytes())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::features::workspace::model::ProjectConfig;

    fn read(dir: &Path, name: &str) -> String {
        std::fs::read_to_string(dir.join(name)).unwrap()
    }

    #[test]
    fn indice_diz_qual_pasta_e_qual_bancada() {
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path();
        let mut space = WorkspaceConfig::new("trampo");
        let project = ProjectConfig::new("deck", "~/deck");
        let mut bench = WorkbenchConfig::new("a|b", "~/wt/a", Vec::new());
        bench.id = "1a2b3c4d".into();
        bench.project = Some(project.id.clone());
        space.projects.push(project);
        let mut loose = WorkbenchConfig::new("solta", "/tmp/x", Vec::new());
        loose.id = "ffffffff".into();
        std::fs::create_dir_all(dir.join("1a2b3c4d")).unwrap();
        std::fs::write(
            dir.join("1a2b3c4d/trace.md"),
            "# a\nbancada `1a2b3c4d`\n\n## 2026-12-04 10:00 · sh\n\nvelha\n\n\
             ## 2026-12-04 11:00 · claude\nClaude Code · conversa abc\n\n\
             pedido: índice\n## 2026-12-04 12:00 · colado no texto\n\n\
             ## não é entrada\nentrega: feito\n\n",
        )
        .unwrap();

        write(dir, &rows(&[space], &[loose, bench])).unwrap();

        let md = read(dir, MARKDOWN_NAME);
        let lines: Vec<&str> = md.lines().filter(|l| l.starts_with("| `")).collect();
        assert_eq!(
            lines,
            [
                "| `1a2b3c4d` | a\\|b | trampo | deck | ~/wt/a | pedido: índice ## 2026-12-04 12:00 · colado no texto ## não é entrada entrega: feito |",
                "| `ffffffff` | solta | — | — | /tmp/x | sem terminais |",
            ]
        );
        let json: serde_json::Value = serde_json::from_str(&read(dir, JSON_NAME)).unwrap();
        assert_eq!(json["workbenches"][0]["id"], "1a2b3c4d");
        assert_eq!(json["workbenches"][0]["project"], "deck");
        assert!(
            json["workbenches"][0]["summary"]
                .as_str()
                .unwrap()
                .ends_with("entrega: feito")
        );
        assert!(json["workbenches"][1]["workspace"].is_null());
        let leftovers = std::fs::read_dir(dir)
            .unwrap()
            .flatten()
            .filter(|e| e.file_name().to_string_lossy().ends_with(".tmp"))
            .count();
        assert_eq!(leftovers, 0);
    }
}
