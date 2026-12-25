import 'package:egeon_deck/commons/widgets/agent_avatar.dart';
import 'package:egeon_deck/commons/widgets/eg/motion_clock.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_avatar.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

final tint = EgeonColors.dark.attention;

Widget avatar(Status status, {bool replay = false, String sprite = 'mago'}) =>
    MovingAvatar(sprite, status: status, tint: tint, replay: replay);

/// Troca o filho sem desmontar: o `egHost` monta do zero a cada `pumpWidget`.
class Swap extends StatefulWidget {
  const Swap(this.first, {super.key});
  final Widget first;
  @override
  State<Swap> createState() => SwapState();
}

class SwapState extends State<Swap> {
  late Widget child = widget.first;
  void to(Widget next) => setState(() => child = next);
  @override
  Widget build(BuildContext context) => child;
}

/// Ler o PNG é assíncrono de verdade: o relógio falso do teste não o adianta.
Future<void> bake(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
    if (find.byType(MovingAvatar).evaluate().isEmpty) return;
    // Na troca, o clipe antigo só sai da memória quando o novo entra.
    if (find.byType(AgentAvatar).evaluate().isEmpty &&
        MovingAvatarSheet.liveCount == 1) {
      return;
    }
  }
  fail('os quadros não ficaram prontos');
}

/// O número do quadro na tela.
int frameOf(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(MovingAvatar),
      matching: find.byType(CustomPaint),
    ),
  );
  // ignore: avoid_dynamic_calls
  return (paint.painter! as dynamic).frame.value as int;
}

// ignore: invalid_use_of_protected_member
bool get ticking => MotionClock.instance.hasListeners;

void main() {
  testWidgets('mostra o retrato parado até os quadros ficarem prontos', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(avatar(Status.idle)));
    expect(find.byType(AgentAvatar), findsOneWidget);
    expect(ticking, isFalse);
    await bake(tester);
    expect(find.byType(AgentAvatar), findsNothing);
    expect(ticking, isTrue);
  });

  testWidgets('o quadro anda com o relógio e só muda quando a pose muda', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(avatar(Status.idle)));
    await bake(tester);
    final seen = <int>[];
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 34));
      seen.add(frameOf(tester));
    }
    final changes = [
      for (var i = 1; i < seen.length; i++)
        if (seen[i] != seen[i - 1]) i,
    ];
    // 2 s de "parado", a 200 ms por pose: umas 10 trocas, não 60.
    expect(changes.length, inInclusiveRange(7, 11));
  });

  testWidgets('a festa toca uma vez ao terminar, e ele segue respirando', (
    tester,
  ) async {
    final key = GlobalKey<SwapState>();
    await tester.pumpWidget(egHost(Swap(avatar(Status.running), key: key)));
    await bake(tester);
    key.currentState!.to(avatar(Status.success));
    await tester.pump();
    await bake(tester);
    expect(ticking, isTrue);
    await tester.pump(const Duration(milliseconds: 34 * 9));
    final start = frameOf(tester);
    final later = <int>{};
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 34));
      if (i > 80) later.add(frameOf(tester));
    }
    expect(ticking, isTrue);
    expect(later.length, greaterThan(4), reason: 'congelou no fim');
    expect(later, isNot(contains(start)), reason: 'a festa se repetiu');
  });

  testWidgets('abrir a bancada com quem já terminou não repete a festa', (
    tester,
  ) async {
    await tester.pumpWidget(egHost(avatar(Status.success)));
    await bake(tester);
    final resting = <int>{};
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 34));
      resting.add(frameOf(tester));
    }
    expect(resting.length, greaterThan(3), reason: 'respira');
    await tester.pumpWidget(egHost(avatar(Status.success, replay: true)));
    await bake(tester);
    await tester.pump(const Duration(milliseconds: 34 * 9));
    expect(resting, isNot(contains(frameOf(tester))), reason: 'com ele, toca');
  });

  testWidgets('movimento reduzido: uma pose do estado, sem relógio', (
    tester,
  ) async {
    for (final status in Status.values) {
      await tester.pumpWidget(egHost(avatar(status), reduceMotion: true));
      await bake(tester);
      expect(find.byType(AgentAvatar), findsNothing, reason: status.name);
      expect(ticking, isFalse, reason: status.name);
    }
  });

  testWidgets('escondido (TickerMode) para; de volta, continua', (
    tester,
  ) async {
    final key = GlobalKey<SwapState>();
    Widget at({required bool enabled}) =>
        TickerMode(enabled: enabled, child: avatar(Status.running));
    await tester.pumpWidget(egHost(Swap(at(enabled: true), key: key)));
    await bake(tester);
    expect(ticking, isTrue);
    key.currentState!.to(at(enabled: false));
    await tester.pump();
    expect(ticking, isFalse);
    key.currentState!.to(at(enabled: true));
    await tester.pump();
    expect(ticking, isTrue);
  });

  testWidgets('dois iguais repartem a imagem, e o último a solta', (
    tester,
  ) async {
    final key = GlobalKey<SwapState>();
    final two = Row(children: [avatar(Status.running), avatar(Status.running)]);
    await tester.pumpWidget(egHost(Swap(two, key: key)));
    await bake(tester);
    expect(MovingAvatarSheet.liveCount, 1);
    key.currentState!.to(Row(children: [avatar(Status.running)]));
    await tester.pump();
    expect(MovingAvatarSheet.liveCount, 1);
    key.currentState!.to(const SizedBox());
    await tester.pump();
    expect(MovingAvatarSheet.liveCount, 0);
    expect(ticking, isFalse);
  });

  testWidgets('trocar de estado depressa não vaza nem quebra', (tester) async {
    final key = GlobalKey<SwapState>();
    await tester.pumpWidget(egHost(Swap(avatar(Status.idle), key: key)));
    for (final status in [...Status.values, ...Status.values.reversed]) {
      key.currentState!.to(avatar(status));
      await tester.pump();
    }
    await bake(tester);
    expect(tester.takeException(), isNull);
    expect(MovingAvatarSheet.liveCount, 1);
    key.currentState!.to(const SizedBox());
    await tester.pump();
    expect(MovingAvatarSheet.liveCount, 0);
  });

  testWidgets(
    'o card se mexe por padrão; com moving falso, fica parado',
    skip: !avatarMotion,
    (tester) async {
      CardAvatar card({bool? moving}) => moving == null
          ? CardAvatar(
              status: Status.running,
              color: EgeonColors.dark.accent,
              sprite: 'mago',
            )
          : CardAvatar(
              status: Status.running,
              color: EgeonColors.dark.accent,
              sprite: 'mago',
              moving: moving,
            );
      await tester.pumpWidget(egHost(card(moving: false)));
      expect(find.byType(MovingAvatar), findsNothing);
      await tester.pumpWidget(egHost(card()));
      await bake(tester);
      expect(find.byType(MovingAvatar), findsOneWidget);
    },
  );
}
