import 'package:egeon_deck/features/node/card/presentation/widgets/card_motion.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_repaint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('os terminais lentos se redesenham juntos, no mesmo relógio', (
    tester,
  ) async {
    final a = TerminalRepaint(BodyPace.slow);
    final b = TerminalRepaint(BodyPace.slow);
    final ticks = <String>[];
    a.addListener(() => ticks.add('a'));
    b.addListener(() => ticks.add('b'));

    a.changed();
    await tester.pump(const Duration(milliseconds: 120));
    b.changed();
    expect(ticks, isEmpty);

    // b mudou no meio do passo de a, e mesmo assim sai no mesmo tique.
    await tester.pump(const Duration(milliseconds: 130));
    expect(ticks, ['a', 'b']);

    await tester.pump(TerminalRepaint.slowStep);
    expect(ticks, ['a', 'b'], reason: 'sem mudança, sem redesenho');

    a.dispose();
    b.dispose();
  });

  testWidgets('quem sai do ritmo lento sai do relógio', (tester) async {
    final a = TerminalRepaint(BodyPace.slow);
    var count = 0;
    a.addListener(() => count++);

    a.changed();
    a.pace = BodyPace.frozen;
    await tester.pump(TerminalRepaint.slowStep * 2);
    expect(count, 0);

    a.pace = BodyPace.live;
    expect(count, 1);
    a.dispose();
  });
}
