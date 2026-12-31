//! Exemplos do tópico `app` (decisão 34) que vão para as fixtures do `/ui`.

use super::app::*;
use super::dictation::*;
use super::duo::*;
use super::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use super::node::NodeTarget;
use super::voice_mode::*;
use super::voice_words::*;
use crate::commons::ids::{NodeId, WorkbenchId};
use crate::features::duo::routine::{OnFind, Run, RunResult, Source, TimeOfDay, When};

pub fn commands() -> Vec<(&'static str, Command)> {
    let c = |id, kind| Command { id, kind };
    vec![
        (
            "subscribe_app",
            c(400, CommandKind::Subscribe { topic: Topic::App }),
        ),
        (
            "subscribe_dictation",
            c(
                470,
                CommandKind::Subscribe {
                    topic: Topic::Dictation,
                },
            ),
        ),
        (
            "dictation_start",
            c(471, CommandKind::DictationStart(dictation_key())),
        ),
        (
            "dictation_finish",
            c(472, CommandKind::DictationFinish(dictation_key())),
        ),
        (
            "dictation_cancel",
            c(473, CommandKind::DictationCancel(dictation_key())),
        ),
        (
            "subscribe_voice_words",
            c(
                474,
                CommandKind::Subscribe {
                    topic: Topic::VoiceWords,
                },
            ),
        ),
        (
            "set_voice_words",
            c(
                475,
                CommandKind::SetVoiceWords(VoiceWords {
                    words: vec![voice_word()],
                }),
            ),
        ),
        (
            "subscribe_duos",
            c(478, CommandKind::Subscribe { topic: Topic::Duos }),
        ),
        (
            "duo_create",
            c(
                479,
                CommandKind::DuoCreate(DuoForm {
                    profile: duo_profile(""),
                }),
            ),
        ),
        (
            "duo_set",
            c(
                480,
                CommandKind::DuoSet(DuoForm {
                    profile: duo_profile("egeon"),
                }),
            ),
        ),
        (
            "duo_say",
            c(
                481,
                CommandKind::DuoSay(DuoSay {
                    images: vec!["/Users/eu/Desktop/print.png".into()],
                    duo: "egeon".into(),
                    text: "O chat demora para abrir".into(),
                }),
            ),
        ),
        (
            "duo_answer",
            c(
                482,
                CommandKind::DuoAnswer(DuoAnswer {
                    duo: "egeon".into(),
                    task: "chat-rapido".into(),
                    text: "Pode apagar".into(),
                }),
            ),
        ),
        (
            "duo_task",
            c(
                483,
                CommandKind::DuoTask(DuoTaskMove {
                    duo: "egeon".into(),
                    task: "chat-rapido".into(),
                    action: DuoMove::Merge,
                }),
            ),
        ),
        (
            "duo_forget",
            c(
                484,
                CommandKind::DuoForget(DuoForget {
                    duo: "egeon".into(),
                    fact: 1,
                    back: true,
                }),
            ),
        ),
        (
            "duo_routine_save",
            c(
                486,
                CommandKind::DuoRoutineSave(DuoRoutineSave {
                    duo: "egeon".into(),
                    routine: None,
                    form: routine_form(),
                }),
            ),
        ),
        (
            "duo_routine_try",
            c(
                487,
                CommandKind::DuoRoutineTry(DuoRoutineSave {
                    duo: "egeon".into(),
                    routine: Some("issues-novas".into()),
                    form: DuoRoutineForm {
                        when: When::Every { minutes: 60 },
                        ..routine_form()
                    },
                }),
            ),
        ),
        (
            "duo_routine",
            c(
                488,
                CommandKind::DuoRoutine(DuoRoutineMove {
                    duo: "egeon".into(),
                    routine: "issues-novas".into(),
                    action: DuoRoutineAction::Pause,
                }),
            ),
        ),
        (
            "duo_adopt",
            c(
                489,
                CommandKind::DuoAdopt(DuoAdopt {
                    duo: "egeon".into(),
                    workbench: "1a2b3c4d".into(),
                }),
            ),
        ),
        (
            "duo_show",
            c(
                490,
                CommandKind::DuoShow(DuoShow {
                    duo: "egeon".into(),
                    task: Some("chat-rapido".into()),
                }),
            ),
        ),
        (
            "duo_check",
            c(
                491,
                CommandKind::DuoCheck(DuoCheckMark {
                    duo: "egeon".into(),
                    task: "chat-rapido".into(),
                    check: 0,
                    seen: true,
                }),
            ),
        ),
        (
            "duo_history",
            c(
                492,
                CommandKind::DuoHistory(DuoHistoryOf {
                    duo: "egeon".into(),
                    task: "chat-rapido".into(),
                }),
            ),
        ),
        (
            "duo_remove",
            c(
                485,
                CommandKind::DuoRemove(DuoRef {
                    duo: "egeon".into(),
                }),
            ),
        ),
        (
            "voice_words_agents",
            c(
                477,
                CommandKind::VoiceWordsAgents(VoiceWordsAgents { on: true }),
            ),
        ),
        (
            "try_voice_word",
            c(
                476,
                CommandKind::TryVoiceWord(TryVoiceWord {
                    spoken: "quéche".into(),
                    voice: "male".into(),
                }),
            ),
        ),
        (
            "subscribe_voice_mode",
            c(
                460,
                CommandKind::Subscribe {
                    topic: Topic::VoiceMode,
                },
            ),
        ),
        (
            "voice_mode_start",
            c(
                461,
                CommandKind::VoiceModeStart(NodeTarget {
                    workbench: WorkbenchId::new("1a2b3c4d").unwrap(),
                    node: NodeId::new("claude").unwrap(),
                }),
            ),
        ),
        (
            "voice_mode_duo",
            c(
                466,
                CommandKind::VoiceModeDuo(DuoRef {
                    duo: "egeon".into(),
                }),
            ),
        ),
        ("voice_mode_stop", c(462, CommandKind::VoiceModeStop)),
        (
            "voice_mode_interrupt",
            c(463, CommandKind::VoiceModeInterrupt),
        ),
        (
            "voice_mode_mute",
            c(464, CommandKind::VoiceModeMute(VoiceMute { on: true })),
        ),
        (
            "voice_mode_voice",
            c(
                465,
                CommandKind::VoiceModeVoice(VoiceChoice {
                    voice: "male".into(),
                }),
            ),
        ),
        ("update_menu", c(401, CommandKind::UpdateMenu)),
        (
            "update_answer",
            c(
                402,
                CommandKind::UpdateAnswer(UpdateAnswer {
                    version: "1.7.0".into(),
                    accept: true,
                    auto: false,
                }),
            ),
        ),
        (
            "update_auto",
            c(403, CommandKind::UpdateAuto(UpdateAuto { on: true })),
        ),
        (
            "reaper_enabled",
            c(404, CommandKind::ReaperEnabled(ReaperEnabled { on: false })),
        ),
        ("assistant_settings", c(405, CommandKind::AssistantSettings)),
        (
            "set_assistant",
            c(
                406,
                CommandKind::SetAssistant(SetAssistant {
                    agent: "claude".into(),
                    config: Some("/Users/ana/.claude-pessoal".into()),
                    model: Some("haiku".into()),
                }),
            ),
        ),
        (
            "open_url",
            c(
                450,
                CommandKind::OpenUrl(OpenUrl {
                    url: "https://example.com/docs".into(),
                }),
            ),
        ),
    ]
}

