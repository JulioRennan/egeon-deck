import '../repository/files_repository.dart';

/// "Abrir no navegador" da prévia web onde não há página nativa.
class OpenInBrowser {
  const OpenInBrowser(this._repository);
  final FilesRepository _repository;

  Future<void> call(String url) => _repository.openInBrowser(url);
}
