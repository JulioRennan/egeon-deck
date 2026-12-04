import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'chat_send_mode_state.dart';

/// O que o enviar do composer faz: manda agora, põe na fila ou salva o item da
/// fila que está sendo editado. Editar carrega o texto do item no composer
/// por [drafts]; ao salvar ou cancelar, volta ao modo de antes.
class ChatSendModeCubit extends Cubit<ChatSendMode> {
  ChatSendModeCubit() : super(const SendNow());

  var _queued = false;
  final _drafts = StreamController<String>.broadcast();

  /// O texto que o composer passa a ter: o do item em edição, ou vazio ao
  /// cancelar. Evento: o mesmo texto duas vezes vale duas vezes.
  Stream<String> get drafts => _drafts.stream;

  void now() {
    _queued = false;
    emit(const SendNow());
  }

  void queue() {
    _queued = true;
    emit(const SendToQueue());
  }

  /// Edita o item [item], o [number]º dos próximos.
  void edit(String item, int number, String text) {
    emit(SendEditing(item: item, number: number));
    _drafts.add(text);
  }

  /// Ajusta um pedido feito para mandá-lo de novo: salvar o põe na fila.
  void editResend(String text) {
    emit(const SendEditing());
    _drafts.add(text);
  }

  /// O item foi salvo: o composer volta ao modo de antes.
  void finish() => emit(_queued ? const SendToQueue() : const SendNow());

  void cancel() {
    finish();
    _drafts.add('');
  }

  @override
  Future<void> close() async {
    await _drafts.close();
    return super.close();
  }
}
