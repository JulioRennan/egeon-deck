import 'package:egeon_deck/core/adapters/screen_sleep.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppLifecycleState? state;
  late List<AppLifecycleState> applied;
  late SleepGate gate;

  setUp(() {
    state = AppLifecycleState.resumed;
    applied = [];
    gate = SleepGate(
      current: () => state,
      apply: (s) {
        state = s;
        applied.add(s);
      },
    );
  });

  testWidgets('tela dormindo esconde o app, passo a passo', (tester) async {
    gate.slept();
    expect(applied, [AppLifecycleState.inactive, AppLifecycleState.hidden]);
    expect(gate.asleep, isTrue);
  });

  testWidgets('o resumed do motor ao acordar espera a tela ficar pronta', (
    tester,
  ) async {
    gate.slept();
    applied.clear();
    gate.woke();
    expect(gate.pass(AppLifecycleState.resumed), isFalse, reason: 'guardado');
    await tester.pump(const Duration(milliseconds: 1900));
    expect(applied, isEmpty, reason: 'nenhum quadro antes do prazo');
    await tester.pump(const Duration(milliseconds: 200));
    expect(applied, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    expect(gate.asleep, isFalse);
    expect(gate.pass(AppLifecycleState.inactive), isTrue);
  });

  testWidgets('dormir de novo antes do prazo cancela a volta', (tester) async {
    gate.slept();
    gate.woke();
    await tester.pump(const Duration(seconds: 1));
    gate.slept();
    await tester.pump(const Duration(seconds: 3));
    expect(state, AppLifecycleState.hidden);
    expect(gate.asleep, isTrue);
  });

  testWidgets('volta ao estado que o motor pediu enquanto dormia', (
    tester,
  ) async {
    gate.slept();
    gate.pass(AppLifecycleState.inactive);
    gate.woke();
    await tester.pump(SleepGate.wakeDelay);
    expect(state, AppLifecycleState.inactive, reason: 'janela sem foco');
  });
}
