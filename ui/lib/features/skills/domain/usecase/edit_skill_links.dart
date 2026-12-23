import '../entities/skills_board.dart';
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

  /// "Passar para todos os agentes": vincula à bancada, tira de cada nó que a
  /// tinha só para si e a religa em quem a desligou. Vincula antes de tirar:
  /// se o core recusar no meio, ninguém fica sem ela.
  Future<void> shareWithAll(SkillsBoard board, String name) async {
    await _repository.link(workbenchId, name);
    for (final n in board.nodes) {
      if (n.links.linked.contains(name)) {
        await _repository.unlink(workbenchId, name, node: n.node);
      }
      if (n.links.off.contains(name)) {
        await _repository.toggle(workbenchId, name, on: true, node: n.node);
      }
    }
  }

  /// De um agente para outro.
  Future<void> move(
    String name, {
    required String from,
    required String to,
  }) async {
    await _repository.link(workbenchId, name, node: to);
    await _repository.unlink(workbenchId, name, node: from);
  }

  /// De todos os agentes para um só.
  Future<void> keepOnly(SkillsBoard board, String name, String node) async {
    await _repository.link(workbenchId, name, node: node);
    await _repository.unlink(workbenchId, name);
    for (final n in board.nodes) {
      if (n.node != node && n.links.linked.contains(name)) {
        await _repository.unlink(workbenchId, name, node: n.node);
      }
    }
  }

  Future<void> toggle(String name, {required bool on, String? node}) =>
      _repository.toggle(workbenchId, name, on: on, node: node);

  /// Várias de uma vez, na bancada inteira.
  Future<void> toggleAll(List<String> names, {required bool on}) async {
    for (final name in names) {
      await _repository.toggle(workbenchId, name, on: on);
    }
  }
}
