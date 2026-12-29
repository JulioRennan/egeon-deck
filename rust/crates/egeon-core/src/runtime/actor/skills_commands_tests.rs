use std::fs;

use super::super::processes_commands::support::Rig;
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::agent::slash::SlashSource;
use crate::features::agent::store::default_profiles;
use crate::features::node::model::{NodeConfig, NodeKind};
use crate::features::skills::model::{SKILL_FILE, SkillFile, SkillName};
use crate::features::skills::service::Catalog;
use crate::features::workbench::model::WorkbenchConfig;
use crate::protocol::handler::wire;
use crate::protocol::message::{CommandKind, EventBody};
use crate::protocol::skills::{SkillLink, SkillToggle};

const WB: &str = "1a2b3c4d";

fn id() -> WorkbenchId {
    WorkbenchId::new(WB).unwrap()
}

/// `claude` (pasta ao vivo), `codex` (índice) e um shell, cada agente com a
/// config numa pasta do teste.
fn rig() -> Rig {
    let mut rig = Rig::new();
    let root = rig.dir.path().to_path_buf();
    rig.actor.org.home = root.to_string_lossy().into_owned();
    rig.actor.org.profiles = default_profiles();
    let agent = |id: &str, cli: &str| {
        let mut node = NodeConfig::new(NodeKind::Agent, id);
        node.agent = Some(cli.into());
        let config = root.join(format!("cfg-{id}"));
        fs::create_dir_all(&config).unwrap();
        node.config = Some(config.to_string_lossy().into_owned());
        node
    };
    let mut bench = WorkbenchConfig::new(
        "deck",
        root.to_string_lossy().as_ref(),
        vec![
            agent("claude", "claude"),
            agent("codex", "codex"),
            NodeConfig::new(NodeKind::Shell, "sh"),
        ],
    );
    bench.id = WB.into();
    rig.actor.org.state.workbenches.push(bench);
    rig
}

fn save(rig: &Rig, name: &str, global: bool) {
    let library = rig.actor.skills_library();
    library
        .save(
            &SkillName::new(name).unwrap(),
            None,
            &format!("sobre {name}"),
            global,
            &[SkillFile {
                path: SKILL_FILE.into(),
                text: "corpo".into(),
            }],
        )
        .unwrap();
}

fn link(name: &str, node: Option<&str>) -> CommandKind {
    CommandKind::SkillLink(SkillLink {
        workbench: id(),
        name: name.into(),
        node: node.map(|n| NodeId::new(n).unwrap()),
    })
}

fn pending(rig: &Rig, node: &str) -> Vec<String> {
    rig.actor
        .skills
        .pending
        .get(&(WB.to_owned(), node.to_owned()))
        .map(|p| p.iter().cloned().collect())
        .unwrap_or_default()
}

#[tokio::test]
async fn mudanca_fica_pendente_ate_a_proxima_mensagem() {
    let mut rig = rig();
    save(&rig, "revisao", false);
    rig.actor.skills_sync(&[]);
    assert!(
        pending(&rig, "claude").is_empty(),
        "primeira conta não pende"
    );

    assert!(rig.actor.skills_command(1, link("revisao", None)).ok);
    assert_eq!(pending(&rig, "claude"), ["revisao"]);
    assert_eq!(pending(&rig, "codex"), ["revisao"]);

    let event = rig.actor.skills_event(&id()).unwrap();
    let EventBody::Skills(state) = event.body else {
        panic!("evento de skills")
    };
    assert_eq!(state.nodes.len(), 3);
    assert_eq!(state.nodes[0].pending, ["revisao"]);

    // Mensagem entregue: o vivo recebe; o do índice só ao subir de novo.
    rig.actor.skills_prompted("deck/claude");
    rig.actor.skills_prompted("deck/codex");
    assert!(pending(&rig, "claude").is_empty());
    assert_eq!(pending(&rig, "codex"), ["revisao"]);

    // Desligar no nó a vinculada à bancada também pende.
    let off = CommandKind::SkillToggle(SkillToggle {
        workbench: id(),
        name: "revisao".into(),
        node: Some(NodeId::new("claude").unwrap()),
        on: false,
    });
    assert!(rig.actor.skills_command(2, off).ok);
    assert_eq!(pending(&rig, "claude"), ["revisao"]);
}

