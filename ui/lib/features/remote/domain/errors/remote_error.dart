/// O que pode dar errado num comando do acesso remoto.
sealed class RemoteError implements Exception {
  const RemoteError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class RemoteRefused extends RemoteError {
  const RemoteRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class RemoteOffline extends RemoteError {
  const RemoteOffline();
}
