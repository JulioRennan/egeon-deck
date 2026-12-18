import '../repository/files_repository.dart';

/// O endereço HTTP de um `.html` da bancada (decisão 99): o core sobe o
/// servidor da bancada, se ainda não houver, e devolve a `url` do arquivo.
class ServeFile {
  const ServeFile(this._repository);
  final FilesRepository _repository;

  Future<String> call(String workbenchId, String path) =>
      _repository.serveFile(workbenchId, path);
}
