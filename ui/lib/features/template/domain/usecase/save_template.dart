import '../entities/template_board.dart';
import '../repository/template_repository.dart';

/// Grava o template aberto na biblioteca.
class SaveTemplate {
  const SaveTemplate(this._repository);

  final TemplateRepository _repository;

  Future<TemplateSaved> call(String draft, {bool replace = false}) =>
      _repository.save(draft, replace: replace);
}
