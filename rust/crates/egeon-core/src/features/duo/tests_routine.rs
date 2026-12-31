use jiff::civil::date;
use jiff::tz::TimeZone;

use super::error::DuoError;
use super::model::{DuoId, Profile};
use super::routine::{
    OnFind, RETRY_MS, RUN_LIMIT_MS, Routine, RoutineEffect, RoutineForm, RunResult, Source,
    TimeOfDay, When,
};
use super::store::DuoStore;

fn zone() -> TimeZone {
    TimeZone::fixed(jiff::tz::offset(-3))
}

/// Terça, 29 de dezembro de 2026, mais `days`.
fn at(days: i8, hour: i8, minute: i8) -> u64 {
    let day = date(2026, 12, 29).day() + days;
    let (month, year, day) = if day > 31 {
        (1, 2027, day - 31)
    } else {
        (12, 2026, day)
    };
    let moment = date(year, month, day)
        .at(hour, minute, 0, 0)
        .to_zoned(zone())
        .unwrap();
    u64::try_from(moment.timestamp().as_millisecond()).unwrap()
}

fn time(raw: &str) -> TimeOfDay {
    TimeOfDay::try_from(raw.to_owned()).unwrap()
}

fn form(when: When) -> RoutineForm {
    RoutineForm {
        name: "R".into(),
        request: "olha".into(),
        when,
        looks_at: vec![Source::Workbenches],
        on_find: OnFind::Tell,
        always_tell: false,
    }
}

fn routine(when: When, now: u64) -> Routine {
    Routine::new("r", form(when), now, &zone()).unwrap()
}

fn daily(now: u64) -> Routine {
    routine(When::Daily { at: time("08:00") }, now)
}

fn runs(routine: &mut Routine, now: u64) -> bool {
    let effects = routine.tick(now, &zone(), false).unwrap();
    effects.contains(&RoutineEffect::Run {
        routine: "r".into(),
    })
}

#[test]
fn next_time_follows_the_calendar() {
    let next = |when: When, now| when.next_after(now, &zone()).unwrap();
    let eight = time("08:00");
    let daily = When::Daily { at: eight };
    assert_eq!(next(daily, at(0, 7, 0)), at(0, 8, 0));
    assert_eq!(next(daily, at(0, 8, 0)), at(1, 8, 0));
    // Sexta, dia 1º: a próxima é segunda.
    assert_eq!(next(When::Weekdays { at: eight }, at(3, 9, 0)), at(6, 8, 0));
    assert_eq!(next(When::Mondays { at: eight }, at(0, 9, 0)), at(6, 8, 0));
    assert_eq!(next(When::Mondays { at: eight }, at(6, 9, 0)), at(13, 8, 0));
    assert_eq!(next(When::Every { minutes: 30 }, at(0, 9, 0)), at(0, 9, 30));
}

#[test]
fn the_hour_is_local_even_when_the_clock_changes() {
    // Nova York adianta o relógio em 14 de março de 2027.
    let zone = TimeZone::get("America/New_York").unwrap();
    let day = |d| {
        date(2027, 3, d)
            .at(8, 0, 0, 0)
            .to_zoned(zone.clone())
            .unwrap()
    };
    let ms = |d| u64::try_from(day(d).timestamp().as_millisecond()).unwrap();
    let daily = When::Daily { at: time("08:00") };
    assert_eq!(daily.next_after(ms(13), &zone).unwrap(), ms(14));
    assert_eq!(ms(14) - ms(13), 23 * 60 * 60 * 1000);
}

#[test]
fn runs_once_at_the_hour() {
    let mut r = daily(at(0, 7, 0));
    assert!(!runs(&mut r, at(0, 7, 59)));
    assert!(runs(&mut r, at(0, 8, 0)));
    assert_eq!(r.next_at, at(1, 8, 0));
    assert!(!runs(&mut r, at(0, 8, 1)));
    assert_eq!(r.finish(RunResult::Quiet, at(0, 8, 2)), None);
    assert!(runs(&mut r, at(1, 8, 0)));
}

#[test]
fn d27_never_two_runs_of_the_same_routine() {
    let mut r = routine(When::Every { minutes: 5 }, at(0, 7, 0));
    assert!(runs(&mut r, at(0, 7, 5)));
    assert!(!runs(&mut r, at(0, 7, 10)));
    assert_eq!(r.history.last().map(|h| h.result), Some(RunResult::Skipped));
}

#[test]
fn d28_a_missed_hour_runs_once_and_only_on_the_same_day() {
    let mut same_day = daily(at(0, 7, 0));
    assert!(runs(&mut same_day, at(0, 15, 0)));

    let mut next_day = daily(at(0, 7, 0));
    assert!(!runs(&mut next_day, at(1, 7, 0)));
    assert_eq!(next_day.next_at, at(1, 8, 0));

    let mut repeating = routine(When::Every { minutes: 30 }, at(0, 7, 0));
    assert!(runs(&mut repeating, at(2, 7, 0)));
    assert_eq!(repeating.next_at, at(2, 7, 30));

    let mut midnight = routine(When::Daily { at: time("23:59") }, at(0, 7, 0));
    assert!(runs(&mut midnight, at(1, 0, 1)));
}

