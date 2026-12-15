/// O que pode dar errado com os arquivos da bancada.
sealed class FilesError implements Exception {
  const FilesError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class FilesRefused extends FilesError {
  const FilesRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Gravar esbarrou numa versão nova no disco: a tela oferece Recarregar ou
/// Sobrescrever.
final class FilesConflict extends FilesError {
  const FilesConflict(this.message);

  final String message;

  @override
  String toString() => message;
}

/// O `file_syntax` incremental partiu de uma versão que o core não tem mais
/// (reiniciou, outra conexão): a aba manda o texto inteiro de novo.
final class FilesResync extends FilesError {
  const FilesResync();
}

/// A conexão com o core caiu antes da resposta.
final class FilesOffline extends FilesError {
  const FilesOffline();
}
