import 'dart:ui';

import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_deck/features/template/domain/entities/template_board.dart';
import 'package:egeon_deck/features/template/domain/errors/template_error.dart';
import 'package:egeon_deck/features/template/domain/repository/socket_template_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

/// O contrato do template aberto (decisão 117) contra as fixtures do core.
void main() {
  late SocketHarness harness;
  late SocketTemplateRepository repository;
  final commands = loadProtocolFixture('commands');
  final replies = loadProtocolFixture('replies');
  const draft = '7e3f0a11';
  const frame = Rect.fromLTWH(40, 60, 720, 460);
  const link = EdgeLink(a: 'claude', b: 'sh', aToB: true, bToA: false);

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketTemplateRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test('assina o template e lê nome, nós e ligações', () async {
    final first = repository.watch(draft).first;
    await pump();
    expect(harness.connection.sent.single['topic'], 'template/$draft');
    harness.connection.say(loadProtocolFixture('events')['template']!);
    final board = await first;

    expect((board.name, board.origin, board.dirty), ('dupla', 'dupla', true));
    final agent = board.nodes.first;
    expect(agent.kind, NodeKind.agent);
    expect((agent.cliName, agent.model), ('Claude Code', 'opus'));
    expect((agent.role, agent.rules), ('dono do core', 'português'));
    expect(agent.frame, const Rect.fromLTWH(120, 80.5, 640, 420));
    expect(agent.port, isTrue);
    expect(agent.linkable, ['sh']);
    expect(board.nodes[1].folder, '../nexus-backend');
    expect(board.nodes[2].url, 'https://docs.rs');
    expect(board.links.last.maxSends, 2);
    expect((board.summary.agents, board.summary.shells), (1, 1));
  });

  final open = {'draft': draft};
  final gestures = <String, (Future<Object?> Function(), Map<String, Object?>)>{
    'template_open_novo': (() => repository.open(const BlankTemplate()), open),
    'template_open': (
      () => repository.open(const SavedTemplate('dupla')),
      open,
    ),
    'template_open_bancada': (
      () => repository.open(const BenchCopy('1a2b3c4d')),
      open,
    ),
    'template_edit_rename': (() => repository.rename(draft, 'dupla'), {}),
    'template_edit_add': (
      () => repository.add(draft, frame, component: 'revisor'),
      {'node': 'revisor'},
    ),
    'template_edit_add_terminal': (
      () => repository.add(draft, frame),
      {'node': 'sh'},
    ),
    'template_edit_set_shell': (
      () => repository.setShell(
        draft,
        'sh',
        name: 'dev',
        command: 'pnpm dev',
        folder: 'web',
      ),
      {'node': 'dev'},
    ),
    'template_edit_place': (() => repository.place(draft, {'sh': frame}), {}),
    'template_edit_remove': (() => repository.remove(draft, 'sh'), {}),
    'template_edit_link': (() => repository.link(draft, 'claude', 'sh'), {}),
    'template_edit_unlink': (() => repository.unlink(draft, link), {}),
    'template_edit_turn': (() => repository.turn(draft, link), {}),
    'template_edit_limit': (() => repository.limit(draft, link, 5), {}),
    'template_close': (() => repository.close(draft), {}),
  };
  for (final MapEntry(key: name, value: (act, reply)) in gestures.entries) {
    test('$name sai como o core espera', () async {
      expect(await harness.sent(act, reply: reply), withoutId(commands[name]!));
    });
  }

  test('salvar diz se o nome é de outro', () async {
    Map<String, Object?> body(String name) => withoutId(replies[name]!)
      ..remove('re')
      ..remove('ok');
    late TemplateSaved saved;
    final sent = await harness.sent(
      () async => saved = await repository.save(draft, replace: true),
      reply: body('template_saved'),
    );
    expect(sent, withoutId(commands['template_save']!));
    expect(saved, (name: 'dupla', exists: false));
    await harness.sent(
      () async => saved = await repository.save(draft, replace: false),
      reply: body('template_saved_exists'),
    );
    expect(saved.exists, isTrue);
  });

  test('a recusa do core chega com o texto dele', () async {
    await expectLater(
      harness.sent(
        () => repository.rename(draft, ''),
        ok: false,
        reply: {'error': 'o template pede um nome'},
      ),
      throwsA(
        isA<TemplateRefused>().having(
          (e) => e.message,
          'message',
          'o template pede um nome',
        ),
      ),
    );
  });
}
