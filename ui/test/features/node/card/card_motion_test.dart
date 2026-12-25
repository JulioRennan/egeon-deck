import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_avatar.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/avatar_stage.dart' as p;
import '../../../support/eg_host.dart';

void main() {
  testWidgets('o CardAvatar com quadros prontos mede o mesmo que parado', (
    tester,
  ) async {
    for (final status in Status.values) {
      CardAvatar card({required bool moving}) => CardAvatar(
        status: status,
        color: EgeonColors.dark.accent,
        sprite: 'mago',
        maestro: true,
        moving: moving,
      );
      await tester.pumpWidget(egHost(card(moving: false)));
      final still = tester.getSize(find.byType(CardAvatar));
      await tester.pumpWidget(egHost(card(moving: true)));
      await p.settle(tester);
      expect(find.byType(MovingAvatar), findsOneWidget);
      expect(tester.getSize(find.byType(CardAvatar)), still);
      expect(tester.takeException(), isNull, reason: status.name);
      await tester.pumpWidget(const SizedBox());
      expect(MovingAvatarSheet.liveCount, 0);
      expect(p.ticking, isFalse);
    }
  });
}
