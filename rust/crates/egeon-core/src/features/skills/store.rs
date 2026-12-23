//! A biblioteca em disco: `<home>/skills/library/<nome>/` e o `library.json`,
//! e a leitura só-leitura das pastas de skill que o CLI já carrega sozinho.

use std::fs;
use std::path::{Path, PathBuf};

use super::model::{
    LibraryIndex, SKILL_FILE, SkillFile, SkillLook, SkillName, SkillsError, parse_skill,
    render_skill, valid_file_path,
};
use crate::features::json_file;

/// Uma skill lida de uma pasta: a nossa ou a de outro lugar.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FoundSkill {
    pub name: String,
    pub description: String,
    pub folder: PathBuf,
    /// Relativos à pasta, o `SKILL.md` primeiro.
    pub files: Vec<String>,
}

/// A pasta `skills/` da casa do app.
#[derive(Debug, Clone)]
pub struct Library {
    root: PathBuf,
}

impl Library {
    pub fn new(skills_root: PathBuf) -> Self {
        Self { root: skills_root }
    }

    pub fn root(&self) -> &Path {
        &self.root
    }

    pub fn library_dir(&self) -> PathBuf {
        self.root.join("library")
    }

    pub fn folder(&self, name: &str) -> PathBuf {
        self.library_dir().join(name)
    }

    pub fn mounts_dir(&self) -> PathBuf {
        self.root.join("mounts")
    }

    /// A pasta que o CLI do nó recebe por `--add-dir`.
    pub fn mount_of(&self, workbench: &str, node: &str) -> PathBuf {
        self.mounts_dir().join(workbench).join(node)
    }

    fn index_file(&self) -> PathBuf {
        self.root.join("library.json")
    }

    pub fn index(&self) -> LibraryIndex {
        json_file::read_bytes(&self.index_file())
            .and_then(|b| json_file::parse(&b).ok())
            .unwrap_or_default()
    }

    fn write_index(&self, index: &LibraryIndex) -> Result<(), SkillsError> {
        fs::create_dir_all(&self.root)?;
        json_file::write_pretty(&self.index_file(), index)
            .map_err(|e| SkillsError::Disk(e.to_string()))
    }

    /// As skills da biblioteca, por nome. Pasta sem `SKILL.md` ou com nome
    /// fora da regra não é skill: fica onde está e não aparece.
    pub fn list(&self) -> Vec<FoundSkill> {
        scan(&self.library_dir())
            .into_iter()
            .filter(|s| SkillName::new(s.name.clone()).is_ok())
            .collect()
    }

    pub fn exists(&self, name: &str) -> bool {
        SkillName::new(name).is_ok() && self.folder(name).join(SKILL_FILE).is_file()
    }

    pub fn is_global(&self, name: &str) -> bool {
        self.index().global.iter().any(|n| n == name)
    }

    /// Os arquivos da skill, o `SKILL.md` primeiro e sem o frontmatter.
    pub fn read(&self, name: &str) -> Result<(String, Vec<SkillFile>), SkillsError> {
        if !self.exists(name) {
            return Err(SkillsError::Unknown(name.to_owned()));
        }
        let folder = self.folder(name);
        let mut description = String::new();
        let mut files = Vec::new();
        for path in files_of(&folder) {
            let text = fs::read_to_string(folder.join(&path)).unwrap_or_default();
            if path == SKILL_FILE {
                let parsed = parse_skill(&text);
                description = parsed.description.unwrap_or_default();
                files.push(SkillFile {
                    path,
                    text: parsed.body,
                });
            } else {
                files.push(SkillFile { path, text });
            }
        }
        Ok((description, files))
    }

