import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/features/node/agent/domain/errors/agent_error.dart';

/// O que se muda num agente que já existe, pelo `set_node`. O computador
/// reinicia o terminal quando precisa, e a conversa continua.
class NodeSettings {
  const NodeSettings(this._client);

  final EgeonSocketClient _client;

  Future<void> set(String bench, String node, Map<String, Object?> changes) =>
      _client
          .request('set_node', {'workbench': bench, 'node': node, ...changes})
          .failingAs(refused: AgentRefused.new, offline: AgentOffline.new);
}
