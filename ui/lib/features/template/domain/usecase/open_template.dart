import '../entities/template_board.dart';
import '../repository/template_repository.dart';

/// Abre um template no modo canvas e o fecha sem salvar.
class OpenTemplate {
  const OpenTemplate(this._repository);

  final TemplateRepository _repository;

  /// O id do template aberto.
  Future<String> call(TemplateSource source) => _repository.open(source);

  Future<void> close(String draft) => _repository.close(draft);
}
