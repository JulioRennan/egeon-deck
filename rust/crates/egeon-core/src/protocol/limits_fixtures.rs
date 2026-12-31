use super::limits::{
    AccountLimits, AccountSpend, DaySpend, DismissLimitAlert, LimitAlerts, LimitWindow, LimitsState,
};
use super::message::{Command, CommandKind, Event, EventBody, Topic};

pub fn commands() -> Vec<(&'static str, Command)> {
    let account = ".claude".to_owned();
    let kind = CommandKind::DismissLimitAlert(DismissLimitAlert { account });
    let alerts = CommandKind::LimitAlerts(LimitAlerts { on: false });
    vec![
        ("dismiss_limit_alert", Command { id: 407, kind }),
        (
            "limit_alerts",
            Command {
                id: 408,
                kind: alerts,
            },
        ),
    ]
}

pub fn events() -> Vec<(&'static str, Event)> {
    let window = |used_percentage, resets_at| {
        Some(LimitWindow {
            used_percentage,
            resets_at,
        })
    };
    vec![(
        "limits",
        Event {
            topic: Topic::Limits,
            body: EventBody::Limits(LimitsState {
                accounts: vec![
                    AccountLimits {
                        account: ".claude".to_owned(),
                        five_hour: window(42.5, 1_798_191_000),
                        seven_day: window(82.0, 1_798_646_400),
                        changed_at: 1_798_180_000,
                        seven_day_alert: true,
                        waiting: false,
                        spend: None,
                    },
                    AccountLimits {
                        account: ".claude-chave".to_owned(),
                        five_hour: None,
                        seven_day: None,
                        changed_at: 1_798_180_000,
                        seven_day_alert: false,
                        waiting: false,
                        spend: Some(AccountSpend {
                            today: 12.4,
                            usual_day: Some(18.0),
                            month: 240.5,
                            days: vec![
                                DaySpend {
                                    date: "2026-12-24".to_owned(),
                                    dollars: 21.7,
                                },
                                DaySpend {
                                    date: "2026-12-25".to_owned(),
                                    dollars: 12.4,
                                },
                            ],
                            unpriced: false,
                        }),
                    },
                ],
                week_alerts: true,
            }),
        },
    )]
}
