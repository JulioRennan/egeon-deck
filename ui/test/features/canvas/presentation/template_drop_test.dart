import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/template_drag.dart';
import 'package:egeon_client/features/canvas/domain/errors/canvas_error.dart';
import 'package:egeon_deck/features/canvas/presentation/widgets/template_drop_area.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_frame.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/eg_host.dart';
import '../../../support/in_memory_canvas_repository.dart';
import '../../../support/pump_canvas.dart';

const _review = TemplateDrag(
  name: 'Revisão de PR',
  nodes: ['revisor', 'qa'],
  linked: true,
  preview: Size(208, 280),
);

/// Soltar um template da barra no canvas de uma bancada.
void main() {
  final caption = find.byKey(const ValueKey('template-drop-caption'));

  testEg('a frase diz o que entra, embaixo da prévia ou por cima dela', (
    tester,
  ) async {
    final drops = <Offset>[];
    await tester.pumpWidget(
      egHost(
        fill: true,
        TemplateDropArea(
          onDrop: (_, corner) => drops.add(corner),
          child: const Align(
            alignment: Alignment.topLeft,
            child: Draggable<TemplateDrag>(
              data: _review,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: SizedBox(width: 10, height: 10),
              child: ColoredBox(
                color: Color(0xFF000000),
                child: SizedBox(width: 50, height: 50),
              ),
            ),
          ),
        ),
      ),
    );
    final hand = await tester.startGesture(
      const Offset(20, 20),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveTo(const Offset(300, 100));
    await tester.pump();
    await tester.pump();
    expect(
      find.textContaining(
        'Soltar acrescenta revisor e qa onde você soltar, ligados como no '
        'template. O que já está na bancada não muda.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(tester.getTopLeft(caption), const Offset(300, 392));

    final height = tester.getSize(find.byType(TemplateDropArea)).height;
    await hand.moveTo(Offset(300, height - 200));
    await tester.pump();
    await tester.pump();
    expect(tester.getBottomLeft(caption), Offset(300, height - 212));

    await hand.up();
    await tester.pump();
    expect(drops, [Offset(300, height - 200)]);
    expect(caption, findsNothing);
  });

  Future<void> drop(WidgetTester tester) async {
    tester
        .widget<DragTarget<TemplateDrag>>(find.byType(DragTarget<TemplateDrag>))
        .onAcceptWithDetails!(
      DragTargetDetails(data: _review, offset: const Offset(300, 300)),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testEg('no canvas, soma os nós e diz com que nome entraram', (tester) async {
    final repository = InMemoryCanvasRepository();
    await pumpCanvas(tester, repository);
    await drop(tester);
    expect(repository.droppedTemplates.single.$1, 'Revisão de PR');
    expect(
      find.textContaining(
        'Revisão de PR acrescentou revisor e qa-2 à bancada',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });

  group('o realce de quem chegou', () {
    CardFrame frame(WidgetTester tester, String id) => tester
        .widgetList<CardFrame>(find.byType(CardFrame))
        .singleWhere((card) => card.id == id);

    Future<void> arrive(WidgetTester tester) async {
      await pumpCanvas(
        tester,
        InMemoryCanvasRepository(
          cards: const [
            CanvasCard(
              id: 'antigo',
              kind: NodeKind.shell,
              title: 'antigo',
              frame: Rect.fromLTWH(20, 100, 400, 300),
            ),
            CanvasCard(
              id: 'revisor',
              kind: NodeKind.shell,
              title: 'revisor',
              frame: Rect.fromLTWH(460, 100, 400, 300),
            ),
          ],
        ),
      );
      await drop(tester);
      expect(frame(tester, 'revisor').arrival, isNotNull);
      expect(frame(tester, 'antigo').arrival, isNull);
    }

    testEg('some sozinho em alguns segundos', (tester) async {
      await arrive(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(frame(tester, 'revisor').arrival, isNotNull);
      await tester.pump(const Duration(seconds: 3));
      expect(frame(tester, 'revisor').arrival, isNull);
    });

    testEg('some no primeiro clique em qualquer ponto do canvas', (
      tester,
    ) async {
      await arrive(tester);
      await tester.tapAt(const Offset(100, 700));
      await tester.pump();
      expect(frame(tester, 'revisor').arrival, isNull);
      await tester.pump(const Duration(seconds: 7));
    });
  });

  testEg('o que o core recusa vira aviso', (tester) async {
    await pumpCanvas(
      tester,
      InMemoryCanvasRepository()
        ..templateError = const CanvasRefused('este template não tem nós'),
    );
    await drop(tester);
    expect(find.text('este template não tem nós'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });
}
