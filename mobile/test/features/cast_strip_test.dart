import 'dart:io';
import 'dart:ui' as ui;

import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_mobile/features/chat/presentation/widgets/cast_strip.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_computer.dart';
import '../support/phone.dart';

void main() {
  final more = find.byKey(const ValueKey('more-people'));

  Future<void> show(WidgetTester tester, int count, {int? asking}) => showPhone(
    tester,
    ColoredBox(
      color: EgeonColors.dark.obsidian,
      child: Padding(
        padding: const EdgeInsets.only(top: 100),
        child: Align(
          alignment: Alignment.topLeft,
          child: CastStrip(
            agents: [
              for (var i = 0; i < count; i++)
                ChatParticipantInfo.fromMap(
                  person('a$i', activity: i == asking ? 'asking' : 'ready'),
                ),
            ],
            to: 'a0',
            onEveryone: () {},
            onAgent: (_) {},
            onSheet: (_) {},
            onTeam: () {},
          ),
        ),
      ),
    ),
  );

  testWidgets('cabendo todos, não há selo', (tester) async {
    await show(tester, 4);
    expect(more, findsNothing);
    await leavePhone(tester);
  });

  testWidgets('o selo conta quem falta ver, anda a fila e some no fim', (
    tester,
  ) async {
    await show(tester, 8, asking: 7);
    if (Platform.environment['EGEON_SHOTS'] case final folder?) {
      final shot = phoneShot.currentContext!.findRenderObject()! as dynamic;
      await tester.runAsync(() async {
        final image = await shot.toImage(pixelRatio: 2.0) as ui.Image;
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$folder/fila.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    expect(find.descendant(of: more, matching: find.text('4')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('precisa de você')), findsWidgets);
    for (var i = 0; i < 4 && more.evaluate().isNotEmpty; i++) {
      await tester.tap(more);
      await settle(tester);
    }
    expect(more, findsNothing);
    expect(find.byKey(const ValueKey('to-a7')).hitTestable(), findsOneWidget);
    await leavePhone(tester);
  });
}
