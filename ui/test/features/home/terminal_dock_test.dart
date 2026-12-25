import 'package:egeon_deck/commons/widgets/eg/toast.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_deck/features/home/presentation/cubit/terminal_dock_cubit.dart';
import 'package:egeon_deck/features/home/presentation/widgets/terminal_dock.dart';
import 'package:egeon_deck/features/home/presentation/widgets/terminal_dock_scope.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_body.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_view.dart';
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
  bool shown = true,
  bool shellsOnly = false,
  Widget? notice,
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
        child: TerminalDock(
          shown: shown,
          shellsOnly: shellsOnly,
          notice: notice,
          child: const Focus(
            autofocus: true,
            child: SizedBox.expand(key: ValueKey('main')),
          ),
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

TerminalDockCubit _dock(WidgetTester tester) =>
    BlocProvider.of(tester.element(find.byType(TerminalDock)), listen: false);

void main() {
  testWidgets(
    'nos arquivos, só terminais comuns: sem abas nem menu de agente',
    (tester) async {
      await _mount(tester, shellsOnly: true);
      final dock = tester
          .element(find.byKey(const ValueKey('main')))
          .read<TerminalDockCubit>();
      dock.openAgent('claude');
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('terminal-dock-tab-sh1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('terminal-dock-tab-claude')),
        findsNothing,
        reason: 'com o agente se fala pela cabecinha',
      );
      await tester.tap(find.byKey(const ValueKey('terminal-dock-new')));
      await tester.pump();
      expect(find.text('Terminal de um agente'), findsNothing);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('⌃` abre o terminal com o teclado nele, e com o '
      'foco no terminal o mesmo atalho fecha sem ir ao programa', (
    tester,
  ) async {
    final terminals = await _mount(tester);
    expect(find.byType(TerminalBody), findsNothing);

    await _ctrlBackquote(tester);
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'sh1',
    );
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'terminal-dock',
      reason: 'abrir pelo atalho é para digitar no terminal',
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('terminal-dock'))).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(find.byKey(const ValueKey('main'))).dy,
      ),
      reason: 'o painel fica embaixo do conteúdo',
    );

    await _ctrlBackquote(tester);
    expect(find.byType(TerminalBody), findsNothing);
    expect(terminals.keys, isEmpty, reason: 'o ⌃` não é tecla do programa');
    expect(terminals.texts, isEmpty);
  });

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

  testWidgets('o botão abre; o + traz o agente; o × fecha', (tester) async {
    await _mount(tester);
    await tester.tap(find.byKey(const ValueKey('terminal-dock-button')));
    await tester.pump();
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'sh1',
      reason: 'sem foco no canvas, o primeiro terminal',
    );

    // O agente só ganha aba quando pedido, pelo "+" ou pela ficha dele.
    expect(
      find.byKey(const ValueKey('terminal-dock-tab-claude')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('terminal-dock-new')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('claude'));
    await tester.pump(const Duration(milliseconds: 300));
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

  testWidgets('fechado, a faixa fica no rodapé com as abas; clicar numa abre '
      'o painel nela', (tester) async {
    await _mount(tester);
    final strip = find.byKey(const ValueKey('terminal-dock'));
    final main = find.byKey(const ValueKey('main'));
    final bottom = tester.getBottomLeft(strip).dy;
    expect(tester.getSize(strip).height, lessThan(40));
    expect(tester.getRect(main).bottom, lessThan(tester.getRect(strip).top));
    expect(find.text('Terminal'), findsOneWidget);
    expect(find.byKey(const ValueKey('terminal-dock-close')), findsNothing);
    expect(find.byKey(const ValueKey('terminal-dock-divider')), findsNothing);
    expect(toastFloor.value, tester.getSize(strip).height + 1);

    await tester.tap(find.byKey(const ValueKey('terminal-dock-tab-sh1')));
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
      'sh1',
    );
    expect(tester.getBottomLeft(strip).dy, bottom, reason: 'sobe do rodapé');

    await tester.tap(find.byKey(const ValueKey('terminal-dock-button')));
    await tester.pump();
    expect(find.byType(TerminalBody), findsNothing);
    await tester.tap(find.byKey(const ValueKey('terminal-dock-open')));
    await tester.pump();
    expect(find.byType(TerminalBody), findsOneWidget);
  });

  testWidgets('com o terminal em outro lugar da tela, nem faixa nem painel', (
    tester,
  ) async {
    await _mount(tester, shown: false);
    _dock(tester).toggle();
    await tester.pump();
    expect(find.byKey(const ValueKey('terminal-dock')), findsNothing);
    expect(find.byType(TerminalBody), findsNothing);
    expect(toastFloor.value, 0);
  });

  testWidgets('maximizado cobre a conversa sem remontá-la nem o terminal, e o '
      'aviso fica à vista', (tester) async {
    await _mount(
      tester,
      notice: const SizedBox(key: ValueKey('notice'), height: 40),
    );
    _dock(tester).toggle();
    await tester.pump();
    await tester.pump();
    final main = tester.element(find.byKey(const ValueKey('main')));
    final terminal = tester.state(find.byType(TerminalView));
    expect(find.byKey(const ValueKey('notice')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('terminal-dock-maximize')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('main')), findsNothing);
    expect(
      tester.element(find.byKey(const ValueKey('main'), skipOffstage: false)),
      same(main),
    );
    expect(tester.state(find.byType(TerminalView)), same(terminal));
    expect(find.byKey(const ValueKey('notice')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('terminal-dock-maximize')));
    await tester.pump();
    expect(find.byKey(const ValueKey('main')), findsOneWidget);
    expect(tester.state(find.byType(TerminalView)), same(terminal));
  });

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
