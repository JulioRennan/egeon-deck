import 'dart:async';

import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_deck/commons/widgets/bench_thumb.dart';
import 'package:egeon_deck/commons/widgets/eg/icon_button.dart';
import 'package:egeon_deck/commons/widgets/preview_slot.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/core/adapters/path_picker.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_drawing.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_errand.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_screen_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/page/duo_page.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_jobs.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/fake_path_picker.dart';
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
      PreviewSlot(
        builder: (asked) => Text('prévia ${asked.workbenchId} ${asked.tab}'),
        child: DuoPage(
          onBench: benches.add,
          onCreate: () => benches.add('criar'),
          onRemoveBench: (id, name) => benches.add('remover $id $name'),
        ),
      ),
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

  /// O cartão de tarefa é o mesmo na conversa e na coluna: a coluna vem depois.
  Future<void> press(WidgetTester tester, Finder at) async {
    await tester.ensureVisible(at);
    await tester.tap(at);
    await settleDuo(tester);
  }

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
      expect(tester.widget<Text>(byKey('duo-now')).data, 'Pensando');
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
      // Um na conversa e um na coluna, de cada tarefa.
      expect(find.text('Chat rápido'), findsNWidgets(2));
      expect(find.text('Menu novo'), findsNWidgets(2));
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
      expect(find.byType(DuoJobCard), findsNothing);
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
      expect(find.text('Juntar na main?'), findsOneWidget);
      await press(tester, byKey('duo-merge-menu'));
      await press(tester, byKey('duo-job-more-menu'));
      await press(tester, find.text('Já fiz o merge'));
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

    testWidgets('o item em andamento se vê com a lista fechada', (
      tester,
    ) async {
      DuoJob job(List<DuoItemState> states, {DuoPause? pause}) =>
          jobWith('chat', items: itemsIn(states), pause: pause);
      final (verified, claimed, doing, pending) = (
        DuoItemState.verified,
        DuoItemState.claimed,
        DuoItemState.doing,
        DuoItemState.pending,
      );
      await open(
        tester,
        duoWith(
          jobs: [
            job([verified, claimed, doing, doing, pending]),
          ],
        ),
      );
      for (final (i, shown) in [false, false, true, true, false].indexed) {
        expect(byKey('duo-now-chat-${i + 1}').evaluate().isNotEmpty, shown);
        expect(
          find.text('item ${i + 1}'),
          shown ? findsOneWidget : findsNothing,
        );
      }
      // Aberta, cada um aparece uma vez só, e o de agora diz que é ele.
      await tester.tap(byKey('duo-job-list-chat'));
      await settleDuo(tester);
      expect(find.text('item 3'), findsOneWidget);
      expect(find.text('Fazendo agora'), findsNWidgets(2));
      expect(find.text('Feito, falta Egeon conferir'), findsOneWidget);
    });

    testWidgets('o reprovado volta a fazer, com o motivo à vista', (
      tester,
    ) async {
      const item = DuoItem(
        id: '1',
        text: 'a busca filtra',
        state: DuoItemState.pending,
        note: 'não acha com acento',
      );
      await open(
        tester,
        duoWith(
          jobs: [
            jobWith('chat', items: [item]),
          ],
        ),
      );
      expect(byKey('duo-now-chat-1'), findsNothing);
      await tester.tap(byKey('duo-job-list-chat'));
      await settleDuo(tester);
      expect(find.text('não acha com acento'), findsOneWidget);
      expect(find.text('Fazendo agora'), findsNothing);
    });

    testWidgets('parada, diz por quê e não mostra item em andamento', (
      tester,
    ) async {
      final job = jobWith(
        'chat',
        items: itemsIn([DuoItemState.pending]),
        pause: DuoPause.asking,
      );
      await open(tester, duoWith(jobs: [job]));
      expect(find.text('Espera uma resposta'), findsWidgets);
      expect(find.text('Trabalhando'), findsNothing);
      expect(byKey('duo-now-chat-1'), findsNothing);
    });

    testWidgets('clicar no cartão abre a lista e não sai da tela', (
      tester,
    ) async {
      await open(tester, duoWith(jobs: [running]));
      for (final (at, shown) in [
        (find.text('Trabalhando').last, findsOneWidget),
        (find.text('Chat rápido'), findsNothing),
      ]) {
        await tester.tap(at);
        await settleDuo(tester);
        expect(find.text('Abre rápido'), shown);
      }
      expect(benches, isEmpty);
    });

    testWidgets('na conversa também: o cartão abre a lista ali mesmo', (
      tester,
    ) async {
      await open(
        tester,
        duoWith(
          lines: [
            said('Abri.', card: const DuoCard(DuoCardKind.bench, job: 'chat')),
          ],
          jobs: [running],
        ),
      );
      await press(tester, find.text('Chat rápido').first);
      expect(find.text('Abre rápido'), findsOneWidget);
      expect(benches, isEmpty);
    });

    testWidgets('a bancada aparece desenhada, com o time dela', (tester) async {
      repository.drawings = const [
        DuoDrawing(
          workbench: 'b1',
          cards: [
            TemplateCard(
              id: 'maestro',
              kind: NodeKind.agent,
              frame: Rect.fromLTWH(0, 0, 640, 420),
            ),
            TemplateCard(
              id: 'revisora',
              kind: NodeKind.agent,
              frame: Rect.fromLTWH(0, 0, 640, 420),
            ),
          ],
        ),
      ];
      await open(tester, duoWith(jobs: [running]));
      expect(find.byType(BenchThumb), findsOneWidget);
      expect(find.text('maestro, revisora'), findsOneWidget);
    });

    testWidgets(
      'as feitas ficam por dia, com o registro, e saem se você quiser',
      (tester) async {
        final now = DateTime.now();
        final done = jobWith(
          'feita',
          title: 'Menu novo',
          state: DuoJobState.merged,
          closed: now,
          link: 'https://x/pull/7',
        );
        final old = jobWith(
          'velha',
          title: 'Coisa antiga',
          state: DuoJobState.merged,
          closed: now.subtract(const Duration(days: 9)),
        );
        repository.happened = [
          DuoHappened(
            at: now.millisecondsSinceEpoch,
            text: 'A bancada foi apagada',
          ),
        ];
        await open(tester, duoWith(jobs: [old, done]));
        expect(find.text('Hoje'), findsOneWidget);
        expect(find.text('Menu novo'), findsOneWidget);
        expect(find.text('Coisa antiga'), findsNothing, reason: 'dia fechado');

        await press(tester, find.text('Menu novo'));
        expect(find.text('o pedido'), findsOneWidget);
        expect(find.text('A bancada foi apagada'), findsOneWidget);
        await press(tester, find.text('Ver no GitHub'));
        await press(tester, byKey('duo-hide-feita'));
        await press(tester, find.text('Desfazer'));
        expect(repository.calls, [
          'history egeon/feita',
          'open https://x/pull/7',
          'hide egeon/feita',
          'unhide egeon/feita',
        ]);
      },
    );

    testWidgets('a concluída fora da principal abre pelo histórico, sem pedir '
        'o merge', (tester) async {
      final plan = jobWith(
        'plano',
        title: 'Plano do site',
        state: DuoJobState.done,
        apart: true,
        workbench: 'sumiu',
        result: const DuoResult(tab: 'preview:plano.md'),
        delivery: const DuoDelivery(
          commit: 'abc',
          summary: 'Em plano.md e https://design/x',
        ),
        closed: DateTime.now(),
      );
      await open(tester, duoWith(jobs: [plan]));
      expect(find.text('1 feita'), findsOneWidget);
      expect(find.textContaining('Fora da main'), findsOneWidget);
      await press(tester, find.text('Plano do site'));
      expect(find.text('Aprovar merge'), findsNothing);
      await press(tester, find.text('Ver o resultado'));
      await press(tester, find.text('Abrir o link'));
      expect(repository.calls, [
        'history egeon/plano',
        'show egeon/plano',
        'open https://design/x',
      ]);
    });

    testWidgets('a bancada que ficou diz por quê, e apagar pergunta antes', (
      tester,
    ) async {
      await open(
        tester,
        duoWith(
          jobs: [
            jobWith(
              'rodape',
              state: DuoJobState.merged,
              workbench: 'b1',
              kept: 'notas.txt',
            ),
          ],
        ),
      );
      expect(find.text('A bancada chat-rapido ficou'), findsOneWidget);
      await press(tester, byKey('duo-kept-open-rodape'));
      expect(benches, ['b1']);
      await press(tester, byKey('duo-kept-clear-rodape'));
      expect(repository.calls, isEmpty);
      await press(tester, find.text('Apagar'));
      expect(repository.calls, ['clear egeon/rodape']);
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

  group('conferir o resultado', () {
    final ready = jobWith(
      'menu',
      title: 'Menu novo',
      state: DuoJobState.ready,
      workbench: 'b1',
      result: const DuoResult(tab: 'http://localhost:5173/', web: true),
      checks: const [
        DuoCheck(text: 'O menu abre', seen: true),
        DuoCheck(text: 'O menu fecha'),
      ],
    );

    testWidgets('marca o que conferiu, abre o resultado e pede ajuste', (
      tester,
    ) async {
      await open(tester, duoWith(jobs: [ready]));
      await press(tester, byKey('duo-check-menu-1'));
      await press(tester, byKey('duo-result-menu'));
      expect(repository.calls, ['check egeon/menu: 1 true', 'show egeon/menu']);
      await press(tester, byKey('duo-adjust-menu'));
      expect(typed(tester, byKey('duo-composer-egeon')), 'Em “Menu novo”, ');
    });

    testWidgets('aberto, fica ao lado da conversa com o seu sim', (
      tester,
    ) async {
      await open(
        tester,
        duoWith(
          jobs: [ready],
          showing: const DuoShowing(job: 'menu', state: DuoShowState.open),
          lines: [
            said('Pronta.', card: const DuoCard(DuoCardKind.task, job: 'menu')),
          ],
        ),
      );
      expect(find.text('prévia b1 http://localhost:5173/'), findsOneWidget);
      expect(find.text('Aberta ao lado'), findsOneWidget);
      expect(find.text('Algo errado? Diga aqui'), findsOneWidget);
      expect(find.textContaining('1 de 2', findRichText: true), findsOneWidget);
      await press(tester, byKey('duo-merge-menu').last);
      await press(tester, byKey('duo-result-close'));
      expect(repository.calls, ['merge egeon/menu', 'show egeon/nada']);
    });

    testWidgets('subindo, espera; se não subiu, diz por quê', (tester) async {
      Duo at(DuoShowState state) => duoWith(
        jobs: [ready],
        showing: DuoShowing(job: 'menu', state: state, why: 'Nada respondeu'),
      );
      await open(tester, at(DuoShowState.rising));
      expect(find.text('Subindo o site…'), findsOneWidget);
      repository.push([at(DuoShowState.failed)]);
      await settleDuo(tester);
      expect(find.text('Nada respondeu'), findsOneWidget);
      expect(find.text('Ver o resultado'), findsOneWidget);
    });
  });

  group('os cartões da conversa', () {
    testWidgets('guardou na memória: desfaz e guarda de novo', (tester) async {
      final line = said(
        '',
        card: const DuoCard(
          DuoCardKind.memory,
          fact: 3,
          text: 'Commits em português',
        ),
      );
      const fact = DuoFact(number: 3, text: 'Commits em português', at: 1);
      await open(tester, duoWith(lines: [line], memory: [fact]));
      expect(
        find.text('Guardei na memória: Commits em português'),
        findsOneWidget,
      );
      await press(tester, find.text('Desfazer'));
      repository.push([
        duoWith(lines: [line]),
      ]);
      await settleDuo(tester);
      expect(find.text('Esqueci: Commits em português'), findsOneWidget);
      await press(tester, find.text('Guardar de novo'));
      expect(repository.calls, ['forget egeon/3', 'remember egeon/3']);
    });

    testWidgets('o recado abre no que ele mandou e no que voltou', (
      tester,
    ) async {
      await open(
        tester,
        duoWith(
          lines: [said('', card: const DuoCard(DuoCardKind.errand, errand: 1))],
          errands: const [
            DuoErrand(
              id: 1,
              workbench: 'b1',
              bench: 'chat-rapido',
              node: 'claude',
              text: 'Em que pé está?',
              state: DuoErrandState.back,
              back: 'Falta o rodapé.',
            ),
          ],
        ),
      );
      expect(find.text('Respondeu'), findsOneWidget);
      expect(find.text('Falta o rodapé.'), findsNothing);
      await press(tester, byKey('duo-errand-1'));
      expect(find.text('Falta o rodapé.'), findsOneWidget);
    });

    testWidgets('remover uma bancada passa pela pergunta de sempre', (
      tester,
    ) async {
      await open(
        tester,
        duoWith(
          lines: [
            said(
              '',
              card: const DuoCard(
                DuoCardKind.remove,
                benches: ['b1'],
                name: 'chat-rapido',
              ),
            ),
          ],
        ),
      );
      await press(tester, byKey('duo-remove-b1'));
      expect(benches, ['remover b1 chat-rapido']);
      expect(repository.calls, isEmpty);
    });

    testWidgets('as fotos vão com a fala, e voltam se o core não recebeu', (
      tester,
    ) async {
      final paths = FakePathPicker()..nextImage = '/tmp/nao-existe.png';
      await open(tester, duoWith());
      Injector.singleton<PathPicker>(paths);
      await press(tester, byKey('duo-photo-add'));
      expect(byKey('duo-photo-draft-/tmp/nao-existe.png'), findsOneWidget);
      repository.refuse = 'sem espaço em disco';
      await press(tester, byKey('duo-send'));
      expect(byKey('duo-photo-draft-/tmp/nao-existe.png'), findsOneWidget);
      repository.refuse = null;
      await press(tester, byKey('duo-send'));
      expect(byKey('duo-photo-draft-/tmp/nao-existe.png'), findsNothing);
      expect(repository.calls.last, 'say egeon:  + /tmp/nao-existe.png');
    });
  });

  testWidgets('as bancadas: as dele e as suas, que podem ficar com ele', (
    tester,
  ) async {
    repository.organization = duoOrganization([
      duoBench('b1', 'chat-rapido'),
      duoBench('b2', 'minha'),
    ]);
    final screen = await open(
      tester,
      duoWith(jobs: [jobWith('chat', workbench: 'b1')]),
    );
    screen.showTab(DuoTab.benches);
    await settleDuo(tester);
    expect(byKey('duo-adopt-b1'), findsNothing);
    await press(tester, byKey('duo-adopt-b2'));
    expect(repository.calls, ['adopt egeon/b2']);
    await press(tester, find.text('minha'));
    expect(benches, ['b2']);
  });

  testWidgets('escrever muda o rosto para ouvindo', (tester) async {
    await open(tester, duoWith());
    expect(tester.widget<Text>(byKey('duo-now')).data, 'Parado');
    await tester.enterText(byKey('duo-composer'), 'O chat');
    await tester.pump();
    expect(tester.widget<Text>(byKey('duo-now')).data, 'Ouvindo você');
    await tester.enterText(byKey('duo-composer'), '');
    await tester.pump();
    expect(tester.widget<Text>(byKey('duo-now')).data, 'Parado');
  });

  testWidgets('a memória: apagar uma frase', (tester) async {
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
