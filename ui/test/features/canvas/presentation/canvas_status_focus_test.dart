import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';

import '../../../support/in_memory_canvas_repository.dart';

import 'package:egeon_deck/features/node/card/domain/entities/card_activity.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/spinner.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/eg/status_dot.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_state.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/protocol_fixtures.dart';
import '../../../support/pump_canvas.dart';

/// O cabeçalho pronto do core (glifo, rótulo, tom, fila) e o foco da interface.
void main() {
  Finder card(String id) => find.byKey(ValueKey('card-$id'));

  CanvasCard agent(
    String id,
    double x, {
    CardActivity? activity,
    bool maestro = false,
  }) => CanvasCard(
    id: id,
    kind: NodeKind.agent,
    title: id,
    frame: Rect.fromLTWH(x, 300, 720, 460),
    activity: activity ?? CardActivity.none,
    maestro: maestro,
  );

  group('o que o cabeçalho diz ao lado da etiqueta', () {
    test('só o que a etiqueta não diz', () {
      expect(
        const CardActivity(
          state: 'working',
          label: 'trabalhando',
          pending: 2,
        ).detail,
        '2 na fila',
      );
      expect(
        const CardActivity(state: 'asking', label: 'precisa de você').detail,
        isEmpty,
      );
      expect(
        const CardActivity(
          state: 'awaiting',
          label: 'aguardando back, painel',
          waitingOn: ['back', 'painel'],
        ).detail,
        'esperando back, painel',
      );
      expect(
        const CardActivity(
          state: 'retrying',
          label: 'tentando de novo às 14:05 (2/3)',
        ).detail,
        'às 14:05 (2/3)',
      );
      expect(
        const CardActivity(
          state: 'failed',
          label: 'falhou — 529',
          error: '529',
        ).detail,
        '529',
      );
      expect(CardActivity.none.detail, isEmpty);
    });

    test('lê glifo, tom e fila da fixture do core', () {
      final nodes = (loadProtocolFixture('events')['nodes']!['nodes']! as List)
          .cast<Map<String, Object?>>();
      final asking = CardActivity.fromMap(
        nodes[0]['activity'] as Map<String, Object?>,
      );
      expect(asking.glyph, ActivityGlyph.dot);
      expect(asking.tone, ActivityTone.orange);
      expect(asking.label, 'precisa de você');
      expect(asking.needsAttention, isTrue);

      final working = CardActivity.fromMap(
        nodes[1]['activity'] as Map<String, Object?>,
      );
      expect(working.glyph, ActivityGlyph.spinner);
      expect(working.tone, isNull);
      expect(working.pending, 2);
      expect(working.detail, '2 na fila');
    });

    test('glifo ou tom desconhecido não derruba a tela', () {
      final activity = CardActivity.fromMap({'glyph': 'novo', 'tone': 'roxo'});
      expect(activity.glyph, isNull);
      expect(activity.tone, isNull);
    });
  });

  group('o ponto de estado do cabeçalho', () {
    test('cada estado do core tem o seu no DS', () {
      Status of(String state) => cardStatus(CardActivity(state: state));
      expect(of('starting'), Status.running);
      expect(of('working'), Status.running);
      expect(of('waiting'), Status.success);
      expect(of('asking'), Status.attention);
      expect(of('background'), Status.background);
      expect(of('awaiting'), Status.waiting);
      expect(of('retrying'), Status.retrying);
      expect(of('failed'), Status.danger);
      expect(of('dead'), Status.dead);
      expect(of('ready'), Status.idle);
      expect(cardStatus(CardActivity.none), Status.idle);
      // Estado que este app não conhece: a regra de atenção é do core.
      expect(
        cardStatus(const CardActivity(state: 'novo', needsAttention: true)),
        Status.attention,
      );
    });

    testWidgets('cada card mostra o estado dele', (tester) async {
      final repo = InMemoryCanvasRepository(
        cards: [
          agent(
            'a',
            200,
            activity: const CardActivity(
              state: 'asking',
              needsAttention: true,
              label: 'precisa de você',
              glyph: ActivityGlyph.dot,
              tone: ActivityTone.orange,
            ),
          ),
          agent(
            'b',
            1100,
            activity: const CardActivity(
              state: 'working',
              label: 'trabalhando',
              glyph: ActivityGlyph.spinner,
              pending: 2,
            ),
          ),
        ],
        links: const [],
      );
      await pumpCanvas(tester, repo);

      Status statusOf(String id) => tester
          .widget<StatusDot>(
            find.descendant(of: card(id), matching: find.byType(StatusDot)),
          )
          .status;
      expect(statusOf('a'), Status.attention);
      expect(statusOf('b'), Status.running);
      expect(
        find.descendant(of: card('b'), matching: find.byType(Spinner)),
        findsOneWidget,
        reason: 'trabalhando gira',
      );
    });
  });

  testWidgets('o maestro leva a coroa e a etiqueta; a borda é a de todos', (
    tester,
  ) async {
    final repo = InMemoryCanvasRepository(
      cards: [agent('m', 200, maestro: true), agent('n', 1100)],
      links: const [],
    );
    await pumpCanvas(tester, repo);
    Finder inside(String id, Finder what) =>
        find.descendant(of: card(id), matching: what);
    final crown = find.byWidgetPredicate(
      (w) => w is EgIcon && w.icon == EgIcons.crown,
    );
    expect(inside('m', find.text('maestro')), findsOneWidget);
    expect(inside('m', crown), findsOneWidget);
    expect(inside('n', find.text('maestro')), findsNothing);
    expect(inside('n', crown), findsNothing);
    for (final id in ['m', 'n']) {
      final frame =
          tester
                  .widgetList<DecoratedBox>(
                    inside(id, find.byType(DecoratedBox)),
                  )
                  .first
                  .decoration
              as BoxDecoration;
      expect(
        (frame.border! as Border).top.color,
        EgeonColors.dark.lineStrong,
        reason: id,
      );
    }
  });

  group('foco da interface (ui_focus)', () {
    testWidgets(
      'clicar no card avisa o core uma vez; outro card avisa de novo',
      (tester) async {
        final repo = InMemoryCanvasRepository(
          cards: [agent('a', 200), agent('b', 1100)],
          links: const [],
        );
        await pumpCanvas(tester, repo);

        await tester.tapAt(tester.getTopLeft(card('a')) + const Offset(60, 20));
        await tester.pump();
        await tester.tapAt(tester.getTopLeft(card('a')) + const Offset(80, 20));
        await tester.pump();
        expect(repo.focuses, hasLength(1), reason: 'o mesmo card não repete');
        expect(repo.focuses.single.appActive, isTrue);
        expect(repo.focuses.single.nodeId, 'a');
        expect(repo.focuses.single.workbenchId, 'bancada');
        expect(
          repo.focuses.single.window,
          const Size(1200, 800),
          reason: 'o core usa o tamanho da área para o frame padrão',
        );

        await tester.tapAt(tester.getTopLeft(card('b')) + const Offset(60, 20));
        await tester.pump();
        expect(repo.focuses.map((f) => f.nodeId), ['a', 'b']);
      },
    );

    testWidgets(
      'a janela mudou com um nó em foco: o core recebe o tamanho novo',
      (tester) async {
        final repo = InMemoryCanvasRepository(
          cards: [agent('a', 200)],
          links: const [],
        );
        await pumpCanvas(tester, repo);
        await tester.tapAt(tester.getTopLeft(card('a')) + const Offset(60, 20));
        await tester.pump();
        expect(repo.focuses, hasLength(1));

        tester.view.physicalSize = const Size(1000, 700);
        await tester.pump();
        await tester.pump();
        expect(repo.focuses, hasLength(1), reason: 'espera o arrasto parar');
        await tester.pump(const Duration(milliseconds: 400));
        expect(repo.focuses, hasLength(2));
        expect(repo.focuses.last.nodeId, 'a');
        expect(repo.focuses.last.window, const Size(1000, 700));
      },
    );

    testWidgets('o app vai para trás e volta: o core sabe, com o nó em foco', (
      tester,
    ) async {
      final repo = InMemoryCanvasRepository(
        cards: [agent('a', 200)],
        links: const [],
      );
      await pumpCanvas(tester, repo);
      await tester.tapAt(tester.getTopLeft(card('a')) + const Offset(60, 20));
      await tester.pump();
      expect(repo.focuses, hasLength(1));

      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(repo.focuses, hasLength(2));
      expect(
        repo.focuses.last.appActive,
        isFalse,
        reason: 'atrás, o aviso vira notificação do sistema',
      );
      expect(repo.focuses.last.nodeId, 'a');

      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(repo.focuses, hasLength(2), reason: 'continua atrás');

      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(repo.focuses, hasLength(3));
      expect(repo.focuses.last.appActive, isTrue);
      expect(repo.focuses.last.nodeId, 'a');

      await tester.tapAt(tester.getTopLeft(card('a')) + const Offset(80, 20));
      await tester.pump();
      expect(repo.focuses, hasLength(3), reason: 'o mesmo card não repete');
    });
  });
}
