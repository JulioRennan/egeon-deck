import '../../../../../core/adapters/egeon_socket_client.dart';
import '../../../../../core/adapters/event_parsing.dart';
import '../entities/agent_status.dart';
import '../entities/model_choice.dart';
import '../errors/agent_error.dart';
import 'agent_repository.dart';

/// O agente de uma bancada falando com o core Rust. O tópico é
/// `node/<bancada>/<nó>`: o estado inteiro a cada mudança. Um repositório por
/// bancada: ela vai em todo comando.
class SocketAgentRepository implements AgentRepository {
  SocketAgentRepository(this._client, this.workbenchId);

  final EgeonSocketClient _client;

  /// Recusa e queda do socket viram [AgentError].
  Future<EgeonMessage> _request(String cmd, [EgeonMessage args = const {}]) =>
      _client
          .request(cmd, args)
          .failingAs(refused: AgentRefused.new, offline: AgentOffline.new);
  final String workbenchId;

  @override
  Stream<AgentStatus> watch(String nodeId) => _client
      .subscribe('node/$workbenchId/$nodeId')
      .where((event) => event['kind'] == 'agent')
      .parsed(
        'node/$workbenchId/$nodeId',
        (event) => AgentStatus.fromMap(event['agent']! as Map<String, Object?>),
        fallback: (_) => const AgentStatus(),
      );

  Future<EgeonMessage> _send(
    String cmd,
    String nodeId, [
    EgeonMessage args = const {},
  ]) => _request(cmd, {'workbench': workbenchId, 'node': nodeId, ...args});

  /// Modelo e ultracode vão em `set_node`; o esforço são as intenções do
  /// seletor, cuja regra é do core.
  @override
  Future<void> choose(String nodeId, ModelChoice choice) => switch (choice) {
    ModePick(:final mode) => _send('set_node', nodeId, {'mode': mode}),
    ModelPick(:final model) => _send('set_node', nodeId, {'model': model}),
    UltracodePick(:final on) => _send('set_node', nodeId, {'ultracode': on}),
    EffortMove(:final index) => _send('effort_move', nodeId, {'index': index}),
    EffortToggleAuto() => _send('effort_toggle_auto', nodeId),
    EffortSettle() => _send('effort_settle', nodeId),
    VoiceModePick(on: true) => _send('voice_mode_start', nodeId),
    // A conversa é uma só para o app: encerrar não diz com quem.
    VoiceModePick(on: false) => _request('voice_mode_stop'),
  };

  @override
  Future<void> clear(String nodeId) => _send('node_clear', nodeId);

  @override
  Future<void> restart(String nodeId) => _send('node_restart', nodeId);

  @override
  Future<void> autoName(String nodeId, {required bool on}) =>
      _send('set_node', nodeId, {'auto_name': on});

  @override
  Future<void> retry(String nodeId, {required bool now}) =>
      _send('retry', nodeId, {'now': now});

  @override
  Future<void> cancelTurn(String nodeId) => _send('node_cancel', nodeId);

  @override
  Future<void> login(String nodeId, String method) =>
      _send('node_login', nodeId, {'method': method});
}
