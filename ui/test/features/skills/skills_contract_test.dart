import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_look.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_client/features/skills/domain/errors/skills_error.dart';
import 'package:egeon_client/features/skills/domain/repository/socket_skills_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/skills_fixtures.dart';
import '../../support/socket_fixture_harness.dart';

/// O contrato das skills (decisão 93, docs/migracao/contrato-skills.md): o
/// tópico e os comandos `skill_*`, como a UI os lê e escreve.
void main() {
  late SocketHarness harness;
  late SocketSkillsRepository repository;

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketSkillsRepository(harness.client);
  });
  tearDown(() => harness.dispose());

  test(
    'assina skills/<bancada> e lê o quadro do exemplo do contrato',
    () async {
      final first = repository.watch('1a2b3c4d').first;
      await pump();
      expect(harness.connection.sent.single['topic'], 'skills/1a2b3c4d');
      harness.connection.say(contractSkillsEvent());
      final board = await first;

      expect(board.library.map((s) => s.name), [
        'revisao-de-pr',
        'escrever-testes',
        'rust-ffi',
      ]);
      expect(board.library.map((s) => s.source), [
        SkillSource.egeon,
        SkillSource.imported,
        SkillSource.repo,
      ]);
      expect(board.library.first.files, ['SKILL.md', 'checklist.md']);
      expect(board.library.first.editable, isTrue);
      expect(board.library[1].config, '/Users/x/.claude-personal');
      expect(board.library[1].editable, isFalse);
      expect(board.workbench.linked, ['flutter-widgets-egeon']);
      expect(board.workbench.off, ['docs-pt-br']);

      final claude = board.node('claude')!;
      expect(claude.links.linked, ['revisao-de-pr']);
      expect(claude.links.off, ['escrever-testes']);
      expect(claude.delivery, SkillDelivery.live);
      expect(claude.effective.map((e) => e.from), [
        SkillOrigin.node,
        SkillOrigin.workbench,
        SkillOrigin.global,
        SkillOrigin.repo,
        SkillOrigin.imported,
      ]);
      expect(claude.conflicts, isEmpty);
    },
  );

  test('o quadro vai e volta pelo toMap sem perder nada', () {
    final event = contractSkillsEvent()..remove('topic');
    final board = SkillsBoard.fromMap(event);
    final again = SkillsBoard.fromMap(board.toMap());
    expect(again.toMap(), board.toMap());
    expect(
      SkillsBoard.fromMap({
        'nodes': [
          {'node': 'x', 'delivery': 'index'},
          {'node': 'y', 'delivery': 'none'},
        ],
      }).nodes.map((n) => n.delivery),
      [SkillDelivery.promptIndex, SkillDelivery.none],
    );
  });

  test('skill_read lê os arquivos, SKILL.md sem frontmatter', () async {
    late SkillDocument document;
    final sent = await harness.sent(
      () async => document = await repository.read('revisao-de-pr'),
      reply: {
        'name': 'revisao-de-pr',
        'description': 'Revisa diffs',
        'global': false,
        'source': 'egeon',
        'files': [
          {'path': 'SKILL.md', 'text': '# Revisão\n1. diff'},
          {'path': 'checklist.md', 'text': '- riscos'},
        ],
      },
    );
    expect(sent, {'cmd': 'skill_read', 'name': 'revisao-de-pr'});
    expect(document.body, '# Revisão\n1. diff');
    expect(document.files.last.path, 'checklist.md');
    expect(document.editable, isTrue);
  });

  test('skill_save cria; com previous, renomeia', () async {
    expect(
      await harness.sent(
        () => repository.save(
          name: 'migracoes',
          description: 'Ao migrar',
          global: true,
          files: const [SkillFile('SKILL.md', '# M')],
        ),
      ),
      {
        'cmd': 'skill_save',
        'name': 'migracoes',
        'description': 'Ao migrar',
        'global': true,
        'files': [
          {'path': 'SKILL.md', 'text': '# M'},
        ],
      },
    );
    expect(
      (await harness.sent(
        () => repository.save(
          name: 'novo',
          previous: 'velho',
          description: '',
          global: false,
          files: const [],
        ),
      ))['previous'],
      'velho',
    );
  });

  test('skill_delete, skill_link, skill_unlink e skill_toggle', () async {
    expect(await harness.sent(() => repository.delete('x')), {
      'cmd': 'skill_delete',
      'name': 'x',
    });
    expect(await harness.sent(() => repository.link('b1', 'x')), {
      'cmd': 'skill_link',
      'workbench': 'b1',
      'name': 'x',
    });
    expect(await harness.sent(() => repository.link('b1', 'x', node: 'n')), {
      'cmd': 'skill_link',
      'workbench': 'b1',
      'name': 'x',
      'node': 'n',
    });
    expect(await harness.sent(() => repository.unlink('b1', 'x', node: 'n')), {
      'cmd': 'skill_unlink',
      'workbench': 'b1',
      'name': 'x',
      'node': 'n',
    });
    expect(await harness.sent(() => repository.toggle('b1', 'x', on: false)), {
      'cmd': 'skill_toggle',
      'workbench': 'b1',
      'name': 'x',
      'on': false,
    });
  });

  test('a recusa do core vira SkillsRefused com o texto dele', () async {
    final linking = repository.link('b1', 'x', node: 'sh');
    await pump();
    final message = harness.connection.sent.last;
    harness.connection.say({
      're': message['id'],
      'ok': false,
      'error': 'terminal shell não recebe skill',
    });
    await expectLater(
      linking,
      throwsA(
        isA<SkillsRefused>().having(
          (e) => e.message,
          'message',
          'terminal shell não recebe skill',
        ),
      ),
    );
  });

  // As fixtures que o core grava em rust/crates/egeon-core/fixtures/protocol/.
  group('as fixtures do core', () {
    final events = loadProtocolFixture('events');
    final commands = loadProtocolFixture('commands');
    final replies = loadProtocolFixture('replies');

    test('subscribe_skills e o tópico skills, lido inteiro', () async {
      final first = repository.watch('7f3c2a').first;
      await pump();
      expect(
        withoutId(harness.connection.sent.single),
        withoutId(commands['subscribe_skills']!),
      );
      final event = events['skills']!;
      harness.connection.say(event);
      final board = await first;
      final map = board.toMap();
      expect(map['library'], event['library']);
      expect(map['workbench'], event['workbench']);
      expect(map['nodes'], event['nodes']);
      expect(board.skill('revisao-de-pr')!.elsewhere, [
        'egeon-site',
        'api/claude',
      ]);
      // O shell vem à parte; os agentes trazem o pendente e o usado.
      expect(board.shells, ['sh']);
      expect(board.nodes.map((n) => n.node), ['claude', 'codex', 'script']);
      expect(board.node('claude')!.pending, ['revisao-de-pr']);
      expect(board.node('claude')!.used, ['commits-convencionais']);
      // A de fora desligada sai do que vale, mas só pega ao reiniciar.
      expect(board.node('claude')!.restart, ['escrever-testes']);
      expect(board.node('codex')!.restart, isEmpty);
    });

    test('skill_read: o comando e a resposta', () async {
      late SkillDocument document;
      final reply = {...replies['skill_read']!}..remove('re');
      final sent = await harness.sent(
        () async => document = await repository.read('revisao-de-pr'),
        reply: reply,
      );
      expect(sent, withoutId(commands['skill_read']!));
      expect(document.name, 'revisao-de-pr');
      expect(document.files.map((f) => f.path), ['SKILL.md', 'checklist.md']);
      expect(document.body, startsWith('# Revisão de PR'));
      expect(document.look?.item, 'lupa');
      expect(document.editable, isTrue);
    });

    Future<void> same(String fixture, Future<Object?> Function() act) async =>
        expect(await harness.sent(act), withoutId(commands[fixture]!));

    List<SkillFile> files(String fixture) => [
      for (final f in commands[fixture]!['files']! as List<Object?>)
        SkillFile.fromMap(f! as Map<String, Object?>),
    ];

    test('skill_save e skill_save_renomeia', () async {
      await same(
        'skill_save',
        () => repository.save(
          name: 'revisao-de-pr',
          description: 'Revisa diffs antes de abrir PR',
          global: false,
          files: files('skill_save'),
          look: const SkillLook(item: 'lupa', color: 'sand'),
        ),
      );
      await same(
        'skill_save_renomeia',
        () => repository.save(
          name: 'revisar-pr',
          previous: 'revisao-de-pr',
          description: 'Revisa diffs antes de abrir PR',
          global: true,
          files: files('skill_save_renomeia'),
        ),
      );
    });

    test('skill_look: só o item e a cor', () async {
      await same(
        'skill_look',
        () => repository.setLook(
          'revisao-de-pr',
          const SkillLook(item: 'pena', color: 'iris'),
        ),
      );
    });

    test('skill_delete, link, unlink e toggle (bancada e nó)', () async {
      await same('skill_delete', () => repository.delete('revisao-de-pr'));
      await same(
        'skill_link_bancada',
        () => repository.link('7f3c2a', 'flutter-widgets-egeon'),
      );
      await same(
        'skill_link_no',
        () => repository.link('7f3c2a', 'revisao-de-pr', node: 'claude'),
      );
      await same(
        'skill_unlink',
        () => repository.unlink('7f3c2a', 'revisao-de-pr', node: 'claude'),
      );
      await same(
        'skill_toggle_bancada',
        () => repository.toggle('7f3c2a', 'docs-pt-br', on: false),
      );
      await same(
        'skill_toggle_no',
        () => repository.toggle(
          '7f3c2a',
          'commits-convencionais',
          on: true,
          node: 'claude',
        ),
      );
    });

    for (final error in [
      'skill_erro_desconhecida',
      'skill_erro_existe',
      'skill_erro_nao_global',
      'skill_erro_shell',
    ]) {
      test('$error chega como SkillsRefused com o texto do core', () async {
        final linking = repository.link('7f3c2a', 'x', node: 'sh');
        await pump();
        final sent = harness.connection.sent.last;
        harness.connection.say({...replies[error]!, 're': sent['id']});
        await expectLater(
          linking,
          throwsA(
            isA<SkillsRefused>().having(
              (e) => e.message,
              'message',
              replies[error]!['error'],
            ),
          ),
        );
      });
    }
  });
}
