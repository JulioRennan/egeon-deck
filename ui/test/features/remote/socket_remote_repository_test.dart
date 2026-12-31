import 'package:egeon_deck/features/remote/domain/entities/remote_access.dart';
import 'package:egeon_deck/features/remote/domain/errors/remote_error.dart';
import 'package:egeon_deck/features/remote/domain/repository/socket_remote_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/socket_fixture_harness.dart';

/// O acesso remoto contra as fixtures do core.
void main() {
  late SocketHarness harness;
  late SocketRemoteRepository repository;
  final commands = loadProtocolFixture('commands');
  final events = loadProtocolFixture('events');

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketRemoteRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test('lê o estado, o código e quem pede para entrar', () {
    final shown = RemoteAccess.fromMap(events['remote']!);
    expect(shown.enabled, isTrue);
    expect(shown.devices, isNotEmpty);
    final code = RemoteAccess.fromMap(events['remote_pairing']!).pairing!;
    expect(code.qr, isNotEmpty);
    expect(code.link, startsWith('egeon://pair?'));
    expect(code.expiresAt, isNotNull);
    final asking = RemoteAccess.fromMap(events['remote_asking']!).pairing!;
    expect(asking.asking, isNotEmpty);
    expect(asking.replaces, isNotEmpty);
    expect(asking.qr, isEmpty);
  });

  test('cada pedido sai como o core espera', () async {
    Map<String, Object?> wire(String name) => withoutId(commands[name]!);
    Object? arg(String name, String field) => commands[name]![field];
    expect(
      await harness.sent(
        () => repository.confirm(
          accept: arg('remote_confirm', 'accept')! as bool,
        ),
      ),
      wire('remote_confirm'),
    );
    expect(
      await harness.sent(
        () => repository.disconnect(
          arg('remote_disconnect', 'device')! as String,
        ),
      ),
      wire('remote_disconnect'),
    );
    expect(
      await harness.sent(
        () => repository.revoke(arg('remote_revoke', 'device')! as String),
      ),
      wire('remote_revoke'),
    );
    expect(
      await harness.sent(
        () => repository.rename(
          arg('remote_rename', 'device')! as String,
          arg('remote_rename', 'name')! as String,
        ),
      ),
      wire('remote_rename'),
    );
    expect(
      await harness.sent(
        () => repository.pair(on: arg('remote_pair', 'on')! as bool),
      ),
      wire('remote_pair'),
    );
  });

  test(
    'a recusa vem com o texto do core',
    () => expectLater(
      harness.sent(
        () => repository.test('wss://x'),
        ok: false,
        reply: {'error': 'o relay não respondeu'},
      ),
      throwsA(
        isA<RemoteRefused>().having(
          (e) => e.message,
          'message',
          'o relay não respondeu',
        ),
      ),
    ),
  );
}
