import 'package:egeon_deck/commons/widgets/side_header.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/glass_surface.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skill_drag_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skills_panel_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/page/skills_panel_page.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/agent_faces.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skill_tiles.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:egeon_deck/commons/widgets/eg/checkbox.dart';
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

  Future<void> mount(WidgetTester tester, {SkillsPanelState? start}) async {
    tester.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeSkillsRepository(
      board: sampleBoard(),
      documents: {
        'revisao-de-pr': const SkillDocument(
          name: 'revisao-de-pr',
          description: 'Revisa diffs antes de abrir PR: riscos e testes.',
          files: [
            SkillFile(
              'SKILL.md',
              '# Revisão de PR\n1. diff\n2. riscos\n3. testes\n4. nomes\n'
                  '5. changelog\n6. docs\n7. fim',
            ),
          ],
        ),
      },
    );
    injectFakes(skills: repo);
    panel = SkillsPanelCubit();
    drag = SkillDragCubit();
    if (start != null) {
      switch (start) {
        case SkillsPanelDetail(:final name):
          panel.showDetail(name);
        case SkillsPanelLibrary():
          panel.showLibrary();
        case SkillsPanelClosed():
          break;
      }
    }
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
          child: Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              height: 840,
              child: SkillsPanelPage(
                workbenchId: 'b1',
                benchName: 'deck',
                // O ponto de estado é do canvas: aqui, um marcador.
                faces: AgentFaces(
                  status: (node) => SizedBox.square(
                    dimension: 8,
                    key: ValueKey('status-$node'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('fechado, não mostra nada; o botão abre a biblioteca', (
    tester,
  ) async {
    await mount(tester);
    expect(find.byKey(const ValueKey('skills-bench-open')), findsNothing);
    panel.toggle();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('skills-bench-open')), findsOneWidget);
    expect(panel.state, isA<SkillsPanelLibrary>());
    panel.toggle();
    await tester.pump();
    expect(find.byKey(const ValueKey('skills-bench-open')), findsNothing);
  });

  testWidgets('painel fixo, sem vidro; Esc fecha', (tester) async {
    await mount(tester, start: SkillsPanelLibrary());
    expect(find.byType(GlassSurface), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(panel.state, isA<SkillsPanelClosed>());
  });

  group('a biblioteca', () {
    testWidgets('as seções e o selo de cada skill', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      for (final group in ['SUAS', 'JÁ INSTALADAS NO CLAUDE']) {
        expect(find.text(group), findsOneWidget);
      }
      Finder markOf(String skill, String mark) => find.descendant(
        of: find.byKey(ValueKey('skill-$skill')),
        matching: find.text(mark),
      );
      expect(markOf('commits-convencionais', 'global'), findsOneWidget);
      expect(markOf('flutter-widgets-egeon', 'nesta bancada'), findsOneWidget);
      expect(markOf('revisao-de-pr', 'em claude'), findsOneWidget);
      // E em mais duas bancadas.
      expect(markOf('revisao-de-pr', '+2'), findsOneWidget);
      expect(markOf('release-macos', 'sem uso'), findsOneWidget);
      // Vinculada só em outra bancada: onde.
      expect(markOf('migracoes-postgres', 'loja/infra'), findsOneWidget);
      expect(markOf('escrever-testes', 'só leitura'), findsOneWidget);
      tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ListView),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .jumpTo(400);
      await tester.pump();
      expect(find.text('DO PROJETO'), findsOneWidget);
      expect(markOf('rust-ffi', 'só leitura'), findsOneWidget);
      // Criar é o + do cabeçalho, como o "Novo" da barra de bancadas.
      final newButton = tester.widget<SkillIconButton>(
        find.byKey(const ValueKey('skills-new')),
      );
      expect(newButton.icon, EgIcons.plus);
      expect(
        tester
            .widget<SkillIconButton>(find.byKey(const ValueKey('skills-close')))
            .icon,
        sideCollapseIcon,
        reason: 'o recolher é o mesmo da barra de bancadas',
      );
      expectHandOnEveryClickable(tester);
    });

    testWidgets('arrastando: o recolher some até soltar', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      expect(find.byKey(const ValueKey('skills-close')), findsOneWidget);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('skill-release-macos'))),
      );
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('skills-close')), findsNothing);
      await gesture.up();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('skills-close')), findsOneWidget);
    });

    testWidgets('a busca filtra pelo nome e pela descrição', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      await tester.tap(find.byKey(const ValueKey('skills-search-toggle')));
      await tester.pump();
      await tester.pump();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('skills-search')),
          matching: find.byType(EditableText),
        ),
        'dmg',
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('skill-release-macos')), findsOneWidget);
      expect(find.byKey(const ValueKey('skill-revisao-de-pr')), findsNothing);
    });
  });

  group('o menu da linha', () {
    Future<void> open(WidgetTester tester, String skill) async {
      await tester.tap(
        find.byKey(ValueKey('skill-$skill')),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('adicionar à bancada, com desfazer', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      await open(tester, 'release-macos');
      await tester.tap(find.text('Adicionar a esta bancada'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['link b1 release-macos *']);
      await tester.tap(find.text('Desfazer'));
      await tester.pump();
      expect(repo.calls.last, 'unlink b1 release-macos *');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('trocar o item grava só a aparência', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      await open(tester, 'release-macos');
      await tester.tap(find.text('Trocar item…'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('item-search')),
          matching: find.byType(EditableText),
        ),
        'LUPA',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('item-lupa')));
      await tester.tap(find.byKey(const ValueKey('tint-sand')));
      await tester.pump();
      expectHandOnEveryClickable(tester);
      await tester.tap(find.byKey(const ValueKey('item-use')));
      await tester.pumpAndSettle();
      expect(repo.calls, ['look release-macos lupa sand']);
    });

    testWidgets('excluir pergunta antes', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      await open(tester, 'release-macos');
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
      await tester.tap(find.text('Excluir').last);
      await tester.pumpAndSettle();
      expect(repo.calls, ['delete release-macos']);
    });

    testWidgets('a global não se adiciona: já vale', (tester) async {
      await mount(tester, start: const SkillsPanelLibrary());
      await open(tester, 'commits-convencionais');
      expect(find.text('Editar skill…'), findsOneWidget);
      expect(find.text('Adicionar a esta bancada'), findsNothing);
    });
  });

  group('o detalhe', () {
    testWidgets('mostra o SKILL.md e volta para a biblioteca', (tester) async {
      await mount(tester, start: const SkillsPanelDetail('revisao-de-pr'));
      expect(panel.state, isA<SkillsPanelDetail>());
      expect(find.text('Biblioteca · não global'), findsOneWidget);
      final preview = tester.widget<Text>(
        find.byKey(const ValueKey('skill-detail-preview')),
      );
      expect(preview.textSpan!.toPlainText(), contains('# Revisão de PR'));
      expect(preview.textSpan!.toPlainText(), contains('… mais 4 linhas'));
      expectHandOnEveryClickable(tester);
      await tester.tap(find.byKey(const ValueKey('skill-detail-back')));
      await tester.pump();
      expect(panel.state, isA<SkillsPanelLibrary>());
    });

    testWidgets(
      'a do padrão desliga só num agente; o shell aparece sem caixa',
      (tester) async {
        await mount(
          tester,
          start: const SkillsPanelDetail('flutter-widgets-egeon'),
        );
        Checkbox box(String node) =>
            tester.widget(find.byKey(ValueKey('skill-detail-node-$node')));
        expect(box('codex').checked, isTrue);
        expect(box('sh1').onChanged, isNull);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('skill-detail-node-sh1')),
            matching: find.byKey(const ValueKey('status-sh1')),
          ),
          findsNothing,
        );
        expect(find.text('shell'), findsOneWidget);
        // Só a vinculada em outro lugar mostra onde.
        expect(find.text('Também em'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('skill-detail-node-codex')));
        await tester.pump();
        expect(repo.calls, ['toggle b1 flutter-widgets-egeon codex false']);
      },
    );

    testWidgets('também em outras bancadas, com o nó na cor dele', (
      tester,
    ) async {
      await mount(tester, start: const SkillsPanelDetail('revisao-de-pr'));
      expect(find.text('Também em'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('skill-detail-elsewhere-loja/revisor')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('skill-detail-elsewhere-site')),
        findsOneWidget,
      );
    });

    testWidgets('marcar um agente, todos, e tirar da bancada', (tester) async {
      await mount(tester, start: const SkillsPanelDetail('revisao-de-pr'));
      // Cada agente com o ponto de estado dele, que a casca traz do canvas.
      for (final node in ['claude', 'codex']) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('skill-detail-node-$node')),
            matching: find.byKey(ValueKey('status-$node')),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(const ValueKey('skill-detail-node-codex')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('skill-detail-node-claude')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('skill-detail-all')));
      await tester.pump();
      expect(repo.calls, [
        'link b1 revisao-de-pr codex',
        'unlink b1 revisao-de-pr claude',
        'link b1 revisao-de-pr *',
      ]);
      repo.calls.clear();
      await tester.tap(find.byKey(const ValueKey('skill-detail-remove')));
      await tester.pump();
      await tester.pump();
      expect(repo.calls, [
        'unlink b1 revisao-de-pr *',
        'unlink b1 revisao-de-pr claude',
      ]);
      expect(panel.state, isA<SkillsPanelLibrary>());
    });

    testWidgets('uma global se liga e desliga por agente', (tester) async {
      await mount(
        tester,
        start: const SkillsPanelDetail('commits-convencionais'),
      );
      expect(find.text('Biblioteca · global'), findsOneWidget);
      expect(find.byKey(const ValueKey('skill-detail-remove')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('skill-detail-node-claude')));
      await tester.pump();
      expect(repo.calls, ['toggle b1 commits-convencionais claude true']);
    });
  });
}
