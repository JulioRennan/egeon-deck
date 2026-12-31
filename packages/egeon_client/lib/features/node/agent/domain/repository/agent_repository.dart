import '../entities/agent_status.dart';
import '../entities/model_choice.dart';

abstract interface class AgentRepository {
  /// A faixa do agente [nodeId]. O core manda o estado inteiro a cada mudança.
  Stream<AgentStatus> watch(String nodeId);

  /// Você mexeu em algo. O core reinicia o processo e mantém a conversa.
  Future<void> choose(String nodeId, ModelChoice choice);

  /// Limpa a conversa deste agente. A confirmação é da tela.
  Future<void> clear(String nodeId);

  /// Derruba e sobe de novo o terminal deste agente; a conversa continua.
  Future<void> restart(String nodeId);

  /// A tentativa agendada depois de uma falha da API: [now] tenta já; falso
  /// cancela (ADR-072).
  Future<void> retry(String nodeId, {required bool now});

  /// Liga ou desliga o nome automático deste agente.
  Future<void> autoName(String nodeId, {required bool on});

  /// Cancela o turno em andamento de um nó sem terminal (ACP).
  Future<void> cancelTurn(String nodeId);

  /// Entra pelo método [method] que o agente anunciou; o agente abre o
  /// navegador.
  Future<void> login(String nodeId, String method);
}
