import '../entities/editor_layout.dart';
import '../entities/file_document.dart';
import '../entities/files_board.dart';
import '../repository/files_repository.dart';

class WatchFilesBoard {
  const WatchFilesBoard(this._repository);
  final FilesRepository _repository;

  Stream<FilesBoard> call(String workbenchId) =>
      _repository.watchBoard(workbenchId);
}

class WatchEditorLayout {
  const WatchEditorLayout(this._repository);
  final FilesRepository _repository;

  Stream<BenchEditor> call(String workbenchId) =>
      _repository.watchEditor(workbenchId);
}

/// Os agentes do canvas da bancada.
class WatchAgentNodes {
  const WatchAgentNodes(this._repository);
  final FilesRepository _repository;

  Stream<List<String>> call(String workbenchId) =>
      _repository.watchAgentNodes(workbenchId);
}

class WatchFile {
  const WatchFile(this._repository);
  final FilesRepository _repository;

  Stream<FileDocument> call(String workbenchId, String path) =>
      _repository.watchFile(workbenchId, path);
}
