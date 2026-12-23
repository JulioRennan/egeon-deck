import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/eg/status_dot.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_deck/features/canvas/presentation/page/node_status_dot.dart';
import 'package:egeon_deck/features/node/card/domain/entities/card_activity.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/in_memory_canvas_repository.dart';
import '../../support/inject_fakes.dart';

void main() {
  testWidgets('o ponto do nó sai do estado do card no canvas', (tester) async {
    injectFakes(
      canvas: InMemoryCanvasRepository(
        cards: const [
          CanvasCard(
            id: 'claude',
            kind: NodeKind.agent,
            title: 'claude',
            subtitle: '~/x',
            frame: Rect.fromLTWH(0, 0, 720, 460),
            activity: CardActivity(needsAttention: true),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      egHost(
        const Column(
          children: [
            NodeStatusDot(workbenchId: 'b1', nodeId: 'claude'),
            NodeStatusDot(workbenchId: 'b1', nodeId: 'sumiu'),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final dot = tester.widget<StatusDot>(find.byType(StatusDot));
    expect(dot.status, Status.attention);
    // O nó que não está no canvas não ganha ponto.
    expect(find.byKey(const ValueKey('node-status-sumiu')), findsNothing);
  });
}
