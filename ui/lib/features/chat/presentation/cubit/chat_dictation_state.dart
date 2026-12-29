part of 'chat_dictation_cubit.dart';

/// O que o microfone do composer mostra.
sealed class ChatDictationState {
  const ChatDictationState();
}

/// Sem a voz instalada não há microfone.
final class DictationHidden extends ChatDictationState {
  const DictationHidden();
}

final class DictationReady extends ChatDictationState {
  const DictationReady();
}

/// O último ditado não deu; [message] diz por quê.
final class DictationFailed extends ChatDictationState {
  const DictationFailed(this.message);

  final String message;
}

/// Ditando: o microfone é deste campo.
sealed class DictationRunning extends ChatDictationState {
  const DictationRunning();
}

/// O que se disser agora ainda se perde.
final class DictationOpening extends DictationRunning {
  const DictationOpening();
}

final class DictationRecording extends DictationRunning {
  const DictationRecording(this.since, {this.notice});

  final DateTime since;

  /// O microfone que não manda som.
  final String? notice;
}

/// Parou; o fim da fala ainda vem.
final class DictationFinishing extends DictationRunning {
  const DictationFinishing();
}
