import 'voice_conversation.dart';

/// Uma palavra do dicionário de pronúncia: como se escreve e como soa.
class VoiceWord {
  const VoiceWord(this.word, this.spoken);

  final String word;
  final String spoken;

  factory VoiceWord.fromMap(Map<String, Object?> map) =>
      VoiceWord(map['word']! as String, map['spoken']! as String);

  Map<String, Object?> toMap() => {'word': word, 'spoken': spoken};

  static final _edges = RegExp(
    r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$',
    unicode: true,
  );
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _space = RegExp(r'\s+');

  /// O termo de um trecho selecionado, sem a pontuação em volta; nulo quando é
  /// uma frase, e não uma palavra que a voz errou.
  static String? pick(String selected) {
    final term = selected.replaceAll(_edges, '');
    return term.length <= 40 &&
            !term.contains('\n') &&
            term.contains(_letter) &&
            term.split(_space).length <= 3
        ? term
        : null;
  }
}

extension VoiceWordList on List<VoiceWord> {
  /// A guardada com este nome; maiúscula não distingue, como no core.
  VoiceWord? named(String word) {
    final look = word.trim().toLowerCase();
    return where((w) => w.word.toLowerCase() == look).firstOrNull;
  }
}

/// A palavra que se está ouvindo.
class VoiceTrying {
  const VoiceTrying({required this.spoken, required this.playing});

  final String spoken;

  /// Já toca; antes disso, a voz carrega.
  final bool playing;

  factory VoiceTrying.fromMap(Map<String, Object?> map) => VoiceTrying(
    spoken: map['spoken']! as String,
    playing: map['playing'] as bool? ?? false,
  );

  Map<String, Object?> toMap() => {'spoken': spoken, 'playing': playing};
}

/// O dicionário de pronúncia da voz, um só para todos os agentes.
class VoiceWords {
  const VoiceWords({
    required this.available,
    this.words = const [],
    this.agents = false,
    this.options = const [],
    this.trying,
    this.notice,
  });

  /// Há voz neste computador.
  final bool available;
  final List<VoiceWord> words;

  /// Os agentes também podem corrigir.
  final bool agents;

  /// As vozes em que se pode ouvir.
  final List<VoiceOption> options;
  final VoiceTrying? trying;

  /// Por que não deu para ouvir, no texto do core.
  final String? notice;

  factory VoiceWords.fromMap(Map<String, Object?> map) => VoiceWords(
    available: map['available'] as bool? ?? false,
    words: [
      for (final w in (map['words'] as List<Object?>? ?? const []))
        VoiceWord.fromMap(w! as Map<String, Object?>),
    ],
    agents: map['agents'] as bool? ?? false,
    options: [
      for (final o in (map['options'] as List<Object?>? ?? const []))
        VoiceOption.fromMap(o! as Map<String, Object?>),
    ],
    trying: switch (map['trying']) {
      final Map<String, Object?> trying => VoiceTrying.fromMap(trying),
      _ => null,
    },
    notice: map['notice'] as String?,
  );

  Map<String, Object?> toMap() => {
    'available': available,
    'words': [for (final w in words) w.toMap()],
    'agents': agents,
    'options': [for (final o in options) o.toMap()],
    'trying': trying?.toMap(),
    'notice': notice,
  };
}
