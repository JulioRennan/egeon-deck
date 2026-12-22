import '../entities/template_board.dart';
import '../repository/template_repository.dart';

/// O template aberto, inteiro a cada mudança.
class WatchTemplate {
  const WatchTemplate(this._repository);

  final TemplateRepository _repository;

  Stream<TemplateBoard> call(String draft) => _repository.watch(draft);
}