pub fn replies() -> Vec<(&'static str, Reply)> {
    let view = AssistantView {
        agent: Some("claude".into()),
        config: Some("/Users/ana/.claude-pessoal".into()),
        model: Some("haiku".into()),
        clis: vec![
            AssistantCli {
                agent: "claude".into(),
                name: "Claude Code".into(),
                configs: vec![AssistantConfig {
                    path: "/Users/ana/.claude-pessoal".into(),
                    label: "~/.claude-pessoal".into(),
                }],
                models: vec!["opus".into(), "haiku".into()],
                light_model: Some("haiku".into()),
            },
            AssistantCli {
                agent: "opencode".into(),
                name: "OpenCode".into(),
                configs: vec![],
                models: vec![],
                light_model: None,
            },
        ],
    };
    let tried = DuoRoutineTried {
        found: true,
        text: "Chegou a issue 41, sobre a rolagem no Linux.".into(),
    };
    let history = DuoHistory {
        entries: vec![
            DuoHappened {
                at: 1_798_000_000_000,
                text: "Você pediu".into(),
            },
            DuoHappened {
                at: 1_798_000_100_000,
                text: "Entrou na main".into(),
            },
        ],
    };
    vec![
        ("assistant_settings", Reply::with(405, &view)),
        ("duo_routine_try", Reply::with(487, &tried)),
        ("duo_history", Reply::with(492, &history)),
    ]
}

