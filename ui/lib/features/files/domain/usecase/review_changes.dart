import '../entities/change_set.dart';
import '../repository/files_repository.dart';

/// O que mudou numa bancada: os commits, os turnos e o diff de cada um.
class ReviewChanges {
  const ReviewChanges(this._repository, this.workbenchId);

  final FilesRepository _repository;
  final String workbenchId;

  Future<List<ChangedPath>> changes(ChangesRange range) =>
      _repository.changes(workbenchId, range);

  Future<CommitLog> commits() => _repository.commits(workbenchId);

  Future<TurnLog> turns() => _repository.turns(workbenchId);
}
