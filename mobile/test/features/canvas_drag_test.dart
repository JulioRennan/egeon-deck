import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/canvas/presentation/widgets/canvas_node.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/phone.dart';

void main() {
  testWidgets('a fila está guardada: nem aba nem opção de envio', (
    tester,
  ) async {
    await showPhone(tester, const BenchPage(benchId: 'loja'));
    expect(find.byKey(const ValueKey('side-canvas')), findsOneWidget);
    expect(find.byKey(const ValueKey('side-queue')), findsNothing);
    await leavePhone(tester);
  });

  late FakeComputer computer;
  late Finder card;

  Future<void> open(WidgetTester tester) async {
    computer = designComputer();
    card = find.byKey(const ValueKey('card-front'));
    await showPhone(
      tester,
      const BenchPage(benchId: 'loja', side: BenchSide.canvas),
      computer: computer,
    );
  }

  Future<TestGesture> hold(WidgetTester tester) async {
    final finger = await tester.startGesture(tester.getCenter(card));
    await tester.pump(const Duration(milliseconds: 600));
    return finger;
  }

  testWidgets('segurar e arrastar muda o card de lugar no computador', (
    tester,
  ) async {
    await open(tester);
    final before = tester.getTopLeft(card);
    final finger = await hold(tester);
    await finger.moveBy(const Offset(20, 10));
    await finger.moveBy(const Offset(20, 20));
    await tester.pump();
    expect(
      tester.getTopLeft(card),
      offsetMoreOrLessEquals(before + const Offset(40, 30), epsilon: 1),
    );
    expect(computer.of('move_node'), isEmpty);

    await finger.up();
    await settle(tester);
    expect(computer.of('move_node').single['node'], 'front');
    expect(
      tester.getTopLeft(card),
      offsetMoreOrLessEquals(before + const Offset(40, 30), epsilon: 1),
    );
    await leavePhone(tester);
  });

  testWidgets('passando da borda, o canvas abre espaço para todos', (
    tester,
  ) async {
    await open(tester);
    final others = find.byType(CanvasNode).evaluate().length;
    final finger = await hold(tester);
    await finger.moveBy(const Offset(-20, 0));
    await finger.moveBy(const Offset(-380, -300));
    await tester.pump();
    final where = tester.getTopLeft(card);
    await finger.up();
    await settle(tester);
    expect(tester.getTopLeft(card), offsetMoreOrLessEquals(where, epsilon: 1));
    final moves = computer.of('move_node').toList();
    expect(moves, hasLength(others));
    for (final move in moves) {
      final frame = move['frame']! as Map<String, Object?>;
      expect(frame['x'], greaterThanOrEqualTo(0));
      expect(frame['y'], greaterThanOrEqualTo(0));
    }
    await leavePhone(tester);
  });

  testWidgets('recusado, o card volta', (tester) async {
    await open(tester);
    computer.refusals['move_node'] = 'não deu';
    final before = tester.getTopLeft(card);
    final finger = await hold(tester);
    await finger.moveBy(const Offset(20, 10));
    await finger.moveBy(const Offset(20, 20));
    await finger.up();
    await settle(tester);
    expect(tester.getTopLeft(card), offsetMoreOrLessEquals(before, epsilon: 1));
    await tester.pump(const Duration(seconds: 10));
    await leavePhone(tester);
  });

  testWidgets('segurar sem arrastar abre o menu', (tester) async {
    await open(tester);
    final finger = await hold(tester);
    await finger.up();
    await settle(tester);
    expect(find.text('Tirar da bancada…'), findsOneWidget);
    expect(computer.of('move_node'), isEmpty);
    await leavePhone(tester);
  });
}
