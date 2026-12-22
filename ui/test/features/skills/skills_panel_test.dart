import 'package:egeon_deck/commons/widgets/side_header.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/glass_surface.dart';
import 'package:egeon_deck/commons/widgets/eg/toggle.dart';
import 'package:egeon_deck/features/skills/domain/entities/skill_document.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skill_drag_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skills_panel_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/page/skills_panel_page.dart';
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
        case SkillsPanelBench():
          panel.showBench();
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
                projectName: 'egeon',
                // O ponto de estado é do canvas: aqui, um marcador.
                agentStatus: (node) => SizedBox.square(
                  dimension: 8,
                  key: ValueKey('status-$node'),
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

  /// A aba do cabeçalho: o rótulo e a contagem, cada um no seu texto.
  void expectTab(String key, String label, int count) {
    Finder inTab(String t) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(t));
    expect(inTab(label), findsOneWidget);
    expect(inTab('$count'), findsOneWidget);
  }

  testWidgets('fechado, não mostra nada; o botão abre em Nesta bancada', (
    tester,
  ) async {
    await mount(tester);
    expect(find.byKey(const ValueKey('skills-tab-library')), findsNothing);
    panel.toggle();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('skills-tab-library')), findsOneWidget);
    expect(panel.state, isA<SkillsPanelBench>());
    panel.toggle();
    await tester.pump();
    expect(find.byKey(const ValueKey('skills-tab-library')), findsNothing);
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
      // A aba e a seção.
      expect(find.text('Biblioteca'), findsNWidgets(2));
      expect(find.text('Importadas · ~/.claude'), findsOneWidget);
      expect(find.text('Do repositório · só leitura'), findsOneWidget);
      Finder markOf(String skill, String mark) => find.descendant(
        of: find.byKey(ValueKey('skill-$skill')),
        matching: find.text(mark),
      );
      expect(markOf('commits-convencionais', 'global'), findsOneWidget);
      expect(markOf('flutter-widgets-egeon', 'nesta bancada'), findsOneWidget);
      expect(markOf('revisao-de-pr', 'em claude'), findsOneWidget);
      expect(markOf('release-macos', 'sem vínculo'), findsOneWidget);
      // Vinculada só em outra bancada: onde.
      expect(markOf('migracoes-postgres', 'loja/infra'), findsOneWidget);
      expect(markOf('escrever-testes', 'global'), findsOneWidget);
      expect(markOf('rust-ffi', 'projeto egeon'), findsOneWidget);
      // A do repositório diz a pasta dela no lugar da descrição.
      expect(
        markOf('rust-ffi', '.claude/skills/rust-ffi · vale pelo repositório.'),
        findsOneWidget,
      );
      expectTab('skills-tab-library', 'Biblioteca', 8);
      // Criar é o + do cabeçalho, como o "Novo" da barra de bancadas.
      final newButton = tester.widget<SideHeaderButton>(
        find.byKey(const ValueKey('skills-new')),
      );
      expect(newButton.icon, EgIcons.plus);
      expect(
        tester
            .widget<SideHeaderButton>(
              find.byKey(const ValueKey('skills-close')),
            )
            .icon,
        sideCollapseIcon,
        reason: 'o recolher é o mesmo da barra de bancadas',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('skills-library-footer')),
          matching: find.byWidgetPredicate(
            (w) => w is EgIcon && w.icon == EgIcons.drop,
          ),
        ),
        findsOneWidget,
      );
      expectHandOnEveryClickable(tester);
    });

    testWidgets('arrastando: o pé diz o que cada lugar faz e o fechar some', (
      tester,
    ) async {
      await mount(tester, start: const SkillsPanelLibrary());
      expect(find.byKey(const ValueKey('skills-close')), findsOneWidget);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('skill-release-macos'))),
      );
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      await tester.pump();
      expect(find.text('Ao soltar'), findsOneWidget);
      expect(find.text('Num card: vale só para aquele terminal.'), findsOne);
      expect(find.text('No canvas: vale para a bancada inteira.'), findsOne);
      expect(find.byKey(const ValueKey('skills-close')), findsNothing);
      await gesture.up();
      await tester.pump();
      await tester.pump();
      expect(find.text('Ao soltar'), findsNothing);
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

  group('nesta bancada', () {
    testWidgets('a busca do cabeçalho filtra a bancada também', (tester) async {
      await mount(tester, start: const SkillsPanelBench());
      await tester.tap(find.byKey(const ValueKey('skills-search-toggle')));
      await tester.pump();
      await tester.pump();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('skills-search')),
          matching: find.byType(EditableText),
        ),
        'revisao',
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('chat-grid-revisao-de-pr')), findsOne);
      expect(
        find.byKey(const ValueKey('chat-grid-flutter-widgets-egeon')),
        findsNothing,
      );
    });

    testWidgets('as ativas na bancada e as globais', (tester) async {
      await mount(tester, start: const SkillsPanelBench());
      expectTab('skills-tab-bench', 'Nesta bancada', 6);
      expect(find.text('Skills ativas na bancada'), findsOneWidget);
      for (final (name, text) in [
        ('escrever-testes', 'importada · todos os agentes'),
        ('rust-ffi', 'desligada em codex'),
      ]) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('global-skill-$name')),
            matching: find.text(text),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Da bancada'), findsNothing);
      expect(find.text('Por terminal'), findsNothing);
      expect(
        find.byKey(const ValueKey('chat-grid-flutter-widgets-egeon')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('chat-grid-revisao-de-pr')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('global-skill-commits-convencionais')),
          matching: find.text('desligada em claude'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('global-skill-docs-pt-br')),
          matching: find.text('desligada nesta bancada'),
        ),
        findsOneWidget,
      );
      final toggle = tester.widget<Toggle>(
        find.byKey(const ValueKey('global-toggle-docs-pt-br')),
      );
      expect(toggle.on, isFalse);
      expectHandOnEveryClickable(tester);
    });

    testWidgets('desligar uma global na bancada vai ao core', (tester) async {
      await mount(tester, start: const SkillsPanelBench());
      await tester.tap(find.byKey(const ValueKey('global-toggle-docs-pt-br')));
      await tester.pump();
      expect(repo.calls, ['toggle b1 docs-pt-br * true']);
    });

    testWidgets('a recusa do core vira aviso com o texto dele', (tester) async {
      await mount(tester, start: const SkillsPanelBench());
      repo.refuse = "a skill 'x' não é global: só se desliga skill global";
      await tester.tap(
        find.byKey(const ValueKey('global-toggle-commits-convencionais')),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text("a skill 'x' não é global: só se desliga skill global"),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('o popover tira a vinculada e desliga a de fora', (
      tester,
    ) async {
      await mount(tester, start: const SkillsPanelBench());
      Future<void> remove(String skill) async {
        await tester.tap(find.byKey(ValueKey('chat-grid-$skill')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('chat-grid-remove-$skill')));
        await tester.pumpAndSettle();
      }

      await remove('revisao-de-pr');
      expect(find.text('Desligar na bancada'), findsNothing, reason: 'fechou');
      await remove('commits-convencionais');
      expect(repo.calls, [
        'unlink b1 revisao-de-pr *',
        'unlink b1 revisao-de-pr claude',
        'toggle b1 commits-convencionais * false',
      ]);
    });

    testWidgets('adicionar da biblioteca leva para a bancada inteira', (
      tester,
    ) async {
      await mount(tester, start: const SkillsPanelBench());
      await tester.tap(find.text('Adicionar da biblioteca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('release-macos').last);
      await tester.pump();
      await tester.pump();
      expect(repo.calls, ['link b1 release-macos *']);
      expect(find.text('release-macos vinculada à bancada deck'), findsOne);
      await tester.tap(find.text('Desfazer'));
      await tester.pump();
      expect(repo.calls.last, 'unlink b1 release-macos *');
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('o detalhe', () {
    testWidgets('abre pela linha, mostra o SKILL.md e volta', (tester) async {
      await mount(tester, start: const SkillsPanelBench());
      await tester.tap(find.byKey(const ValueKey('chat-grid-revisao-de-pr')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('chat-grid-open-revisao-de-pr')),
      );
      await tester.pump();
      await tester.pump();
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
      expect(panel.state, isA<SkillsPanelBench>());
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
      expect(panel.state, isA<SkillsPanelBench>());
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
