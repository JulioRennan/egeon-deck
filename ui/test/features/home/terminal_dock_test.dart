import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_deck/features/home/presentation/cubit/terminal_dock_cubit.dart';
import 'package:egeon_deck/features/home/presentation/widgets/terminal_dock.dart';
import 'package:egeon_deck/features/home/presentation/widgets/terminal_dock_scope.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_body.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_terminal_repository.dart';
import '../../support/in_memory_canvas_repository.dart';
import '../../support/inject_fakes.dart';

const _frame = Rect.fromLTWH(0, 0, 720, 460);

const _cards = [
  CanvasCard(id: 'sh1', kind: NodeKind.shell, title: 'sh1', frame: _frame),
  CanvasCard(
    id: 'claude',
    kind: NodeKind.agent,
    title: 'claude',
    screen: 'deck.claude',
    frame: _frame,
  ),
];

Future<FakeTerminalRepository> _mount(
  WidgetTester tester, {
  bool enabled = true,
  String? follow,
  ValueListenable<String?>? following,
  String? shownAbove,
  bool shellsOnly = false,
}) async {
  final terminals = FakeTerminalRepository();
  injectFakes(
    terminals: terminals,
    canvas: InMemoryCanvasRepository(cards: [..._cards], links: const []),
  );
  await tester.pumpWidget(
    egHost(
      fill: true,
      TerminalDockScope(
        workbenchId: 'b1',
        enabled: enabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: Alignment.centerRight,
              child: TerminalDockButton(),
            ),
            Expanded(
              child: ValueListenableBuilder<String?>(
                valueListenable: following ?? ValueNotifier(follow),
                builder: (context, follow, _) => TerminalDock(
                  follow: follow,
                  shownAbove: shownAbove,
                  shellsOnly: shellsOnly,
                  child: const Focus(
                    autofocus: true,
                    child: SizedBox.expand(key: ValueKey('main')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  // Os nós da bancada chegam pelo stream do canvas, um quadro depois.
  await tester.pump();
  await tester.pump();
  return terminals;
}

Future<void> _ctrlBackquote(
  WidgetTester tester, {
  LogicalKeyboardKey key = LogicalKeyboardKey.backquote,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(
    key,
    physicalKey: PhysicalKeyboardKey.backquote,
  );
  await tester.sendKeyUpEvent(key, physicalKey: PhysicalKeyboardKey.backquote);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
  await tester.pump();
}

TerminalDockCubit _dock(WidgetTester tester) => BlocProvider.of(
  tester.element(find.byType(TerminalDockButton)),
  listen: false,
);

void main() {
  testWidgets(
    '⌃` abre o terminal do agente da conversa com o teclado nele, e com o '
    'foco no terminal o mesmo atalho fecha sem ir ao programa',
    (tester) async {
      final terminals = await _mount(tester, follow: 'claude');
      expect(find.byType(TerminalBody), findsNothing);

      await _ctrlBackquote(tester);
      expect(
        tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
        'deck.claude',
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'terminal-dock',
        reason: 'abrir pelo atalho é para digitar no terminal',
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('terminal-dock'))).dy,
        greaterThan(
          tester.getBottomLeft(find.byKey(const ValueKey('main'))).dy,
        ),
        reason: 'o painel fica embaixo do conteúdo',
      );

      await _ctrlBackquote(tester);
      expect(find.byType(TerminalBody), findsNothing);
      expect(terminals.keys, isEmpty, reason: 'o ⌃` não é tecla do programa');
      expect(terminals.texts, isEmpty);
    },
  );

  testWidgets('a crase do ABNT2 (tecla morta) vale pela tecla física', (
    tester,
  ) async {
    await _mount(tester);
    await _ctrlBackquote(tester, key: LogicalKeyboardKey.bracketLeft);
    expect(find.byType(TerminalBody), findsOneWidget);
  });

  testWidgets('no canvas o atalho não abre nada', (tester) async {
    await _mount(tester, enabled: false);
    await _ctrlBackquote(tester);
    expect(find.byType(TerminalBody), findsNothing);
  });

  testWidgets('o botão abre; a aba troca o terminal; o × fecha', (
    tester,
  ) async {
    await _mount(tester);
    await tester.tap(find.byKey(const ValueKey('terminal-dock-button')));
    await tester.pump();
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'sh1',
      reason: 'sem conversa nem foco no canvas, o primeiro terminal',
    );

    await tester.tap(find.byKey(const ValueKey('terminal-dock-tab-claude')));
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'deck.claude',
    );
    expect(find.byType(TerminalView), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('terminal-dock-close')));
    await tester.pump();
    expect(find.byType(TerminalBody), findsNothing);
  });

  testWidgets('nos arquivos: só terminais comuns, + e aumentar', (
    tester,
  ) async {
    await _mount(tester, shellsOnly: true);
    await tester.tap(find.byKey(const ValueKey('terminal-dock-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('terminal-dock-tab-sh1')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('terminal-dock-tab-claude')),
      findsNothing,
      reason: 'com o agente se fala pela cabecinha',
    );
    expect(find.byKey(const ValueKey('terminal-dock-add')), findsOneWidget);
    double height() =>
        tester.getSize(find.byKey(const ValueKey('terminal-dock'))).height;
    final normal = height();
    await tester.tap(find.byKey(const ValueKey('terminal-dock-tall')));
    await tester.pump();
    expect(height(), greaterThan(normal));
    await tester.tap(find.byKey(const ValueKey('terminal-dock-tall')));
    await tester.pump();
    expect(height(), normal);
  });

  testWidgets('mudar de conversa leva o painel ao agente dela', (tester) async {
    final following = ValueNotifier<String?>('sh1');
    addTearDown(following.dispose);
    await _mount(tester, following: following);
    _dock(tester).toggle();
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'sh1',
    );

    // O teclado no composer (aqui, o conteúdo de cima) ao trocar de conversa.
    Focus.of(tester.element(find.byKey(const ValueKey('main')))).requestFocus();
    await tester.pump();
    following.value = 'claude';
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'deck.claude',
    );
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      isNot('terminal-dock'),
      reason: 'seguir a conversa não tira o teclado do composer',
    );
  });

  testWidgets(
    'a tela que a conversa já mostra não ganha segunda vista no painel',
    (tester) async {
      await _mount(tester, follow: 'claude', shownAbove: 'deck.claude');
      _dock(tester).toggle();
      await tester.pump();
      await tester.pump();
      expect(find.byType(TerminalBody), findsNothing);
      expect(find.textContaining('já está aberto na conversa'), findsOneWidget);
    },
  );

  testWidgets('arrastar o divisor muda a altura, e ela fica', (tester) async {
    await _mount(tester);
    _dock(tester).toggle();
    await tester.pump();
    await tester.pump();
    final before = tester
        .getSize(find.byKey(const ValueKey('terminal-dock')))
        .height;
    expect(before, TerminalDockCubit.defaultHeight);

    await tester.drag(
      find.byKey(const ValueKey('terminal-dock-divider')),
      const Offset(0, -100),
    );
    await tester.pump();
    final after = tester
        .getSize(find.byKey(const ValueKey('terminal-dock')))
        .height;
    expect(after, closeTo(before + 100, 20));
    expect(_dock(tester).state.height, after);
  });
}
