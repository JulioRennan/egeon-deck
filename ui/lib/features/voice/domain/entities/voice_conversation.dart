/// De quem é a vez na conversa, como o core diz.
enum VoicePhase {
  loading,
  listening,
  hearing,
  thinking,
  speaking,
  failed;

  static VoicePhase parse(Object? raw) => values.firstWhere(
    (phase) => phase.name == raw,
    orElse: () => VoicePhase.loading,
  );
}

class VoiceOption {
  const VoiceOption({required this.value, required this.label});

  final String value;
  final String label;

  factory VoiceOption.fromMap(Map<String, Object?> map) => VoiceOption(
    value: map['value']! as String,
    label: map['label']! as String,
  );

  Map<String, Object?> toMap() => {'value': value, 'label': label};
}

/// Com quem se fala.
sealed class VoiceWith {
  const VoiceWith();

  /// Quem é, para onde a conversa não está à vista.
  String get label;
}

final class VoiceWithAgent extends VoiceWith {
  const VoiceWithAgent({
    required this.workbenchId,
    required this.nodeId,
    required this.bench,
  });

  final String workbenchId;
  final String nodeId;

  /// O nome da bancada.
  final String bench;

  @override
  String get label => '$nodeId · $bench';
}

final class VoiceWithDuo extends VoiceWith {
  const VoiceWithDuo({required this.id, required this.name});

  final String id;
  final String name;

  @override
  String get label => name;
}

/// O modo voz aberto: a conversa falada com um agente ou com o Duo. Uma só
/// para o app.
class VoiceConversation {
  const VoiceConversation({
    required this.partner,
    required this.phase,
    required this.voice,
    this.options = const [],
    this.muted = false,
    this.heard,
    this.reply,
    this.notice,
  });

  final VoiceWith partner;
  final VoicePhase phase;
  final String voice;
  final List<VoiceOption> options;
  final bool muted;

  /// O que você disse por último, como foi entendido.
  final String? heard;
  final String? reply;

  /// O que atrapalha a conversa, no texto do core.
  final String? notice;

  factory VoiceConversation.fromMap(Map<String, Object?> map) =>
      VoiceConversation(
        partner: switch (map['duo']) {
          final Map<String, Object?> duo => VoiceWithDuo(
            id: duo['id']! as String,
            name: duo['name']! as String,
          ),
          _ => VoiceWithAgent(
            workbenchId: map['workbench']! as String,
            nodeId: map['node']! as String,
            bench: map['bench'] as String? ?? '',
          ),
        },
        phase: VoicePhase.parse(map['phase']),
        voice: map['voice'] as String? ?? '',
        options: [
          for (final o in (map['options'] as List<Object?>? ?? const []))
            VoiceOption.fromMap(o! as Map<String, Object?>),
        ],
        muted: map['muted'] as bool? ?? false,
        heard: map['heard'] as String?,
        reply: map['reply'] as String?,
        notice: map['notice'] as String?,
      );

  Map<String, Object?> toMap() => {
    ...switch (partner) {
      VoiceWithAgent(:final workbenchId, :final nodeId, :final bench) => {
        'workbench': workbenchId,
        'node': nodeId,
        'bench': bench,
      },
      VoiceWithDuo(:final id, :final name) => {
        'duo': {'id': id, 'name': name},
      },
    },
    'phase': phase.name,
    'voice': voice,
    'options': [for (final o in options) o.toMap()],
    'muted': muted,
    'heard': heard,
    'reply': reply,
    'notice': notice,
  };
}
