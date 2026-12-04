/// O que pode dar errado ao abrir o que se escolheu na paleta.
sealed class GotoError implements Exception {
  const GotoError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class GotoRefused extends GotoError {
  const GotoRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class GotoOffline extends GotoError {
  const GotoOffline();
}
