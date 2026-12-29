enum DictationPhase {
  /// O microfone está abrindo: o que se disser agora se perde.
  opening,
  recording,

  /// Parou, e o fim da fala ainda está sendo transcrito.
  finishing,
  done,
  failed;

  static DictationPhase parse(Object? raw) => values.firstWhere(
    (phase) => phase.name == raw,
    orElse: () => DictationPhase.failed,
  );
}

/// Um ditado: a fala que vira texto no campo de quem pediu.
class DictationText {
  const DictationText({
    required this.key,
    required this.phase,
    this.text = '',
    this.notice,
  });

  /// De quem pediu.
  final String key;
  final DictationPhase phase;

  /// Tudo o que se entendeu até agora; só cresce.
  final String text;

  /// O que atrapalha, no texto do core.
  final String? notice;

  factory DictationText.fromMap(Map<String, Object?> map) => DictationText(
    key: map['key']! as String,
    phase: DictationPhase.parse(map['phase']),
    text: map['text'] as String? ?? '',
    notice: map['notice'] as String?,
  );

  Map<String, Object?> toMap() => {
    'key': key,
    'phase': phase.name,
    'text': text,
    'notice': notice,
  };
}

/// O ditado do app: se há, e o que está em curso (ou o último).
class DictationStatus {
  const DictationStatus({required this.available, this.current});

  final bool available;
  final DictationText? current;

  factory DictationStatus.fromMap(Map<String, Object?> map) => DictationStatus(
    available: map['available'] as bool? ?? false,
    current: switch (map['current']) {
      final Map<String, Object?> current => DictationText.fromMap(current),
      _ => null,
    },
  );

  Map<String, Object?> toMap() => {
    'available': available,
    'current': current?.toMap(),
  };
}
