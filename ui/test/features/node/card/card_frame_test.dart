import 'package:egeon_deck/commons/widgets/agent_avatar.dart';
import 'package:egeon_deck/commons/widgets/eg/identity.dart';
import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_deck/features/node/card/domain/entities/card_activity.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_frame.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_metrics.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/eg_host.dart';

CardFrame frame(
  NodeKind kind, {
  CardActivity activity = CardActivity.none,
  bool maestro = false,
  Widget? accessory,
  VoidCallback? onDragStart,
  String title = 'x',
  Identity? identity,
}) => CardFrame(
  id: 'x',
  kind: kind,
  title: title,
  avatar: 'mago',
  identity: identity,
  subtitle: '~/Documents/a/b/c',
  height: 400,
  linkable: false,
  activity: activity,
  maestro: maestro,
  accessory: accessory,
  onConfigure: () {},
  onWorktree: () {},
  onDragStart: (_) => onDragStart?.call(),
  onDrag: (_) {},
  onDragEnd: () {},
  onResize: (_) {},
  onResizeEnd: () {},
  onClose: () {},
  onPortDrag: (_) {},
  onPortRelease: (_) {},
  onPortCancel: () {},
  child: const SizedBox.expand(key: ValueKey('body')),
);

Widget host(Widget child) =>
    egHost(SizedBox(width: 600, height: 400, child: child));

void main() {
  testWidgets('o cabeçalho do terminal tem 63 e o dos outros nós, 50', (
    tester,
  ) async {
    expect(CardFrame.headerHeightOf(NodeKind.agent), 63);
    expect(CardFrame.headerHeightOf(NodeKind.shell), 63);
    expect(CardFrame.headerHeightOf(NodeKind.web), 50);
    expect(CardFrame.headerHeightOf(NodeKind.queue), 50);
  });

  testWidgets('o agente leva o retrato; o shell, o >_, e os dois a etiqueta', (
    tester,
  ) async {
    await tester.pumpWidget(host(frame(NodeKind.agent)));
    expect(tester.widget<AgentAvatar>(find.byType(AgentAvatar)).sprite, 'mago');
    expect(find.text('Parado'), findsOneWidget);
    await tester.pumpWidget(host(frame(NodeKind.shell)));
    expect(find.byType(AgentAvatar), findsNothing);
    expect(find.text('>_'), findsOneWidget);
    expect(find.text('Parado'), findsOneWidget);
  });

  testWidgets('nome comprido não estoura o cabeçalho do card mínimo', (
    tester,
  ) async {
    await tester.pumpWidget(
      egHost(
        SizedBox(
          width: 280,
          height: 180,
          child: frame(
            NodeKind.agent,
            title: 'implementacao-do-login-com-google',
            maestro: true,
            activity: const CardActivity(
              state: 'awaiting',
              waitingOn: ['back', 'painel'],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('maestro'), findsOneWidget);
  });

  testWidgets('a borda é neutra; quem falhou a troca para danger', (
    tester,
  ) async {
    BoxDecoration deco() =>
        tester
                .widgetList<DecoratedBox>(find.byType(DecoratedBox))
                .firstWhere(
                  (d) => (d.decoration as BoxDecoration).boxShadow != null,
                )
                .decoration
            as BoxDecoration;
    await tester.pumpWidget(host(frame(NodeKind.agent)));
    expect((deco().border! as Border).top.color, EgeonColors.dark.lineStrong);
    expect(
      deco().boxShadow!.first.color,
      EgeonColors.dark.obsidian,
      reason: 'o contorno que separa cards encostados',
    );
    await tester.pumpWidget(
      host(
        frame(
          NodeKind.agent,
          activity: const CardActivity(state: 'failed', needsAttention: true),
        ),
      ),
    );
    expect(
      (deco().border! as Border).top.color,
      EgeonColors.dark.danger.withValues(alpha: 0.5),
    );
  });

  testWidgets('arrastado, o card leva a sombra de arrasto', (tester) async {
    await tester.pumpWidget(host(frame(NodeKind.agent)));
    List<BoxShadow>? shadows() =>
        (tester
                    .widgetList<DecoratedBox>(find.byType(DecoratedBox))
                    .firstWhere(
                      (d) => (d.decoration as BoxDecoration).boxShadow != null,
                    )
                    .decoration
                as BoxDecoration)
            .boxShadow;
    expect(shadows(), isNot(EgeonShadow.drag));
    final gesture = await tester.startGesture(
      tester.getTopLeft(find.byType(CardFrame)) + const Offset(300, 20),
    );
    await tester.pump();
    expect(shadows(), EgeonShadow.drag);
    await gesture.up();
    await tester.pump();
    expect(shadows(), isNot(EgeonShadow.drag));
  });

  testWidgets(
    'a faixa de controles ocupa 24 sob o cabeçalho, e o corpo começa em 95',
    (tester) async {
      await tester.pumpWidget(
        host(
          frame(
            NodeKind.agent,
            accessory: const SizedBox(key: ValueKey('strip')),
          ),
        ),
      );
      final strip = tester.getRect(find.byKey(const ValueKey('strip')));
      expect(strip.height, 24);
      expect(strip.top - tester.getTopLeft(find.byType(CardFrame)).dy, 63);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('body'))).dy -
            tester.getTopLeft(find.byType(CardFrame)).dy,
        95,
      );
    },
  );

  testWidgets('o fundo do cabeçalho leva a cor do agente; o maestro é sand', (
    tester,
  ) async {
    bool tinted(Identity identity) => tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .any(
          (d) =>
              d.color ==
              identity.color(EgeonColors.dark).withValues(alpha: 0.1),
        );
    await tester.pumpWidget(
      host(frame(NodeKind.agent, identity: Identity.teal)),
    );
    expect(tinted(Identity.teal), isTrue);
    await tester.pumpWidget(
      host(frame(NodeKind.agent, identity: Identity.teal, maestro: true)),
    );
    expect(tinted(Identity.sand), isTrue);
    await tester.pumpWidget(host(frame(NodeKind.shell)));
    expect(tinted(Identity.slate), isFalse, reason: 'o shell não tem cor');
  });

  test('o terminal usa JetBrains Mono 14/20 e a paleta nova', () {
    expect(TerminalMetrics.baseStyle.fontFamily, 'JetBrains Mono');
    expect(TerminalMetrics.baseStyle.fontSize, 14);
    expect(TerminalMetrics.baseStyle.height, closeTo(20 / 14, 1e-9));
  });
}
