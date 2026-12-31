import 'dart:async';

import 'package:egeon_client/features/node/terminal/domain/entities/terminal_key.dart';
import 'package:egeon_client/features/node/terminal/domain/entities/terminal_pointer.dart';
import 'package:egeon_client/features/node/terminal/domain/errors/terminal_error.dart';
import 'package:egeon_client/features/node/terminal/domain/repository/terminal_repository.dart';
import 'package:egeon_ds/features/node/terminal/presentation/widgets/terminal_buffer.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// O terminal de um agente, visto do celular. O tamanho da tela é o do
/// computador: daqui nunca sai um `resize`. O estado diz se já há o que
/// mostrar; o conteúdo muda no [buffer], linha a linha.
class ScreenCubit extends Cubit<bool> {
  ScreenCubit(this._terminals, this.screen) : super(false) {
    _subscription = _terminals.watch(screen).listen((frame) {
      buffer.apply(frame);
      emit(true);
    });
  }

  final TerminalRepository _terminals;
  final String screen;
  final buffer = TerminalBuffer();
  late final StreamSubscription<Object?> _subscription;
  final _notices = StreamController<String>.broadcast();

  Stream<String> get notices => _notices.stream;

  /// Negativo sobe no histórico.
  void scroll(int rows) => _fire(_terminals.scroll(screen, ScrollRows(rows)));

  void toEnd() => _fire(_terminals.scroll(screen, const ScrollBottom()));

  void press(TerminalKey key) => _fire(_terminals.sendKey(screen, key));

  /// O texto e o Enter. Colar mantém as quebras de linha juntas; o Enter vai
  /// depois da resposta, senão entraria no texto colado. Devolve o que não foi.
  Future<String?> type(String text) async {
    try {
      if (text.isNotEmpty) await _terminals.paste(screen, text);
      await _terminals.sendKey(screen, const TerminalKey(key: 'enter'));
      return null;
    } on TerminalError catch (error) {
      _tell(error);
      return text;
    }
  }

  Future<void> _fire(Future<void> sent) async {
    try {
      await sent;
    } on TerminalError catch (error) {
      _tell(error);
    }
  }

  void _tell(TerminalError error) {
    if (_notices.isClosed) return;
    _notices.add(switch (error) {
      TerminalRefused(:final message) => message,
      TerminalOffline() => 'Sem conexão com o computador.',
    });
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await _notices.close();
    buffer.dispose();
    return super.close();
  }
}
