part of 'duo_presence_cubit.dart';

sealed class DuoPresenceState {
  const DuoPresenceState();

  /// De qual Duo se trata; nulo, de nenhum.
  String? get duo => switch (this) {
    DuoPresenceNone() => null,
    DuoListening(:final duo) || DuoSpeaking(:final duo) => duo,
  };
}

final class DuoPresenceNone extends DuoPresenceState {
  const DuoPresenceNone();
}

/// Você escreve a ele.
final class DuoListening extends DuoPresenceState {
  const DuoListening(this.duo);

  @override
  final String duo;
}

/// Ele acabou de responder.
final class DuoSpeaking extends DuoPresenceState {
  const DuoSpeaking(this.duo);

  @override
  final String duo;
}
