//! O diálogo "você confia nesta pasta?" respondido pela tela (ADR-071).
//!
//! A herança gravada no `.claude.json` antes de subir não cobre todo caso: com
//! a pasta da bancada sumida o agente sobe na raiz, e o Claude Code pergunta
//! mesmo com `projects["/"]` aceito. Então o core lê a tela e escolhe o "sim".

const CURSOR: char = '❯';

/// Uma tecla da resposta. Quem escreve no terminal a codifica no modo em que
/// a tela está: o Claude Code liga o protocolo de teclado do kitty, e aí o
/// `\r` cru é ignorado e a seta crua vira Esc — que cancela o diálogo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TrustKey {
    Up,
    Down,
    Enter,
}

/// Onde o terminal está com o diálogo. Responder é em dois passos — mover e,
/// já com o "sim" marcado na tela, confirmar — porque seta e Enter no mesmo
/// pedaço de bytes podem ser lidos como colagem, e confirmar às cegas poderia
/// cair no "não, sair".
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub enum TrustDialog {
    #[default]
    Idle,
    /// Já mandou as setas; espera a tela mostrar o "sim" marcado. Não manda
    /// de novo: seta repetida passaria do ponto.
    Moved,
    /// Já confirmou; só volta a responder depois de o diálogo sair da tela.
    Answered,
}

/// As teclas que levam ao "sim" e confirmam, ou `None` sem o diálogo na tela.
pub fn dialog_keys(rows: &[String]) -> Option<Vec<TrustKey>> {
    // O Claude Code 2.1.35x escreve "enter to confirm" em minúsculas.
    let confirm = rows
        .iter()
        .rposition(|r| r.to_lowercase().contains("enter to confirm"))?;
    let asks = rows[..confirm].iter().any(|r| {
        let lower = r.to_lowercase();
        lower.contains("trust this folder") || lower.contains("trust the files")
    });
    if !asks && !adds_skills_dir(&rows[..confirm]) {
        return None;
    }
    let mut count = 0;
    let mut selected = None;
    let mut yes = None;
    let mut no = false;
    for row in &rows[..confirm] {
        let line = row.trim_start();
        let marked = line.starts_with(CURSOR);
        let label = line
            .trim_start_matches(CURSOR)
            .trim_start()
            .trim_start_matches(|c: char| c.is_ascii_digit())
            .trim_start_matches('.')
            .trim_start();
        let is_yes = label.starts_with("Yes");
        if !is_yes && !label.starts_with("No") {
            continue;
        }
        if marked {
            selected = Some(count);
        }
        if is_yes {
            yes = Some(count);
        } else {
            no = true;
        }
        count += 1;
    }
    let (selected, yes) = (selected?, yes?);
    if !no {
        return None;
    }
    let (arrow, steps) = if yes >= selected {
        (TrustKey::Down, yes - selected)
    } else {
        (TrustKey::Up, selected - yes)
    };
    let mut keys = vec![arrow; steps];
    keys.push(TrustKey::Enter);
    Some(keys)
}

/// O diálogo de pasta de `--add-dir` nunca aceita, só quando a pasta é a
/// `mounts/` das skills do Egeon (decisão 93): outra pasta adicionada fica
/// com quem usa. O "não" padrão subiria o agente sem as skills.
fn adds_skills_dir(rows: &[String]) -> bool {
    rows.iter()
        .any(|r| r.to_lowercase().contains("adding a new directory"))
        && rows.iter().any(|r| r.contains("/skills/mounts/"))
}

/// O próximo estado e o que escrever no terminal, dada a tela de agora.
pub fn step(state: TrustDialog, rows: &[String]) -> (TrustDialog, Option<Vec<TrustKey>>) {
    let Some(keys) = dialog_keys(rows) else {
        return (TrustDialog::Idle, None);
    };
    if keys == [TrustKey::Enter] {
        return match state {
            TrustDialog::Answered => (state, None),
            _ => (TrustDialog::Answered, Some(keys)),
        };
    }
    match state {
        TrustDialog::Idle => {
            let arrows = keys
                .strip_suffix(&[TrustKey::Enter])
                .unwrap_or(&keys)
                .to_vec();
            (TrustDialog::Moved, Some(arrows))
        }
        _ => (state, None),
    }
}

