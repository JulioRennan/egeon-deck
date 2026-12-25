import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_face.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/avatar_stage.dart' as p;
import '../../support/eg_host.dart';

void main() {
  testWidgets('com o estado o retrato se mexe; o das mensagens respira', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(const ChatFace('front')));
    expect(
      tester.widget<MovingAvatar>(find.byType(MovingAvatar)).status,
      Status.ready,
    );
    final still = tester.getSize(find.byType(ChatFace));

    for (final activity in ['working', 'asking', 'waiting', 'idle']) {
      await tester.pumpWidget(egHost(ChatFace('front', activity: activity)));
      await p.settle(tester);
      expect(find.byType(MovingAvatar), findsOneWidget, reason: activity);
      expect(tester.getSize(find.byType(ChatFace)), still, reason: activity);
      expect(tester.takeException(), isNull, reason: activity);
    }

    await tester.pumpWidget(const SizedBox());
    expect(MovingAvatarSheet.liveCount, 0);
    expect(p.ticking, isFalse, reason: 'ninguém na tela, nada bate');
  }, skip: !avatarMotion);
}
