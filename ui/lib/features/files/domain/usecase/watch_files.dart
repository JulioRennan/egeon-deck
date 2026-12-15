import '../entities/file_document.dart';
import '../entities/files_board.dart';
import '../repository/files_repository.dart';

class WatchFilesBoard {
  const WatchFilesBoard(this._repository);
  final FilesRepository _repository;

  Stream<FilesBoard> call(String workbenchId) =>
      _repository.watchBoard(workbenchId);
}

class WatchFile {
  const WatchFile(this._repository);
  final FilesRepository _repository;

  Stream<FileDocument> call(String workbenchId, String path) =>
      _repository.watchFile(workbenchId, path);
}