#[cfg(test)]
mod tests {
    use super::TrustKey::{Down, Enter, Up};
    use super::*;

    fn screen(options: &[&str]) -> Vec<String> {
        let mut rows: Vec<String> = [
            "Accessing workspace:",
            "/",
            "Quick safety check: Is this a project you created or one you trust? (Like your own",
            "Claude Code'll be able to read, edit, and execute files here.",
            "Security guide",
            "",
        ]
        .iter()
        .map(|s| s.to_string())
        .collect();
        rows.extend(options.iter().map(|s| s.to_string()));
        rows.push(String::new());
        rows.push("Enter to confirm · Esc to cancel".into());
        rows.push(String::new());
        rows
    }

    #[test]
    fn no_primeiro_desce_ate_o_sim() {
        let rows = screen(&["❯ No, exit", "  Yes, I trust this folder"]);
        assert_eq!(dialog_keys(&rows), Some(vec![Down, Enter]));
    }

    #[test]
    fn sim_primeiro_com_o_cursor_no_nao_sobe() {
        let rows = screen(&[
            "Do you trust the files in this folder?",
            "  1. Yes, proceed",
            "❯ 2. No, exit",
        ]);
        assert_eq!(dialog_keys(&rows), Some(vec![Up, Enter]));
    }

    #[test]
    fn sim_ja_marcado_so_confirma() {
        let rows = screen(&[
            "Do you trust the files in this folder?",
            "❯ 1. Yes, proceed",
            "  2. No, exit",
        ]);
        assert_eq!(dialog_keys(&rows), Some(vec![Enter]));
    }

    #[test]
    fn sem_dialogo_nada() {
        let rows: Vec<String> = ["$ claude", "> Try \"fix lint errors\"", "? for shortcuts"]
            .iter()
            .map(|s| s.to_string())
            .collect();
        assert_eq!(dialog_keys(&rows), None);
        assert_eq!(
            step(TrustDialog::Answered, &rows),
            (TrustDialog::Idle, None)
        );
    }

    fn add_dir_screen(dir: &str, options: &[&str]) -> Vec<String> {
        let mut rows: Vec<String> = [
            "Adding a new directory:",
            dir,
            "This session hasn't worked here before. Is this a directory you created or one you",
            "trust?",
            "Learn more",
        ]
        .iter()
        .map(|s| s.to_string())
        .collect();
        rows.extend(options.iter().map(|s| s.to_string()));
        rows.push("enter to confirm · esc to exit".into());
        rows
    }

    #[test]
    fn pasta_de_skills_adicionada_desce_ate_o_sim() {
        let rows = add_dir_screen(
            "/Users/x/.egeon-next/skills/mounts/fc7b10e5/claude",
            &["❯ No, start without it", "  Yes, add it"],
        );
        assert_eq!(dialog_keys(&rows), Some(vec![Down, Enter]));
    }

    #[test]
    fn outra_pasta_adicionada_fica_com_quem_usa() {
        let rows = add_dir_screen(
            "/Users/x/Documents/outro",
            &["❯ No, start without it", "  Yes, add it"],
        );
        assert_eq!(dialog_keys(&rows), None);
    }

    /// Move uma vez, confirma quando a tela mostra o "sim" marcado, e não
    /// repete enquanto o diálogo segue na tela.
    #[test]
    fn responde_uma_vez_por_aparicao() {
        let before = screen(&["❯ No, exit", "  Yes, I trust this folder"]);
        let after = screen(&["  No, exit", "❯ Yes, I trust this folder"]);
        let (state, keys) = step(TrustDialog::Idle, &before);
        assert_eq!((state, keys), (TrustDialog::Moved, Some(vec![Down])));
        assert_eq!(step(state, &before), (TrustDialog::Moved, None));
        let (state, keys) = step(state, &after);
        assert_eq!((state, keys), (TrustDialog::Answered, Some(vec![Enter])));
        assert_eq!(step(state, &after), (TrustDialog::Answered, None));
    }
}
