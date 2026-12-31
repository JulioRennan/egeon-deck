import 'dart:ui';

import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:egeon_client/features/library/domain/errors/library_error.dart';
import 'package:egeon_client/features/library/domain/repository/socket_library_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

/// O contrato da biblioteca (decisão 116) contra as fixtures que o core grava.
void main() {
  late SocketHarness harness;
  late SocketLibraryRepository repository;
  final commands = loadProtocolFixture('commands');

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketLibraryRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test('assina o tópico e lê os componentes e os templates', () async {
    final first = repository.watch().first;
    await pump();
    expect(harness.connection.sent.single['topic'], 'library');
    harness.connection.say(loadProtocolFixture('events')['library']!);
    final library = await first;

    final component = library.components.single;
    expect((component.name, component.nodeId), ('revisor', 'revisor'));
    expect(component.kind, NodeKind.agent);
    final template = library.templates.single;
    expect((template.agents, template.shells), (1, 1));
    expect(template.cards.map((c) => c.id), ['claude', 'sh']);
    expect(template.cards.first.avatar, 'mago');
    expect(template.cards.first.frame.topLeft.dx, 120);
    expect(template.cards.last.kind, NodeKind.shell);
    expect(template.cards.last.frame, isA<Rect>());
  });

  test('duplicar e excluir saem como o core os lê', () async {
    const parts = LibrarySection.values;
    for (final (section, name) in [
      (parts[0], 'revisor'),
      (parts[1], 'dupla'),
    ]) {
      final item = section == LibrarySection.components
          ? 'component'
          : 'template';
      expect(
        await harness.sent(
          () => repository.duplicate(section, name),
          reply: {'name': '$name-2'},
        ),
        withoutId(commands['duplicate_$item']!),
      );
      expect(
        await harness.sent(
          () => repository.remove(section, name),
          reply: {'name': name},
        ),
        withoutId(commands['remove_$item']!),
      );
    }
  });

  test('a recusa do core vira o erro da feature', () async {
    final asked = repository.remove(LibrarySection.components, 'x');
    final failure = expectLater(
      asked,
      throwsA(
        isA<LibraryRefused>().having((e) => e.message, 'message', 'sumiu'),
      ),
    );
    await pump();
    harness.connection.say({
      're': harness.connection.sent.last['id'],
      'ok': false,
      'error': 'sumiu',
    });
    await failure;
  });
}
