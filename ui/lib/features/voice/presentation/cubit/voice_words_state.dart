part of 'voice_words_cubit.dart';

sealed class VoiceWordsState {
  const VoiceWordsState();
}

/// Sem voz neste computador, ou sem resposta do core ainda: nada na tela.
final class VoiceWordsHidden extends VoiceWordsState {
  const VoiceWordsHidden();
}

final class VoiceWordsShown extends VoiceWordsState {
  const VoiceWordsShown(this.book, {required this.voice});

  final VoiceWords book;

  /// A voz em que se ouve.
  final String voice;

  /// Por que não deu para ouvir ou guardar.
  String? get problem => book.notice;
}

/// O core recusou o último gesto; o dicionário é o que vale.
final class VoiceWordsRefused extends VoiceWordsShown {
  const VoiceWordsRefused(super.book, this.error, {required super.voice});

  final VoiceError error;

  @override
  String get problem => switch (error) {
    VoiceRefused(:final message) => message,
    VoiceOffline() => 'Sem conexão com o core. Tente de novo.',
  };
}
