/// O que pode dar errado ao mexer na biblioteca.
sealed class LibraryError implements Exception {
  const LibraryError();
}

/// O core recusou, com o texto dele.
class LibraryRefused extends LibraryError {
  const LibraryRefused(this.message);

  final String message;
}

/// O socket caiu no meio do pedido.
class LibraryOffline extends LibraryError {
  const LibraryOffline();
}
