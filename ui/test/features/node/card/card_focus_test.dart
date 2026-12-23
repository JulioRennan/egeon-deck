import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/node/card/domain/entities/card_activity.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_frame.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/card_border_of.dart';
import '../../../support/eg_host.dart';

/// O card em que você está digitando leva o `accent` na borda (decisão 111);
/// alerta ganha de foco.
void main() {
  final c = EgeonColors.dark;
  final focused = c.accent.withValues(alpha: 0.5);

  Future<FocusNode> mount(WidgetTester tester, {bool alert = false}) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      egHost(
        SizedBox(
          width: 400,
          height: 300,
          child: CardFrame(
            id: 'sh',
            kind: NodeKind.shell,
            title: 'sh',
            subtitle: '~',
            height: 300,
            linkable: false,
            activity: alert
                ? const CardActivity(state: 'asking', needsAttention: true)
                : CardActivity.none,
            onDragStart: (_) {},
            onDrag: (_) {},
            onDragEnd: () {},
            onResize: (_) {},
            onResizeEnd: () {},
            onClose: () {},
            onPortDrag: (_) {},
            onPortRelease: (_) {},
            onPortCancel: () {},
            child: Focus(focusNode: node, child: const SizedBox.expand()),
          ),
        ),
      ),
    );
    return node;
  }

  Color border(WidgetTester tester) => borderOf(tester, find.byType(CardFrame));

  testWidgets('foco dentro do card acende a borda em accent', (tester) async {
    final node = await mount(tester);
    expect(border(tester), EgeonColors.overlay12);
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(node.hasFocus, isTrue, reason: 'o teste deu o foco');
    expect(border(tester), focused);
    node.unfocus();
    await tester.pump();
    await tester.pump();
    expect(border(tester), EgeonColors.overlay12);
  });

  testWidgets('alerta ganha de foco', (tester) async {
    final node = await mount(tester, alert: true);
    node.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(border(tester), c.attention.withValues(alpha: 0.5));
  });
}
