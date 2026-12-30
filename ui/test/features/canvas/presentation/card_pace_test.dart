import 'package:egeon_client/features/canvas/domain/entities/canvas_viewport.dart';
import 'package:egeon_deck/features/canvas/presentation/widgets/canvas_surface.dart';
import 'package:egeon_deck/features/node/card/presentation/widgets/card_motion.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const card = Rect.fromLTWH(100, 100, 400, 300);

  CanvasViewport view({double zoom = 1, Offset origin = Offset.zero}) =>
      CanvasViewport(
        zoom: zoom,
        rawZoom: zoom,
        origin: origin,
        document: const Size(10000, 10000),
        size: const Size(1000, 800),
      );

  test('à vista e com zoom legível: a cada mudança', () {
    expect(paceOf(card, view()), BodyPace.live);
    expect(paceOf(card, view(zoom: 0.5)), BodyPace.live);
  });

  test('zoom abaixo de 50%: devagar', () {
    expect(paceOf(card, view(zoom: 0.34)), BodyPace.slow);
  });

  test('fora da vista: parado, em qualquer zoom', () {
    expect(paceOf(card, view(origin: const Offset(2000, 0))), BodyPace.frozen);
    expect(
      paceOf(card, view(zoom: 0.34, origin: const Offset(4000, 0))),
      BodyPace.frozen,
    );
  });

  test('um canto à vista já conta como à vista', () {
    expect(paceOf(card, view(origin: const Offset(450, 350))), BodyPace.live);
  });
}
