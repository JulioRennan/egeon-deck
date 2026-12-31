import 'package:egeon_deck/core/adapters/organization_feed.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_profile.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_deck/features/duo/domain/errors/duo_error.dart';
import 'package:egeon_deck/features/duo/domain/repository/socket_duo_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/protocol_fixtures.dart';
import '../../support/pump.dart';
import '../../support/socket_fixture_harness.dart';

/// O contrato do Duo (decisão 147) contra os exemplos que o core grava.
void main() {
  late SocketHarness harness;
  late SocketDuoRepository repository;
  final commands = loadProtocolFixture('commands');

  setUp(() async {
    harness = await SocketHarness.start();
    repository = SocketDuoRepository(
      harness.client,
      OrganizationFeed(harness.client),
    );
  });
  tearDown(() => harness.dispose());

  test('assina o tópico e lê o Duo inteiro', () async {
    final first = repository.watch().first;
    await pump();
    expect(harness.connection.sent.single['topic'], 'duos');
    harness.connection.say(loadProtocolFixture('events')['duos']!);
    final duo = (await first).single;

    expect((duo.id, duo.name, duo.profile.face), ('egeon', 'Egeon', 'dragao'));
    expect(duo.profile.projects, ['p1']);
    expect((duo.profile.model, duo.profile.effort), ('opus', 'high'));
    expect(duo.profile.config, '/Users/eu/.claude-pessoal');
    expect((duo.doing, duo.about), (DuoDoing.checking, 'chat-rapido'));
    expect((duo.thinking, duo.held), (true, false));
    expect((duo.waiting, duo.queued), (0, 1));

    final job = duo.jobs.first;
    expect((job.title, job.state), ('Chat rápido', DuoJobState.checking));
    expect((job.done, job.total), (1, 2));
    expect(
      (job.workbench, job.branch, job.base),
      ('1a2b3c4d', 'duo/chat-rapido', 'main'),
    );
    expect(job.items.map((i) => i.state), [
      DuoItemState.verified,
      DuoItemState.claimed,
    ]);
    expect(job.items.first.note, 'abriu em 80 ms');
    expect(job.items.last.technical, true);
    expect(job.delivery?.files, 6);
    expect(job.delivery?.summary, 'O chat abre do índice');
    expect(duo.jobs.last.state, DuoJobState.queued);

    expect(duo.lines.map((l) => l.mine), [true, false, false]);
    expect(duo.lines[1].card?.kind, DuoCardKind.task);
    expect(duo.lines[1].card?.job, 'chat-rapido');
    expect(duo.lines[2].card?.routine, 'issues-novas');
    expect(duo.lines[2].card?.suggests, true);
    expect(duo.memory.single.text, 'Escrever em português');

    final routine = duo.routines.single;
    expect(routine.form.when, isA<DuoAt>());
    expect(routine.form.looksAt, [DuoSource.issuesAndPrs]);
    expect(routine.form.onFind, DuoOnFind.suggest);
    expect(routine.history, [DuoRunResult.quiet, DuoRunResult.found]);
    expect(routine.last, 'Chegou a issue 41.');
  });

  test('cada comando sai como o core o lê', () async {
    DuoProfile profile(String name) =>
        DuoProfile.fromMap(commands[name]!['profile']! as Map<String, Object?>);
    DuoRoutineForm form(String name) => DuoRoutineForm.fromMap(
      commands[name]!['form']! as Map<String, Object?>,
    );
    final cases = <String, Future<Object?> Function()>{
      'duo_create': () => repository.create(profile('duo_create')),
      'duo_set': () => repository.update(profile('duo_set')),
      'duo_remove': () => repository.dismiss('egeon'),
      'duo_say': () => repository.say('egeon', 'O chat demora para abrir'),
      'duo_answer': () =>
          repository.answer('egeon', 'chat-rapido', 'Pode apagar'),
      'duo_task': () => repository.move('egeon', 'chat-rapido', DuoMove.merge),
      'ui_duo': () => repository.look('egeon'),
      'ui_duo_nenhum': () => repository.look(null),
      'duo_forget': () => repository.forget('egeon', 1),
      'duo_routine_save': () =>
          repository.saveRoutine('egeon', form('duo_routine_save')),
      'duo_routine': () => repository.actOnRoutine(
        'egeon',
        'issues-novas',
        DuoRoutineAction.pause,
      ),
    };
    for (final MapEntry(key: name, value: act) in cases.entries) {
      expect(await harness.sent(act), withoutId(commands[name]!), reason: name);
    }
  });

  test('o teste de uma rotina volta com o que ela achou', () async {
    final asked = commands['duo_routine_try']!;
    DuoRoutineTried? tried;
    final sent = await harness.sent(
      () async => tried = await repository.tryRoutine(
        'egeon',
        DuoRoutineForm.fromMap(asked['form']! as Map<String, Object?>),
        routine: 'issues-novas',
      ),
      reply: {...loadProtocolFixture('replies')['duo_routine_try']!}
        ..remove('re'),
    );
    expect(sent, withoutId(asked));
    expect(tried?.found, true);
    expect(tried?.text, startsWith('Chegou a issue 41'));
  });

  test('a recusa chega com as palavras do core', () async {
    final refused = harness.sent(
      () => repository.say('egeon', ''),
      ok: false,
      reply: {'error': 'escreva alguma coisa'},
    );
    await expectLater(
      refused,
      throwsA(
        isA<DuoRefused>().having(
          (e) => e.message,
          'o motivo',
          'escreva alguma coisa',
        ),
      ),
    );
  });
}