fn routine_form() -> DuoRoutineForm {
    DuoRoutineForm {
        name: "Issues novas".into(),
        request: "Vê se chegou issue nova".into(),
        when: When::Weekdays {
            at: TimeOfDay::try_from("08:00".to_owned()).unwrap_or_default(),
        },
        looks_at: vec![Source::IssuesAndPrs],
        on_find: OnFind::Suggest,
        always_tell: false,
    }
}

fn state(update: UpdateView, enabled: bool) -> Event {
    Event {
        topic: Topic::App,
        body: EventBody::App(AppState {
            update,
            reaper: ReaperView { enabled },
        }),
    }
}

fn effect(effect: AppEffect) -> Event {
    Event {
        topic: Topic::App,
        body: EventBody::AppEffect(effect),
    }
}

fn dictation_key() -> DictationKey {
    DictationKey { key: "c1".into() }
}

fn voice_word() -> VoiceWord {
    VoiceWord {
        word: "cache".into(),
        spoken: "quéche".into(),
    }
}

fn duo_profile(id: &str) -> DuoProfile {
    DuoProfile {
        id: id.into(),
        name: "Egeon".into(),
        face: "dragao".into(),
        projects: vec!["p1".into()],
        workspaces: Some(vec!["w1".into()]),
        config: Some("/Users/eu/.claude-pessoal".into()),
        model: Some("opus".into()),
        effort: Some("high".into()),
        limit: 3,
        routine_model: Some("haiku".into()),
        maestro_model: None,
        tone: DuoTone::Warm,
    }
}

