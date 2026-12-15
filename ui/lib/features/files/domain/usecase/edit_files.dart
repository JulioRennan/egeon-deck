import '../entities/editor_layout.dart';
import '../repository/files_repository.dart';

/// Gravar e arrumar o grupo de editores de uma bancada.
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

  Future<void> layout(EditorLayout layout) =>
      _repository.setLayout(workbenchId, layout);
}
