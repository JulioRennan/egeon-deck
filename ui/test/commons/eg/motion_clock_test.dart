import 'package:egeon_deck/commons/widgets/eg/spinner.dart';
import 'package:flutter/widgets.dart';

import '../../support/eg_host.dart';

import 'package:egeon_deck/commons/widgets/eg/motion_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'o relógio bate 30 vezes por segundo só enquanto alguém ouve, e zera ao parar',
    (tester) async {
      final clock = MotionClock.instance;
      var beats = 0;
      void listener() => beats++;
      clock.addListener(listener);
      await tester.pump(const Duration(milliseconds: 110));
      expect(beats, 3, reason: '30 batidas por segundo, não uma por vsync');
      expect(
        clock.phase(const Duration(milliseconds: 900)),
        closeTo(100 / 900, 0.001),
      );
      clock.removeListener(listener);
      expect(clock.phase(const Duration(milliseconds: 900)), 0);
      await tester.pump(const Duration(milliseconds: 500));
      expect(beats, 3, reason: 'sem ninguém ouvindo, o relógio para');
    },
  );

  testWidgets('o spinner reconstruído em rajada continua girando', (
    tester,
  ) async {
    late StateSetter rebuild;
    await tester.pumpWidget(
      egHost(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            // Instância nova a cada build, como num pai que reconstrói: um
            // `const` igual seria reaproveitado e não testaria nada.
            // ignore: prefer_const_constructors
            return Spinner();
          },
        ),
      ),
    );
    double turns() => tester
        .widget<RotationTransition>(find.byType(RotationTransition))
        .turns
        .value;
    for (var i = 0; i < 6; i++) {
      rebuild(() {});
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(turns(), closeTo(300 / 900, 0.02), reason: 'não volta ao zero');
  });

  // O testWidgets falha com "Timer is still pending" se o relógio não parar.
  testWidgets('quem sai de dentro da batida também para o relógio', (
    tester,
  ) async {
    final clock = MotionClock.instance;
    var beats = 0;
    void once() {
      beats++;
      clock.removeListener(once);
    }

    clock.addListener(once);
    await tester.pump(MotionClock.step * 3);
    expect(beats, 1);
    expect(clock.elapsed, Duration.zero);
  });
}
