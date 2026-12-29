/// O que pode dar errado ao ler ou trocar a IA do Egeon.
sealed class AssistantError implements Exception {
  const AssistantError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class AssistantRefused extends AssistantError {
  const AssistantRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class AssistantOffline extends AssistantError {
  const AssistantOffline();
}
