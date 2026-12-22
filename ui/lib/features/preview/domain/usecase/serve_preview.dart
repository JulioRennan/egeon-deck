import '../repository/preview_repository.dart';

/// A `url` do servidor da bancada para um `.html` (decisão 99).
class ServePreview {
  const ServePreview(this._repository);

  final PreviewRepository _repository;

  Future<String> call(String workbenchId, String path) =>
      _repository.serveFile(workbenchId, path);
}

/// "Abrir no navegador" onde não há página nativa.
class OpenPreviewInBrowser {
  const OpenPreviewInBrowser(this._repository);

  final PreviewRepository _repository;

  Future<void> call(String url) => _repository.openInBrowser(url);
}
