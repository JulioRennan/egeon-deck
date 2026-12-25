import 'dart:ui' as ui;

import 'package:egeon_deck/commons/utils/agent_avatar.dart';
import 'package:egeon_deck/commons/widgets/agent_avatar.dart';
import 'package:egeon_deck/commons/widgets/eg/motion_clock.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'eg_host.dart';

final sprites = agentAvatars.keys.toList();
final colors = [
  EgeonColors.dark.attention,
  EgeonColors.dark.accent,
  EgeonColors.dark.danger,
];

/// Uma vaga na tela: a chave mantém o estado entre as trocas.
typedef Slot = ({
  int id,
  String sprite,
  Status status,
  Color tint,
  bool enabled,
  bool reduce,
  bool replay,
});

Slot slot(
  int id, {
  String sprite = 'mago',
  Status status = Status.running,
  Color? tint,
  bool enabled = true,
  bool reduce = false,
  bool replay = false,
}) => (
  id: id,
  sprite: sprite,
  status: status,
  tint: tint ?? colors[0],
  enabled: enabled,
  reduce: reduce,
  replay: replay,
);

class Stage extends StatefulWidget {
  const Stage(this.first, {super.key});
  final List<Slot> first;
  @override
  State<Stage> createState() => StageState();
}

class StageState extends State<Stage> {
  late List<Slot> slots = widget.first;
  void show(List<Slot> next) => setState(() => slots = next);

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      for (final s in slots)
        MediaQuery(
          key: ValueKey(s.id),
          data: MediaQuery.of(context).copyWith(disableAnimations: s.reduce),
          child: TickerMode(
            enabled: s.enabled,
            child: MovingAvatar(
              s.sprite,
              status: s.status,
              tint: s.tint,
              replay: s.replay,
            ),
          ),
        ),
    ],
  );
}

final stage = GlobalKey<StageState>();

// ignore: invalid_use_of_protected_member
bool get ticking => MotionClock.instance.hasListeners;

Future<void> mount(WidgetTester tester, List<Slot> slots) =>
    tester.pumpWidget(egHost(Stage(slots, key: stage)));

Future<void> show(WidgetTester tester, List<Slot> slots) async {
  stage.currentState!.show(slots);
  await tester.pump();
}

Future<void> realTime(WidgetTester tester, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}

/// Espera todos os retratos terem quadros, e mais um pouco para as cargas
/// abandonadas chegarem.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 600; i++) {
    await realTime(tester);
    if (find.byType(AgentAvatar).evaluate().isEmpty && i > 30) return;
  }
  fail('os quadros não ficaram prontos');
}

int frameOf(WidgetTester tester, [int id = 0]) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.byType(MovingAvatar),
      ),
      matching: find.byType(CustomPaint),
    ),
  );
  // ignore: avoid_dynamic_calls
  return (paint.painter! as dynamic).frame.value as int;
}

Future<void> advance(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 34) {
    await tester.pump(const Duration(milliseconds: 34));
  }
}

Future<void> end(WidgetTester tester) async {
  await show(tester, []);
  await realTime(tester, 60);
  expect(tester.takeException(), isNull);
  expect(MovingAvatarSheet.liveCount, 0, reason: 'folhas presas na memória');
  expect(ticking, isFalse, reason: 'relógio com ouvinte');
}

/// As imagens de folha (mais altas que um quadro) criadas e ainda não soltas.
Set<ui.Image> watchSheets() {
  final alive = <ui.Image>{};
  ui.Image.onCreate = (i) {
    if (i.width == 128 && i.height > 128) alive.add(i);
  };
  ui.Image.onDispose = alive.remove;
  addTearDown(() {
    ui.Image.onCreate = null;
    ui.Image.onDispose = null;
  });
  return alive;
}
