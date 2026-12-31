import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_states.dart';
import 'package:egeon_deck/commons/widgets/duo_avatar.dart';
import 'package:egeon_deck/commons/widgets/duo_player.dart';
import 'package:egeon_deck/commons/widgets/eg/motion_clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

DuoState state(String id) => duoStates.firstWhere((s) => s.id == id);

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
  testWidgets('sem estado é o retrato, e o relógio não anda', (tester) async {
    await tester.pumpWidget(egHost(const DuoAvatar('dragao')));
    await settle(tester);
    expect(painter(tester, find.byType(DuoAvatar)), '_PortraitPainter');
    expect(ticking, isFalse);
    expect(find.bySemanticsLabel('Dragão'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('mostra a cena a no máximo 10 quadros por segundo', (
    tester,
  ) async {
    await tester.pumpWidget(
      egHost(DuoAvatar('dragao', duo: 'egeon', state: state('trabalhando'))),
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

  testWidgets('os rostos do mesmo Duo mostram a mesma cena', (tester) async {
    Widget face(String duo, double size) =>
        DuoAvatar('hidra', duo: duo, state: state('parado'), size: size);
    await tester.pumpWidget(
      egHost(
        Row(children: [face('agro', 28), face('agro', 92), face('outro', 28)]),
      ),
    );
    await settle(tester);
    expect(DuoPlayer.liveCount, 2);
    await leave(tester);
  });

  testWidgets('trocar o estado e o rosto troca o que passa', (tester) async {
    final host = GlobalKey<SwapState>();
    Widget face(String face, String what) =>
        DuoAvatar(face, duo: 'egeon', state: state(what));
    await tester.pumpWidget(egHost(Swap(face('dragao', 'parado'), key: host)));
    await settle(tester);
    final player = DuoPlayer.of(
      'egeon',
      face: 'dragao',
      state: state('parado'),
    );
    host.currentState!.to(face('yeti', 'esperando'));
    await settle(tester);
    expect(player.show.state.id, 'esperando');
    expect(find.bySemanticsLabel('Yeti'), findsOneWidget);
    player.release();
    await leave(tester);
  });

  testWidgets('com "reduzir movimento" fica só o quadro que resume o estado', (
    tester,
  ) async {
    await tester.pumpWidget(
      egHost(
        DuoAvatar('fenix', duo: 'egeon', state: state('trabalhando')),
        reduceMotion: true,
      ),
    );
    await settle(tester);
    expect(painter(tester, find.byType(DuoAvatar)), '_FramePainter');
    expect(ticking, isFalse);
    await leave(tester);
  });

  testWidgets('escondido, o relógio não anda; de volta, segue', (tester) async {
    final host = GlobalKey<SwapState>();
    Widget face(bool shown) => TickerMode(
      enabled: shown,
      child: DuoAvatar('kraken', duo: 'egeon', state: state('parado')),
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
