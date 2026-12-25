//! O trabalho aberto de cada agente, guardado fora do processo: quem estava no
//! meio de um turno quando o app fechou (ou o terminal reiniciou) volta e
//! continua sozinho (decisão 129).

use std::collections::BTreeMap;
use std::path::PathBuf;

use serde::{Deserialize, Serialize};

use crate::features::json_file::{PersistError, parse, read_bytes, write_pretty};

/// O que ficou aberto.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Unfinished {
    /// Um turno em curso.
    Turn,
    /// Parou com trabalho de fundo (`[[ED:wait]]`), que morre com o processo.
    Background,
    /// Esperava a hora de tentar de novo depois de um erro da API.
    Retry,
}

impl Unfinished {
    /// O "oi" que você mandava, dizendo o que houve. Leva o pedido em curso: ao
    /// reabrir uma conversa cortada o Claude Code responde "No response
    /// requested." por conta própria, e sem a citação o agente dava aquele
    /// pedido por encerrado e ia atrás de um mais antigo.
    pub fn resume_prompt(self, request: Option<&str>) -> String {
        let what = match self {
            Self::Turn => {
                "Continue de onde parou, conferindo antes o que já ficou pronto: o que \
                 rodava na hora pode ter parado pela metade."
            }
            Self::Background => {
                "O que você tinha deixado em segundo plano parou junto. Confira o que ficou \
                 pronto, rode de novo o que faltar e continue."
            }
            Self::Retry => "A última chamada à API tinha falhado. Continue de onde parou.",
        };
        let Some(request) = request else {
            return format!("{RESTARTED} {what}");
        };
        let mut quoted: String = request.chars().take(QUOTE).collect();
        if quoted.len() < request.len() {
            quoted.push('…');
        }
        format!("{RESTARTED} {what}\n\nO pedido em curso, ainda sem resposta completa:\n\n{quoted}")
    }
}

/// O começo da mensagem de retomada, que a distingue de um pedido.
const RESTARTED: &str = "Este terminal reiniciou no meio do seu trabalho.";

/// As mensagens que o app manda por conta própria para o agente seguir.
pub const NUDGES: [&str; 2] = [RESTARTED, "A última chamada à API falhou ("];

/// Quanto do pedido vai citado; o inteiro está na conversa.
const QUOTE: usize = 1500;

/// Retomadas seguidas sem o agente fechar um turno: passou disso, é o próprio
/// trabalho que derruba o terminal, e insistir seria um laço.
pub const MAX_RESUMES: u32 = 3;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OpenWork {
    pub kind: Unfinished,
    /// A conversa em que ficou aberto: noutra (limpa, trocada) não há o que
    /// continuar.
    pub conversation: String,
    /// De quem veio o pedido: a volta não vira pedido seu.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub chain: Vec<String>,
    #[serde(default)]
    pub resumes: u32,
}

type Bench = BTreeMap<String, OpenWork>;

/// O trabalho aberto das bancadas, por id da bancada e do nó, em
/// `workbenches/<id>/unfinished.json`. Gravado na hora em que muda: tem de
/// valer também quando o app cai.
#[derive(Debug)]
pub struct UnfinishedStore {
    directory: PathBuf,
    benches: BTreeMap<String, Bench>,
}

impl UnfinishedStore {
    /// `directory` é `workbenches/` dentro da pasta de dados.
    pub fn new(directory: PathBuf) -> Self {
        Self {
            directory,
            benches: BTreeMap::new(),
        }
    }

    fn file(&self, bench: &str) -> PathBuf {
        self.directory.join(bench).join("unfinished.json")
    }

    fn bench(&mut self, bench: &str) -> &mut Bench {
        if !self.benches.contains_key(bench) {
            let loaded = read_bytes(&self.file(bench))
                .and_then(|bytes| parse(&bytes).ok())
                .unwrap_or_default();
            self.benches.insert(bench.to_owned(), loaded);
        }
        self.benches.entry(bench.to_owned()).or_default()
    }

    pub fn get(&mut self, bench: &str, node: &str) -> Option<OpenWork> {
        self.bench(bench).get(node).cloned()
    }

    pub fn nodes(&mut self, bench: &str) -> Vec<String> {
        self.bench(bench).keys().cloned().collect()
    }

    /// Guarda (ou, com `None`, tira) o trabalho aberto do nó. Só vai ao disco
    /// quando muda.
    pub fn set(
        &mut self,
        bench: &str,
        node: &str,
        work: Option<OpenWork>,
    ) -> Result<(), PersistError> {
        let all = self.bench(bench);
        if all.get(node) == work.as_ref() {
            return Ok(());
        }
        match work {
            Some(work) => all.insert(node.to_owned(), work),
            None => all.remove(node),
        };
        let all = all.clone();
        write_pretty(&self.file(bench), &all)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::features::agent::claude::transcript::last_request;
    use crate::features::dispatch::failure::ApiFailure;

    #[test]
    fn a_retomada_cita_o_pedido_e_nao_a_si_mesma() {
        let nudge = Unfinished::Turn.resume_prompt(Some("conte até 250"));
        assert!(nudge.ends_with("conte até 250"));
        let user = |text: &str| {
            serde_json::json!({"type": "user", "message": {"role": "user", "content": text}})
                .to_string()
        };
        let result = serde_json::json!({"type": "user", "message": {"content": [
            {"type": "tool_result", "tool_use_id": "t", "content": "ok"}
        ]}})
        .to_string();
        let jsonl = [
            user("touch topo.txt"),
            user("conte até 250"),
            result,
            user(&nudge),
            user(&ApiFailure::new("overloaded").retry_prompt()),
        ]
        .join("\n");
        assert_eq!(
            last_request(&jsonl, &NUDGES).as_deref(),
            Some("conte até 250")
        );
    }

    #[test]
    fn pedido_longo_vai_cortado() {
        let prompt = Unfinished::Background.resume_prompt(Some(&"é".repeat(5000)));
        assert!(prompt.ends_with("é…"));
        assert!(prompt.chars().count() < 2000);
    }
}
