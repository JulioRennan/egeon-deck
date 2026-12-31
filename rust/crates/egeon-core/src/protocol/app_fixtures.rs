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
    vec![
        ("assistant_settings", Reply::with(405, &view)),
        ("duo_routine_try", Reply::with(487, &tried)),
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
        config: Some("/Users/eu/.claude-pessoal".into()),
        model: Some("opus".into()),
        effort: Some("high".into()),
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
    };
    let working = DuoTask {
        id: "chat-rapido".into(),
        title: "Chat rápido".into(),
        request: "O chat demora para abrir".into(),
        project: "p1".into(),
        state: DuoTaskState::Checking,
        done: 1,
        total: 2,
        items: vec![
            item("1", "Abre rápido", DuoItemState::Verified, false),
            item("2", "Índice novo", DuoItemState::Claimed, true),
        ],
        workbench: Some("1a2b3c4d".into()),
        branch: Some("duo/chat-rapido".into()),
        base: Some("main".into()),
        delivery: Some(DuoDelivery {
            commit: "9f8e7d6c5b".into(),
            files: 6,
            summary: Some("O chat abre do índice".into()),
            approved: false,
            review: None,
        }),
        question: None,
        notice: None,
        created_at: 1_798_000_000_000,
    };
    let waiting = DuoTask {
        id: "menu-novo".into(),
        title: "Menu novo".into(),
        request: "Refaz o menu".into(),
        state: DuoTaskState::Queued,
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
        ..working.clone()
    };
    Event {
        topic: Topic::Duos,
        body: EventBody::Duos(DuosState {
            duos: vec![DuoView {
                profile: duo_profile("egeon"),
                held: false,
                mood: DuoMood::Checking,
                about: Some("chat-rapido".into()),
                thinking: true,
                waiting: 0,
                queued: 1,
                tasks: vec![working, waiting],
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
                            kind: DuoCardKind::Task,
                            task: Some("chat-rapido".into()),
                            routine: None,
                            suggests: false,
                        }),
                    ),
                    line(
                        1_798_000_009_000,
                        Speaker::Duo,
                        "Chegou a issue 41. Quer que eu abra uma tarefa?",
                        Some(DuoCard {
                            kind: DuoCardKind::Routine,
                            task: None,
                            routine: Some("issues-novas".into()),
                            suggests: true,
                        }),
                    ),
                ],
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
