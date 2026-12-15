part of 'files_cubit.dart';

/// Os arquivos da bancada: esperando o core, ou com o quadro dele.
sealed class FilesState {
  const FilesState();

  FilesBoard? get board => switch (this) {
    FilesWaiting() => null,
    FilesShown(:final board) => board,
  };
}

final class FilesWaiting extends FilesState {
  const FilesWaiting();
}

final class FilesShown extends FilesState {
  const FilesShown(this.board);

  @override
  final FilesBoard board;
}