#[test]
fn d29_three_failures_pause_only_that_routine() {
    let mut r = daily(at(0, 7, 0));
    let mut now = at(0, 8, 0);
    for failure in 1..=3 {
        assert!(runs(&mut r, now), "{failure}");
        let effect = r.finish(RunResult::Failed, now);
        assert_eq!(effect.is_some(), failure == 3);
        assert!(!runs(&mut r, now + 1));
        now += RETRY_MS;
    }
    assert!(!runs(&mut r, at(1, 8, 0)));
    r.resume(at(1, 9, 0), &zone()).unwrap();
    assert!(runs(&mut r, at(2, 8, 0)));
}

#[test]
fn d1_a_run_that_hangs_is_stopped_and_retried() {
    let mut r = daily(at(0, 7, 0));
    let start = at(0, 8, 0);
    assert!(runs(&mut r, start));
    let effects = r.tick(start + RUN_LIMIT_MS, &zone(), false).unwrap();
    assert_eq!(
        effects,
        vec![RoutineEffect::Stop {
            routine: "r".into()
        }]
    );
    assert!(runs(&mut r, start + RUN_LIMIT_MS + RETRY_MS));
}

#[test]
fn closing_the_app_mid_run_counts_as_a_failure() {
    let mut r = daily(at(0, 7, 0));
    assert_eq!(r.interrupted(at(0, 7, 30)), None);
    assert_eq!(r.failures, 0);
    assert!(runs(&mut r, at(0, 8, 0)));
    r.interrupted(at(0, 9, 0));
    assert_eq!(r.failures, 1);
    assert!(runs(&mut r, at(0, 9, 5)));
}

#[test]
fn an_impossible_time_is_refused() {
    for raw in ["25:00", "8", "", "08:60", "a:b"] {
        assert!(TimeOfDay::try_from(raw.to_owned()).is_err(), "{raw:?}");
    }
    let zero = When::Every { minutes: 0 }.next_after(0, &zone());
    assert!(matches!(zero, Err(DuoError::BadTime(_))));
    assert_eq!(serde_json::to_string(&time("8:05")).unwrap(), "\"08:05\"");
}

#[test]
fn d12_and_d30_opens_a_task_only_when_you_chose_and_no_stranger_wrote() {
    let mut r = daily(at(0, 7, 0));
    assert_eq!(r.allowed(), OnFind::Tell);
    r.on_find = OnFind::OpenTask;
    r.looks_at = vec![Source::Workbenches];
    assert_eq!(r.allowed(), OnFind::OpenTask);
    r.looks_at.push(Source::IssuesAndPrs);
    assert_eq!(r.allowed(), OnFind::Suggest);
}

#[test]
fn routines_come_back_from_disk_and_a_broken_file_is_reported() {
    let dir = tempfile::tempdir().unwrap();
    let store = DuoStore::new(dir.path());
    let id = DuoId::new("egeon").unwrap();
    let profile: Profile =
        serde_json::from_value(serde_json::json!({ "id": "egeon", "name": "Egeon" })).unwrap();
    store.save_profile(&profile).unwrap();
    let mut r = daily(at(0, 7, 0));
    assert!(runs(&mut r, at(0, 8, 0)));
    store.save_routines(&id, std::slice::from_ref(&r)).unwrap();
    assert_eq!(store.load().book.duos[0].routines, vec![r]);

    let file = dir.path().join("duos/egeon/rotinas.json");
    std::fs::write(&file, "[{").unwrap();
    // Guardado de lado, para a gravação seguinte não passar por cima dele.
    let kept = file.with_extension("json.quebrado");
    assert_eq!(store.load().broken, vec![kept.clone()]);
    assert!(kept.exists() && !file.exists());
}

#[test]
fn d26_parado_por_voce_nada_roda_e_a_hora_segue() {
    let mut r = daily(at(0, 7, 0));
    assert!(r.tick(at(0, 8, 0), &zone(), true).unwrap().is_empty());
    assert_eq!(r.history.last().map(|h| h.result), Some(RunResult::Skipped));
    assert!(runs(&mut r, at(1, 8, 0)));
}

#[test]
fn mudar_so_o_texto_nao_mexe_na_hora() {
    let mut r = daily(at(0, 7, 0));
    let mut other = form(r.when);
    other.request = "olha direito".into();
    r.edit(other, at(0, 7, 30), &zone()).unwrap();
    assert_eq!(
        (r.next_at, r.request.as_str()),
        (at(0, 8, 0), "olha direito")
    );
    let nine = When::Daily { at: time("09:00") };
    r.edit(form(nine), at(0, 7, 30), &zone()).unwrap();
    assert_eq!(r.next_at, at(0, 9, 0));
}

#[test]
fn ficha_incompleta_e_recusada_com_o_que_falta() {
    let every = |minutes| When::Every { minutes };
    let refused = |change: fn(&mut RoutineForm)| {
        let mut form = form(every(30));
        change(&mut form);
        form.checked().unwrap_err()
    };
    assert_eq!(refused(|f| f.request = " ".into()), "diga o que ela faz");
    assert_eq!(
        refused(|f| f.looks_at.clear()),
        "escolha o que ela pode olhar"
    );
    assert!(refused(|f| f.when = When::Every { minutes: 1 }).contains("no mínimo 5"));
    let mut unnamed = form(every(5));
    unnamed.name.clear();
    assert_eq!(unnamed.checked().unwrap().name, "olha");
    assert!(When::spoken("daily", None, None).is_err());
    assert!(When::spoken("hourly", Some("08:00"), None).is_err());
}
