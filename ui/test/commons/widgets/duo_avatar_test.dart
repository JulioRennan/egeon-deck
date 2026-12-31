import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tale.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tales.dart';
import 'package:egeon_deck/commons/widgets/duo_avatar.dart';
import 'package:egeon_deck/commons/widgets/duo_player.dart';
import 'package:egeon_deck/commons/widgets/eg/motion_clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

DuoTask task(String id) => duoTasks.firstWhere((t) => t.id == id);

// ignore: invalid_use_of_protected_member
bool get ticking => MotionClock.instance.hasListeners;

/// Ler o PNG e subir o quadro são assíncronos de verdade.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}

Future<void> leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await settle(tester);
  expect(DuoPlayer.liveCount, 0, reason: 'sobrou um Duo na memória');
  expect(ticking, isFalse, reason: 'o relógio bate para ninguém');
}

String painter(WidgetTester tester, Finder of) => tester
    .widget<CustomPaint>(
      find.descendant(of: of, matching: find.byType(CustomPaint)),
    )
    .painter
    .runtimeType
    .toString();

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

void main() {
  testWidgets('sem tarefa é o retrato, e o relógio não anda', (tester) async {
    await tester.pumpWidget(egHost(const DuoAvatar('dragao')));
    await settle(tester);
    expect(painter(tester, find.byType(DuoAvatar)), '_PortraitPainter');
    expect(ticking, isFalse);
    expect(find.bySemanticsLabel('Dragão'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('conta a história a no máximo 10 quadros por segundo', (
    tester,
  ) async {
    await tester.pumpWidget(
      egHost(DuoAvatar('dragao', duo: 'egeon', task: task('acompanhando'))),
    );
    await settle(tester);
    final avatar = find.byType(DuoAvatar);
    expect(painter(tester, avatar), '_FramePainter');
    final render = tester.renderObject(
      find.descendant(of: avatar, matching: find.byType(CustomPaint)),
    );
    var paints = 0;
    debugOnProfilePaint = (o) {
      if (o == render) paints++;
    };
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(microseconds: 16667));
    }
    debugOnProfilePaint = null;
    expect(paints, inInclusiveRange(5, 11));
    await leave(tester);
  });

  testWidgets('os rostos do mesmo Duo passam a mesma história', (tester) async {
    Widget face(String duo, double size) =>
        DuoAvatar('hidra', duo: duo, task: task('folga'), size: size);
    await tester.pumpWidget(
      egHost(
        Row(children: [face('agro', 28), face('agro', 92), face('outro', 28)]),
      ),
    );
    await settle(tester);
    expect(DuoPlayer.liveCount, 2);
    await leave(tester);
  });

  testWidgets('trocar a tarefa e o rosto troca o que passa', (tester) async {
    final host = GlobalKey<SwapState>();
    Widget face(String face, String what) =>
        DuoAvatar(face, duo: 'egeon', task: task(what));
    await tester.pumpWidget(egHost(Swap(face('dragao', 'folga'), key: host)));
    await settle(tester);
    final player = DuoPlayer.of('egeon', face: 'dragao', task: task('folga'));
    host.currentState!.to(face('yeti', 'esperando'));
    await settle(tester);
    expect(player.show.task.id, 'esperando');
    expect(find.bySemanticsLabel('Yeti'), findsOneWidget);
    player.release();
    await leave(tester);
  });

  testWidgets('com "reduzir movimento" fica parado no retrato', (tester) async {
    await tester.pumpWidget(
      egHost(
        DuoAvatar('fenix', duo: 'egeon', task: task('acompanhando')),
        reduceMotion: true,
      ),
    );
    await settle(tester);
    expect(painter(tester, find.byType(DuoAvatar)), '_PortraitPainter');
    expect(ticking, isFalse);
    await leave(tester);
  });

  testWidgets('escondido, o relógio não anda; de volta, segue', (tester) async {
    final host = GlobalKey<SwapState>();
    Widget face(bool shown) => TickerMode(
      enabled: shown,
      child: DuoAvatar('kraken', duo: 'egeon', task: task('folga')),
    );
    await tester.pumpWidget(egHost(Swap(face(true), key: host)));
    await settle(tester);
    expect(ticking, isTrue);
    host.currentState!.to(face(false));
    await tester.pump();
    expect(ticking, isFalse);
    host.currentState!.to(face(true));
    await tester.pump();
    expect(ticking, isTrue);
    await leave(tester);
  });

  testWidgets('rosto que este app não conhece vira o primeiro', (tester) async {
    await tester.pumpWidget(egHost(const DuoAvatar('de-outra-versao')));
    await settle(tester);
    expect(find.bySemanticsLabel('Dragão'), findsOneWidget);
    await leave(tester);
  });
}
