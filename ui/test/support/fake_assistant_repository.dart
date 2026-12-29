import 'package:egeon_deck/features/assistant/domain/entities/assistant_settings.dart';
import 'package:egeon_deck/features/assistant/domain/repository/assistant_repository.dart';

/// A IA do Egeon de mentira: dois CLIs, e guarda o que foi escolhido.
class FakeAssistantRepository implements AssistantRepository {
  final chosen = <AssistantChoice>[];

  @override
  Future<AssistantSettings> settings() async => const AssistantSettings(
    choice: AssistantChoice(
      agent: 'claude',
      config: '/h/.claude-b',
      model: 'opus',
    ),
    clis: [
      AssistantCli(
        agent: 'claude',
        name: 'Claude Code',
        configs: [AssistantConfig(path: '/h/.claude-b', label: '~/.claude-b')],
        models: ['opus', 'haiku'],
        lightModel: 'haiku',
      ),
      AssistantCli(
        agent: 'codex',
        name: 'Codex',
        models: ['mini'],
        lightModel: 'mini',
      ),
    ],
  );

  @override
  Future<void> choose(AssistantChoice choice) async => chosen.add(choice);
}
