import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_face.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_header.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egeon_ds/commons/widgets/eg/status.dart';
import 'package:egeon_ds/commons/widgets/moving_avatar.dart';

import '../../support/eg_host.dart';

void main() {
  testEg('o rosto de quem está com o terminal fechado fica na cor cheia', (
    tester,
  ) async {
    await tester.pumpWidget(
      egHost(
        fill: true,
        ChatHeader(
          participants: const [
            ChatParticipantInfo(
              id: 'front',
              address: 'deck/front',
              isAgent: true,
              activity: 'dead',
            ),
          ],
          queueCount: 0,
          queueOpen: false,
          onToggleQueue: () {},
          onPick: (_) {},
        ),
      ),
    );
    await tester.pump();
    final faded = find.ancestor(
      of: find.byType(ChatFace),
      matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1),
    );
    expect(find.byType(ChatFace), findsOneWidget);
    expect(faded, findsNothing);
    // O movimento do encerrado termina numa sombra cinza.
    expect(
      find.byWidgetPredicate(
        (w) => w is MovingAvatar && w.status == Status.dead,
      ),
      findsNothing,
    );
  });
}
