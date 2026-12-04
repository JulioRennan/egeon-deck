import 'dart:async';

/// O pedido, vindo de fora do chat, de abrir uma conversa de uma bancada.
class ConversationRequest {
  const ConversationRequest(this.workbenchId, {this.agent});

  final String workbenchId;

  /// O agente com quem se quer falar; `null` é a Geral.
  final String? agent;
}

/// A caixa por onde a paleta "Ir para…" pede uma conversa. O chat da bancada
/// pedida pode ainda não estar na tela (outra bancada, ou o canvas): o pedido
/// espera aqui até ele nascer e o buscar.
class ConversationRequests {
  final _asked = StreamController<void>.broadcast();
  ConversationRequest? _pending;

  /// Cada pedido novo.
  Stream<void> get asked => _asked.stream;

  void ask(ConversationRequest request) {
    _pending = request;
    _asked.add(null);
  }

  /// O pedido para a bancada, dado por atendido.
  ConversationRequest? take(String workbenchId) {
    final pending = _pending;
    if (pending?.workbenchId != workbenchId) return null;
    _pending = null;
    return pending;
  }
}