#[tokio::test]
async fn aviso_na_conversa_da_bancada() {
    let mut rig = rig();
    save(&rig, "revisao", false);
    rig.actor.skills_sync(&[]);
    assert!(rig.actor.chat_subscribe(&id(), None));
    assert!(
        rig.actor
            .skills_command(1, link("revisao", Some("claude")))
            .ok
    );
    let snapshot = rig
        .actor
        .chat_with(|rt, _| rt.snapshot(WB, None).map(|s| wire(&s)))
        .expect("conversa");
    let notes: Vec<&serde_json::Value> = snapshot["blocks"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|b| b["kind"] == "skills_note")
        .collect();
    assert_eq!(notes.len(), 1, "{snapshot}");
    assert_eq!(
        notes[0]["text"],
        "você adicionou revisao a claude · vale na próxima mensagem dele"
    );
    assert_eq!(notes[0]["action"], "added");
    assert_eq!(notes[0]["node"], "claude");
    // Sem mudança, sem aviso.
    assert!(
        rig.actor
            .skills_command(2, link("revisao", Some("claude")))
            .ok
    );
    let again = rig
        .actor
        .chat_with(|rt, _| rt.snapshot(WB, None).map(|s| wire(&s)))
        .unwrap();
    let count = again["blocks"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|b| b["kind"] == "skills_note")
        .count();
    assert_eq!(count, 1);
}

#[tokio::test]
async fn barra_traz_as_skills_do_agente_e_as_da_biblioteca() {
    let mut rig = rig();
    save(&rig, "revisao", false);
    save(&rig, "geral", true);
    let repo = rig.dir.path().join(".claude/skills/rust-ffi");
    fs::create_dir_all(&repo).unwrap();
    fs::write(repo.join(SKILL_FILE), "---\ndescription: ffi\n---\n").unwrap();
    rig.actor.skills_sync(&[]);

    let lists = rig.actor.skills_for_complete(&id());
    assert!(!lists.contains_key("sh"), "shell não tem barra de skill");
    let claude: Vec<(&str, &SlashSource, &str)> = lists["claude"]
        .iter()
        .map(|c| (c.name.as_str(), &c.source, c.detail.as_str()))
        .collect();
    assert_eq!(
        claude,
        [
            ("geral", &SlashSource::Skill, "sobre geral"),
            ("rust-ffi", &SlashSource::Skill, "ffi"),
            ("revisao", &SlashSource::SkillLibrary, "sobre revisao"),
        ]
    );
}

#[tokio::test]
async fn barra_vira_use_a_skill_e_vincula_a_da_biblioteca() {
    let mut rig = rig();
    save(&rig, "revisao", false);
    rig.actor.skills_sync(&[]);
    let to = vec!["claude".to_owned()];

    assert_eq!(rig.actor.skills_rewrite(&id(), &to, "/clear"), "/clear");
    assert_eq!(rig.actor.skills_rewrite(&id(), &to, "oi"), "oi");
    assert_eq!(
        rig.actor
            .skills_rewrite(&id(), &to, "/revisao olha o PR 42"),
        "use a skill revisao: olha o PR 42"
    );
    let catalog = Catalog::load(&rig.actor.skills_library());
    let bench = rig.actor.org.state.workbenches[0].clone();
    let line = rig
        .actor
        .skills_line(&bench, &bench.nodes[0], &catalog)
        .unwrap();
    assert_eq!(line.linked, ["revisao"], "vinculada ao nó antes de mandar");
    assert_eq!(pending(&rig, "claude"), ["revisao"]);

    // O agente do índice não vê a pasta: a mensagem diz onde está o SKILL.md.
    let codex = vec!["codex".to_owned()];
    let text = rig.actor.skills_rewrite(&id(), &codex, "/revisao");
    assert!(
        text.starts_with("use a skill revisao (o SKILL.md está em ")
            && text.ends_with(&format!("revisao{}SKILL.md)", std::path::MAIN_SEPARATOR)),
        "{text}"
    );
}

