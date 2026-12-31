//! Os limites de uso das contas do Claude (decisão 132): o tópico `limits` e a
//! rota `/limits`.

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Uma janela de uso da conta.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct LimitWindow {
    /// De 0 a 100.
    pub used_percentage: f64,
    /// Quando a janela renova, em segundos desde 1970.
    pub resets_at: u64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct AccountLimits {
    /// A pasta de configuração do Claude (`.claude`), uma por conta.
    pub account: String,
    /// A janela de 5 horas; não vem depois que ela renova, até o próximo uso.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub five_hour: Option<LimitWindow>,
    /// A janela de 7 dias.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub seven_day: Option<LimitWindow>,
    /// Quando o número mudou pela última vez, em segundos desde 1970.
    pub changed_at: u64,
    /// A semana passou de 80% e o aviso ainda não foi fechado.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub seven_day_alert: bool,
    /// Tem limite, mas nenhum número chegou ainda: vem na próxima resposta.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub waiting: bool,
    /// O gasto, no lugar das janelas, da conta que não tem limite.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub spend: Option<AccountSpend>,
}

/// Quanto uma conta sem limite gastou, em dólares pela tabela de preços do
/// Egeon: uma estimativa, não a fatura.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct AccountSpend {
    /// Desde a meia-noite local.
    pub today: f64,
    /// A mediana dos dias com uso nos últimos 30, sem hoje; não vem com menos
    /// de três deles.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub usual_day: Option<f64>,
    /// Os últimos 30 dias, com hoje.
    pub month: f64,
    /// Os últimos 7 dias, hoje no fim.
    pub days: Vec<DaySpend>,
    /// Houve modelo sem preço conhecido: os valores são um piso.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub unpriced: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct DaySpend {
    /// O dia local, `2026-12-28`.
    pub date: String,
    pub dollars: f64,
}

/// Fecha o aviso da semana de uma conta; ele só volta na semana seguinte.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DismissLimitAlert {
    /// A pasta de configuração da conta, como vem em `limits`.
    pub account: String,
}

/// Liga ou desliga o aviso da semana, para todas as contas.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LimitAlerts {
    pub on: bool,
}

/// Todas as contas vistas, em ordem de nome.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct LimitsState {
    /// As contas, cada uma com as janelas ou o gasto.
    pub accounts: Vec<AccountLimits>,
    /// O aviso da semana está ligado.
    pub week_alerts: bool,
}

/// O que o gancho manda: o `rate_limits` da linha de status do Claude Code.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct LimitsReport {
    pub account: String,
    #[serde(default)]
    pub five_hour: Option<LimitWindow>,
    #[serde(default)]
    pub seven_day: Option<LimitWindow>,
    /// A pasta da conta, quando ela respondeu sem informar limite nenhum.
    #[serde(default)]
    pub unlimited_dir: Option<String>,
    /// A conta tem assinatura e respondeu, mas o número ainda não veio.
    #[serde(default)]
    pub subscription: bool,
}
