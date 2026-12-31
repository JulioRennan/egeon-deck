import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/canvas/presentation/widgets/team_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/phone.dart';

void main() {
  late FakeComputer computer;

  Finder key(String key) => find.byKey(ValueKey(key));

  Future<void> open(WidgetTester tester, BenchSide side) async {
    computer = designComputer();
    await showPhone(
      tester,
      BenchPage(benchId: 'loja', side: side),
      computer: computer,
    );
  }

  Future<void> openTeam(WidgetTester tester, BenchSide side) async {
    await open(tester, side);
    await tester.tap(key('team'));
    await settle(tester);
    expect(find.text('Trazer da biblioteca'), findsOneWidget);
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await settle(tester);
  }

  for (final side in [BenchSide.chat, BenchSide.canvas]) {
    testWidgets('${side.name}: um toque traz, e a gaveta continua aberta', (
      tester,
    ) async {
      await openTeam(tester, side);
      final first = find.byType(ComponentFigure).first;
      final name = tester.widget<ComponentFigure>(first).item.name;
      await tap(tester, first);
      await tap(tester, first);
      final placed = computer.of('create_node').toList();
      expect(placed, hasLength(2));
      expect(placed.first['component'], name);
      final [a, b] = [
        for (final one in placed) (one['frame']! as Map)['x'] as num,
      ];
      expect(b - a, greaterThanOrEqualTo(720));
      expect(find.text('Trazer da biblioteca'), findsOneWidget);
      await leavePhone(tester);
    });

    testWidgets('${side.name}: tirar só depois de confirmar', (tester) async {
      await openTeam(tester, side);
      await tap(tester, key('remove-revisor'));
      expect(computer.of('remove_node'), isEmpty);
      await tap(tester, find.text('Cancelar'));
      expect(key('confirm-remove'), findsNothing);
      await tap(tester, key('remove-revisor'));
      await tap(tester, key('confirm-remove'));
      expect(computer.of('remove_node').single['node'], 'revisor');
      await leavePhone(tester);
    });
  }

  testWidgets('soltar um card embaixo pede para tirar, e não o move', (
    tester,
  ) async {
    await open(tester, BenchSide.canvas);
    final finger = await tester.startGesture(
      tester.getCenter(key('card-front')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(key('bin'), findsNothing);
    await finger.moveBy(const Offset(20, 20));
    await tester.pump();
    await finger.moveTo(tester.getCenter(key('bin')));
    await tester.pump();
    await finger.up();
    await settle(tester);
    expect(computer.of('move_node'), isEmpty);
    expect(computer.of('remove_node'), isEmpty);
    await tap(tester, key('confirm'));
    expect(computer.of('remove_node').single['node'], 'front');
    expect(key('bin'), findsNothing);
    await leavePhone(tester);
  });

  Future<TestGesture> pull(WidgetTester tester) async {
    await openTeam(tester, BenchSide.canvas);
    final first = find.byType(ComponentFigure).first;
    await tester.ensureVisible(first);
    await tester.pump();
    final finger = await tester.startGesture(tester.getCenter(first));
    await tester.pump(const Duration(milliseconds: 600));
    return finger;
  }

  testWidgets('segurar um componente o leva para onde o dedo soltar', (
    tester,
  ) async {
    final finger = await pull(tester);
    await finger.moveTo(const Offset(200, 420));
    await settle(tester);
    final where = tester.getCenter(key('landing'));
    expect(where, offsetMoreOrLessEquals(const Offset(200, 420), epsilon: 1));
    await finger.up();
    await settle(tester);
    expect(computer.of('create_node'), hasLength(1));
    expect(find.text('Trazer da biblioteca'), findsNothing);
    expect(key('landing'), findsNothing);
    await leavePhone(tester);
  });

  testWidgets('solto fora do canvas, não traz e a gaveta volta', (
    tester,
  ) async {
    final finger = await pull(tester);
    await finger.moveTo(const Offset(200, 20));
    await finger.up();
    await settle(tester);
    expect(computer.of('create_node'), isEmpty);
    expect(find.text('Trazer da biblioteca').hitTestable(), findsOneWidget);
    await leavePhone(tester);
  });
}
