import '../repository/agent_repository.dart';

/// O botão parar do nó sem terminal: cancela o turno em andamento.
class CancelAgentTurn {
  const CancelAgentTurn(this._repository);
  final AgentRepository _repository;

  Future<void> call(String nodeId) => _repository.cancelTurn(nodeId);
}
