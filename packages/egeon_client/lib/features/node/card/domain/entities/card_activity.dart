/// O glifo do cabeçalho: a animação é da UI, o que mostrar é do core.
enum ActivityGlyph {
  spinner,
  hourglass,
  dot,
  retry,
  cross;

  static ActivityGlyph? parse(Object? raw) {
    for (final glyph in values) {
      if (glyph.name == raw) return glyph;
    }
    return null;
  }
}

/// O tom do estado. Ausente, o título fica com o acento do tipo e o texto com
/// o cinza de sempre.
enum ActivityTone {
  green,
  orange,
  red;

  static ActivityTone? parse(Object? raw) {
    for (final tone in values) {
      if (tone.name == raw) return tone;
    }
    return null;
  }
}

/// O que o agente está fazendo, como o core diz — o cabeçalho vem pronto. A
/// borda acende por [needsAttention]; a regra de quando acender é do core, não
/// se repete aqui.
class CardActivity {
  const CardActivity({
    this.state = '',
    this.needsAttention = false,
    this.label,
    this.glyph,
    this.tone,
    this.pending = 0,
    this.waitingOn = const [],
    this.talkingTo = const [],
    this.error,
    this.attempt,
  });

  static const none = CardActivity();

  final String state;
  final bool needsAttention;

  /// "trabalhando", "precisa de você", "tentando de novo às 14:05 (2ª vez)"…
  final String? label;
  final ActivityGlyph? glyph;
  final ActivityTone? tone;

  /// Prompts na fila do agente: o "N na fila".
  final int pending;

  /// Em `awaiting`: os vizinhos que ainda não responderam. Lista no fio — lida
  /// como texto, derrubava a bancada inteira e o canvas ficava vazio.
  final List<String> waitingOn;

  /// Os endereços a quem este agente falou e que ainda não responderam, com
  /// ele trabalhando ou parado.
  final List<String> talkingTo;
  final String? error;
  final int? attempt;

  factory CardActivity.fromMap(Map<String, Object?>? map) => map == null
      ? none
      : CardActivity(
          state: map['state'] as String? ?? '',
          needsAttention: map['needs_attention'] as bool? ?? false,
          label: map['label'] as String?,
          glyph: ActivityGlyph.parse(map['glyph']),
          tone: ActivityTone.parse(map['tone']),
          pending: (map['pending'] as num?)?.toInt() ?? 0,
          waitingOn: [
            for (final peer in map['waiting_on'] as List<Object?>? ?? const [])
              ?peer as String?,
          ],
          talkingTo: [
            for (final peer in map['talking_to'] as List<Object?>? ?? const [])
              ?peer as String?,
          ],
          error: map['error'] as String?,
          attempt: (map['attempt'] as num?)?.toInt(),
        );

  /// O que a etiqueta de estado não diz, ao lado dela: por quem espera, a hora
  /// da nova tentativa, o erro, quantos prompts na fila. Vazio quando o core não
  /// sabe mais que o estado.
  String get detail => [
    ?switch (state) {
      'starting' => label,
      'awaiting' when waitingOn.isNotEmpty =>
        'esperando ${waitingOn.join(', ')}',
      'retrying' => label?.replaceFirst('tentando de novo ', ''),
      'failed' => error,
      _ => null,
    },
    if (pending > 0) '$pending na fila',
  ].join(' · ');
}
