import 'package:egeon_deck/commons/utils/app_shortcut.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/card_menu.dart';
import '../../../support/in_memory_canvas_repository.dart';
import '../../../support/pump_canvas.dart';

/// O ⋯ do card de terminal (decisão 111): todas as ações num menu só, e o mesmo
/// no botão direito do cabeçalho. Web e fila não o têm.
void main() {
  const shell = CanvasCard(
    id: 'sh',
    kind: NodeKind.shell,
    title: 'sh',
    subtitle: '~/x/api',
    frame: Rect.fromLTWH(200, 300, 720, 460),
  );
  const web = CanvasCard(
    id: 'w',
    kind: NodeKind.web,
    title: 'w',
    subtitle: 'https://docs.rs',
    frame: Rect.fromLTWH(1100, 300, 720, 460),
  );

  Future<List<String>> mount(WidgetTester tester) async {
    final log = <String>[];
    await pumpCanvas(
      tester,
      InMemoryCanvasRepository(cards: const [shell, web]),
      onCopyPath: (card) => log.add('copiar ${card.subtitle}'),
      onOpenFolder: (card) => log.add('pasta ${card.id}'),
      onOpenInEditor: (card) => log.add('vscode ${card.id}'),
      onRequestWorktree: (card) => log.add('worktree ${card.id}'),
      onRequestConfigure: (card) => log.add('editar ${card.id}'),
    );
    return log;
  }

  testWidgets('cada item do menu faz a ação do terminal', (tester) async {
    final log = await mount(tester);
    for (final label in [
      '~/x/api',
      'Abrir no Finder',
      'Abrir no VS Code',
      'Branch e worktree…',
      'Editar…',
    ]) {
      await chooseCardAction(tester, 'sh', label);
    }
    expect(log, [
      'copiar ~/x/api',
      'pasta sh',
      'vscode sh',
      'worktree sh',
      'editar sh',
    ]);
    await chooseCardAction(tester, 'sh', 'Fechar terminal');
    await tester.pump();
    expect(find.byKey(const ValueKey('card-sh')), findsNothing);
  });

  testWidgets('só o agente se nomeia sozinho, e o nome novo se escreve', (
    tester,
  ) async {
    final toggled = <bool>[];
    CanvasCard agent(String? name) => CanvasCard.fromNode({
      'id': 'claude',
      'type': 'agent',
      'name': ?name,
      'auto_name': true,
      'frame': {'x': 200, 'y': 300, 'w': 720, 'h': 460},
    });
    final repository = InMemoryCanvasRepository(cards: [agent(null), web]);
    await pumpCanvas(
      tester,
      repository,
      onAutoName: (card) => toggled.add(card.autoName),
    );
    expect(find.text('claude'), findsOneWidget);
    await chooseCardAction(tester, 'claude', 'Nomear automaticamente');
    expect(toggled, [true]);

    expect(agent('Revisor de PR').title, 'Revisor de PR');
    expect(agent('Revisor de PR').id, 'claude');
  });

  testWidgets('o botão direito no cabeçalho abre o mesmo menu', (tester) async {
    final log = await mount(tester);
    final corner = tester.getTopLeft(find.byKey(const ValueKey('card-sh')));
    await tester.tapAt(
      corner + const Offset(200, 6),
      buttons: kSecondaryButton,
    );
    await tester.pump();
    expect(find.text('Endereço'), findsOneWidget);
    expect(find.text('Fechar terminal'), findsOneWidget);
    await tester.tap(find.text('Branch e worktree…'));
    await tester.pump();
    expect(log, ['worktree sh']);
  });

  testWidgets('o caminho saiu do cabeçalho; o web guarda o subtítulo e o ✕', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('~/x/api'), findsNothing);
    expect(cardMore('w'), findsNothing);
    expect(find.text('https://docs.rs'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-close')), findsOneWidget);
  });

  testWidgets('fora do macOS não se fala em Finder', (tester) async {
    debugUsesCommandKey = false;
    addTearDown(() => debugUsesCommandKey = true);
    final log = await mount(tester);
    await chooseCardAction(tester, 'sh', 'Abrir a pasta');
    expect(log, ['pasta sh']);
  });
}
