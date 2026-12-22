import '../entities/skill_document.dart';
import '../entities/skills_board.dart';

/// As skills falando com o core Rust. Falhas saem como `SkillsError`.
abstract interface class SkillsRepository {
  /// O quadro da bancada [workbenchId]: inteiro a cada mudança.
  Stream<SkillsBoard> watch(String workbenchId);

  Future<SkillDocument> read(String name);

  /// Cria ou edita; com [previous], renomeia (os vínculos vão junto).
  Future<void> save({
    required String name,
    required String description,
    required bool global,
    required List<SkillFile> files,
    String? previous,
  });

  Future<void> delete(String name);

  /// Sem [node], a bancada inteira.
  Future<void> link(String workbenchId, String name, {String? node});

  Future<void> unlink(String workbenchId, String name, {String? node});

  /// Liga ou desliga uma global na bancada ou, com [node], no nó.
  Future<void> toggle(
    String workbenchId,
    String name, {
    required bool on,
    String? node,
  });
}
