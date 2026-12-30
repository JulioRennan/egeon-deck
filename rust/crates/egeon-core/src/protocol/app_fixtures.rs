//! Exemplos do tópico `app` (decisão 34) que vão para as fixtures do `/ui`.

use super::app::*;
use super::dictation::*;
use super::message::{Command, CommandKind, Event, EventBody, Reply, Topic};
use super::node::NodeTarget;
use super::voice_mode::*;
use super::voice_words::*;
use crate::commons::ids::{NodeId, WorkbenchId};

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
    vec![("assistant_settings", Reply::with(405, &view))]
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
                workbench: WorkbenchId::new("1a2b3c4d").unwrap(),
                node: NodeId::new("claude").unwrap(),
                bench: "nexus".into(),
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
    ]
}
