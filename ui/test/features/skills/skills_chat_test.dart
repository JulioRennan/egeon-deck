import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/toggle.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skill_drag_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skills_panel_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/page/skills_scope.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/agent_skills_button.dart';
import 'package:egeon_deck/commons/widgets/eg/checkbox.dart';
import 'package:flutter/services.dart';
import 'package:egeon_deck/features/skills/presentation/cubit/skills_cubit.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skills_bench_view.dart';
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
  late int canvas;

  Future<void> mount(WidgetTester tester, Widget child) async {
    tester.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeSkillsRepository(board: sampleBoard());
    injectFakes(skills: repo);
    panel = SkillsPanelCubit();
    addTearDown(panel.close);
    canvas = 0;
    await tester.pumpWidget(
      egHost(
        fill: true,
        size: const Size(1400, 900),
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: panel),
            BlocProvider(create: (_) => SkillDragCubit()),
          ],
          child: SkillsScope(workbenchId: 'b1', child: child),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// A aba "Nesta bancada" do painel de skills, alta o bastante para a grade.
  Future<void> openBench(WidgetTester tester) => mount(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 380,
        height: 1600,
        child: BlocBuilder<SkillsCubit, SkillsState>(
          builder: (context, state) => switch (state) {
            SkillsShown(:final board) => SkillsBenchView(
              board: board,
              benchName: 'deck',
              onOpen: (_) {},
            ),
            _ => const SizedBox.shrink(),
          },
        ),
      ),
    ),
  );

  Finder inside(String key, Finder matching) =>
      find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

  group('no privado do agente', () {
    Future<void> open(WidgetTester tester) async {
      await mount(
        tester,
        Align(
          alignment: Alignment.topRight,
          child: AgentSkillsButton(
            nodeId: 'claude',
            benchName: 'deck',
            onShowCanvas: () => canvas++,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('chat-skills-agent')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('o botão conta o que vale, com a pastinha', (tester) async {
      await mount(
        tester,
        AgentSkillsButton(
          nodeId: 'claude',
          benchName: 'deck',
          onShowCanvas: () {},
        ),
      );
      final button = tester.widget<Button>(
        find.byKey(const ValueKey('chat-skills-agent')),
      );
      expect(button.label, 'Skills 4');
      expect(button.icon, EgIcons.skill);
      expect(button.selected, isFalse);
    });

    testWidgets('sem agente no quadro (shell), sem botão', (tester) async {
      await mount(
        tester,
        AgentSkillsButton(
          nodeId: 'sh1',
          benchName: 'deck',
          onShowCanvas: () {},
        ),
      );
      expect(find.byKey(const ValueKey('chat-skills-agent')), findsNothing);
    });

    testWidgets('as dele, o padrão da bancada, as globais e as de fora', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Skills de claude', findRichText: true), findsOne);
      expect(find.text('4 ativas'), findsOne);
      expect(find.byKey(const ValueKey('agent-own-revisao-de-pr')), findsOne);
      expect(
        find.byKey(const ValueKey('agent-bench-flutter-widgets-egeon')),
        findsOne,
      );
      // O que ele usou nesta conversa vem marcado.
      expect(
        inside('agent-own-revisao-de-pr', find.text('usada nesta conversa')),
        findsOne,
      );
      expect(find.text('usada nesta conversa'), findsOne);
      final bench = tester.widget<Toggle>(
        find.byKey(const ValueKey('agent-toggle-flutter-widgets-egeon')),
      );
      expect(bench.on, isTrue);
      expect(bench.onChanged, isNotNull);
      // A global desligada para ele aparece apagada, com a chave desligada;
      // a desligada na bancada inteira não aparece.
      final global = tester.widget<Toggle>(
        find.byKey(const ValueKey('agent-toggle-commits-convencionais')),
      );
      expect(global.on, isFalse);
      expect(
        find.byKey(const ValueKey('agent-global-docs-pt-br')),
        findsNothing,
      );
      expect(
        find.text('Fora do Egeon · 2 do repositório e da máquina'),
        findsOne,
      );
      expect(
        find.byKey(const ValueKey('agent-outside-rust-ffi')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('agent-outside')));
      await tester.pump();
      expect(find.byKey(const ValueKey('agent-outside-rust-ffi')), findsOne);
      expect(
        inside('agent-outside-rust-ffi', find.text('Do repositório')),
        findsOne,
      );
      expectHandOnEveryClickable(tester);
    });

    testWidgets('tirar, ligar a global e adicionar vão ao core', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(
        find.byKey(const ValueKey('agent-remove-revisao-de-pr')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('agent-toggle-commits-convencionais')),
      );
      await tester.pump();
      // O padrão da bancada e as de fora do Egeon se desligam só nele.
      await tester.tap(
        find.byKey(const ValueKey('agent-toggle-flutter-widgets-egeon')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('agent-outside')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('agent-toggle-rust-ffi')));
      await tester.pump();
      expect(repo.calls, [
        'unlink b1 revisao-de-pr claude',
        'toggle b1 commits-convencionais claude true',
        'toggle b1 flutter-widgets-egeon claude false',
        'toggle b1 rust-ffi claude false',
      ]);
      await tester.tap(find.text('Adicionar a claude…'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('release-macos').last);
      await tester.pump();
      await tester.pump();
      expect(repo.calls.last, 'link b1 release-macos claude');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('abrir a biblioteca leva ao canvas com o painel nela', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('agent-open-library')));
      await tester.pump();
      expect(panel.state, isA<SkillsPanelLibrary>());
      expect(canvas, 1);
      await tester.pump(const Duration(milliseconds: 300));
    });
  });

  group('Nesta bancada, no painel à esquerda', () {
    testWidgets('a bancada: adicionar da biblioteca', (tester) async {
      await openBench(tester);
      await tester.tap(find.text('Adicionar da biblioteca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('release-macos').last);
      await tester.pump();
      await tester.pump();
      expect(repo.calls.last, 'link b1 release-macos *');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a grade: quem tem o quê, de marcar para ligar', (
      tester,
    ) async {
      await openBench(tester);
      // A caixa mora no popover da linha: abre o da skill (fechando o
      // anterior) quando ainda não está na tela.
      String? open;
      Future<void> pick(String skill) async {
        if (open == skill) return;
        if (open != null) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(ValueKey('chat-grid-$skill')));
        await tester.pumpAndSettle();
        open = skill;
      }

      Future<Checkbox> cell(String skill, String node) async {
        await pick(skill);
        return tester.widget(find.byKey(ValueKey('chat-grid-$skill-$node')));
      }

      Future<void> tapCell(String skill, String node) async {
        await pick(skill);
        await tester.tap(find.byKey(ValueKey('chat-grid-$skill-$node')));
        await tester.pump();
      }

      expect(
        inside('chat-grid-flutter-widgets-egeon', find.text('padrão')),
        findsOne,
      );
      expect(
        inside('chat-grid-revisao-de-pr', find.text('por agente')),
        findsOne,
      );
      expect(
        inside('chat-grid-commits-convencionais', find.text('global')),
        findsOne,
      );
      // A desligada na bancada inteira sai da grade.
      expect(find.byKey(const ValueKey('chat-grid-docs-pt-br')), findsNothing);
      // Na linha, só os agentes em que ela vale, e quantos de quantos.
      expect(inside('chat-grid-revisao-de-pr', find.text('claude')), findsOne);
      expect(
        inside('chat-grid-revisao-de-pr', find.text('codex')),
        findsNothing,
      );
      expect(inside('chat-grid-revisao-de-pr', find.text('1/2')), findsOne);
      expect((await cell('flutter-widgets-egeon', 'codex')).checked, isTrue);
      // O que o agente ainda não recebeu leva o ponto, e a legenda aparece.
      expect(
        find.byKey(const ValueKey('chat-pending-commits-convencionais-codex')),
        findsOne,
      );
      expect(
        find.byKey(const ValueKey('chat-pending-commits-convencionais-claude')),
        findsNothing,
      );
      expect(find.text('vale na próxima mensagem do agente'), findsOne);
      // O shell não entra na grade.
      expect(
        find.byKey(const ValueKey('chat-grid-revisao-de-pr-sh1')),
        findsNothing,
      );
      expect((await cell('revisao-de-pr', 'claude')).checked, isTrue);
      expect((await cell('revisao-de-pr', 'codex')).checked, isFalse);
      expect((await cell('commits-convencionais', 'claude')).checked, isFalse);
      expect((await cell('commits-convencionais', 'codex')).checked, isTrue);
      await tapCell('revisao-de-pr', 'codex');
      await tapCell('revisao-de-pr', 'claude');
      await tapCell('commits-convencionais', 'claude');
      // A célula do padrão desliga só naquele agente.
      await tapCell('flutter-widgets-egeon', 'codex');
      expect(repo.calls, [
        'link b1 revisao-de-pr codex',
        'unlink b1 revisao-de-pr claude',
        'toggle b1 commits-convencionais claude true',
        'toggle b1 flutter-widgets-egeon codex false',
      ]);
      expectHandOnEveryClickable(tester);
    });
  });

  group('desligada que vale até reiniciar', () {
    testWidgets('no popover do agente, a linha de fora diz quando pega', (
      tester,
    ) async {
      await mount(
        tester,
        Align(
          alignment: Alignment.topRight,
          child: AgentSkillsButton(
            nodeId: 'claude',
            benchName: 'deck',
            onShowCanvas: () => canvas++,
          ),
        ),
      );
      repo.push(sampleBoard(restarting: true));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat-skills-agent')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('agent-outside')));
      await tester.pump();
      // A chave mostra o estado novo; a linha avisa que só pega ao reiniciar.
      expect(
        find.text('Fora do Egeon · 2 do repositório e da máquina'),
        findsOne,
      );
      expect(
        tester
            .widget<Toggle>(
              find.byKey(const ValueKey('agent-toggle-escrever-testes')),
            )
            .on,
        isFalse,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('agent-restart-escrever-testes')),
            )
            .data,
        'Importada · vale quando reiniciar',
      );
      // A religada também espera o reinício, com a chave ligada.
      expect(
        tester
            .widget<Toggle>(find.byKey(const ValueKey('agent-toggle-rust-ffi')))
            .on,
        isTrue,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('agent-restart-rust-ffi')))
            .data,
        'Do repositório · vale quando reiniciar',
      );
      await tester.tap(
        find.byKey(const ValueKey('agent-toggle-escrever-testes')),
      );
      await tester.pump();
      expect(repo.calls, ['toggle b1 escrever-testes claude true']);
    });

    testWidgets('desligada na bancada, a de fora fica só nas Globais', (
      tester,
    ) async {
      await openBench(tester);
      repo.push(
        sampleBoard(restarting: true, benchOff: const ['escrever-testes']),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('chat-grid-escrever-testes')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('global-skill-escrever-testes')),
          matching: find.text(
            'desligada nesta bancada · vale quando reiniciar',
          ),
        ),
        findsOne,
      );
    });

    testWidgets('na grade, a de fora desligada entra com o ponto e a legenda', (
      tester,
    ) async {
      await openBench(tester);
      expect(find.text('vale quando reiniciar o terminal'), findsNothing);
      repo.push(sampleBoard(restarting: true));
      await tester.pump();
      await tester.pump();
      // A caixa mora no popover da linha: abre o da skill (fechando o
      // anterior) quando ainda não está na tela.
      String? open;
      Future<void> pick(String skill) async {
        if (open == skill) return;
        if (open != null) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(ValueKey('chat-grid-$skill')));
        await tester.pumpAndSettle();
        open = skill;
      }

      Future<Checkbox> cell(String skill, String node) async {
        await pick(skill);
        return tester.widget(find.byKey(ValueKey('chat-grid-$skill-$node')));
      }

      Future<void> tapCell(String skill, String node) async {
        await pick(skill);
        await tester.tap(find.byKey(ValueKey('chat-grid-$skill-$node')));
        await tester.pump();
      }

      expect(
        inside('chat-grid-escrever-testes', find.text('importada')),
        findsOne,
      );
      expect(
        inside('chat-grid-rust-ffi', find.text('do repositório')),
        findsOne,
      );
      expect((await cell('escrever-testes', 'claude')).checked, isFalse);
      expect((await cell('escrever-testes', 'codex')).checked, isTrue);
      expect(
        find.byKey(const ValueKey('chat-restart-escrever-testes-claude')),
        findsOne,
      );
      expect((await cell('rust-ffi', 'claude')).checked, isTrue);
      expect(
        find.byKey(const ValueKey('chat-restart-rust-ffi-claude')),
        findsOne,
      );
      expect(
        find.byKey(const ValueKey('chat-restart-rust-ffi-codex')),
        findsNothing,
      );
      expect(find.text('vale quando reiniciar o terminal'), findsOne);
      await tapCell('escrever-testes', 'claude');
      expect(repo.calls, ['toggle b1 escrever-testes claude true']);
    });
  });

  group('⇥ do menu /: o detalhe da skill no chat', () {
    testWidgets('no privado, o popover abre já no detalhe e volta à lista', (
      tester,
    ) async {
      final peeks = StreamController<String>.broadcast();
      addTearDown(peeks.close);
      await mount(
        tester,
        Align(
          alignment: Alignment.topRight,
          child: AgentSkillsButton(
            nodeId: 'claude',
            benchName: 'deck',
            onShowCanvas: () => canvas++,
            peeks: peeks.stream,
            agentStatus: (node) =>
                SizedBox.square(dimension: 6, key: ValueKey('status-$node')),
          ),
        ),
      );
      peeks.add('revisao-de-pr');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('agent-skill-detail')), findsOne);
      expect(find.text('Skills de claude'), findsOne, reason: 'o voltar');
      expect(find.byKey(const ValueKey('status-claude')), findsOne);
      expect(
        tester
            .widget<Button>(find.byKey(const ValueKey('chat-skills-agent')))
            .selected,
        isTrue,
      );
      // Outro ⇥ troca a skill sem empilhar popover.
      peeks.add('rust-ffi');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('agent-skill-detail')), findsOne);
      expect(
        tester
            .widget<Button>(find.byKey(const ValueKey('chat-skills-agent')))
            .selected,
        isTrue,
      );
      expect(find.text('Skills de claude'), findsOne);
      await tester.tap(find.byKey(const ValueKey('skill-detail-back')));
      await tester.pump();
      expect(find.byKey(const ValueKey('agent-skill-detail')), findsNothing);
      expect(find.byKey(const ValueKey('agent-own-revisao-de-pr')), findsOne);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
