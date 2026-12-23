/// O que pode dar errado na prévia.
sealed class PreviewError implements Exception {
  const PreviewError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class PreviewRefused extends PreviewError {
  const PreviewRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class PreviewOffline extends PreviewError {
  const PreviewOffline();
}
