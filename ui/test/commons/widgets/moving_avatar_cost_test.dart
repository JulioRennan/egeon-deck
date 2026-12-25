import 'dart:math';

import 'package:egeon_deck/commons/utils/pixel_motion/avatar_rigs.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_clip.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_state.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/avatar_pixels.dart';
import '../../support/avatar_stage.dart' as p;

/// Pinturas em cada um dos 5 segundos de relógio falso, a 60 quadros por
/// segundo.
Future<List<int>> paints(WidgetTester tester) async {
  final render = tester.renderObject(
    find.descendant(
      of: find.byType(MovingAvatar),
      matching: find.byType(CustomPaint),
    ),
  );
  final perSecond = <int>[];
  var count = 0;
  debugOnProfilePaint = (o) {
    if (o == render) count++;
  };
  for (var second = 0; second < 5; second++) {
    count = 0;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    perSecond.add(count);
  }
  debugOnProfilePaint = null;
  return perSecond;
}

void main() {
  for (final status in Status.values) {
    testWidgets('pinturas: ${status.name}', (tester) async {
      await p.mount(tester, [p.slot(0, status: status, replay: true)]);
      await p.settle(tester);
      final first = await paints(tester);
      final after = await paints(tester);
      expect(first.every((n) => n <= 10), isTrue, reason: '$first');
      if (const [Status.success, Status.danger].contains(status)) {
        expect(after.every((n) => n <= 6), isTrue, reason: 'descanso: $after');
      }
      if (status == Status.dead) {
        expect(after, everyElement(0));
        expect(p.ticking, isFalse);
      }
      await p.end(tester);
    });
  }

  testWidgets('pinturas: running em cada ofício', (tester) async {
    var worst = 0;
    final byCraft = {
      for (final MapEntry(:key, :value) in avatarRigs.entries) value.craft: key,
    };
    for (final sprite in byCraft.values) {
      await p.mount(tester, [p.slot(0, sprite: sprite)]);
      await p.settle(tester);
      for (final n in await paints(tester)) {
        worst = max(worst, n);
      }
      await p.end(tester);
      await tester.pumpWidget(const SizedBox());
    }
    expect(worst, lessThanOrEqualTo(10));
  });

  test('bytes de imagem por estado, mago', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final mago = await readSprite('mago');
    for (final status in Status.values) {
      final clip = clipOf(status, mago.rig);
      final tint = cardStatusColor(EgeonColors.dark, status).toARGB32();
      final baked = bakeClip(mago, clip, tint);
      final bytes = baked.frames.fold(0, (a, f) => a + f.length);
      // Até 64 quadros: dez retratos diferentes trabalhando, uns 40 MB.
      expect(bytes, lessThanOrEqualTo(4 * 1024 * 1024), reason: status.name);
    }
  });
}
