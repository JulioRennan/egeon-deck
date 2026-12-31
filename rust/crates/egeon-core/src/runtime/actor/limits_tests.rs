use std::time::SystemTime;

use serde_json::{Value, json};

use super::super::processes_commands::support::{Rig, request};
use crate::protocol::routes::FeatureRoute;

async fn report(rig: &mut Rig, body: Value) {
    let mut request = request("POST", "/limits", None);
    request.body = body.to_string().into_bytes();
    let answer = rig.call(FeatureRoute::LimitsReport, request).await;
    assert_eq!(answer.status, 200);
}

async fn accounts(rig: &mut Rig) -> Value {
    let answer = rig
        .call(FeatureRoute::Limits, request("GET", "/limits", None))
        .await;
    answer.json["accounts"].clone()
}

#[tokio::test]
async fn conta_sem_limite_mostra_o_gasto_ate_passar_a_ter() {
    let mut rig = Rig::new();
    let dir = rig.dir.path().join(".claude-chave");
    std::fs::create_dir_all(dir.join("projects/p")).unwrap();
    let now = jiff::Timestamp::now();
    let line = format!(
        r#"{{"type":"assistant","timestamp":"{now}","message":{{"id":"a","model":"claude-opus-5-5","usage":{{"output_tokens":100000}}}}}}"#
    );
    std::fs::write(dir.join("projects/p/s.jsonl"), line + "\n").unwrap();

    report(
        &mut rig,
        json!({"account": ".claude-chave", "unlimited_dir": dir}),
    )
    .await;
    assert_eq!(accounts(&mut rig).await, json!([]), "ainda não leu");
    rig.actor.read_spend(SystemTime::now());
    rig.pump_until(|actor| !actor.accounts.reading).await;
    let seen = accounts(&mut rig).await;
    assert_eq!(seen[0]["account"], ".claude-chave");
    assert_eq!(seen[0]["spend"]["today"], 2.0);
    assert_eq!(seen[0]["spend"]["days"].as_array().unwrap().len(), 7);

    let window = json!({"used_percentage": 5.0, "resets_at": 4_000_000_000_u64});
    report(
        &mut rig,
        json!({"account": ".claude-chave", "five_hour": window}),
    )
    .await;
    let seen = accounts(&mut rig).await;
    assert_eq!(seen.as_array().unwrap().len(), 1);
    assert_eq!(seen[0]["spend"], Value::Null);
}

#[tokio::test]
async fn assinatura_lida_como_sem_limite_passa_a_esperar_o_numero() {
    let mut rig = Rig::new();
    let dir = rig.dir.path().join(".claude-pessoal");
    std::fs::create_dir_all(dir.join("projects")).unwrap();
    let wrong = json!({"account": ".claude-pessoal", "unlimited_dir": dir});
    report(&mut rig, wrong).await;
    rig.actor.read_spend(SystemTime::now());
    rig.pump_until(|actor| !actor.accounts.reading).await;

    let logged = json!({"account": ".claude-pessoal", "subscription": true});
    report(&mut rig, logged.clone()).await;
    let seen = accounts(&mut rig).await;
    assert_eq!(seen.as_array().unwrap().len(), 1);
    assert_eq!(seen[0]["waiting"], true);
    assert_eq!(seen[0]["spend"], Value::Null);

    let window = json!({"used_percentage": 3.0, "resets_at": 4_000_000_000_u64});
    let number = json!({"account": ".claude-pessoal", "five_hour": window});
    report(&mut rig, number).await;
    report(&mut rig, logged).await;
    let seen = accounts(&mut rig).await;
    assert_eq!(seen[0]["five_hour"]["used_percentage"], 3.0);
    assert_eq!(seen[0]["waiting"], Value::Null);
}
