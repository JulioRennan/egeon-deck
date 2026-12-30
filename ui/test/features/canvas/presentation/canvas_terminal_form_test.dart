import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_deck/features/canvas/presentation/cubit/canvas_tool_cubit.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/card_menu.dart';
import '../../../support/in_memory_canvas_repository.dart';
import '../../../support/pump_canvas.dart';

/// Onde o formulário de terminal se abre a partir do canvas: o ⋯ do card,
/// o menu do botão Terminal e o terminal solto sem componente.
void main() {
  testWidgets(
    '"Editar…" do card de terminal pede o formulário; o web não tem',
    (tester) async {
      final asked = <String>[];
      await pumpCanvas(
        tester,
        InMemoryCanvasRepository(),
        onRequestConfigure: (CanvasCard card) => asked.add(card.id),
      );
      expect(cardMore('web1'), findsNothing);
      await chooseCardAction(tester, 'sh1', 'Editar…');
      await chooseCardAction(tester, 'claude', 'Editar…');
      expect(asked, ['sh1', 'claude']);
    },
  );

  testWidgets('segurar o Terminal lista os componentes salvos na hora', (
    tester,
  ) async {
    final configured = <Rect>[];
    await pumpCanvas(
      tester,
      InMemoryCanvasRepository(),
      componentNames: const ['revisor', 'build'],
      onConfigureTerminal: configured.add,
    );
    await tester.longPress(find.byKey(const ValueKey('tool-agent')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Componentes salvos'), findsOneWidget);
    expect(find.text('revisor'), findsOneWidget);
    expect(find.text('build'), findsOneWidget);
    await tester.tap(find.text('Configurar novo agente…'));
    await tester.pump();
    // O que está à vista, no espaço do canvas: é onde o core põe o nó.
    expect(configured.single.isEmpty, isFalse);
  });

  testWidgets('terminal solto sem componente abre o formulário naquele lugar', (
    tester,
  ) async {
    final asked = <TerminalSpot>[];
    final repo = InMemoryCanvasRepository();
    await pumpCanvas(tester, repo, onConfigureTerminalAt: asked.add);

    await pickTool(tester, 'shell');
    await tester.pump();
    await tester.tapAt(const Offset(600, 600));
    await tester.pump();
    await tester.pump();

    expect(asked.single.tool, CanvasTool.shell);
    // O repositório falso chama o terminal novo de `sh`: ele não nasceu.
    expect(find.byKey(const ValueKey('card-sh')), findsNothing);
  });

  testWidgets('o botão direito no Terminal abre o mesmo menu do segurar', (
    tester,
  ) async {
    await pumpCanvas(
      tester,
      InMemoryCanvasRepository(),
      componentNames: const ['revisor'],
    );
    await tester.tap(
      find.byKey(const ValueKey('tool-agent')),
      buttons: kSecondaryButton,
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Componentes salvos'), findsOneWidget);
    expect(find.text('revisor'), findsOneWidget);
  });

  testWidgets('parar o mouse num botão da barra mostra a dica, sem atalho', (
    tester,
  ) async {
    await pumpCanvas(tester, InMemoryCanvasRepository());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('tool-agent'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Terminal de agente'), findsOneWidget);
  });
}
