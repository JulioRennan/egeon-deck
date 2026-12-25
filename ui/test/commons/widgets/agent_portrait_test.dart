import 'package:egeon_deck/commons/widgets/agent_portrait.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/avatar_stage.dart' as p;
import '../../support/eg_host.dart';

void main() {
  testWidgets('sem estado o retrato respira, cada um no seu tempo', (
    tester,
  ) async {
    AgentPortrait portrait(String sprite, int id) => AgentPortrait(
      sprite,
      key: ValueKey(id),
      size: 40,
      color: EgeonColors.dark.accent,
    );
    await tester.pumpWidget(
      egHost(Row(children: [portrait('mago', 0), portrait('druida', 1)])),
    );
    await p.settle(tester);
    final seen = <(int, int)>{};
    for (var i = 0; i < 14; i++) {
      await p.advance(tester, 300);
      seen.add((p.frameOf(tester), p.frameOf(tester, 1)));
    }
    expect({for (final s in seen) s.$1}.length, greaterThan(2));
    expect(seen.any((s) => s.$1 != s.$2), isTrue, reason: 'não em coro');

    await tester.pumpWidget(const SizedBox());
    expect(MovingAvatarSheet.liveCount, 0);
    expect(p.ticking, isFalse);
  }, skip: !avatarMotion);
}