#[tokio::test]
async fn used_vem_dos_turnos_da_conversa_atual() {
    use crate::features::chat::model::{ChatRecord, ChatStep, ChatTurn};
    use crate::features::chat::store::ChatHistory;
    use std::time::{Duration, SystemTime};

    let mut rig = rig();
    rig.actor.org.state.workbenches[0].nodes[0].conversation_id = Some("c2".into());
    let at = SystemTime::UNIX_EPOCH + Duration::from_secs(1_700_000_000);
    let turn = |id: &str, skill: &str| {
        let mut turn = ChatTurn::new(id, "faz", at, None);
        turn.steps.push(ChatStep::used_skill(skill));
        turn
    };
    let record = |conversation: &str, t: ChatTurn| {
        let mut r = ChatRecord::new("claude", t);
        r.conversation = Some(conversation.into());
        r
    };
    let mut history = ChatHistory::new(rig.data.join("workbenches"), |_| 0);
    assert!(history.append(&record("c1", turn("t1", "velha")), WB));
    assert!(history.append(&record("c2", turn("t2", "revisao")), WB));
    assert!(history.append(&record("c2", turn("t3", "revisao")), WB));
    assert!(rig.actor.chat_subscribe(&id(), None));
    // A leitura do histórico é job: o teste a espera.
    for _ in 0..50 {
        if !rig
            .actor
            .chat_skills_used(WB, "claude", Some("c2"))
            .is_empty()
        {
            break;
        }
        if let Ok(super::super::Msg::Run(run)) = rig.rx.try_recv() {
            run(&mut rig.actor);
        } else {
            tokio::time::sleep(Duration::from_millis(20)).await;
        }
    }
    let event = rig.actor.skills_event(&id()).unwrap();
    let EventBody::Skills(state) = event.body else {
        panic!("evento de skills")
    };
    assert_eq!(state.nodes[0].used, ["revisao"]);
    assert!(state.nodes[1].used.is_empty());
}

fn restart(rig: &mut Rig, node: &str) -> Vec<String> {
    let event = rig.actor.skills_event(&id()).unwrap();
    let EventBody::Skills(state) = event.body else {
        panic!("evento de skills")
    };
    state
        .nodes
        .into_iter()
        .find(|n| n.node.as_str() == node)
        .map(|n| n.restart)
        .unwrap_or_default()
}

#[tokio::test]
async fn desligar_a_do_repositorio_proibe_na_subida_e_espera_o_reinicio() {
    let mut rig = rig();
    let repo = rig.dir.path().join(".claude/skills/rust-ffi");
    fs::create_dir_all(&repo).unwrap();
    fs::write(repo.join(SKILL_FILE), "---\ndescription: ffi\n---\n").unwrap();
    rig.actor.skills_sync(&[]);
    assert!(rig.actor.chat_subscribe(&id(), None));
    let bench = rig.actor.org.state.workbenches[0].clone();
    let (claude, codex) = (bench.nodes[0].clone(), bench.nodes[1].clone());
    let launch = |rig: &mut Rig, node: &NodeConfig| {
        let profile = rig.actor.skill_profile(node).cloned();
        let bench = rig.actor.org.state.workbenches[0].clone();
        let node = bench.nodes.iter().find(|n| n.id == node.id).unwrap();
        rig.actor.skills_launch(&bench, node, profile.as_ref())
    };
    assert!(launch(&mut rig, &claude).denied.is_empty());
    assert!(
        launch(&mut rig, &codex).denied.is_empty(),
        "codex não proíbe"
    );

    let toggle = |name: &str, node: &str, on: bool| {
        CommandKind::SkillToggle(SkillToggle {
            workbench: id(),
            name: name.into(),
            node: Some(NodeId::new(node).unwrap()),
            on,
        })
    };
    assert!(
        rig.actor
            .skills_command(1, toggle("rust-ffi", "claude", false))
            .ok
    );
    assert!(
        rig.actor
            .skills_command(2, toggle("rust-ffi", "codex", false))
            .ok
    );
    assert_eq!(restart(&mut rig, "claude"), ["rust-ffi"]);
    assert!(
        restart(&mut rig, "codex").is_empty(),
        "sem bloqueio, sem reinício"
    );

    let snapshot = rig
        .actor
        .chat_with(|rt, _| rt.snapshot(WB, None).map(|s| wire(&s)))
        .unwrap();
    let texts: Vec<&str> = snapshot["blocks"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|b| b["kind"] == "skills_note")
        .filter_map(|b| b["text"].as_str())
        .collect();
    assert_eq!(
        texts,
        [
            "você desligou rust-ffi em claude · vale quando ele reiniciar",
            "você desligou rust-ffi em codex",
        ]
    );

    assert_eq!(launch(&mut rig, &claude).denied, ["rust-ffi"]);
    assert!(restart(&mut rig, "claude").is_empty(), "subiu: some");

    // Religar também espera: a linha ainda proíbe.
    assert!(
        rig.actor
            .skills_command(3, toggle("rust-ffi", "claude", true))
            .ok
    );
    assert_eq!(restart(&mut rig, "claude"), ["rust-ffi"]);
}
