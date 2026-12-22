part of 'files_tree_cubit.dart';

sealed class FilesTreeState {
  const FilesTreeState();
}

final class FilesTreeLoading extends FilesTreeState {
  const FilesTreeLoading();
}

/// [entries] por pasta (`''` é a raiz); [expanded], as pastas abertas.
final class FilesTreeShown extends FilesTreeState {
  const FilesTreeShown({required this.entries, required this.expanded});

  final Map<String, List<FileEntry>> entries;
  final Set<String> expanded;

  /// As linhas visíveis da árvore, na ordem, com a profundidade.
  List<({String path, FileEntry entry, int depth})> rows() {
    final out = <({String path, FileEntry entry, int depth})>[];
    void walk(String dir, int depth) {
      for (final e in entries[dir] ?? const <FileEntry>[]) {
        final path = dir.isEmpty ? e.name : '$dir/${e.name}';
        out.add((path: path, entry: e, depth: depth));
        if (e.dir && expanded.contains(path)) walk(path, depth + 1);
      }
    }

    walk('', 0);
    return out;
  }
}
