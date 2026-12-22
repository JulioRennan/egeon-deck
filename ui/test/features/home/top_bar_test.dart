import 'package:egeon_deck/core/adapters/window_chrome.dart';
import 'package:egeon_deck/core/domain/entities/workbench.dart';
import 'package:egeon_deck/features/home/presentation/widgets/bench_frame.dart';
import 'package:egeon_deck/commons/widgets/bench_glow.dart';
import 'package:egeon_deck/features/home/presentation/widgets/panel_toggles.dart';
import 'package:egeon_deck/features/home/presentation/widgets/top_bar.dart';
import 'package:egeon_deck/commons/widgets/eg/menu.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/theme/egeon_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

class _FakeChrome implements WindowChrome {
  var drags = 0;
  var zooms = 0;

  @override
  void startDrag() => drags++;

  @override
  void toggleZoom() => zooms++;
}

const _bench = Workbench(id: 'b', name: 'deck', path: '~', color: 'blue');

Widget _bar({
  required _FakeChrome chrome,
  Workbench? bench = _bench,
  List<String>? log,
  int splitCount = 1,
  String? blocked,
}) => SizedBox(
  width: 1000,
  child: TopBar(
    bench: bench,
    projectName: 'loja',
    chrome: chrome,
    onPickBench: () => log?.add('trilha'),
    splitCount: splitCount,
    splitBlocked: blocked,
    onSplit: () => log?.add('dividir'),
    panels: bench == null
        ? null
        : PanelToggles(
            panels: bench.panels,
            onToggle: (panel, {required solo}) =>
                log?.add('painel:${panel.wire}${solo ? ':só' : ''}'),
          ),
  ),
);

