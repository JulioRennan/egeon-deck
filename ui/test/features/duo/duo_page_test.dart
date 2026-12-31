import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/icon_button.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_screen_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/page/duo_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/pump_duo.dart';

void main() {
  late FakeDuoRepository repository;
  late List<String> benches;
  setUp(() {
    benches = [];
    repository = FakeDuoRepository(
      organization: duoOrganization([duoBench('b1', 'chat-rapido')]),
    );
  });

  Future<DuoScreenCubit> open(
    WidgetTester tester,
    Duo duo, {
    Size size = const Size(1400, 900),
  }) {
    repository.duos = [duo];
    return pumpDuo(
      tester,
      repository,
      DuoPage(onBench: benches.add),
      open: duo.id,
      size: size,
    );
  }

  DuoLine said(String text, {bool mine = false, DuoCard? card, int at = 1}) =>
      DuoLine(at: at, mine: mine, text: text, card: card);

  /// O texto do campo que tem o foco do teclado.
  String typed(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .controller
      .text;

  group('a conversa à vista', () {
    void lifecycle(WidgetTester tester, AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);

    testWidgets('conta ao core ao entrar, e ao sair do app e da tela', (
      tester,
    ) async {
      addTearDown(() => lifecycle(tester, AppLifecycleState.resumed));
      final screen = await open(tester, duoWith());
      expect(repository.seen, ['egeon']);

      lifecycle(tester, AppLifecycleState.inactive);
      expect(repository.seen, ['egeon', null], reason: 'em segundo plano');
      lifecycle(tester, AppLifecycleState.resumed);
      expect(repository.seen, ['egeon', null, 'egeon']);

      screen.hide();
      await settleDuo(tester);
      expect(repository.seen, ['egeon', null, 'egeon', null]);
    });

    testWidgets('na janela estreita, outra aba não é a conversa', (
      tester,
    ) async {
      final screen = await open(tester, duoWith(), size: const Size(600, 800));
      expect(repository.seen, ['egeon']);
      screen.showTab(DuoTab.memory);
      await settleDuo(tester);
      expect(repository.seen, ['egeon', null]);
      screen.showTab(DuoTab.talk);
      await settleDuo(tester);
      expect(repository.seen, ['egeon', null, 'egeon']);
    });

    testWidgets('na larga, a conversa segue ao lado das outras abas', (
      tester,
    ) async {
      final screen = await open(tester, duoWith());
      screen.showTab(DuoTab.memory);
      await settleDuo(tester);
      expect(repository.seen, ['egeon']);
    });

    testWidgets('na volta da conexão, conta de novo', (tester) async {
      final screen = await open(tester, duoWith());
      repository.reconnect();
      await settleDuo(tester);
      expect(repository.seen, ['egeon', 'egeon']);
      screen.hide();
      await settleDuo(tester);
      repository.reconnect();
      await settleDuo(tester);
      expect(repository.seen, ['egeon', 'egeon', null]);
    });
  });

  group('a conversa', () {
    testWidgets('Enter manda, Shift+Enter quebra a linha', (tester) async {
      await open(tester, duoWith());
      await tester.enterText(byKey('duo-composer'), 'O chat demora');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(repository.calls, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settleDuo(tester);
      expect(repository.calls.single, startsWith('say egeon: O chat demora'));
      expect(typed(tester, byKey('duo-composer-egeon')), '');
    });

    testWidgets('o que o core não recebeu volta para o campo', (tester) async {
      repository.refuse = 'sem espaço em disco';
      await open(tester, duoWith());
      await tester.enterText(byKey('duo-composer'), 'O chat demora');
      await tester.pump();
      await tester.tap(byKey('duo-send'));
      await settleDuo(tester);
      expect(typed(tester, byKey('duo-composer-egeon')), 'O chat demora');
    });

    testWidgets('diz o que ele faz agora e quando está escrevendo', (
      tester,
    ) async {
      final job = jobWith('a', title: 'Chat rápido', workbench: 'b1');
      await open(
        tester,
        duoWith(
          doing: DuoDoing.listing,
          about: 'a',
          thinking: true,
          jobs: [job],
        ),
      );
      expect(find.text('Escrevendo para você'), findsOneWidget);
      expect(tester.widget<Text>(byKey('duo-now')).data, 'Montando a lista');
    });

    testWidgets('o cartão mostra a tarefa de agora, não a de antes', (
      tester,
    ) async {
      final lines = [
        said('Abri.', card: const DuoCard(DuoCardKind.task, job: 'a')),
      ];
      Duo at(List<DuoItemState> items) => duoWith(
        lines: lines,
        jobs: [jobWith('a', title: 'Chat rápido', items: itemsIn(items))],
      );
      await open(tester, at([DuoItemState.doing, DuoItemState.pending]));
      expect(find.text('0 de 2'), findsWidgets);
      repository.push([
        at([DuoItemState.verified, DuoItemState.doing]),
      ]);
      await settleDuo(tester);
      expect(find.text('0 de 2'), findsNothing);
      expect(find.text('1 de 2'), findsWidgets);
    });

    testWidgets('só o cartão mais novo de cada tarefa fica vivo', (
      tester,
    ) async {
      await open(
        tester,
        duoWith(
          lines: [
            said('Abri.', card: const DuoCard(DuoCardKind.task, job: 'a')),
            said('', card: const DuoCard(DuoCardKind.bench, job: 'a')),
            said('E outra.', card: const DuoCard(DuoCardKind.task, job: 'b')),
            said('', card: const DuoCard(DuoCardKind.delivery, job: 'a')),
          ],
          jobs: [
            jobWith('a', title: 'Chat rápido', state: DuoJobState.ready),
            jobWith('b', title: 'Menu novo'),
          ],
        ),
      );
      expect(find.text('Tarefa: Chat rápido'), findsOneWidget);
      expect(find.text('Bancada aberta: Chat rápido'), findsOneWidget);
      expect(find.textContaining('Entregue e conferida'), findsNothing);
      expect(find.text('Tarefa: Menu novo'), findsNothing);
      expect(find.text('Abrir a tarefa'), findsNWidgets(2));
    });

    testWidgets('o que foi apagado não deixa cartão vazio', (tester) async {
      await open(
        tester,
        duoWith(
          lines: [
            said('Feito.', card: const DuoCard(DuoCardKind.task, job: 'sumiu')),
          ],
        ),
      );
      expect(find.textContaining('Feito.', findRichText: true), findsOneWidget);
      expect(find.text('Abrir a tarefa'), findsNothing);
    });

    testWidgets('a sugestão da rotina pergunta até você falar', (tester) async {
      final asked = said(
        'Chegou a issue 41.',
        card: const DuoCard(DuoCardKind.routine, routine: 'r1', suggests: true),
      );
      await open(
        tester,
        duoWith(lines: [asked], routines: [routineWith('r1')]),
      );
      await tester.tap(byKey('duo-suggested-r1'));
      await settleDuo(tester);
      expect(repository.calls, ['say egeon: Pode abrir a tarefa']);
      repository.push([
        duoWith(
          lines: [asked, said('Pode abrir a tarefa', mine: true, at: 2)],
          routines: [routineWith('r1')],
        ),
      ]);
      await settleDuo(tester);
      expect(byKey('duo-suggested-r1'), findsNothing);
    });
  });

  group('o que espera você', () {
    testWidgets('a pergunta se responde na própria tarefa', (tester) async {
      await open(
        tester,
        duoWith(
          jobs: [
            jobWith(
              'fila',
              state: DuoJobState.asking,
              question: 'Some ou volta?',
            ),
          ],
        ),
      );
      expect(find.text('Some ou volta?'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: byKey('duo-answer-fila'),
          matching: find.byType(EditableText),
        ),
        'Volta',
      );
      await tester.pump();
      await tester.tap(find.text('Responder'));
      await settleDuo(tester);
      expect(repository.calls, ['answer egeon/fila: Volta']);
    });

    testWidgets('a pronta mostra para onde vai e pede o sim', (tester) async {
      await open(
        tester,
        duoWith(jobs: [jobWith('menu', state: DuoJobState.ready)]),
      );
      expect(find.text('Aprovar o merge em main'), findsOneWidget);
      await tester.tap(byKey('duo-merge-menu'));
      await tester.tap(find.text('Já fiz o merge'));
      expect(repository.calls, ['merge egeon/menu', 'merged egeon/menu']);
    });

    testWidgets('a que travou diz por quê e tenta de novo', (tester) async {
      await open(
        tester,
        duoWith(
          jobs: [
            jobWith(
              'x',
              state: DuoJobState.blocked,
              notice: 'O maestro parou de responder.',
            ),
          ],
        ),
      );
      expect(find.text('O maestro parou de responder.'), findsOneWidget);
      await tester.tap(byKey('duo-retry-x'));
      expect(repository.calls, ['retry egeon/x']);
    });

    testWidgets('encerrar pergunta antes', (tester) async {
      await open(
        tester,
        duoWith(jobs: [jobWith('x', state: DuoJobState.blocked)]),
      );
      await tester.tap(find.text('Encerrar'));
      await settleDuo(tester);
      expect(repository.calls, isEmpty);
      await tester.tap(find.text('Cancelar'));
      await settleDuo(tester);
      expect(repository.calls, isEmpty);
      await tester.tap(find.text('Encerrar'));
      await settleDuo(tester);
      await tester.tap(find.text('Encerrar').last);
      await settleDuo(tester);
      expect(repository.calls, ['drop egeon/x']);
    });
  });

  group('as tarefas', () {
    final running = jobWith(
      'chat',
      title: 'Chat rápido',
      workbench: 'b1',
      items: [
        const DuoItem(
          id: '1',
          text: 'Abre rápido',
          state: DuoItemState.verified,
          note: 'abriu em 80 ms',
        ),
        const DuoItem(
          id: '2',
          text: 'Índice novo',
          state: DuoItemState.claimed,
          technical: true,
        ),
      ],
    );

    testWidgets('a lista mostra o que já foi conferido e com que prova', (
      tester,
    ) async {
      await open(tester, duoWith(jobs: [running]));
      expect(find.text('Abre rápido'), findsNothing);
      await tester.tap(byKey('duo-job-list-chat'));
      await settleDuo(tester);
      expect(find.text('Abre rápido'), findsOneWidget);
      expect(find.textContaining('abriu em 80 ms'), findsOneWidget);
    });

    testWidgets('a bancada dela abre na bancada', (tester) async {
      await open(tester, duoWith(jobs: [running]));
      await tester.tap(byKey('duo-job-bench-chat'));
      expect(benches, ['b1']);
    });

    testWidgets('só se assume o que está andando', (tester) async {
      Future<void> more(String id) async {
        await tester.tap(byKey('duo-job-more-$id'));
        await settleDuo(tester);
      }

      await open(
        tester,
        duoWith(
          jobs: [
            running,
            jobWith('espera', state: DuoJobState.queued),
          ],
        ),
      );
      await more('espera');
      expect(find.text('Assumir'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await settleDuo(tester);
      await more('chat');
      await tester.tap(find.text('Assumir'));
      await settleDuo(tester);
      expect(repository.calls, ['takeOver egeon/chat']);

      repository.push([
        duoWith(jobs: [jobWith('chat', state: DuoJobState.withYou)]),
      ]);
      await settleDuo(tester);
      await more('chat');
      expect(find.text('Assumir'), findsNothing);
      await tester.tap(find.text('Devolver para Egeon'));
      await settleDuo(tester);
      expect(repository.calls.last, 'handBack egeon/chat');
    });

    testWidgets('a que se veio ver fica na frente, de lista aberta', (
      tester,
    ) async {
      final screen = await open(
        tester,
        duoWith(
          jobs: [
            jobWith('fila', state: DuoJobState.asking),
            running,
          ],
        ),
      );
      screen.show('egeon', job: 'chat');
      await settleDuo(tester);
      expect(find.text('Abre rápido'), findsOneWidget);
      expect(
        tester.getTopLeft(byKey('duo-job-chat-true')).dy,
        lessThan(tester.getTopLeft(byKey('duo-job-fila-false')).dy),
      );
    });
  });

  testWidgets('a memória: apagar um combinado', (tester) async {
    final screen = await open(
      tester,
      duoWith(
        memory: const [DuoFact(number: 3, text: 'Commits em português', at: 1)],
      ),
    );
    screen.showTab(DuoTab.memory);
    await settleDuo(tester);
    expect(find.text('Commits em português'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: byKey('duo-fact-3'),
        matching: find.byType(IconButton),
      ),
    );
    await settleDuo(tester);
    expect(repository.calls, ['forget egeon/3']);
  });

  group('as rotinas', () {
    Future<void> routines(WidgetTester tester, List<DuoRoutine> list) async {
      final screen = await open(tester, duoWith(routines: list));
      screen.showTab(DuoTab.routines);
      await settleDuo(tester);
    }

    testWidgets('roda agora, para e volta a rodar', (tester) async {
      await routines(tester, [
        routineWith('r1', last: 'Nada novo.'),
        routineWith('r2', name: 'Paradas', paused: true),
      ]);
      expect(find.text('Nada novo.'), findsOneWidget);
      expect(find.text('Parada'), findsOneWidget);
      for (final (id, label) in [
        ('r1', 'Rodar agora'),
        ('r1', 'Parar'),
        ('r2', 'Voltar a rodar'),
      ]) {
        await tester.tap(byKey('duo-routine-more-$id'));
        await settleDuo(tester);
        await tester.tap(find.text(label));
        await settleDuo(tester);
      }
      expect(repository.calls, [
        'run egeon/r1',
        'pause egeon/r1',
        'resume egeon/r2',
      ]);
    });

    testWidgets('nasce com o que você escolheu, depois de testar', (
      tester,
    ) async {
      await routines(tester, const []);
      await tester.tap(byKey('duo-routine-new'));
      await settleDuo(tester);
      await tester.enterText(byKey('routine-request'), 'Vê as issues');
      await tester.pump();
      await tester.tap(find.text('Todo dia'));
      await settleDuo(tester);
      await tester.enterText(byKey('routine-time'), '730');
      await tester.pump();
      await tester.tap(byKey('routine-source-issuesAndPrs'));
      await tester.pump();
      await tester.tap(byKey('routine-source-workbenches'));
      await tester.pump();
      await tester.tap(find.text('Sugere uma tarefa'));
      await settleDuo(tester);

      await tester.tap(byKey('routine-try'));
      await settleDuo(tester);
      expect(byKey('routine-tried'), findsOneWidget);
      expect(find.textContaining('Achou.'), findsOneWidget);

      await tester.ensureVisible(byKey('routine-save'));
      await tester.tap(byKey('routine-save'));
      await settleDuo(tester);
      expect(repository.calls, ['try egeon/nova', 'routine egeon/nova']);
      final form = repository.form!;
      expect(form.request, 'Vê as issues');
      final when = form.when as DuoAt;
      expect((when.days, when.time), (DuoDays.daily, '07:30'));
      expect(form.looksAt, [DuoSource.issuesAndPrs]);
      expect(form.onFind, DuoOnFind.suggest);
      expect(byKey('duo-routine-new'), findsOneWidget, reason: 'volta à lista');
    });

    testWidgets('uma hora que não existe não deixa criar', (tester) async {
      await routines(tester, const []);
      await tester.tap(byKey('duo-routine-new'));
      await settleDuo(tester);
      await tester.enterText(byKey('routine-request'), 'Vê as issues');
      await tester.enterText(byKey('routine-time'), '25:00');
      await tester.pump();
      await tester.tap(byKey('routine-save'), warnIfMissed: false);
      await settleDuo(tester);
      expect(repository.calls, isEmpty);
    });

    testWidgets('a recusa do core aparece no formulário', (tester) async {
      repository.refuse = 'já são 20 rotinas';
      await routines(tester, const []);
      await tester.tap(byKey('duo-routine-new'));
      await settleDuo(tester);
      await tester.enterText(byKey('routine-request'), 'Vê as issues');
      await tester.pump();
      await tester.tap(byKey('routine-save'));
      await settleDuo(tester);
      expect(byKey('routine-error'), findsOneWidget);
      expect(find.textContaining('já são 20 rotinas'), findsOneWidget);
    });
  });

  testWidgets('estreita, vira uma aba por vez', (tester) async {
    final screen = await open(
      tester,
      duoWith(jobs: [jobWith('chat', title: 'Chat rápido')]),
      size: const Size(820, 700),
    );
    expect(byKey('duo-composer'), findsOneWidget);
    expect(find.text('Chat rápido'), findsNothing);
    screen.showTab(DuoTab.jobs);
    await settleDuo(tester);
    expect(byKey('duo-composer'), findsNothing);
    expect(find.text('Chat rápido'), findsOneWidget);
    unawaited(screen.close());
  });
}
