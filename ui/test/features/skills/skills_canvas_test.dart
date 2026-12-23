import 'package:egeon_deck/commons/widgets/dashed_ring.dart';
import 'package:egeon_deck/commons/widgets/shell_layers.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skill_drag_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skills_panel_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/page/skills_canvas_scope.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/node_skills_chip.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skill_drag.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skill_item.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skills_card_decorator.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_skills_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/skills_fixtures.dart';

void main() {
  late FakeSkillsRepository repo;
  late SkillsPanelCubit panel;
  late SkillDragCubit drag;

  Widget card(String id, Offset at) => Positioned(
    left: at.dx,
    top: at.dy,
    width: 320,
    height: 200,
    child: SkillsCardDecorator(
      key: ValueKey('card-$id'),
      nodeId: id,
      address: 'deck/$id',
      child: ColoredBox(
        color: const Color(0x00000000),
        child: Align(
          alignment: Alignment.topRight,
          child: NodeSkillsChip(nodeId: id, benchName: 'deck'),
        ),
      ),
    ),
  );

  Future<void> mount(WidgetTester tester, {Widget? extra}) async {
    tester.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeSkillsRepository(board: sampleBoard());
    injectFakes(skills: repo);
    panel = SkillsPanelCubit();
    drag = SkillDragCubit();
    addTearDown(panel.close);
    await tester.pumpWidget(
      egHost(
        fill: true,
        size: const Size(1400, 900),
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: panel),
            BlocProvider(create: (_) => drag),
          ],
          child: SkillsCanvasScope(
            workbenchId: 'b1',
            benchName: 'deck',
            child: Stack(
              children: [
                const Positioned.fill(
                  child: ColoredBox(color: Color(0x00000000)),
                ),
                card('claude', const Offset(500, 100)),
                card('codex', const Offset(500, 500)),
                // Fora do quadro: um shell.
                card('sh1', const Offset(900, 100)),
                const Positioned(
                  left: 20,
                  top: 20,
                  child: SkillDraggable(
                    key: ValueKey('drag-release'),
                    name: 'release-macos',
                    child: SizedBox(
                      width: 200,
                      height: 40,
                      child: Text('release-macos'),
                    ),
                  ),
                ),
                ?extra,
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> dragTo(WidgetTester tester, Offset to, {String? label}) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('drag-release'))),
    );
    await gesture.moveBy(const Offset(20, 20));
    await tester.pump();
    await gesture.moveTo(to);
    await tester.pump();
    if (label != null) expect(find.text('Soltar: $label'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    await tester.pump();
  }

  testWidgets('soltar num card vincula só aquele terminal, com desfazer', (
    tester,
  ) async {
    await mount(tester);
    await dragTo(tester, const Offset(660, 220), label: 'só para o claude');
    expect(repo.calls, ['link b1 release-macos claude']);
    expect(find.text('release-macos vinculada a deck/claude'), findsOneWidget);
    await tester.tap(find.text('Desfazer'));
    await tester.pump();
    expect(repo.calls.last, 'unlink b1 release-macos claude');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a skill de outra bancada (a outra divisão da janela dividida) '
      'não acende nem cai nesta', (tester) async {
    await mount(
      tester,
      extra: Positioned(
        left: 20,
        top: 300,
        child: Draggable<SkillDrag>(
          data: SkillDrag('release-macos', workbenchId: 'b2'),
          onDragStarted: () => drag.start('release-macos', workbenchId: 'b2'),
          onDragEnd: (_) => drag.end(),
          feedback: const SizedBox(width: 10, height: 10),
          child: const SizedBox(
            key: ValueKey('drag-other'),
            width: 200,
            height: 40,
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('drag-other'))),
    );
    await gesture.moveBy(const Offset(20, 20));
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-canvas-zone')), findsNothing);
    await gesture.moveTo(const Offset(660, 220));
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-drop-over')), findsNothing);
    await gesture.up();
    await tester.pump();
    expect(repo.calls, isEmpty);

    // A desta bancada continua acendendo aqui.
    final mine = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('drag-release'))),
    );
    await mine.moveBy(const Offset(20, 20));
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-canvas-zone')), findsOneWidget);
    await mine.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('soltar no canvas vincula a bancada inteira', (tester) async {
    await mount(tester);
    await dragTo(
      tester,
      const Offset(200, 600),
      label: 'para todos os agentes',
    );
    expect(repo.calls, ['link b1 release-macos *']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('o shell recusa no core, e o aviso diz por quê', (tester) async {
    await mount(tester);
    repo.refuse = 'terminal shell não recebe skill';
    await dragTo(tester, const Offset(660, 600));
    expect(repo.calls, ['link b1 release-macos codex']);
    expect(find.text('terminal shell não recebe skill'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('o chip conta o que vale e abre as skills do terminal', (
    tester,
  ) async {
    await mount(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('node-skills-claude')),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    expectHandOnEveryClickable(tester);
    await tester.tap(find.byKey(const ValueKey('node-skills-claude')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Skills do claude'), findsOneWidget);
    expect(find.byKey(const ValueKey('node-own-revisao-de-pr')), findsOne);
    Finder subtitle(String key, String text) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.text(text),
    );
    expect(
      subtitle('node-inherited-flutter-widgets-egeon', 'Da bancada'),
      findsOne,
    );
    expect(subtitle('node-inherited-rust-ffi', 'Do projeto'), findsOne);
    expect(
      subtitle('node-inherited-escrever-testes', 'Instalada no Claude'),
      findsOne,
    );
    expect(
      subtitle('node-off-commits-convencionais', 'Desligada neste terminal'),
      findsOne,
    );
    expectHandOnEveryClickable(tester);
    await tester.tap(
      find.byKey(const ValueKey('node-toggle-commits-convencionais')),
    );
    await tester.pump();
    // As herdadas da bancada e as de fora do Egeon desligam só neste.
    await tester.tap(
      find.byKey(const ValueKey('node-toggle-flutter-widgets-egeon')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('node-toggle-escrever-testes')));
    await tester.pump();
    expect(repo.calls, [
      'toggle b1 commits-convencionais claude true',
      'toggle b1 flutter-widgets-egeon claude false',
      'toggle b1 escrever-testes claude false',
    ]);
    await tester.tap(find.byKey(const ValueKey('node-own-revisao-de-pr')));
    await tester.pump();
    expect(panel.state, isA<SkillsPanelDetail>());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('mexida que só pega ao reiniciar: a linha diz quando', (
    tester,
  ) async {
    await mount(tester);
    repo.push(sampleBoard(restarting: true));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('node-skills-claude')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('node-inherited-escrever-testes')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('node-off-escrever-testes')), findsOne);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('node-restart-escrever-testes')),
          )
          .data,
      'Instalada no Claude · vale quando reiniciar',
    );
    // A religada segue nas herdadas, ligada, com o mesmo aviso.
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('node-restart-rust-ffi')))
          .data,
      'Do projeto · vale quando reiniciar',
    );
    expect(find.byKey(const ValueKey('node-inherited-rust-ffi')), findsOne);
    await tester.tap(find.byKey(const ValueKey('node-toggle-escrever-testes')));
    await tester.pump();
    expect(repo.calls, ['toggle b1 escrever-testes claude true']);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('adicionar a este terminal pelo menu', (tester) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('node-skills-claude')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('node-add-skill')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // A global desligada aqui se liga pelo interruptor, não pelo menu.
    expect(find.text('commits-convencionais'), findsOne);
    await tester.tap(find.text('release-macos').last);
    await tester.pump();
    await tester.pump();
    expect(repo.calls, ['link b1 release-macos claude']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('o codex recebe por índice: o aviso diz quando vale', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('node-skills-codex')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('valem ao reiniciar o terminal'), findsOne);
    // A do repositório desligada só nele volta pela chave.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('node-off-rust-ffi')),
        matching: find.text('Desligada neste terminal'),
      ),
      findsOne,
    );
    await tester.tap(find.byKey(const ValueKey('node-open-library')));
    await tester.pump();
    expect(panel.state, isA<SkillsPanelLibrary>());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('com uma skill aberta no painel, o card dela fica em destaque', (
    tester,
  ) async {
    await mount(tester);
    expect(find.byKey(const ValueKey('skill-highlight-claude')), findsNothing);
    panel.showDetail('revisao-de-pr');
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-highlight-claude')), findsOne);
    expect(find.byKey(const ValueKey('skill-highlight-codex')), findsNothing);
  });

  testWidgets('com uma skill no ar: o agente aceita, o shell apaga e o canvas '
      'mostra a faixa da bancada', (tester) async {
    await mount(tester);
    expect(find.byKey(const ValueKey('skill-canvas-zone')), findsNothing);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('drag-release'))),
    );
    await gesture.moveBy(const Offset(20, 20));
    await tester.pump();
    expect(drag.state, isA<SkillDragging>());
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-canvas-zone')), findsOne);
    expect(
      find.text('Soltar no canvas: a bancada deck inteira', findRichText: true),
      findsOne,
    );
    expect(find.text('shell não usa skills'), findsOne);
    final shell = tester.widget<Opacity>(
      find
          .descendant(
            of: find.byKey(const ValueKey('card-sh1')),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(shell.opacity, EgeonOpacity.disabled);
    // O lugar da linha, os dois agentes e a faixa, tracejados; o agente de
    // baixo do ponteiro acende.
    expect(find.byType(DashedRing), findsNWidgets(4));
    expect(
      find.byKey(const ValueKey('skill-drag-slot-release-macos')),
      findsOne,
    );
    await gesture.moveTo(const Offset(660, 220));
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-drop-over')), findsOne);
    expect(find.text('Soltar: só neste terminal'), findsOne);
    expect(find.byType(DashedRing), findsNWidgets(3));
    await gesture.moveTo(const Offset(1060, 200));
    await tester.pump();
    expect(find.byKey(const ValueKey('skill-drop-over')), findsNothing);
    await gesture.up();
    await tester.pump();
    await tester.pump();
    expect(drag.state, isA<SkillDragIdle>());
    expect(find.byKey(const ValueKey('skill-canvas-zone')), findsNothing);
    expect(find.text('shell não usa skills'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a pastilha do card acende com a skill dele aberta no painel', (
    tester,
  ) async {
    await mount(tester);
    final c = tester.element(find.byType(SkillsCanvasScope)).eg;
    Color? chip(String id) =>
        (tester
                    .widget<DecoratedBox>(
                      find.byKey(ValueKey('node-skills-chip-$id')),
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(chip('claude'), isNull, reason: 'como as outras da barra');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('node-skills-claude')),
        matching: find.byType(SkillItemImage),
      ),
      findsNWidgets(3),
      reason: 'os itens das três primeiras',
    );
    panel.showDetail('revisao-de-pr');
    await tester.pump();
    await tester.pump();
    expect(chip('claude'), c.steel);
    expect(chip('codex'), isNull);
  });

  testWidgets('ShellLayers: o painel lateral vai de cima a baixo na direita, '
      'por cima do canto e do pé, sem empurrá-los', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      egHost(
        fill: true,
        const ShellLayers(
          corner: _Solid(key: ValueKey('corner'), width: 120, height: 40),
          composer: _Solid(key: ValueKey('composer'), width: 900, height: 60),
          side: _Solid(key: ValueKey('side'), width: 380),
        ),
      ),
    );
    await tester.pump();
    const m = ShellLayers.margin;
    final side = tester.getRect(find.byKey(const ValueKey('side')));
    expect(
      side,
      const Rect.fromLTRB(
        1000 - m - 380,
        m,
        1000 - m,
        800 - ShellLayers.bottomMargin,
      ),
    );
    final corner = tester.getRect(find.byKey(const ValueKey('corner')));
    expect(corner.right, 1000 - m);
    expect(corner.top, m);
    expect(cornerInset.value, 120 + m + EgeonSpace.s2);
    final composer = tester.getRect(find.byKey(const ValueKey('composer')));
    expect(composer.center.dx, 500);
    // Onde cruzam, o toque cai no painel antes: ele é a camada de cima.
    Iterable<Object> hitAt(Offset at) =>
        tester.hitTestOnBinding(at).path.map((e) => e.target);
    Object box(String key) => tester.renderObject(find.byKey(ValueKey(key)));
    expect(hitAt(corner.center), contains(box('side')));
    expect(hitAt(corner.center), isNot(contains(box('corner'))));
    expect(
      hitAt(composer.centerRight - const Offset(10, 0)),
      isNot(contains(box('composer'))),
    );
  });
}

/// Uma peça que recebe o toque em toda a área: mostra quem fica por cima.
class _Solid extends StatelessWidget {
  const _Solid({required this.width, this.height, super.key});

  final double width;
  final double? height;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    child: SizedBox(width: width, height: height),
  );
}