fn duos() -> Event {
    let item = |id: &str, text: &str, state: DuoItemState, technical: bool| DuoItem {
        id: id.into(),
        text: text.into(),
        state,
        technical,
        note: (state == DuoItemState::Verified).then(|| "abriu em 80 ms".into()),
    };
    let line = |at: u64, by: Speaker, text: &str, card: Option<DuoCard>| DuoLine {
        at,
        by,
        text: text.into(),
        card,
        images: vec![],
    };
    let card = |kind: DuoCardKind| DuoCard {
        kind,
        task: None,
        routine: None,
        suggests: false,
        errand: None,
        benches: vec![],
        name: None,
        fact: None,
        text: None,
    };
    let working = DuoTask {
        id: "chat-rapido".into(),
        title: "Chat rápido".into(),
        request: "O chat demora para abrir".into(),
        project: "p1".into(),
        state: DuoTaskState::Checking,
        waits: None,
        pause: None,
        updating: false,
        done: 1,
        total: 2,
        items: vec![
            item("1", "Abre rápido", DuoItemState::Verified, false),
            item("2", "Índice novo", DuoItemState::Claimed, true),
        ],
        workbench: Some("1a2b3c4d".into()),
        branch: Some("duo/chat-rapido".into()),
        base: Some("main".into()),
        link: None,
        in_place: false,
        apart: false,
        stays: false,
        delivery: Some(DuoDelivery {
            commit: "9f8e7d6c5b".into(),
            files: 6,
            summary: Some("O chat abre do índice".into()),
            approved: false,
            review: None,
        }),
        result: Some(DuoResult {
            tab: "http://localhost:5173/chat".into(),
            web: true,
        }),
        checks: vec![],
        kept: None,
        question: None,
        notice: None,
        created_at: 1_798_000_000_000,
        closed_at: None,
    };
    let waiting = DuoTask {
        id: "menu-novo".into(),
        title: "Menu novo".into(),
        request: "Refaz o menu".into(),
        state: DuoTaskState::Queued,
        waits: Some(DuoWait {
            why: DuoWaitReason::After,
            tasks: vec!["chat-rapido".into()],
        }),
        done: 0,
        total: 1,
        items: vec![item(
            "1",
            "Mostra os projetos",
            DuoItemState::Pending,
            false,
        )],
        workbench: None,
        branch: None,
        base: None,
        delivery: None,
        result: None,
        ..working.clone()
    };
    let landing = DuoTask {
        id: "busca".into(),
        title: "Busca".into(),
        request: "A busca não acha nada".into(),
        state: DuoTaskState::Landing,
        done: 1,
        total: 1,
        items: vec![item("1", "Acha pelo nome", DuoItemState::Waived, false)],
        workbench: Some("2b3c4d5e".into()),
        branch: Some("duo/busca".into()),
        link: Some("https://github.com/exemplo/app/pull/7".into()),
        ..working.clone()
    };
    let standby = DuoTask {
        id: "site".into(),
        title: "Site".into(),
        request: String::new(),
        state: DuoTaskState::Standby,
        done: 0,
        total: 0,
        items: vec![],
        workbench: Some("3c4d5e6f".into()),
        in_place: true,
        stays: true,
        delivery: None,
        result: None,
        ..working.clone()
    };
    let ready = DuoTask {
        id: "contato".into(),
        title: "Contato".into(),
        request: "Quero uma página de contato".into(),
        state: DuoTaskState::Ready,
        done: 1,
        total: 1,
        items: vec![item("1", "Envia a mensagem", DuoItemState::Verified, false)],
        workbench: Some("4d5e6f70".into()),
        branch: Some("duo/contato".into()),
        checks: vec![DuoCheck {
            text: "Abra Contato e envie sem nome: ele pede o nome".into(),
            seen: true,
        }],
        ..working.clone()
    };
    let paused = DuoTask {
        id: "avisos".into(),
        title: "Avisos".into(),
        request: "Quero avisos por e-mail".into(),
        state: DuoTaskState::Working,
        pause: Some(DuoPause::Deciding),
        done: 0,
        total: 1,
        items: vec![item("1", "Manda o e-mail", DuoItemState::Pending, false)],
        delivery: None,
        result: None,
        workbench: Some("5e6f7081".into()),
        branch: Some("duo/avisos".into()),
        ..working.clone()
    };
    let merged = DuoTask {
        id: "rodape".into(),
        title: "Rodapé".into(),
        request: "Arruma o rodapé".into(),
        state: DuoTaskState::Merged,
        result: None,
        kept: Some("1 arquivo dela não está na main: notas.txt".into()),
        closed_at: Some(1_798_000_100_000),
        ..landing.clone()
    };
    let done = DuoTask {
        id: "plano-do-site".into(),
        title: "Plano do site".into(),
        request: "Quero um plano do site novo".into(),
        state: DuoTaskState::Done,
        apart: true,
        done: 1,
        total: 1,
        items: vec![item(
            "1",
            "Diz por onde começar",
            DuoItemState::Verified,
            false,
        )],
        workbench: Some("6f708192".into()),
        branch: Some("duo/plano-do-site".into()),
        result: Some(DuoResult {
            tab: "preview:docs/plano.md".into(),
            web: false,
        }),
        closed_at: Some(1_798_000_200_000),
        ..working.clone()
    };
    Event {
        topic: Topic::Duos,
        body: EventBody::Duos(DuosState {
            benches: {
                let drawn = super::org_fixtures::template_view();
                vec![DuoBench {
                    workbench: "1a2b3c4d".into(),
                    cards: drawn.cards,
                    links: drawn.links,
                    working: vec!["claude".into()],
                    asking: vec![],
                }]
            },
            duos: vec![DuoView {
                profile: duo_profile("egeon"),
                held: false,
                mood: DuoMood::Checking,
                about: Some("chat-rapido".into()),
                thinking: true,
                waiting: 0,
                queued: 1,
                tasks: vec![
                    working, waiting, landing, standby, ready, merged, paused, done,
                ],
                lines: vec![
                    line(
                        1_798_000_000_000,
                        Speaker::You,
                        "O chat demora para abrir",
                        None,
                    ),
                    line(
                        1_798_000_004_000,
                        Speaker::Duo,
                        "Vou abrir uma tarefa.",
                        Some(DuoCard {
                            task: Some("chat-rapido".into()),
                            ..card(DuoCardKind::Task)
                        }),
                    ),
                    line(
                        1_798_000_009_000,
                        Speaker::Duo,
                        "Chegou a issue 41. Quer que eu abra uma tarefa?",
                        Some(DuoCard {
                            routine: Some("issues-novas".into()),
                            suggests: true,
                            ..card(DuoCardKind::Routine)
                        }),
                    ),
                    line(
                        1_798_000_010_000,
                        Speaker::Duo,
                        "Perguntei a ele.",
                        Some(DuoCard {
                            errand: Some(1),
                            ..card(DuoCardKind::Errand)
                        }),
                    ),
                    line(
                        1_798_000_011_000,
                        Speaker::Duo,
                        "Estas são as de lá.",
                        Some(DuoCard {
                            benches: vec!["1a2b3c4d".into(), "3c4d5e6f".into()],
                            ..card(DuoCardKind::Benches)
                        }),
                    ),
                    line(
                        1_798_000_012_000,
                        Speaker::Duo,
                        "Quem apaga é você.",
                        Some(DuoCard {
                            benches: vec!["3c4d5e6f".into()],
                            name: Some("Site".into()),
                            ..card(DuoCardKind::Remove)
                        }),
                    ),
                    line(
                        1_798_000_013_000,
                        Speaker::Duo,
                        "Pode deixar.",
                        Some(DuoCard {
                            fact: Some(1),
                            text: Some("Comentar em issue sem perguntar".into()),
                            ..card(DuoCardKind::Memory)
                        }),
                    ),
                    line(
                        1_798_000_100_000,
                        Speaker::Duo,
                        "A bancada de \"Rodapé\" ficou.",
                        Some(DuoCard {
                            task: Some("rodape".into()),
                            ..card(DuoCardKind::Kept)
                        }),
                    ),
                ],
                showing: Some(DuoShowing {
                    task: "contato".into(),
                    state: DuoShowState::Failed,
                    why: Some("nada respondeu em http://localhost:5173/chat".into()),
                }),
                errands: vec![DuoErrand {
                    id: 1,
                    at: 1_798_000_010_000,
                    workbench: "3c4d5e6f".into(),
                    bench: "Site".into(),
                    node: "claude".into(),
                    text: "Em que pé está o menu?".into(),
                    state: ErrandState::Back,
                    back: Some("Falta só o rodapé.".into()),
                }],
                routines: vec![DuoRoutine {
                    id: "issues-novas".into(),
                    form: routine_form(),
                    next_at: 1_798_100_000_000,
                    paused: false,
                    running: false,
                    last: Some("Chegou a issue 41.".into()),
                    history: vec![
                        Run {
                            at: 1_797_900_000_000,
                            result: RunResult::Quiet,
                        },
                        Run {
                            at: 1_798_000_009_000,
                            result: RunResult::Found,
                        },
                    ],
                }],
                memory: vec![DuoFact {
                    number: 1,
                    text: "Escrever em português".into(),
                    at: 1_798_000_000_000,
                }],
            }],
        }),
    }
}

