import '../entities/assistant_settings.dart';
import '../repository/assistant_repository.dart';

/// Ler e trocar a IA do Egeon.
class EditAssistant {
  const EditAssistant(this._repository);

  final AssistantRepository _repository;

  Future<AssistantSettings> settings() => _repository.settings();

  Future<void> call(AssistantChoice choice) => _repository.choose(choice);
}
