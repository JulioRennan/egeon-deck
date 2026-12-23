part of 'files_cubit.dart';

/// Os arquivos da bancada: esperando o core, com o editor fora da tela (só o
/// que o `workspaces` conta), ou com o quadro do `files/<bancada>`.
sealed class FilesState {
  const FilesState();

  FilesBoard? get board => switch (this) {
    FilesWaiting() || FilesHidden() => null,
    FilesShown(:final board) => board,
  };

  EditorLayout get layout => switch (this) {
    FilesWaiting() => const EditorLayout(),
    FilesHidden(:final layout) => layout,
    FilesShown(:final board) => board.layout,
  };

  /// A pasta da bancada; vazia enquanto o core não a contou.
  String get root => switch (this) {
    FilesWaiting() => '',
    FilesHidden(:final root) => root,
    FilesShown(:final board) => board.root,
  };
}

final class FilesWaiting extends FilesState {
  const FilesWaiting();
}

/// O editor não está na tela: sem o `files/<bancada>` assinado (nem o `git
/// status` dele), só o layout e a pasta que o `workspaces` conta.
final class FilesHidden extends FilesState {
  const FilesHidden(this.layout, this.root);

  @override
  final EditorLayout layout;

  @override
  final String root;
}

final class FilesShown extends FilesState {
  const FilesShown(this.board);

  @override
  final FilesBoard board;
}
