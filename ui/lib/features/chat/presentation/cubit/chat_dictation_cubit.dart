import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/dictation.dart';
import '../../domain/errors/chat_error.dart';
import '../../domain/usecase/dictate.dart';

part 'chat_dictation_state.dart';

/// O ditado de um campo de mensagem. O microfone é um só no app: o que outro
/// campo dita não aparece aqui.
class ChatDictationCubit extends Cubit<ChatDictationState> {
  ChatDictationCubit({required this._dictate})
    : super(const DictationHidden()) {
    _watching = _dictate.watch().listen(
      _hear,
      onError: (_) {
        _key = null;
        emit(const DictationHidden());
      },
    );
  }

  static var _last = 0;

  final Dictate _dictate;
  StreamSubscription<DictationStatus>? _watching;
  final _pieces = StreamController<String>.broadcast(sync: true);

  /// O ditado deste campo, e quanto do texto dele já foi entregue.
  String? _key;
  var _taken = 0;
  var _available = false;

  /// O que se entendeu, trecho a trecho, para o campo. Chega antes do estado
  /// que o acompanha.
  Stream<String> get pieces => _pieces.stream;

  /// O microfone: começa, ou para e espera o fim da transcrição.
  void toggle() {
    if (_key case final key?) {
      if (state is DictationFinishing) return;
      emit(const DictationFinishing());
      unawaited(_ask(_dictate.finish(key)));
      return;
    }
    if (!_available) return;
    final key = '${DateTime.now().microsecondsSinceEpoch}-${_last++}';
    _key = key;
    _taken = 0;
    emit(const DictationOpening());
    unawaited(_ask(_dictate.start(key)));
  }

  Future<void> _ask(Future<void> request) async {
    final key = _key;
    try {
      await request;
    } on ChatError catch (error) {
      if (isClosed || _key != key) return;
      _key = null;
      emit(
        DictationFailed(switch (error) {
          ChatRefused(:final message) => message,
          ChatOffline() => 'Sem conexão com o core',
        }),
      );
    }
  }

  void _hear(DictationStatus status) {
    _available = status.available;
    final current = status.current;
    if (_key == null) {
      if (!_available) {
        emit(const DictationHidden());
      } else if (state is DictationHidden) {
        emit(const DictationReady());
      }
      return;
    }
    if (current?.key != _key) {
      // Outro campo ou a conversa por voz tomou o microfone. Ainda abrindo, é
      // só o estado de antes do pedido.
      if (state is DictationOpening) return;
      _key = null;
      emit(const DictationReady());
      return;
    }
    final text = current!.text;
    if (text.length > _taken) {
      _pieces.add(text.substring(_taken).trim());
      _taken = text.length;
    }
    final now = state;
    switch (current.phase) {
      case DictationPhase.opening:
        break;
      // Já pediu para parar: o core só não soube ainda.
      case DictationPhase.recording when now is DictationFinishing:
        break;
      case DictationPhase.recording:
        emit(
          DictationRecording(
            now is DictationRecording ? now.since : DateTime.now(),
            notice: current.notice,
          ),
        );
      case DictationPhase.finishing:
        emit(const DictationFinishing());
      case DictationPhase.done:
        _key = null;
        emit(const DictationReady());
      case DictationPhase.failed:
        _key = null;
        emit(DictationFailed(current.notice ?? 'O ditado falhou'));
    }
  }

  @override
  Future<void> close() async {
    // Trocar de bancada ditando não deixa o microfone aberto.
    if (_key case final key?) {
      unawaited(_dictate.cancel(key).catchError((_) {}));
    }
    await _watching?.cancel();
    await _pieces.close();
    return super.close();
  }
}
