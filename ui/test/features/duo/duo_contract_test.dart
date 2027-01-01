import 'package:egeon_deck/core/adapters/organization_feed.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_errand.dart';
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
    final seen = await first;
    final duo = seen.duos.single;

    final drawing = seen.drawings.single;
    expect(drawing.workbench, '1a2b3c4d');
    expect(drawing.cards.map((card) => card.id), ['claude', 'sh']);
    expect(drawing.links.single.b, 'sh');
    expect(drawing.working, {'claude'});
    expect(drawing.asking, isEmpty);

    expect((duo.id, duo.name, duo.profile.face), ('egeon', 'Egeon', 'dragao'));
    expect(duo.profile.projects, ['p1']);
    expect(duo.profile.workspaces, ['w1']);
    expect(duo.profile.limit, 3);
    expect(duo.profile.tone, DuoTone.warm);
    expect(
      (duo.profile.routineModel, duo.profile.maestroModel),
      ('haiku', null),
    );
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
    expect((job.waits, job.inPlace, job.stays), (null, false, false));

    final [_, queued, landing, standby, ready, merged, paused, plan] =
        duo.jobs;
    expect(queued.state, DuoJobState.queued);
    expect(
      queued.waits,
      isA<DuoWaitAfter>().having((w) => w.jobs, 'quem', ['chat-rapido']),
    );
    expect((paused.pause, job.pause), (DuoPause.deciding, null));
    expect(landing.state, DuoJobState.landing);
    expect(landing.link, 'https://github.com/exemplo/app/pull/7');
    expect(landing.items.single.state, DuoItemState.waived);
    expect(standby.state, DuoJobState.standby);
    expect((standby.inPlace, standby.stays), (true, true));

    expect(
      (job.result?.tab, job.result?.web),
      ('http://localhost:5173/chat', true),
    );
    expect((queued.result, job.closedAt), (null, null));
    expect(ready.checks.single.text, startsWith('Abra Contato'));
    expect(ready.checks.single.seen, true);
    expect(merged.kept, contains('notas.txt'));
    expect(merged.closedAt, 1798000100000);
    expect((plan.state, plan.apart), (DuoJobState.done, true));
    expect(plan.result?.tab, 'preview:docs/plano.md');
    expect(merged.apart, false);
    expect(
      (duo.showing?.job, duo.showing?.state),
      ('contato', DuoShowState.failed),
    );
    expect(duo.showing?.why, startsWith('nada respondeu'));

    expect(duo.lines.first.mine, true);
    expect(duo.lines.skip(1).any((l) => l.mine), false);
    expect(duo.lines[1].card?.kind, DuoCardKind.task);
    expect(duo.lines[1].card?.job, 'chat-rapido');
    expect(duo.lines[2].card?.routine, 'issues-novas');
    expect(duo.lines[2].card?.suggests, true);
    final errand = duo.errand(duo.lines[3].card?.errand);
    expect(duo.lines[3].card?.kind, DuoCardKind.errand);
    expect((errand?.bench, errand?.node), ('Site', 'claude'));
    expect(errand?.text, 'Em que pé está o menu?');
    expect(
      (errand?.state, errand?.back),
      (DuoErrandState.back, 'Falta só o rodapé.'),
    );
    expect(duo.lines[4].card?.kind, DuoCardKind.benches);
    expect(duo.lines[4].card?.benches, ['1a2b3c4d', '3c4d5e6f']);
    expect(duo.lines[5].card?.kind, DuoCardKind.remove);
    expect(duo.lines[5].card?.name, 'Site');
    expect(duo.lines[6].card?.kind, DuoCardKind.memory);
    expect(duo.lines[6].card?.fact, 1);
    expect(duo.lines[6].card?.text, 'Comentar em issue sem perguntar');
    expect(duo.lines[7].card?.kind, DuoCardKind.kept);
    expect(duo.lines[7].card?.job, 'rodape');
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
      'duo_say': () => repository.say(
        'egeon',
        'O chat demora para abrir',
        images: ['/Users/eu/Desktop/print.png'],
      ),
      'duo_adopt': () => repository.adopt('egeon', '1a2b3c4d'),
      'duo_answer': () =>
          repository.answer('egeon', 'chat-rapido', 'Pode apagar'),
      'duo_task': () => repository.move('egeon', 'chat-rapido', DuoMove.merge),
      'duo_show': () => repository.show('egeon', 'chat-rapido'),
      'duo_check': () =>
          repository.check('egeon', 'chat-rapido', 0, seen: true),
      'ui_duo': () => repository.look('egeon'),
      'ui_duo_nenhum': () => repository.look(null),
      'duo_forget': () => repository.forget('egeon', 1, back: true),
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

  test('o registro da tarefa volta em ordem', () async {
    List<DuoHappened>? entries;
    final sent = await harness.sent(
      () async => entries = await repository.history('egeon', 'chat-rapido'),
      reply: {...loadProtocolFixture('replies')['duo_history']!}..remove('re'),
    );
    expect(sent, withoutId(commands['duo_history']!));
    expect(entries?.map((e) => e.text), ['Você pediu', 'Entrou na main']);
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
