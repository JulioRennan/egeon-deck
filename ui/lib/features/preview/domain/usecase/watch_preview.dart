import '../entities/preview_bench.dart';
import '../entities/preview_file.dart';
import '../repository/preview_repository.dart';

class WatchPreviewFile {
  const WatchPreviewFile(this._repository);

  final PreviewRepository _repository;

  Stream<PreviewFile> call(String workbenchId, String path) =>
      _repository.watchFile(workbenchId, path);
}

class WatchPreviewBench {
  const WatchPreviewBench(this._repository);

  final PreviewRepository _repository;

  Stream<PreviewBench> call(String workbenchId) =>
      _repository.watchBench(workbenchId);
}
