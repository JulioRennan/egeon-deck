import '../entities/skill_document.dart';
import '../entities/skill_look.dart';
import '../repository/skills_repository.dart';

/// A biblioteca: ler, salvar e apagar uma skill.
class SkillLibrary {
  const SkillLibrary(this._repository);
  final SkillsRepository _repository;

  Future<SkillDocument> read(String name) => _repository.read(name);

  /// Sem [previous] o core cria (e recusa se o nome existe); com ele igual ao
  /// nome, edita; diferente, renomeia. [SkillDocument.files] vai inteira: o
  /// arquivo que saiu dela é apagado.
  Future<void> save(SkillDocument skill, {String? previous}) =>
      _repository.save(
        name: skill.name,
        description: skill.description,
        global: skill.global,
        files: skill.files,
        previous: previous,
        look: skill.look,
      );

  Future<void> setLook(String name, SkillLook look) =>
      _repository.setLook(name, look);

  Future<void> delete(String name) => _repository.delete(name);
}
