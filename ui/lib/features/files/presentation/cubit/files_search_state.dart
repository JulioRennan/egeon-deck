part of 'files_search_cubit.dart';

sealed class FilesSearchState {
  const FilesSearchState();
}

final class SearchIdle extends FilesSearchState {
  const SearchIdle();
}

final class SearchRunning extends FilesSearchState {
  const SearchRunning(this.query);

  final String query;
}

final class SearchFound extends FilesSearchState {
  const SearchFound(this.query, this.results);

  final String query;
  final SearchResults results;

  /// Os achados por arquivo, na ordem em que o core os mandou.
  Map<String, List<SearchMatch>> get byFile {
    final out = <String, List<SearchMatch>>{};
    for (final m in results.matches) {
      (out[m.path] ??= []).add(m);
    }
    return out;
  }
}

/// A expressão regular não compila, por exemplo: o texto é do core.
final class SearchFailed extends FilesSearchState {
  const SearchFailed(this.query, this.message);

  final String query;
  final String message;
}
