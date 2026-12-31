import 'package:egeon_deck/commons/widgets/eg/spinner.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/features/sidebar/presentation/widgets/bench_signal.dart';
import 'package:egeon_deck/features/sidebar/domain/entities/sidebar_bench.dart';
import 'package:egeon_deck/commons/widgets/eg/done_check.dart';
import 'package:egeon_deck/commons/widgets/eg/hourglass.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/status_dot.dart';
import 'package:egeon_deck/commons/widgets/workspace_mark.dart';
import 'package:egeon_deck/core/domain/entities/activity_summary.dart';
import 'package:egeon_deck/features/sidebar/domain/entities/sidebar_tree.dart';
import 'package:egeon_deck/features/sidebar/domain/entities/stack_badge.dart';
import 'package:egeon_deck/features/sidebar/presentation/widgets/sidebar_item.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/theme/egeon_tokens.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/inject_fakes.dart';
import '../../support/sidebar_fixtures.dart';

const _c = EgeonColors.dark;

Widget _host(Widget child) => egHost(SizedBox(width: 320, child: child));

void main() {
  testEg(
    'workspace: 40 de altura, inicial em quadrado de 28, nome e contagem',
    (tester) async {
      await tester.pumpWidget(
        _host(
          SidebarItem.workspace(
            workspace: const SidebarWorkspace(id: 'w', name: 'duck'),
            onPressed: () {},
            onMenu: (_) {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(SidebarItem)).height, 40);
      expect(find.text('D'), findsOneWidget);
      expect(tester.getSize(find.byType(WorkspaceMark)), const Size(28, 28));
      expect(find.text('duck'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.byType(StatusDot), findsNothing);
    },
  );

  testEg('workspace: o ponto laranja aparece quando algo precisa de você', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        SidebarItem.workspace(
          workspace: const SidebarWorkspace(
            id: 'w',
            name: 'duck',
            collapsed: true,
            activity: ActivitySummary(attention: 1),
          ),
          onPressed: () {},
          onMenu: (_) {},
        ),
      ),
    );
    expect(find.byType(StatusDot), findsOneWidget);
  });

  testEg('workspace com foto cai na inicial se o arquivo não abre', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const WorkspaceMark(name: 'casa', iconPath: '/nao/existe.png')),
    );
    await tester.pump();
    expect(find.text('C'), findsOneWidget);
  });

  testEg(
    'projeto: nome em textPrimary e a contagem, que dá lugar ao + no hover',
    (tester) async {
      final project = SidebarProject(
        id: 'p',
        name: 'egeon',
        path: '~/egeon',
        benches: [bench('a'), bench('b')],
      );
      await tester.pumpWidget(
        _host(
          SidebarItem.project(
            project: project,
            owner: const SidebarWorkspace(id: 'w', name: 'W'),
            onPressed: () {},
            onMenu: (_) {},
            onAdd: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(SidebarItem)).height, 36);
      expect(find.text('2'), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('egeon')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.text('2').hitTestable(),
        findsNothing,
        reason: 'o + entra no lugar',
      );
      expect(
        tester.widget<Text>(find.text('egeon')).style!.color,
        EgeonColors.dark.textPrimary,
      );
      await mouse.removePointer();
    },
  );

  testEg('projeto sem caminho leva o alerta', (tester) async {
    await tester.pumpWidget(
      _host(
        SidebarItem.project(
          project: const SidebarProject(
            id: 'p',
            name: 'velho',
            path: '~/velho',
            pathExists: false,
            stored: true,
          ),
          owner: const SidebarWorkspace(id: 'w', name: 'W'),
          onPressed: () {},
          onMenu: (_) {},
          onAdd: () {},
        ),
      ),
    );
    final icons = tester
        .widgetList<EgIcon>(find.byType(EgIcon))
        .map((i) => i.icon.name);
    expect(icons, contains('alert'));
    expect(tester.widget<Text>(find.text('velho')).style!.color, _c.danger);
  });

  testEg('bancada: uma linha de 36; a selecionada em 600 com fundo a 12%', (
    tester,
  ) async {
    Future<void> show({required bool selected}) => tester.pumpWidget(
      _host(
        SidebarItem.bench(
          bench: bench('deck', selected: selected, color: 'red'),
          onPressed: () {},
          onMenu: (_) {},
        ),
      ),
    );
    await show(selected: false);
    expect(tester.getSize(find.byType(SidebarItem)).height, 36);
    var name = tester.widget<Text>(find.text('deck'));
    expect(name.style!.color, _c.textPrimary);
    expect(name.maxLines, 1);

    await show(selected: true);
    name = tester.widget<Text>(find.text('deck'));
    expect(name.style!.fontWeight, FontWeight.w600);
    final fills = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((d) => (d.decoration as BoxDecoration).color);
    expect(fills, contains(_c.idRose.withValues(alpha: 0.12)));
  });

  testEg('a gaveta dos guardados: "Gaveta vazia" não abre, "Gaveta · N" abre', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(DrawerRow(count: 0, open: false, onToggle: () => taps++)),
    );
    expect(find.text('Gaveta vazia'), findsOneWidget);
    await tester.tap(find.text('Gaveta vazia'));
    expect(taps, 0);
    await tester.pumpWidget(
      _host(DrawerRow(count: 2, open: false, onToggle: () => taps++)),
    );
    expect(find.text('Gaveta · 2'), findsOneWidget);
    await tester.tap(find.text('Gaveta · 2'));
    expect(taps, 1);
    expect(tester.getSize(find.byType(DrawerRow)).height, DrawerRow.height);
    expect(EgeonSize.row, 32);
  });

  testEg('o hover revela o ⋯ e o botão direito pede o menu no ponto', (
    tester,
  ) async {
    injectFakes();
    final anchors = <Rect>[];
    await tester.pumpWidget(
      _host(
        SidebarItem.bench(
          bench: bench('deck'),
          onPressed: () {},
          onMenu: anchors.add,
        ),
      ),
    );
    final opacity = tester
        .widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first)
        .opacity;
    expect(opacity, 0);
    await tester.tapAt(
      tester.getCenter(find.text('deck')),
      buttons: kSecondaryButton,
    );
    expect(anchors.single.width, 0, reason: 'âncora é um ponto');
  });

  group('o sinal da bancada', () {
    Future<void> show(
      WidgetTester tester,
      SidebarBench b, {
      bool showIdle = false,
    }) => tester.pumpWidget(_host(BenchSignal(b, showIdle: showIdle)));

    testEg('um só, na ordem: pedido, terminou, trabalho, segundo plano', (
      tester,
    ) async {
      await show(
        tester,
        bench(
          'a',
          activity: const ActivitySummary(attention: 1, done: 1, working: 1),
        ),
      );
      expect(
        tester.widget<StatusDot>(find.byType(StatusDot)).status,
        Status.attention,
      );
      expect(find.byType(DoneCheck), findsNothing);

      await show(
        tester,
        bench('a', activity: const ActivitySummary(done: 1, working: 1)),
      );
      expect(find.byType(DoneCheck), findsOneWidget);
      expect(find.byType(Spinner), findsNothing);

      await show(
        tester,
        bench('a', activity: const ActivitySummary(working: 1, background: 1)),
      );
      expect(find.byType(Spinner), findsOneWidget);

      await show(
        tester,
        bench('a', activity: const ActivitySummary(background: 1)),
      );
      expect(find.byType(Hourglass), findsOneWidget);
    });

    testEg('parada fica vazia na árvore e com o ponto no cartão', (
      tester,
    ) async {
      await show(tester, bench('a'));
      expect(find.byType(StatusDot), findsNothing);
      await show(tester, bench('a'), showIdle: true);
      expect(
        tester.widget<StatusDot>(find.byType(StatusDot)).status,
        Status.idle,
      );
      await show(tester, bench('a', live: true), showIdle: true);
      expect(
        tester.widget<StatusDot>(find.byType(StatusDot)).status,
        Status.ready,
      );
    });

    test('a dica diz tudo por extenso', () {
      String text(SidebarBench b) => BenchSignal.textOf(b);
      expect(
        text(
          bench(
            'a',
            activity: const ActivitySummary(attention: 2, working: 1, done: 1),
          ),
        ),
        '2 esperando você · 1 terminou · 1 em trabalho',
      );
      expect(text(bench('a')), 'Parada');
      expect(text(bench('a', live: true)), 'Pronta');
      expect(text(bench('a', removing: true)), 'removendo…');
      expect(
        text(bench('a', pathExists: false)),
        'caminho não existe — ~/code/a',
      );
    });
  });

  testEg('projeto: os selos de stack vêm sob o nome; sem eles, nada', (
    tester,
  ) async {
    Widget item(List<StackBadge> stacks) => _host(
      SidebarItem.project(
        project: SidebarProject(
          id: 'p',
          name: 'egeon',
          path: '~/egeon',
          stacks: stacks,
        ),
        owner: const SidebarWorkspace(id: 'w', name: 'W'),
        onPressed: () {},
        onMenu: (_) {},
        onAdd: () {},
      ),
    );
    await tester.pumpWidget(item(const []));
    expect(find.byKey(const ValueKey('stack-Rs')), findsNothing);
    expect(tester.getSize(find.byType(SidebarItem)).height, 36);

    await tester.pumpWidget(
      item(const [
        StackBadge(abbr: 'Rs', name: 'Rust'),
        StackBadge(abbr: 'Dt', name: 'Flutter'),
      ]),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('stack-Rs'))),
      const Size(16, 16),
    );
    expect(find.text('Dt'), findsOneWidget);
    final name = tester.getBottomLeft(find.text('egeon')).dy;
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('stack-Rs'))).dy,
      greaterThan(name),
    );
  });
}
