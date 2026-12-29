/// O que pode dar errado num comando do consumo.
sealed class UsageError implements Exception {
  const UsageError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class UsageRefused extends UsageError {
  const UsageRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class UsageOffline extends UsageError {
  const UsageOffline();
}
