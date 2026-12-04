import '../repository/agent_repository.dart';

/// Entrar pelo método que o agente anunciou.
class LoginAgent {
  const LoginAgent(this._repository);
  final AgentRepository _repository;

  Future<void> call(String nodeId, String method) =>
      _repository.login(nodeId, method);
}
