import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'duo_presence_state.dart';

/// O que o rosto mostra e o core não sabe: você escrevendo a um Duo, ou lendo o
/// que ele acabou de dizer. Um só para a casca, porque o rosto do menu e o da
/// conversa mostram a mesma cena.
class DuoPresenceCubit extends Cubit<DuoPresenceState> {
  DuoPresenceCubit() : super(const DuoPresenceNone());

  Timer? _timer;

  /// Parou de escrever há este tanto, já não está falando com ele.
  static const patience = Duration(seconds: 6);

  /// Falar dura o tempo de ler, dentro destes limites.
  static const _shortest = Duration(seconds: 3);
  static const _longest = Duration(seconds: 12);

  /// Você mexeu no campo da conversa com [duo].
  void typing(String duo, {required bool empty}) {
    if (empty) return quiet(duo);
    _show(DuoListening(duo), patience);
  }

  /// Chegou uma fala dele, com a conversa à vista.
  void spoke(String duo, String text) {
    final reading = Duration(milliseconds: 45 * text.length);
    _show(
      DuoSpeaking(duo),
      reading < _shortest
          ? _shortest
          : reading > _longest
          ? _longest
          : reading,
    );
  }

  /// Você mandou, apagou o que escrevia, ou saiu da conversa com [duo].
  void quiet(String duo) {
    if (state.duo != duo) return;
    _timer?.cancel();
    emit(const DuoPresenceNone());
  }

  void _show(DuoPresenceState next, Duration during) {
    _timer?.cancel();
    _timer = Timer(during, () => emit(const DuoPresenceNone()));
    if (next.runtimeType != state.runtimeType || next.duo != state.duo) {
      emit(next);
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
