import '../repository/agent_repository.dart';

/// Liga ou desliga o nome automático do agente.
class AutoNameAgent {
  const AutoNameAgent(this._repository);
  final AgentRepository _repository;

  Future<void> call(String nodeId, {required bool on}) =>
      _repository.autoName(nodeId, on: on);
}