    /// Cria, edita ou renomeia (ver `SkillSave`). A lista de arquivos é a
    /// skill inteira: o que estava na pasta e não veio sai.
    pub fn save(
        &self,
        name: &SkillName,
        previous: Option<&str>,
        description: &str,
        global: bool,
        files: &[SkillFile],
    ) -> Result<(), SkillsError> {
        if let Some(bad) = files.iter().find(|f| !valid_file_path(&f.path)) {
            return Err(SkillsError::FilePath(bad.path.clone()));
        }
        let renaming = previous.filter(|p| *p != name.as_str());
        match (previous, renaming) {
            (None, _) if self.exists(name.as_str()) => {
                return Err(SkillsError::Exists(name.to_string()));
            }
            (Some(_), Some(from)) => {
                if !self.exists(from) {
                    return Err(SkillsError::Unknown(from.to_owned()));
                }
                if self.folder(name.as_str()).exists() {
                    return Err(SkillsError::Exists(name.to_string()));
                }
            }
            (Some(p), None) if !self.exists(p) => {
                return Err(SkillsError::Unknown(p.to_owned()));
            }
            _ => {}
        }
        let folder = self.folder(name.as_str());
        if let Some(from) = renaming {
            fs::create_dir_all(self.library_dir())?;
            fs::rename(self.folder(from), &folder)?;
        }
        fs::create_dir_all(&folder)?;
        let body = files
            .iter()
            .find(|f| f.path == SKILL_FILE)
            .map_or("", |f| f.text.as_str());
        let skill_md = render_skill(name, description, body);
        json_file::write_atomic(&folder.join(SKILL_FILE), skill_md.as_bytes())
            .map_err(|e| SkillsError::Disk(e.to_string()))?;
        for file in files.iter().filter(|f| f.path != SKILL_FILE) {
            let path = folder.join(&file.path);
            if let Some(parent) = path.parent() {
                fs::create_dir_all(parent)?;
            }
            json_file::write_atomic(&path, file.text.as_bytes())
                .map_err(|e| SkillsError::Disk(e.to_string()))?;
        }
        for stale in files_of(&folder) {
            if stale != SKILL_FILE && !files.iter().any(|f| f.path == stale) {
                let _ = fs::remove_file(folder.join(&stale));
            }
        }
        prune_empty_dirs(&folder);

        let mut index = self.index();
        let before = index.clone();
        if let Some(from) = renaming {
            index.global.retain(|n| n != from);
            if let Some(look) = index.looks.remove(from) {
                index.looks.insert(name.to_string(), look);
            }
        }
        index.global.retain(|n| n != name.as_str());
        if global {
            index.global.push(name.to_string());
        }
        index.global.sort();
        if index != before || !self.index_file().exists() {
            self.write_index(&index)?;
        }
        Ok(())
    }

    /// O item e a cor da skill. Só mexe no índice: a pasta dela fica como está.
    pub fn set_look(&self, name: &str, look: SkillLook) -> Result<(), SkillsError> {
        if !self.exists(name) {
            return Err(SkillsError::Unknown(name.to_owned()));
        }
        let mut index = self.index();
        index.looks.insert(name.to_owned(), look);
        self.write_index(&index)
    }

    pub fn delete(&self, name: &str) -> Result<(), SkillsError> {
        if !self.exists(name) {
            return Err(SkillsError::Unknown(name.to_owned()));
        }
        fs::remove_dir_all(self.folder(name))?;
        let mut index = self.index();
        let had_look = index.looks.remove(name).is_some();
        if had_look || index.global.iter().any(|n| n == name) {
            index.global.retain(|n| n != name);
            self.write_index(&index)?;
        }
        Ok(())
    }
}

/// As skills de uma pasta `skills/`: cada subpasta com `SKILL.md`. O nome é o
/// da pasta, que é o que o CLI usa para o comando.
pub fn scan(directory: &Path) -> Vec<FoundSkill> {
    let Ok(entries) = fs::read_dir(directory) else {
        return Vec::new();
    };
    let mut out: Vec<FoundSkill> = entries
        .flatten()
        .filter_map(|entry| {
            let folder = entry.path();
            let name = entry.file_name().to_str()?.to_owned();
            if name.starts_with('.') {
                return None;
            }
            let text = fs::read_to_string(folder.join(SKILL_FILE)).ok()?;
            let parsed = parse_skill(&text);
            Some(FoundSkill {
                name,
                description: parsed.description.unwrap_or_default(),
                files: files_of(&folder),
                folder,
            })
        })
        .collect();
    out.sort_by(|a, b| a.name.cmp(&b.name));
    out
}

/// Os arquivos de uma pasta de skill, relativos e com `/`; o `SKILL.md`
/// primeiro, o resto em ordem. Sem ocultos, e sem seguir link de pasta.
pub fn files_of(folder: &Path) -> Vec<String> {
    let mut out = Vec::new();
    walk(folder, "", &mut out, 0);
    out.sort_by(|a, b| (a != SKILL_FILE, a).cmp(&(b != SKILL_FILE, b)));
    out
}

/// Fundo bastante para `referencias/api/x.md`; uma árvore mais funda que isso
/// não é texto de skill.
const MAX_DEPTH: usize = 4;

fn walk(folder: &Path, prefix: &str, out: &mut Vec<String>, depth: usize) {
    let Ok(entries) = fs::read_dir(folder) else {
        return;
    };
    for entry in entries.flatten() {
        let Some(name) = entry.file_name().to_str().map(str::to_owned) else {
            continue;
        };
        if name.starts_with('.') {
            continue;
        }
        let relative = format!("{prefix}{name}");
        let Ok(kind) = entry.file_type() else {
            continue;
        };
        if kind.is_dir() && depth < MAX_DEPTH {
            walk(&entry.path(), &format!("{relative}/"), out, depth + 1);
        } else if kind.is_file() || (kind.is_symlink() && entry.path().is_file()) {
            out.push(relative);
        }
    }
}

fn prune_empty_dirs(folder: &Path) {
    let Ok(entries) = fs::read_dir(folder) else {
        return;
    };
    for entry in entries.flatten() {
        if entry.file_type().is_ok_and(|k| k.is_dir()) {
            let path = entry.path();
            prune_empty_dirs(&path);
            let _ = fs::remove_dir(&path);
        }
    }
}
