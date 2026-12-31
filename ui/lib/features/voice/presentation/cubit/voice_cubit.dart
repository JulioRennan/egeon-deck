import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/voice_conversation.dart';
import '../../domain/errors/voice_error.dart';
import '../../domain/usecase/drive_voice.dart';
import '../../domain/usecase/watch_voice.dart';

part 'voice_state.dart';

/// O modo voz na tela. Quem decide a vez de cada um é o core; aqui só se mostra
/// e se devolve o gesto.
class VoiceCubit extends Cubit<VoiceState> {
  VoiceCubit({required WatchVoice watch, required this._drive})
    : super(const VoiceClosed()) {
    _subscription = watch().listen(
      (conversation) => emit(
        conversation == null ? const VoiceClosed() : VoiceOpen(conversation),
      ),
      // Sem conexão não há conversa: o microfone é do core.
      onError: (_) => emit(const VoiceClosed()),
    );
  }

  final DriveVoice _drive;
  StreamSubscription<VoiceConversation?>? _subscription;

  void restart(VoiceConversation conversation) =>
      _fire(_drive.restart(conversation));

  void startDuo(String duo) => _fire(_drive.startDuo(duo));

  void stop() => _fire(_drive.stop());

  void interrupt() => _fire(_drive.interrupt());

  void setMuted({required bool on}) => _fire(_drive.setMuted(on: on));

  /// Faz [act] com o microfone fechado: o que se diz ali não é para o agente.
  /// Quem já estava mudo continua.
  Future<void> pausedDuring(Future<void> Function() act) async {
    final paused = switch (state) {
      VoiceOpen(:final conversation) => !conversation.muted,
      VoiceClosed() => false,
    };
    if (paused) setMuted(on: true);
    await act();
    if (paused && !isClosed && state is VoiceOpen) setMuted(on: false);
  }

  void chooseVoice(String voice) => _fire(_drive.chooseVoice(voice));

  /// Mande e siga: o próximo estado do core corrige a tela se ele recusar.
  void _fire(Future<void> future) => unawaited(
    future.catchError((_) {}, test: (error) => error is VoiceError),
  );

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