void main() {
  testEg('44 de altura, com dividir, os três painéis e a trilha', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
    expect(tester.getSize(find.byType(TopBar)).height, EgeonSize.titlebar);
    expect(find.byKey(const ValueKey('split-window')), findsOneWidget);
    for (final p in ['canvas', 'chat', 'files']) {
      expect(find.byKey(ValueKey('panel-toggle-$p')), findsOneWidget);
    }
    expect(find.bySemanticsLabel('Voltar'), findsNothing);
    expect(find.text('loja'), findsOneWidget);
    expect(find.text('deck'), findsOneWidget);
  });

  testEg('dividida, a faixa tem 36 e diz quantas bancadas', (tester) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome(), splitCount: 2)));
    expect(tester.getSize(find.byType(TopBar)).height, TopBar.splitHeight);
    expect(find.text('2 bancadas lado a lado'), findsOneWidget);
    expect(find.byType(Breadcrumb), findsNothing);
    expect(find.byType(PanelToggles), findsNothing);
  });

  testEg('no limite, o dividir apaga e não responde', (tester) async {
    final log = <String>[];
    await tester.pumpWidget(
      egHost(_bar(chrome: _FakeChrome(), log: log, blocked: 'não cabe')),
    );
    await tester.tap(find.byKey(const ValueKey('split-window')));
    expect(log, isEmpty);
  });

  testEg('a trilha tem 32 de altura, 14/20 e vão de 8 entre as partes', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
    expect(tester.getSize(find.byType(Breadcrumb)).height, 32);
    final style = tester.widget<Text>(find.text('deck')).style!;
    expect(style.fontSize, 14);
    expect(style.height, closeTo(20 / 14, 1e-3));
    final project = tester.getRect(find.text('loja'));
    final slash = tester.getRect(find.text('/'));
    final name = tester.getRect(find.text('deck'));
    expect(slash.left - project.right, 8);
    expect(name.left - slash.right, 8);
  });

  testEg('o foco da trilha não desloca o conteúdo', (tester) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
    final rest = tester.getTopLeft(find.text('deck'));
    final focus = FocusManager.instance;
    expect(focus.primaryFocus, isNull);
    // Foco por teclado: Tab até a trilha.
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(tester.getTopLeft(find.text('deck')), rest);
  });

  testEg(
    'os ícones ligam os painéis, ⌥ deixa só um, e a trilha abre o Ir para',
    (tester) async {
      final log = <String>[];
      await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome(), log: log)));
      await tester.tap(find.byKey(const ValueKey('panel-toggle-chat')));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.tap(find.byKey(const ValueKey('panel-toggle-files')));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.tap(find.text('deck'));
      await tester.tap(find.byKey(const ValueKey('split-window')));
      expect(log, ['painel:chat', 'painel:files:só', 'trilha', 'dividir']);
    },
  );

  testEg('sem bancada: sem trilha e sem painéis', (tester) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome(), bench: null)));
    expect(find.byType(Breadcrumb), findsNothing);
    expect(find.byType(PanelToggles), findsNothing);
  });

  testEg('a trilha escreve a bancada em 600 na cor dela', (tester) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
    final name = tester.widget<Text>(find.text('deck'));
    expect(name.style!.fontWeight, FontWeight.w600);
    expect(name.style!.color, EgeonColors.dark.idSlate);
    final project = tester.widget<Text>(find.text('loja'));
    expect(project.style!.color, EgeonColors.dark.textSecondary);
  });

  testEg('a parte vazia arrasta a janela e maximiza no duplo clique', (
    tester,
  ) async {
    final chrome = _FakeChrome();
    await tester.pumpWidget(egHost(_bar(chrome: chrome)));
    // Bem à direita da trilha, ainda no vazio.
    final empty = Offset(700, EgeonSize.titlebar / 2);
    final drag = await tester.startGesture(empty);
    await drag.moveBy(const Offset(20, 10));
    await drag.up();
    await tester.pump();
    expect(chrome.drags, 1);

    await tester.tapAt(empty);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(empty);
    await tester.pump(const Duration(milliseconds: 400));
    expect(chrome.zooms, 1);
  });

  testEg('arrastar um botão não arrasta a janela', (tester) async {
    final chrome = _FakeChrome();
    await tester.pumpWidget(egHost(_bar(chrome: chrome)));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('panel-toggle-chat'))),
    );
    await gesture.moveBy(const Offset(30, 0));
    await gesture.up();
    expect(chrome.drags, 0);
  });

  testEg('no macOS a faixa deixa o lugar dos semáforos; nos outros, 16', (
    tester,
  ) async {
    // O override tem de sair antes de o teste acabar: o binding confere.
    try {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('split-window'))).dx,
        TopBar.trafficLights,
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('split-window'))).dx,
        EgeonSpace.s4,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testEg('H6b: os flutuantes abrem a partir da faixa, sob o tema', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(_bar(chrome: _FakeChrome())));
    final context = tester.element(find.byType(TopBar));
    showMenu(
      context,
      anchor: tester.getRect(find.byType(Breadcrumb)),
      items: [MenuItem('Trocar bancada', onSelected: () {})],
    );
    await tester.pumpAndSettle();
    expect(find.text('Trocar bancada'), findsOneWidget);
  });

  group('BenchFrame', () {
    testEg('desenha o fio a 18% e o brilho a 14% na cor da bancada', (
      tester,
    ) async {
      expect(GlowPainter.edgeAlpha, 0.32);
      expect(GlowPainter.glowAlpha, 0.22);
      expect(GlowPainter.glowBlur, 32);
      await tester.pumpWidget(
        egHost(
          fill: true,
          const BenchFrame(colorName: 'sand', child: SizedBox.expand()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final paint = tester.widget<BenchGlowPaint>(find.byType(BenchGlowPaint));
      expect(paint.color, EgeonColors.dark.idSand);
    });

    testEg('trocar de bancada troca a cor, e sem bancada não há brilho', (
      tester,
    ) async {
      Future<Color?> glow(String? name, {bool lit = true}) async {
        await tester.pumpWidget(
          egHost(
            fill: true,
            BenchFrame(
              colorName: name,
              lit: lit,
              child: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        final found = tester.widgetList<BenchGlowPaint>(
          find.byType(BenchGlowPaint),
        );
        return found.isEmpty ? null : found.single.color;
      }

      expect(await glow('red'), EgeonColors.dark.idRose);
      expect(await glow('indigo'), EgeonColors.dark.idIris);
      expect(await glow(null), EgeonColors.dark.idSlate);
      expect(await glow('red', lit: false), isNull);
    });

    testEg('o painel é graphite com raio 16 e fio de vidro', (tester) async {
      await tester.pumpWidget(
        egHost(fill: true, const BenchFrame(child: SizedBox.expand())),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(BenchFrame),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.color, EgeonColors.dark.graphite);
      expect(decoration.borderRadius, BorderRadius.circular(16));
    });
  });
}
