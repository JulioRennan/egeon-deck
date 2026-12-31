import '../entities/template_plan.dart';
import '../repository/workbench_repository.dart';

/// "Atualizar o template de origem": o plano para o diálogo e a gravação.
/// Um template novo se salva pelo modo canvas dele (decisão 117).
class SaveBenchTemplate {
  const SaveBenchTemplate(this._repository);

  final WorkbenchRepository _repository;

  Future<TemplatePlan> plan(String id) => _repository.planTemplate(id);

  Future<String> call(String id) => _repository.saveTemplate(id);
}
