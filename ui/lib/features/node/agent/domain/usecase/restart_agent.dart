import '../repository/agent_repository.dart';

class RestartAgent {
  const RestartAgent(this._repository);
  final AgentRepository _repository;

  Future<void> call(String nodeId) => _repository.restart(nodeId);
}
