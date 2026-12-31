import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/component_drag.dart';
import 'package:egeon_deck/features/canvas/presentation/widgets/component_drop_area.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/eg_host.dart';
import '../../../support/in_memory_canvas_repository.dart';
import '../../../support/pump_canvas.dart';

const _qa = ComponentDrag(name: 'QA', nodeId: 'qa', kind: NodeKind.agent);

/// Soltar um componente da barra no canvas.
void main() {
  final preview = find.byKey(const ValueKey('component-drop-preview'));

  testEg('mostra onde o terminal nasce e o que ele vira, até soltar', (
    tester,
  ) async {
    final drops = <(String, Offset)>[];
    await tester.pumpWidget(
      egHost(
        fill: true,
        Row(
          children: [
            Draggable<ComponentDrag>(
              data: _qa,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: const SizedBox(width: 10, height: 10),
              child: const ColoredBox(
                color: Color(0xFF000000),
                child: SizedBox(width: 200, height: 800),
              ),
            ),
            Expanded(
              child: ComponentDropArea(
                benchName: 'deck',
                sizeOnScreen: (_) => const Size(360, 230),
                onDrop: (c, corner) => drops.add((c.name, corner)),
                child: const SizedBox.expand(
                  child: ColoredBox(color: Color(0xFF111111)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final hand = await tester.startGesture(
      const Offset(100, 100),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(preview, findsNothing);
    await hand.moveTo(const Offset(420, 318));
    await tester.pump();
    // O canvas começa em 200, e a moldura 20 × 18 antes da etiqueta.
    expect(tester.getRect(preview), const Rect.fromLTWH(400, 300, 360, 230));
    expect(find.textContaining('deck/qa', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('na raiz da bancada', findRichText: true),
      findsOneWidget,
    );

    await hand.moveTo(const Offset(100, 318));
    await tester.pump();
    expect(preview, findsNothing, reason: 'saiu do canvas');

    await hand.moveTo(const Offset(420, 318));
    await hand.up();
    await tester.pump();
    expect(drops, [('QA', const Offset(200, 300))]);
    expect(preview, findsNothing);
  });

  testWidgets('no canvas, cria o terminal do componente', (tester) async {
    await pumpCanvas(tester, InMemoryCanvasRepository());
    final target = tester.widget<DragTarget<ComponentDrag>>(
      find.byType(DragTarget<ComponentDrag>),
    );
    target.onAcceptWithDetails!(
      DragTargetDetails(data: _qa, offset: const Offset(300, 300)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('QA'), findsOneWidget);
  });
}
