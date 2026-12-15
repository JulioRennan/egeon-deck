import '../entities/file_queries.dart';
import '../repository/files_repository.dart';

/// As consultas da árvore, do ⌘P e da busca numa bancada.
class QueryFiles {
  const QueryFiles(this._repository, this.workbenchId);

  final FilesRepository _repository;
  final String workbenchId;

  Future<List<FileEntry>> list(String dir) =>
      _repository.list(workbenchId, dir);

  Future<List<FoundFile>> find(String query, {int? limit}) =>
      _repository.find(workbenchId, query, limit: limit);

  Future<List<FileSymbol>> symbols(String path) =>
      _repository.symbols(workbenchId, path);

  Future<SearchResults> search(
    String query, {
    bool regex = false,
    bool caseSensitive = false,
  }) => _repository.search(
    workbenchId,
    query,
    regex: regex,
    caseSensitive: caseSensitive,
  );
}