fn voice_words() -> Event {
    let option = |value: &str, label: &str| VoiceOption {
        value: value.into(),
        label: label.into(),
    };
    Event {
        topic: Topic::VoiceWords,
        body: EventBody::VoiceWords {
            voice_words: VoiceWordsState {
                available: true,
                words: vec![voice_word()],
                agents: true,
                options: vec![option("female", "Feminina"), option("male", "Masculina")],
                trying: Some(VoiceTrying {
                    spoken: "quéche".into(),
                    playing: true,
                }),
                notice: None,
            },
        },
    }
}

fn dictation(current: Option<DictationText>) -> Event {
    Event {
        topic: Topic::Dictation,
        body: EventBody::Dictation {
            dictation: DictationState {
                available: true,
                current,
            },
        },
    }
}

fn voice_mode(voice_mode: Option<VoiceMode>) -> Event {
    Event {
        topic: Topic::VoiceMode,
        body: EventBody::VoiceMode { voice_mode },
    }
}

pub fn events() -> Vec<(&'static str, Event)> {
    vec![
        ("voice_words", voice_words()),
        ("duos", duos()),
        ("dictation_parado", dictation(None)),
        (
            "dictation_gravando",
            dictation(Some(DictationText {
                key: "c1".into(),
                phase: DictationPhase::Recording,
                text: "A tela de login precisa de dois campos.".into(),
                notice: None,
            })),
        ),
        ("voice_mode_fechado", voice_mode(None)),
        (
            "voice_mode_falando",
            voice_mode(Some(VoiceMode {
                workbench: Some(WorkbenchId::new("1a2b3c4d").unwrap()),
                node: Some(NodeId::new("claude").unwrap()),
                bench: Some("nexus".into()),
                duo: None,
                phase: VoicePhase::Speaking,
                muted: false,
                voice: "female".into(),
                options: vec![
                    VoiceOption {
                        value: "female".into(),
                        label: "Feminina".into(),
                    },
                    VoiceOption {
                        value: "male".into(),
                        label: "Masculina".into(),
                    },
                ],
                heard: Some("Terminou a revisão?".into()),
                reply: Some("Terminei. Achei dois problemas.".into()),
                notice: None,
            })),
        ),
        (
            "voice_mode_duo_ouvindo",
            voice_mode(Some(VoiceMode {
                workbench: None,
                node: None,
                bench: None,
                duo: Some(VoiceDuo {
                    id: "egeon".into(),
                    name: "Egeon".into(),
                }),
                phase: VoicePhase::Listening,
                muted: false,
                voice: "female".into(),
                options: vec![VoiceOption {
                    value: "female".into(),
                    label: "Feminina".into(),
                }],
                heard: None,
                reply: None,
                notice: None,
            })),
        ),
        (
            "app_idle",
            state(
                UpdateView {
                    phase: UpdatePhase::Idle,
                    version: None,
                    menu: "Procurar atualizações…".into(),
                    menu_enabled: true,
                    auto: false,
                    installed: "1.6.0".into(),
                    staged: false,
                },
                true,
            ),
        ),
        (
            "app_update_ready",
            state(
                UpdateView {
                    phase: UpdatePhase::Ready,
                    version: Some("1.7.0".into()),
                    menu: "Reiniciar para atualizar para a versão 1.7.0".into(),
                    menu_enabled: true,
                    auto: true,
                    installed: "1.6.0".into(),
                    staged: true,
                },
                false,
            ),
        ),
        (
            "app_update_prompt",
            effect(AppEffect::UpdatePrompt {
                version: "1.7.0".into(),
                title: "Versão 1.7.0 do Egeon Deck disponível".into(),
                text: "novidades\n\nReiniciar encerra o que estiver rodando: 2 agentes abertos. \
                       As conversas são retomadas quando o app voltar.\n\nO app não tem \
                       assinatura da Apple. Ao atualizar, ele confere a assinatura própria da \
                       versão baixada e tira dela a quarentena do macOS."
                    .into(),
                auto: false,
                auto_label:
                    "Atualizar automaticamente: baixar sozinho e trocar quando eu fechar o app"
                        .into(),
                accept_label: "Atualizar e reiniciar".into(),
                later_label: "Depois".into(),
            }),
        ),
        (
            "app_update_message",
            effect(AppEffect::UpdateMessage {
                title: "Você está na última versão".into(),
                text: "Egeon Deck 1.6.0.".into(),
            }),
        ),
        ("app_terminate", effect(AppEffect::Terminate)),
        ("app_show_processes", effect(AppEffect::ShowProcesses)),
        ("app_activate", effect(AppEffect::Activate)),
        (
            "app_open_duo",
            effect(AppEffect::OpenDuo {
                duo: "egeon".into(),
            }),
        ),
    ]
}
