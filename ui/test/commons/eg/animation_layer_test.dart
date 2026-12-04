import 'package:egeon_deck/commons/widgets/eg/attention_ring.dart';
import 'package:egeon_deck/commons/widgets/eg/hourglass.dart';
import 'package:egeon_deck/commons/widgets/eg/spinner.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

/// Conta quantas vezes o vizinho da animação foi pintado.
class _Counter extends CustomPainter {
  var paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(_Counter old) => false;
}

void main() {
  final cases = <String, Widget>{
    'pulso': const AttentionRing(child: SizedBox(width: 8, height: 8)),
    'spinner': const Spinner(),
    'ampulheta': const Hourglass(),
  };
  for (final MapEntry(key: name, value: animation) in cases.entries) {
    testWidgets('o $name anima sem repintar o que está em volta', (
      tester,
    ) async {
      final counter = _Counter();
      await tester.pumpWidget(
        egHost(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(size: const Size(20, 20), painter: counter),
              animation,
            ],
          ),
        ),
      );
      final before = counter.paints;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(counter.paints, before, reason: 'a animação tem camada própria');
    });
  }
}
