import '../entities/skills_board.dart';
import '../repository/skills_repository.dart';

class WatchSkills {
  const WatchSkills(this._repository);
  final SkillsRepository _repository;

  Stream<SkillsBoard> call(String workbenchId) =>
      _repository.watch(workbenchId);
}
