part of 'served_file_cubit.dart';

sealed class ServedFileState {
  const ServedFileState();
}

/// O `file_serve` foi pedido.
final class ServedWaiting extends ServedFileState {
  const ServedWaiting();
}

/// O endereço do arquivo no servidor da bancada.
final class ServedReady extends ServedFileState {
  const ServedReady(this.url);

  final String url;
}

/// O core recusou: o texto dele.
final class ServedFailed extends ServedFileState {
  const ServedFailed(this.message);

  final String message;
}
