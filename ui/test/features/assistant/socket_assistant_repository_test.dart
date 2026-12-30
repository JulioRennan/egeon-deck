import 'package:egeon_deck/features/assistant/domain/entities/assistant_settings.dart';
import 'package:egeon_deck/features/assistant/domain/errors/assistant_error.dart';
import 'package:egeon_deck/features/assistant/domain/repository/socket_assistant_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/socket_fixture_harness.dart';

/// A IA do Egeon contra as fixtures do core.
void main() {
  late SocketHarness harness;
  late SocketAssistantRepository repository;
  final commands = loadProtocolFixture('commands');
  final replies = loadProtocolFixture('replies');

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketAssistantRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test('lê a escolha e o que cada CLI oferece', () async {
    late AssistantSettings settings;
    final reply = {...replies['assistant_settings']!}..remove('re');
    final sent = await harness.sent(
      () async => settings = await repository.settings(),
      reply: reply,
    );
    expect(sent, withoutId(commands['assistant_settings']!));
    expect(settings.choice!.model, 'haiku');
    expect(settings.clis.map((c) => c.name), ['Claude Code', 'OpenCode']);
    expect(settings.clis.first.configs.single.label, '~/.claude-pessoal');
    expect(settings.clis.last.lightModel, isNull);
  });

  test('manda a escolha e traduz a recusa', () async {
    const choice = AssistantChoice(
      agent: 'claude',
      config: '/Users/ana/.claude-pessoal',
      model: 'haiku',
    );
    expect(
      await harness.sent(() => repository.choose(choice)),
      withoutId(commands['set_assistant']!),
    );
    await expectLater(
      harness.sent(
        () => repository.choose(choice),
        ok: false,
        reply: {'error': 'não'},
      ),
      throwsA(isA<AssistantRefused>()),
    );
  });
}
