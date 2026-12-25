import 'dart:math';

import 'package:egeon_deck/commons/utils/pixel_motion/avatar_rigs.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_clip.dart';
import 'package:egeon_deck/commons/widgets/eg/motion_clock.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:egeon_deck/commons/widgets/moving_avatar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/avatar_stage.dart';

/// A festa interrompida não recomeça: só respira.
Future<void> _onlyRests(WidgetTester tester) async {
  final party = _partyFrames(Status.success);
  expect(ticking, isTrue);
  for (var i = 0; i < 20; i++) {
    await advance(tester, 100);
    expect(party, isNot(contains(frameOf(tester))));
  }
}

/// Os quadros que só a festa usa, na ordem em que a folha os numera.
Set<int> _partyFrames(Status status) {
  final clip = clipOf(status, avatarRigs['mago']!);
  final seen = <Object, int>{};
  final order = [
    for (final pose in clip.poses)
      seen.putIfAbsent(pose.key, () => seen.length),
  ];
  final rest = order.skip(clip.restFrom!).toSet();
  return order.toSet().difference(rest);
}

void main() {
  group('desmontar antes de ficar pronto', () {
    testWidgets('um retrato sozinho', (tester) async {
      await mount(tester, [slot(0)]);
      await end(tester);
    });

    testWidgets('12 diferentes de uma vez', (tester) async {
      await mount(tester, [
        for (var i = 0; i < 12; i++) slot(i, sprite: sprites[i]),
      ]);
      await end(tester);
    });

    testWidgets('um de dois IGUAIS sai, o outro fica', (tester) async {
      await mount(tester, [slot(0), slot(1)]);
      await show(tester, [slot(1)]);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await end(tester);
    });

    testWidgets('um de dois iguais MUDA de estado antes de ficar pronto', (
      tester,
    ) async {
      await mount(tester, [slot(0), slot(1)]);
      await show(tester, [slot(0, status: Status.idle), slot(1)]);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await end(tester);
    });
  });

  testWidgets('12 retratos com estados diferentes ao mesmo tempo', (
    tester,
  ) async {
    final images = watchSheets();
    final all = [
      for (var i = 0; i < 12; i++)
        slot(
          i,
          sprite: sprites[i],
          status: Status.values[i % Status.values.length],
          tint: colors[i % 3],
          replay: true,
        ),
    ];
    await mount(tester, all);
    await settle(tester);
    expect(MovingAvatarSheet.liveCount, 12);
    expect(images.length, 12);
    await advance(tester, 5000);
    expect(tester.takeException(), isNull);
    await end(tester);
    expect(images, isEmpty, reason: 'imagens não soltas');
  });

  for (final shared in [false, true]) {
    testWidgets('rajada no meio do carregamento, chaves '
        '${shared ? 'REPETIDAS entre vagas' : 'exclusivas por vaga'}', (
      tester,
    ) async {
      final images = watchSheets();
      final random = Random(7);
      T pick<T>(List<T> l) => l[random.nextInt(l.length)];
      // Vagas exclusivas: cada uma tem o seu sprite, ninguém reparte folha.
      Slot roll(int i) => slot(
        i,
        sprite: shared ? pick(sprites.sublist(0, 2)) : sprites[i],
        status: pick(Status.values),
        tint: shared ? colors[0] : pick(colors),
        enabled: random.nextInt(5) > 0,
        reduce: random.nextInt(5) == 0,
      );
      await mount(tester, [for (var i = 0; i < 6; i++) roll(i)]);
      for (var step = 0; step < 300; step++) {
        await show(tester, [
          for (final s in stage.currentState!.slots)
            random.nextInt(3) == 0 ? roll(s.id) : s,
        ]);
        if (random.nextInt(10) == 0) {
          final gone = random.nextInt(6);
          await show(tester, [
            for (final s in stage.currentState!.slots)
              if (s.id != gone) s,
          ]);
          await show(tester, [...stage.currentState!.slots, roll(gone)]);
        }
        if (random.nextBool()) await realTime(tester);
        await tester.pump(Duration(milliseconds: random.nextInt(120)));
        expect(tester.takeException(), isNull, reason: 'passo $step');
      }
      await settle(tester);
      await end(tester);
      expect(images, isEmpty, reason: 'imagens não soltas');
    });
  }

  group('TickerMode', () {
    testWidgets('desligado desde o início, para todos os estados', (
      tester,
    ) async {
      for (final status in Status.values) {
        await mount(tester, [slot(0, status: status, enabled: false)]);
        expect(ticking, isFalse, reason: status.name);
        await settle(tester);
        expect(ticking, isFalse, reason: status.name);
        await end(tester);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('já em cache e desligado desde o início', (tester) async {
      await mount(tester, [slot(0)]);
      await settle(tester);
      await show(tester, [slot(0), slot(1, enabled: false)]);
      await show(tester, [slot(1, enabled: false)]);
      expect(ticking, isFalse);
      await end(tester);
    });

    testWidgets('desligado no meio do success e religado', (tester) async {
      await mount(tester, [slot(0, status: Status.success, replay: true)]);
      await settle(tester);
      await advance(tester, 700);
      expect(ticking, isTrue);
      await show(tester, [
        slot(0, status: Status.success, replay: true, enabled: false),
      ]);
      expect(ticking, isFalse);
      await advance(tester, 3000);
      await show(tester, [slot(0, status: Status.success, replay: true)]);
      await _onlyRests(tester);
      await end(tester);
    });
  });

  group('reduzir movimento com o widget montado', () {
    testWidgets('liga e desliga em cada estado', (tester) async {
      for (final status in Status.values) {
        await mount(tester, [slot(0, status: status)]);
        await settle(tester);
        final loops = ticking;
        await show(tester, [slot(0, status: status, reduce: true)]);
        expect(ticking, isFalse, reason: status.name);
        final still = frameOf(tester);
        await advance(tester, 2000);
        expect(frameOf(tester), still, reason: status.name);
        await show(tester, [slot(0, status: status)]);
        expect(ticking, loops, reason: status.name);
        await end(tester);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('no meio do success: liga, desliga, termina', (tester) async {
      await mount(tester, [slot(0, status: Status.success, replay: true)]);
      await settle(tester);
      await advance(tester, 700);
      await show(tester, [
        slot(0, status: Status.success, replay: true, reduce: true),
      ]);
      expect(ticking, isFalse);
      await show(tester, [slot(0, status: Status.success, replay: true)]);
      await _onlyRests(tester);
      await end(tester);
    });
  });

  // A animação de uma vez só do estado novo não pode ser engolida porque a do
  // estado anterior acabou enquanto a nova ainda carregava.
  testWidgets('success acaba durante a carga do danger: o danger ainda toca', (
    tester,
  ) async {
    await mount(tester, [slot(0)]);
    await settle(tester);
    await show(tester, [slot(0, status: Status.success)]);
    await settle(tester);
    expect(ticking, isTrue);
    await show(tester, [slot(0, status: Status.danger)]);
    // Só relógio falso: o success acaba antes de o isolate responder.
    await advance(tester, 4000);
    await realTime(tester, 60);
    expect(ticking, isTrue, reason: 'o danger foi direto para o último quadro');
    await advance(tester, 4000);
    await end(tester);
  });

  testWidgets('dez parados que chegaram em horas diferentes trocam juntos', (
    tester,
  ) async {
    final slots = <Slot>[];
    await mount(tester, slots);
    for (var i = 0; i < 10; i++) {
      slots.add(slot(i, sprite: sprites[i], status: Status.idle));
      await show(tester, [...slots]);
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 34 * 2));
    }
    List<int> frames() => [for (var i = 0; i < 10; i++) frameOf(tester, i)];
    var busy = 0;
    var before = frames();
    for (var beat = 0; beat < 90; beat++) {
      await tester.pump(MotionClock.step);
      final now = frames();
      if (!listEquals(now, before)) busy++;
      before = now;
    }
    // 3 s a 200 ms por pose. Cada um na sua hora, eram as 90 batidas.
    expect(busy, lessThanOrEqualTo(16));
    await end(tester);
  });
}
