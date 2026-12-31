import 'dart:async';

import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_profile.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_deck/features/duo/domain/errors/duo_error.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_form_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_screen_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duos_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/routine_form_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/inject_fakes.dart';
import '../../support/pump.dart';

void main() {
  late FakeDuoRepository repository;
  setUp(() => repository = FakeDuoRepository());

  const profile = DuoProfile(name: 'Aurora', face: 'fenix', projects: ['p1']);
  const form = DuoRoutineForm(
    request: 'Olha as bancadas',
    when: DuoEvery(60),
    looksAt: [DuoSource.workbenches],
  );

  group('os Duos', () {
    late DuosCubit cubit;
    setUp(() {
      repository
        ..duos = [
          duoWith(
            jobs: [
              jobWith('a', workbench: 'b1'),
              jobWith('b', workbench: 'b2', state: DuoJobState.merged),
              jobWith('c', state: DuoJobState.queued),
            ],
          ),
        ]
        ..organization = duoOrganization([duoBench('b1', 'chat')]);
      injectFakes(duo: repository);
      cubit = inject<DuosCubit>();
    });
    tearDown(() => cubit.close());

    test('juntam as tarefas com as bancadas e os projetos', () async {
      expect(cubit.state, isA<DuosWaiting>());
      await pump();
      final board = cubit.state.board;
      expect(board.benches, {'b1'}, reason: 'a que já entrou voltou a ser sua');
      expect(board.ofBench('b1')?.$2.id, 'a');
      expect(board.ofBench('b2'), isNull);
      expect(board.benchOf(board.duos.single.jobs.first)?.name, 'chat');
      expect(board.projectName('p1'), 'egeon-deck');
    });

    test('a recusa vira aviso, e quem mandou sabe que não foi', () async {
      await pump();
      repository.refuse = 'escreva alguma coisa';
      final failure = cubit.failures.first;
      expect(await cubit.say('egeon', '?'), isFalse);
      expect((await failure as DuoRefused).message, 'escreva alguma coisa');
      repository.refuse = null;
      expect(await cubit.move('egeon', 'a', DuoMove.takeOver), isTrue);
      expect(repository.calls, ['say egeon: ?', 'takeOver egeon/a']);
    });

    test('o que acabou de nascer é achado pelo nome', () async {
      await pump();
      final born = cubit.named('Aurora');
      await pump();
      repository.push([
        ...repository.duos,
        duoWith(id: 'aurora', name: 'Aurora'),
      ]);
      expect((await born)?.id, 'aurora');
    });
  });

  test('a tela: ir a uma tarefa abre as tarefas, e trocar de aba a larga', () {
    final cubit = DuoScreenCubit();
    addTearDown(cubit.close);
    cubit.show('egeon');
    expect((cubit.state as DuoScreenOpen).tab, DuoTab.talk);
    cubit.show('egeon', job: 'a');
    final open = cubit.state as DuoScreenOpen;
    expect((open.tab, open.job), (DuoTab.jobs, 'a'));
    cubit.showTab(DuoTab.memory);
    expect((cubit.state as DuoScreenOpen).job, isNull);
    cubit.hide();
    expect(cubit.state.duo, isNull);
    cubit.showTab(DuoTab.jobs);
    expect(cubit.state, isA<DuoScreenClosed>());
  });

  test('a tela: configurar e ver todos também cobrem a bancada', () {
    final cubit = DuoScreenCubit();
    addTearDown(cubit.close);
    expect(cubit.state.isOpen, isFalse);
    cubit.configure('egeon');
    expect((cubit.state.duo, cubit.state.isOpen), ('egeon', true));
    cubit.showAll();
    expect((cubit.state.duo, cubit.state.isOpen), (null, true));
    cubit.hide();
    expect(cubit.state.isOpen, isFalse);
  });

  test('o começo de frase leva à conversa e só vale para aquele Duo', () {
    final cubit = DuoScreenCubit()..show('egeon', job: 'a');
    addTearDown(cubit.close);
    cubit.draft('egeon', 'Em “a”, ');
    expect((cubit.state as DuoScreenOpen).tab, DuoTab.talk);
    expect(cubit.takeDraft('aurora'), isNull);
    expect(cubit.takeDraft('egeon'), 'Em “a”, ');
    expect(cubit.takeDraft('egeon'), isNull);
  });

  group('o formulário', () {
    late DuoFormCubit cubit;
    setUp(() {
      injectFakes(duo: repository);
      cubit = inject<DuoFormCubit>();
    });
    tearDown(() => cubit.close());

    test('mostra o que o Claude oferece e cria', () async {
      await pump();
      expect(cubit.state.agent?.available, isTrue);
      final gate = repository.gate = Completer<void>();
      final saved = cubit.save(profile);
      expect(cubit.state.isSaving, isTrue);
      expect(await cubit.save(profile), isFalse, reason: 'um pedido por vez');
      gate.complete();
      expect(await saved, isTrue);
      expect(repository.calls, ['create Aurora']);
    });

    test('com id, guarda no mesmo Duo', () async {
      await pump();
      await cubit.save(
        const DuoProfile(
          id: 'egeon',
          name: 'E',
          face: 'grifo',
          projects: ['p'],
        ),
      );
      expect(repository.calls, ['update egeon']);
    });

    test('o que não deu certo fica até você mexer', () async {
      await pump();
      repository.refuse = 'O Claude não respondeu: conta deslogada';
      expect(await cubit.save(profile), isFalse);
      expect(cubit.state, isA<DuoFormFailed>());
      expect(cubit.state.agent, isNotNull, reason: 'o que se via continua');
      cubit.edited();
      expect(cubit.state, isA<DuoFormEditing>());
    });
  });

  group('a rotina', () {
    test('testa sem criar, e mexer apaga o resultado', () async {
      injectFakes(duo: repository);
      final cubit = inject<RoutineFormCubit>((duo: 'egeon', routine: null));
      addTearDown(cubit.close);
      await cubit.attempt(form);
      expect((cubit.state as RoutineTried).result.text, 'Achou.');
      expect(repository.calls, ['try egeon/nova']);
      cubit.edited();
      expect(cubit.state, isA<RoutineEditing>());
      expect(await cubit.save(form), isTrue);
      expect(await cubit.remove(), isFalse, reason: 'ainda não existe');
      expect(repository.calls.last, 'routine egeon/nova');
    });

    test('a que existe é guardada e apagada pelo id', () async {
      injectFakes(duo: repository);
      final cubit = inject<RoutineFormCubit>((duo: 'egeon', routine: 'r1'));
      addTearDown(cubit.close);
      await cubit.save(form);
      await cubit.remove();
      expect(repository.calls, ['routine egeon/r1', 'remove egeon/r1']);
    });
  });
}
