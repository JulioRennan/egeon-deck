import '../../../../commons/utils/text_edit.dart';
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

  /// As cores do texto da aba, que ainda não está no disco: o texto inteiro
  /// ou as trocas desde a versão [base] que o core tem.
  Future<FileSyntax> syntax(
    String path, {
    required int rev,
    String? text,
    int? base,
    List<TextEdit> edits = const [],
  }) => _repository.syntax(
    workbenchId,
    path,
    rev: rev,
    text: text,
    base: base,
    edits: edits,
  );

  /// Solta a cópia da aba no core, ao fechá-la.
  Future<void> closeSyntax(String path) =>
      _repository.closeSyntax(workbenchId, path);

  Future<void> layout(EditorLayout layout) =>
      _repository.setLayout(workbenchId, layout);
}
