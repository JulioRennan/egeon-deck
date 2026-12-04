import 'package:egeon_deck/core/adapters/organization_feed.dart';
import 'package:egeon_deck/features/goto/domain/errors/goto_error.dart';
import 'package:egeon_deck/features/goto/domain/repository/socket_goto_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/socket_fixture_harness.dart';

// Os gestos da paleta são rotas que o core já tinha: abrir a bancada e pôr a
// visão de chat.
void main() {
  late SocketHarness harness;
  late SocketGotoRepository repository;

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketGotoRepository(OrganizationFeed(harness.client));
  });

  tearDown(() => harness.dispose());

  test('abrir manda open_workbench', () async {
    final sent = await harness.sent(() => repository.open('1a2b'));
    expect(sent, {'cmd': 'open_workbench', 'workbench': '1a2b'});
  });

  test('ver o chat manda set_workbench com a visão', () async {
    final sent = await harness.sent(() => repository.showChat('1a2b'));
    expect(sent, {'cmd': 'set_workbench', 'workbench': '1a2b', 'view': 'chat'});
  });

  test('a recusa do core vira GotoRefused com o texto dele', () async {
    await expectLater(
      harness.sent(
        () => repository.open('x'),
        ok: false,
        reply: {'error': 'bancada desconhecida'},
      ),
      throwsA(
        isA<GotoRefused>().having(
          (e) => e.message,
          'message',
          'bancada desconhecida',
        ),
      ),
    );
  });
}
