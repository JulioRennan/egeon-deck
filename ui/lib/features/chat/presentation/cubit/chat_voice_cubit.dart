import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/chat_voice.dart';
import '../../domain/errors/chat_error.dart';
import '../../domain/usecase/chat_actions.dart';

part 'chat_voice_state.dart';

/// A mão que aperta e a resposta do core ao apertar: `false`, recusou.
class _Press {
  _Press(this.agent, {required this.private});

  final String agent;

  /// Apertado na conversa privada dele: o texto sai por lá.
  final bool private;
  late final Future<bool> accepted;
}

/// A voz da bancada: segurar e soltar, e o que o core conta da voz de cada
/// agente. Não sabe para quem o composer manda: quem aperta diz o agente.
class ChatVoiceCubit extends Cubit<ChatVoiceState> {
  ChatVoiceCubit({
    required this.workbenchId,
    required Stream<VoiceEvent> events,
    required this._actions,
  }) : super(const VoiceHandFree()) {
    _listening = events.listen(_hear);
  }

  /// Quanto um erro ou um recado fica na tela.
  static const messageTime = Duration(seconds: 6);

  final String workbenchId;
  final ChatActions _actions;
  StreamSubscription<VoiceEvent>? _listening;

  /// Solta em quem foi apertado, mesmo que o destino mude.
  _Press? _held;

  /// O último passo da voz de cada agente; sem passo, está em repouso.
  final _heard = <String, VoiceOfAgent>{};
  final _fading = <String, Timer>{};

  void hold(String agent, {bool private = false}) {
    if (_held != null || _heard[agent] is VoiceTranscribing) return;
    if (_heard[agent] case VoiceFailed() || VoiceHint()) _forget(agent);
    final press = _Press(agent, private: private);
    _held = press;
    _publish();
    press.accepted = _hold(press);
  }

  Future<bool> _hold(_Press press) async {
    try {
      await _actions.holdVoice(workbenchId, press.agent);
      return true;
    } on ChatError catch (error) {
      if (identical(_held, press)) _held = null;
      _fail(press.agent, _message(error));
      return false;
    }
  }

  void release() {
    final press = _held;
    if (press == null) return;
    final agent = press.agent;
    _held = null;
    // Gravando, o que vem é a transcrição; antes disso não há o que esperar.
    // O recado do core fica: é o que explica o aperto que não gravou.
    switch (_heard[agent]) {
      case VoiceRecording():
        _put(VoiceTranscribing(agent));
      case VoiceHint():
        break;
      default:
        _forget(agent);
    }
    _publish();
    unawaited(_release(press));
  }

  /// Só depois da resposta ao apertar: recusado, não há o que soltar, e a
  /// recusa do soltar cobriria o motivo verdadeiro.
  Future<void> _release(_Press press) async {
    if (!await press.accepted) return;
    try {
      await _actions.releaseVoice(
        workbenchId,
        press.agent,
        private: press.private,
      );
    } on ChatError catch (error) {
      _fail(press.agent, _message(error));
    }
  }

  String _message(ChatError error) => switch (error) {
    ChatRefused(:final message) => message,
    ChatOffline() => 'Sem conexão com o core',
  };

  void _hear(VoiceEvent event) {
    final VoiceEvent(:node, :phase) = event;
    if (_held?.agent == node) {
      // Com o botão apertado, "parou" sem recado e "enviado" podem ser da vez
      // anterior; soltar depois não faz mal.
      if (phase == VoicePhase.sent) return;
      if (phase == VoicePhase.idle && event.message.isEmpty) return;
      // O core encerrou por conta própria: não sobra o que soltar.
      if (phase == VoicePhase.transcribing || phase == VoicePhase.error) {
        _held = null;
      }
    }
    switch (phase) {
      case VoicePhase.idle when event.message.isNotEmpty:
        _flash(VoiceHint(node, event.message));
        return;
      case VoicePhase.idle || VoicePhase.sent:
        _forget(node);
      case VoicePhase.error:
        _fail(node, event.message);
        return;
      case VoicePhase.enabling:
        _put(VoicePreparing(node, enabling: true, notice: event.message));
      case VoicePhase.warming:
        _put(VoicePreparing(node));
      case VoicePhase.recording:
        // O mesmo passo repetido não zera o relógio.
        if (_heard[node] is! VoiceRecording) {
          _put(VoiceRecording(node, DateTime.now()));
        }
      case VoicePhase.transcribing:
        _put(VoiceTranscribing(node));
    }
    _publish();
  }

  void _put(VoiceOfAgent voice) {
    _fading.remove(voice.agent)?.cancel();
    _heard[voice.agent] = voice;
  }

  void _forget(String agent) {
    _fading.remove(agent)?.cancel();
    _heard.remove(agent);
  }

  void _fail(String agent, String message) =>
      _flash(VoiceFailed(agent, message));

  /// O que fica um tempo na tela e sai sozinho.
  void _flash(VoiceOfAgent voice) {
    if (isClosed) return;
    _put(voice);
    _fading[voice.agent] = Timer(messageTime, () {
      _forget(voice.agent);
      _publish();
    });
    _publish();
  }

  void _publish() {
    if (isClosed) return;
    final heard = Map.of(_heard);
    emit(switch (_held) {
      null => VoiceHandFree(heard),
      final press => VoiceHandHolding(press.agent, heard),
    });
  }

  @override
  Future<void> close() async {
    // Trocar de bancada com o botão apertado não deixa o CLI gravando.
    release();
    for (final timer in _fading.values) {
      timer.cancel();
    }
    await _listening?.cancel();
    return super.close();
  }
}
