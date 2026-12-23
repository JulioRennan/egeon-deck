part of 'file_syntax_cubit.dart';

/// As cores do arquivo: pelo realce local (sem gramática no core, ou ainda
/// sem resposta) ou pelos trechos do tree-sitter.
sealed class FileSyntaxState {
  const FileSyntaxState();

  /// Os trechos para o editor; nulo, o realce local.
  CodeHighlights? get highlights => switch (this) {
    FileSyntaxPainted(:final highlights) => highlights,
    FileSyntaxLocal() => null,
  };
}

final class FileSyntaxLocal extends FileSyntaxState {
  const FileSyntaxLocal();
}

final class FileSyntaxPainted extends FileSyntaxState {
  const FileSyntaxPainted(this.highlights);

  @override
  final CodeHighlights highlights;
}
