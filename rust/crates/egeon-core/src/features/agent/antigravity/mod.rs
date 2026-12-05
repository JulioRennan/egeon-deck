//! O que é só do Antigravity CLI (`agy`) quando ele fala ACP: o papel pelo
//! `_meta` do `session/new` e a pergunta da `ask_question`. O cliente do
//! protocolo é genérico ([`crate::features::acp`]); aqui fica a extensão.

pub mod plugin;

use std::collections::BTreeMap;

use serde_json::{Map, Value, json};

use crate::features::acp::model::ToolCall;

/// A ferramenta de pergunta do `agy`. Não é pedido do protocolo: ela fecha o
/// turno, e a resposta vai como o prompt seguinte.
pub const ASK_QUESTION: &str = "ask_question";

/// O `_meta` do `session/new` que acrescenta o papel ao system prompt do
/// `agy`. Extensão sem documentação: o `initialize` diz se ela existe
/// ([`appends_system_prompt`]).
pub fn session_meta(system_prompt: &str) -> Value {
    json!({"antigravity": {"systemPrompt": {"append": system_prompt}}})
}

/// O agente anunciou, no `_meta` das capacidades, que aceita o papel acrescido.
pub fn appends_system_prompt(capabilities_meta: Option<&Value>) -> bool {
    capabilities_meta
        .and_then(|m| m.pointer("/antigravity/systemPrompt/append"))
        .and_then(Value::as_bool)
        .unwrap_or(false)
}

/// A pasta de config do nó, que no `agy` só entra por flag e só no `agy acp`
/// (não há variável como o `CLAUDE_CONFIG_DIR`): isola conversas e config,
/// não a conta, que fica fora da pasta. Nada quando o comando não é o `agy`
/// ou já traz a flag.
pub fn config_arguments(command: &[String], config: Option<&str>) -> Vec<String> {
    const FLAG: &str = "--gemini-dir";
    let Some(config) = config.filter(|c| !c.trim().is_empty()) else {
        return Vec::new();
    };
    let is_agy = command.first().is_some_and(|program| {
        std::path::Path::new(program)
            .file_name()
            .is_some_and(|name| name == "agy")
    });
    let given = command
        .iter()
        .any(|a| a == FLAG || a.starts_with("--gemini-dir="));
    if !is_agy || given || !command.iter().any(|a| a == "acp") {
        return Vec::new();
    }
    vec![FLAG.to_owned(), config.to_owned()]
}

/// A ferramenta de shell do `agy`.
pub const RUN_COMMAND: &str = "run_command";

/// A linha que o `run_command` quer rodar (`CommandLine`), como o agente a
/// mandou: na entrada crua ou nos argumentos.
pub fn command_line(call: &ToolCall) -> Option<&str> {
    if call.name.as_deref() != Some(RUN_COMMAND) {
        return None;
    }
    [call.raw_input.as_ref(), call.args.as_ref()]
        .into_iter()
        .flatten()
        .find_map(|input| input.get("CommandLine")?.as_str())
}

/// A `ask_question` que o turno deixou sem resposta: o id da ferramenta e a
/// entrada dela (`{"questions": [...]}`), no formato que a bandeja lê.
pub fn pending_question(calls: &[ToolCall]) -> Option<(String, Map<String, Value>)> {
    let call = calls.iter().rev().find(|c| {
        c.name.as_deref() == Some(ASK_QUESTION)
            && !matches!(c.status.as_deref(), Some("completed" | "failed"))
    })?;
    let input = call.raw_input.as_ref().or(call.args.as_ref())?;
    let questions = input.get("questions")?.as_array()?;
    if questions.is_empty() {
        return None;
    }
    let mut map = Map::new();
    map.insert("questions".to_owned(), Value::Array(questions.clone()));
    Some((call.tool_call_id.clone(), map))
}

/// A resposta às perguntas como a mensagem seguinte ao agente: uma linha por
/// pergunta, com a escolha.
pub fn answer_prompt(answers: &BTreeMap<String, String>) -> String {
    answers
        .iter()
        .map(|(question, choice)| format!("{question} → {choice}"))
        .collect::<Vec<_>>()
        .join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn argv(args: &[&str]) -> Vec<String> {
        args.iter().map(|a| (*a).to_owned()).collect()
    }

    #[test]
    fn pasta_do_no_vira_gemini_dir_so_no_agy_acp() {
        let agy = argv(&["agy", "acp"]);
        assert_eq!(
            config_arguments(&agy, Some("~/.agy-trabalho")),
            ["--gemini-dir", "~/.agy-trabalho"]
        );
        assert!(config_arguments(&agy, None).is_empty());
        assert!(config_arguments(&agy, Some(" ")).is_empty());
        assert!(config_arguments(&argv(&["agy"]), Some("/x")).is_empty());
        assert!(config_arguments(&argv(&["outro", "acp"]), Some("/x")).is_empty());
        assert!(
            config_arguments(&argv(&["agy", "acp", "--gemini-dir", "/y"]), Some("/x")).is_empty()
        );
        assert_eq!(
            config_arguments(&argv(&["/usr/local/bin/agy", "acp"]), Some("/x")).len(),
            2
        );
    }

    fn call(status: &str) -> ToolCall {
        ToolCall {
            tool_call_id: "q1".into(),
            name: Some(ASK_QUESTION.into()),
            status: Some(status.into()),
            raw_input: Some(json!({"questions": [
                {"is_multi_select": false, "options": ["Maçã", "Pera"], "question": "Qual fruta?"}
            ]})),
            ..ToolCall::default()
        }
    }

    #[test]
    fn pergunta_pendente_no_fim_do_turno() {
        let (id, input) = pending_question(&[call("pending")]).expect("pendente");
        assert_eq!(id, "q1");
        assert_eq!(input["questions"][0]["options"][1], "Pera");
        assert!(pending_question(&[call("completed")]).is_none());
    }

    #[test]
    fn papel_vai_no_meta_e_a_capacidade_e_lida() {
        assert_eq!(
            session_meta("PAPEL")["antigravity"]["systemPrompt"]["append"],
            "PAPEL"
        );
        let caps = json!({"antigravity": {"tier": true, "systemPrompt": {"append": true}}});
        assert!(appends_system_prompt(Some(&caps)));
        assert!(!appends_system_prompt(Some(&json!({}))));
        assert!(!appends_system_prompt(None));
    }

    #[test]
    fn resposta_vira_o_prompt_seguinte() {
        let answers = BTreeMap::from([("Qual fruta?".to_owned(), "Pera".to_owned())]);
        assert_eq!(answer_prompt(&answers), "Qual fruta? → Pera");
    }
}
