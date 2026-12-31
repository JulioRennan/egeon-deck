import 'package:egeon_deck/features/voice/domain/entities/voice_conversation.dart';
import 'package:egeon_deck/features/voice/domain/repository/socket_voice_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

/// O tópico `voice_mode` contra as fixtures do core.
void main() {
  late SocketHarness harness;
  late SocketVoiceRepository repository;
  final commands = loadProtocolFixture('commands');
  final events = loadProtocolFixture('events');

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketVoiceRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test('lê a conversa e o modo fechado', () async {
    final seen = <VoiceConversation?>[];
    final sub = repository.watch().listen(seen.add);
    await pump();
    expect(
      withoutId(harness.connection.sent.single),
      withoutId(commands['subscribe_voice_mode']!),
    );
    harness.connection
      ..say(events['voice_mode_fechado']!)
      ..say(events['voice_mode_falando']!);
    await pump();
    expect(seen.first, isNull);
    final talk = seen.last!;
    expect(talk.phase, VoicePhase.speaking);
    expect(talk.partner.label, 'claude · nexus');
    expect(talk.options.map((o) => o.label), ['Feminina', 'Masculina']);
    expect(talk.heard, 'Terminou a revisão?');
    harness.connection.say(events['voice_mode_duo_ouvindo']!);
    await pump();
    expect(seen.last!.partner, isA<VoiceWithDuo>());
    await sub.cancel();
  });

  test('os gestos são os comandos do core', () async {
    final gestures = {
      'voice_mode_start': () =>
          repository.start(workbenchId: '1a2b3c4d', nodeId: 'claude'),
      'voice_mode_duo': () =>
          repository.startDuo(commands['voice_mode_duo']!['duo']! as String),
      'voice_mode_stop': repository.stop,
      'voice_mode_interrupt': repository.interrupt,
      'voice_mode_mute': () => repository.setMuted(on: true),
      'voice_mode_voice': () => repository.chooseVoice('male'),
    };
    for (final MapEntry(:key, :value) in gestures.entries) {
      expect(await harness.sent(value), withoutId(commands[key]!), reason: key);
    }
  });
}
