/// O que pode dar errado ao falar com o Duo.
sealed class DuoError implements Exception {
  const DuoError();
}

/// O core recusou, com o texto dele.
class DuoRefused extends DuoError {
  const DuoRefused(this.message);

  final String message;
}

/// O socket caiu no meio do pedido.
class DuoOffline extends DuoError {
  const DuoOffline();
}
