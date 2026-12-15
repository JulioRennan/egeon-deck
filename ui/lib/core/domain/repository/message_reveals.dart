import 'dart:async';

/// O pedido, vindo de fora do chat, de mostrar uma mensagem da conversa da
/// bancada: o "Ver turno na conversa" do histórico de um arquivo (decisão 94).
/// O chat pode ainda não estar na tela (o modo Arquivos troca para ele): o
/// pedido espera aqui até a página nascer e o buscar.
class MessageReveals {
  final _asked = StreamController<String>.broadcast();
  final _pending = <String, String>{};

  /// A bancada que ganhou um pedido novo.
  Stream<String> get asked => _asked.stream;

  void ask(String workbenchId, String messageKey) {
    _pending[workbenchId] = messageKey;
    _asked.add(workbenchId);
  }

  /// A chave pedida para a bancada, dada por atendida.
  String? take(String workbenchId) => _pending.remove(workbenchId);
}
