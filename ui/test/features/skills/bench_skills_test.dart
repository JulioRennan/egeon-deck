import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/pressable.dart';
import 'package:egeon_deck/commons/widgets/eg/toggle.dart';
import 'package:egeon_deck/features/skills/domain/entities/skills_board.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/bench_skills_dialog.dart';
import 'package:egeon_deck/features/skills/presentation/widgets/skill_item.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_skills_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/skills_fixtures.dart';

/// Oito agentes com dez skills cada: o quadro compacto.
SkillsBoard crowdedBoard() => SkillsBoard.fromMap({
  'library': [
    for (var i = 0; i < 20; i++) {'name': 'skill-$i', 'source': 'egeon'},
  ],
  'nodes': [
    for (var n = 0; n < 8; n++)
      {
        'node': 'agente-$n',
        'delivery': 'live',
        'linked': [for (var i = 0; i < 10; i++) 'skill-${(n + i) % 20}'],
      },
  ],
});

void main() {
  late FakeSkillsRepository repo;

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> open(
    WidgetTester tester, {
    SkillsBoard? board,
    Size size = const Size(1500, 950),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = FakeSkillsRepository(board: board ?? sampleBoard());
    injectFakes(skills: repo);
    await tester.pumpWidget(
      egHost(
        fill: true,
        size: size,
        Builder(
          builder: (context) => Pressable(
            key: const ValueKey('open'),
            builder: (_, _) => const SizedBox.expand(),
            onPressed: () => unawaited(
              showBenchSkills(context, workbenchId: 'b1', benchName: 'deck'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(key('open'));
    await tester.pumpAndSettle();
  }

  Future<void> dragOnto(WidgetTester tester, Finder from, Finder to) async {
    final gesture = await tester.startGesture(tester.getCenter(from));
    await gesture.moveBy(const Offset(20, 20));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(to));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('cada agente com o que é dele, e a coluna do que é de todos', (
    tester,
  ) async {
    await open(tester);
    expect(key('bench-own-claude-revisao-de-pr'), findsOneWidget);
    expect(key('bench-all-flutter-widgets-egeon'), findsOneWidget);
    expect(key('bench-toggle-commits-convencionais'), findsOneWidget);
    expect(key('bench-globals-empty'), findsNothing);
    expect(
      tester.widget<Toggle>(key('bench-toggle-docs-pt-br')).on,
      isFalse,
      reason: 'desligada nesta bancada',
    );
    // Desligada na bancada não aparece nos agentes.
    expect(key('bench-inherited-claude-docs-pt-br'), findsNothing);
    expect(key('bench-inherited-codex-commits-convencionais'), findsOneWidget);
    expect(key('bench-wait-codex-commits-convencionais'), findsOneWidget);
    // Shell não é agente.
    expect(key('bench-agent-sh1'), findsNothing);
    expectHandOnEveryClickable(tester);
  });

  testWidgets('tirar de todos e ligar a global na bancada', (tester) async {
    await open(tester);
    await tester.tap(key('bench-remove-flutter-widgets-egeon'));
    await tester.tap(key('bench-toggle-docs-pt-br'));
    await tester.tap(key('bench-inherited-codex-commits-convencionais'));
    await tester.pump();
    expect(repo.calls, [
      'unlink b1 flutter-widgets-egeon *',
      'toggle b1 docs-pt-br * true',
      'toggle b1 commits-convencionais codex false',
    ]);
  });

  testWidgets('as já instaladas ficam fechadas, e se desligam de uma vez', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('O agente carrega sozinho, de ~/.claude'), findsOneWidget);
    expect(find.text('1 instalada · 1 ligada'), findsNWidgets(2));
    expect(key('bench-toggle-escrever-testes'), findsNothing);
    await tester.tap(key('bench-fold-imported'));
    await tester.pump();
    expect(key('bench-toggle-escrever-testes'), findsOneWidget);
    expect(key('bench-toggle-rust-ffi'), findsNothing, reason: 'do projeto');
    await tester.tap(key('bench-toggle-all-imported'));
    await tester.pump();
    expect(repo.calls, ['toggle b1 escrever-testes * false']);
    // Com todas desligadas, o mesmo interruptor liga.
    repo.push(sampleBoard(benchOff: ['escrever-testes']));
    await tester.pumpAndSettle();
    expect(find.text('1 instalada · 0 ligadas'), findsOneWidget);
    await tester.tap(key('bench-toggle-all-imported'));
    await tester.pump();
    expect(repo.calls.last, 'toggle b1 escrever-testes * true');
  });

  testWidgets('no agente, as já instaladas viram um resumo que abre', (
    tester,
  ) async {
    await open(tester);
    expect(key('bench-inherited-claude-escrever-testes'), findsNothing);
    expect(key('bench-inherited-claude-rust-ffi'), findsOneWidget);
    expect(find.text('+1 do Claude'), findsOneWidget);
    await tester.tap(key('bench-installed-claude'));
    await tester.pumpAndSettle();
    expectHandOnEveryClickable(tester);
    await tester.tap(key('bench-installed-claude-escrever-testes'));
    await tester.pump();
    expect(repo.calls, ['toggle b1 escrever-testes claude false']);
    // Desligada, a lista aberta acompanha e o ponto diz que falta reiniciar.
    repo.push(sampleBoard(restarting: true));
    await tester.pumpAndSettle();
    expect(find.text('0 do Claude'), findsOneWidget);
    expect(
      tester.widget<Toggle>(key('bench-installed-claude-escrever-testes')).on,
      isFalse,
    );
  });

  testWidgets('sem nenhuma global, o grupo fica e diz como marcar uma', (
    tester,
  ) async {
    await open(tester, board: crowdedBoard());
    expect(find.text('GLOBAIS'), findsOneWidget);
    expect(find.textContaining('marque "Global" em "Onde vale"'), findsOne);
  });

  testWidgets('o menu do item tira só do agente', (tester) async {
    await open(tester);
    await tester.tap(key('bench-own-claude-revisao-de-pr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tirar do claude'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['unlink b1 revisao-de-pr claude']);
  });

  testWidgets('arrastar para outro agente passa a skill: põe antes de tirar', (
    tester,
  ) async {
    await open(tester);
    await dragOnto(
      tester,
      key('bench-own-claude-revisao-de-pr'),
      key('bench-agent-codex'),
    );
    expect(repo.calls, [
      'link b1 revisao-de-pr codex',
      'unlink b1 revisao-de-pr claude',
    ]);
  });

  testWidgets('arrastar para a coluna vale para todos', (tester) async {
    await open(tester);
    await dragOnto(
      tester,
      key('bench-own-claude-revisao-de-pr'),
      key('bench-everyone'),
    );
    expect(repo.calls.first, 'link b1 revisao-de-pr *');
    expect(repo.calls, contains('unlink b1 revisao-de-pr claude'));
  });

  testWidgets('arrastar da coluna para um agente deixa só nele', (
    tester,
  ) async {
    await open(tester);
    await dragOnto(
      tester,
      find.descendant(
        of: key('bench-all-flutter-widgets-egeon'),
        matching: find.byType(SkillItem),
      ),
      key('bench-agent-codex'),
    );
    expect(repo.calls, [
      'link b1 flutter-widgets-egeon codex',
      'unlink b1 flutter-widgets-egeon *',
    ]);
  });

  testWidgets('a recusa do core aparece em cima da janela', (tester) async {
    await open(tester);
    repo.refuse = 'a skill não existe mais';
    await tester.tap(key('bench-remove-flutter-widgets-egeon'));
    await tester.pump();
    await tester.pump();
    expect(find.text('a skill não existe mais'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  group('adicionar da biblioteca', () {
    testWidgets('pelo agente: ele já vem marcado; duas de uma vez', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(key('bench-add-codex'));
      await tester.pumpAndSettle();
      expect(find.text('As skills que o codex ainda não tem.'), findsOneWidget);
      // Global e a da bancada já valem.
      expect(key('bench-pick-docs-pt-br'), findsNothing);
      expect(key('bench-pick-flutter-widgets-egeon'), findsNothing);
      expect(find.text('Já com claude'), findsOneWidget);
      expectHandOnEveryClickable(tester);
      await tester.tap(key('bench-pick-release-macos'));
      await tester.tap(key('bench-pick-migracoes-postgres'));
      await tester.pump();
      await tester.tap(find.text('Adicionar 2 skills'));
      await tester.pumpAndSettle();
      expect(repo.calls, [
        'link b1 release-macos codex',
        'link b1 migracoes-postgres codex',
      ]);
      expect(key('bench-everyone'), findsOneWidget, reason: 'voltou');
    });

    testWidgets('para todos, com a busca', (tester) async {
      await open(tester);
      await tester.tap(key('bench-skills-add'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: key('bench-add-search'),
          matching: find.byType(EditableText),
        ),
        'dmg',
      );
      await tester.pump();
      expect(key('bench-pick-migracoes-postgres'), findsNothing);
      await tester.tap(key('bench-pick-release-macos'));
      await tester.pump();
      await tester.tap(key('bench-add-confirm'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['link b1 release-macos *']);
    });
  });

  testWidgets('oito agentes com dez skills: itens menores, sem estourar', (
    tester,
  ) async {
    await open(tester, board: crowdedBoard());
    final item = tester.widget<SkillItem>(
      find.descendant(
        of: key('bench-own-agente-7-skill-7'),
        matching: find.byType(SkillItem),
      ),
    );
    expect(item.size, 40);
  });

  testWidgets('oito agentes numa janela baixa: rola', (tester) async {
    await open(tester, board: crowdedBoard(), size: const Size(1100, 640));
    expect(tester.takeException(), isNull);
  });

  test('os automáticos não se repetem, e o escolhido vence', () {
    final board = crowdedBoard();
    final items = {
      for (final s in board.library) skillFigure(board, s.name).item,
    };
    expect(items, hasLength(board.library.length));
    final chosen = SkillsBoard.fromMap({
      'library': [
        {
          'name': 'a',
          'source': 'egeon',
          'look': {'item': 'lupa', 'color': 'sand'},
        },
        {
          'name': 'b',
          'source': 'egeon',
          'look': {'item': 'item-do-futuro', 'color': 'sand'},
        },
      ],
    });
    expect(skillFigure(chosen, 'a').item, 'lupa');
    expect(skillFigure(chosen, 'b').item, isNot('item-do-futuro'));
  });
}
