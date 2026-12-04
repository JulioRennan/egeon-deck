part of 'chat_send_mode_cubit.dart';

/// O que o enviar faz agora.
sealed class ChatSendMode {
  const ChatSendMode();
}

/// Manda ao destino na hora.
final class SendNow extends ChatSendMode {
  const SendNow();
}

/// Põe o texto no fim da fila da bancada.
final class SendToQueue extends ChatSendMode {
  const SendToQueue();
}

/// O composer tem o texto de um item da fila: enviar salva nele. Sem [item],
/// é um pedido feito sendo ajustado, que volta à fila como o próximo.
final class SendEditing extends ChatSendMode {
  const SendEditing({this.item, this.number});

  final String? item;

  /// A posição do item entre os próximos, para o "Editando item N".
  final int? number;
}
