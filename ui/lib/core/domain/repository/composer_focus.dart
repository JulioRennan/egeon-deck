import 'dart:async';

/// O que o composer do chat de cada bancada mostra: o agente para quem a
/// mensagem vai e os agentes da conversa. O chat publica; quem está fora dele
/// lê (a revisão da prévia de markdown escolhe o destino por aqui quando o
/// arquivo não foi editado por ninguém, decisão 98).
class ComposerFocus {
  final _focus = <String, ({String? agent, List<String> agents})>{};
  final _changes = StreamController<String>.broadcast(sync: true);

  /// A bancada cujo composer mudou.
  Stream<String> get changes => _changes.stream;

  ({String? agent, List<String> agents}) of(String workbenchId) =>
      _focus[workbenchId] ?? (agent: null, agents: const []);

  void publish(
    String workbenchId, {
    required String? agent,
    required List<String> agents,
  }) {
    final current = _focus[workbenchId];
    if (current != null &&
        current.agent == agent &&
        _same(current.agents, agents)) {
      return;
    }
    _focus[workbenchId] = (agent: agent, agents: List.unmodifiable(agents));
    _changes.add(workbenchId);
  }

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
