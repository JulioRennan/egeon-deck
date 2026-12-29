import '../entities/assistant_settings.dart';

abstract interface class AssistantRepository {
  Future<AssistantSettings> settings();

  Future<void> choose(AssistantChoice choice);
}
