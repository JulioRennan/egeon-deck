import '../entities/editor_layout.dart';
import '../entities/file_document.dart';
import '../repository/files_repository.dart';

/// Gravar e colorir os arquivos e arrumar o grupo de editores de uma bancada.
class EditFiles {
  const EditFiles(this._repository, this.workbenchId);

  final FilesRepository _repository;
  final String workbenchId;

  /// A versão nova do arquivo.
  Future<String> save(
    String path, {
    required String text,
    required String version,
    bool force = false,
  }) => _repository.write(
    workbenchId,
    path,
    text: text,
    version: version,
    force: force,
  );

  /// As cores do texto da aba, que ainda não está no disco.
  Future<FileSyntax> syntax(
    String path, {
    required String text,
    required int rev,
  }) => _repository.syntax(workbenchId, path, text: text, rev: rev);

  Future<void> layout(EditorLayout layout) =>
      _repository.setLayout(workbenchId, layout);
}
