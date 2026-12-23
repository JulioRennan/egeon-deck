import '../repository/skills_repository.dart';

/// Os vínculos das skills numa bancada: levar para a bancada ou para um nó,
/// tirar, e ligar ou desligar uma global.
class EditSkillLinks {
  const EditSkillLinks(this._repository, this.workbenchId);

  final SkillsRepository _repository;
  final String workbenchId;

  Future<void> link(String name, {String? node}) =>
      _repository.link(workbenchId, name, node: node);

  Future<void> unlink(String name, {String? node}) =>
      _repository.unlink(workbenchId, name, node: node);

  /// Tira a skill da bancada e de cada nó dela em [nodes].
  Future<void> unlinkEverywhere(String name, Iterable<String> nodes) async {
    await _repository.unlink(workbenchId, name);
    for (final node in nodes) {
      await _repository.unlink(workbenchId, name, node: node);
    }
  }

  Future<void> toggle(String name, {required bool on, String? node}) =>
      _repository.toggle(workbenchId, name, on: on, node: node);
}
