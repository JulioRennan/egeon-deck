import 'dart:math';

import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'stories_art.dart';
import 'story_hand.dart';

/// Os cantores pousam no fio; um desafina; no fim, todos juntos.
List<PixelPose> conductBirds(StoryHand hand) {
  final wire = hand.prop(PropKind.wire, 0, 24);
  const seats = [(12, 26), (32, 26), (98, 26), (116, 26)];
  final (hx, hy) = hand.home;
  PixelProp bird(int k, {bool sing = false, int dy = 0}) => hand.prop(
    PropKind.thingBehind,
    seats[k].$1,
    seats[k].$2 + dy,
    size: (sing ? Thing.birdUp : Thing.bird).index,
    beat: 2,
  );
  List<PixelProp> choir(bool Function(int k) sings) => [
    wire,
    for (var k = 0; k < 4; k++) bird(k, sing: sings(k), dy: sings(k) ? -2 : 0),
  ];
  PixelProp note(int i, int x) =>
      hand.thing(Thing.note, x, 66 - i % 8 * 5, cell: 2);
  List<PixelPose> beat(int beats, {required bool all}) => [
    for (var i = 0; i < beats; i++)
      hand.pose(
        tip: (
          hx - 4 + pixelSnap(8 * sin(i * pi / 8)),
          hy - 4 - pixelSnap(6 * cos(i * pi / 4)),
        ),
        turn: -8 + 16 * sin(i * pi / 8),
        lean: pixelSnap(3 * sin(i * pi / 8)),
        eyes: all ? PoseEyes.happy : PoseEyes.open,
        props: [
          ...choir((k) => all ? i % 8 < 4 : k == i ~/ 4 % 4),
          note(i, 10),
          if (all) note(i + 4, 118),
        ],
      ),
  ];
  return [
    for (var k = 0; k < 4; k++)
      for (var i = 0; i < 3; i++)
        hand.pose(
          eyes: k < 2 ? PoseEyes.left : PoseEyes.right,
          props: [
            wire,
            for (var j = 0; j < k; j++) bird(j),
            bird(k, sing: i < 2, dy: i * 8 - 16),
          ],
        ),
    ...beat(12, all: false),
    // Quem foi?
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 4 : -2,
        props: [
          ...choir((k) => k == 0),
          hand.thing(Thing.badNote, 14, 58 - i * 2, cell: 4),
        ],
      ),
    // A batuta aponta para ele.
    for (var i = 0; i < 8; i++)
      hand.pose(
        tip: (hx - 24, hy + 4),
        turn: -46,
        eyes: PoseEyes.left,
        lean: -4,
        props: choir((_) => false),
      ),
    ...beat(16, all: true),
    for (final squash in const [4, 10, 16, 16, 16, 10, 4])
      hand.pose(
        tip: hand.off(0, 6),
        squash: squash,
        eyes: PoseEyes.closed,
        props: choir((_) => false),
      ),
    for (var i = 1; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.up,
        props: [
          wire,
          for (var k = 0; k < 4; k++) bird(k, sing: i.isOdd, dy: -i * 7),
        ],
      ),
  ];
}

/// O metrônomo dispara, ele corre atrás, agarra, acerta, e regem juntos.
List<PixelPose> tameMetronome(StoryHand hand) {
  const x = 28;
  PixelProp tick(double phase, [int wide = 28]) =>
      hand.prop(PropKind.metronome, x, 0, size: (wide * sin(phase)).round());
  PixelPose follow(double phase, PoseEyes eyes, List<PixelProp> more) =>
      hand.pose(
        turn: 14 * sin(phase),
        lean: pixelSnap(3 * sin(phase)),
        eyes: eyes,
        props: [tick(phase), ...more],
      );
  return [
    for (var i = 0; i < 16; i++) follow(i * pi / 8, PoseEyes.open, const []),
    // Depressa demais.
    for (var i = 0; i < 16; i++)
      hand.pose(
        turn: 14 * sin((i - 1) * pi / 4),
        lean: i % 8 < 4 ? 4 : -4,
        eyes: PoseEyes.crossed,
        props: [tick(i * pi / 4, 36)],
      ),
    // Agarra a haste.
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: const (50, 82),
        turn: -46,
        lean: -4,
        squash: i < 3 ? 8 : 4,
        eyes: PoseEyes.closed,
        props: [tick(0)],
      ),
    ...hand.think([tick(0)]),
    for (var i = 0; i < 32; i++)
      follow(i * pi / 8, PoseEyes.happy, [
        hand.thing(Thing.note, i % 16 < 8 ? 14 : 112, 66 - i % 8 * 6, cell: 3),
      ]),
    for (final squash in const [4, 10, 14, 14, 10, 4])
      hand.pose(squash: squash, eyes: PoseEyes.closed, props: [tick(0)]),
  ];
}

/// Dá cor à estátua de um passarinho, e ele sai voando.
List<PixelPose> tintBird(StoryHand hand) {
  const x = 26;
  PixelProp bird(Thing stage, [int dx = 0, int dy = 0]) =>
      hand.thing(stage, x + dx, 124 + dy, cell: 5);
  List<PixelPose> dab(Thing from, Thing to, int y) => [
    for (var k = 0; k < 3; k++)
      for (var i = 0; i < 6; i++)
        hand.pose(
          eyes: PoseEyes.left,
          lean: swing(i) ? -4 : -2,
          props: [
            bird(k < 2 ? from : to),
            hand.thing(
              Thing.brush,
              x + (swing(i) ? 16 : 8),
              y + (swing(i) ? 0 : 6),
              cell: 3,
            ),
          ],
        ),
  ];
  // Molha na paleta.
  final dip = [
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 2 : 0),
        eyes: PoseEyes.right,
        squash: 2,
        props: [
          bird(Thing.birdHalf),
          hand.thing(Thing.brush, 100, swing(i) ? 98 : 94, cell: 3),
        ],
      ),
  ];
  return [
    ...dab(Thing.birdStone, Thing.birdHalf, 112),
    ...hand.think([bird(Thing.birdHalf)]),
    ...dip,
    ...dab(Thing.birdHalf, Thing.bird, 96),
    for (final glint in const [4, 8, 12, 8, 4])
      hand.pose(
        eyes: PoseEyes.happy,
        props: [
          bird(Thing.bird),
          hand.prop(PropKind.glint, x + 10, 92, size: glint),
        ],
      ),
    // Bate as asas.
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: i < 6 ? PoseEyes.crossed : PoseEyes.happy,
        squash: i < 3 ? -4 : 0,
        props: [
          bird(swing(i) ? Thing.birdUp : Thing.bird, 0, swing(i) ? -6 : 0),
        ],
      ),
    for (var i = 1; i < 8; i++)
      hand.pose(
        eyes: i < 4 ? PoseEyes.left : PoseEyes.up,
        props: [bird(i % 4 < 2 ? Thing.birdUp : Thing.bird, -i * 2, -i * 14)],
      ),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lean: swing(i) ? -2 : 2,
        props: [hand.thing(Thing.heart, 22, 60 - i * 6, cell: 3)],
      ),
    ...hand.puff(
      x,
      104,
      24,
      after: [bird(Thing.birdStone)],
      eyes: PoseEyes.left,
    ),
  ];
}

/// O muro atrás dela vira paisagem, camada por camada.
List<PixelPose> paintMural(StoryHand hand) {
  PixelProp wall(int stage) => hand.prop(PropKind.mural, 0, 0, size: stage);
  List<PixelPose> coat(int from, int to) => [
    for (var stage = from; stage <= to; stage++)
      for (var i = 0; i < 9; i++)
        hand.pose(
          tip: (swing(i) ? 118 : 110, swing(i) ? 44 : 64),
          turn: swing(i) ? 6 : -4,
          lean: swing(i) ? 4 : 2,
          lift: swing(i) ? 2 : 0,
          eyes: PoseEyes.right,
          props: [wall(i < 5 ? stage - 1 : stage)],
        ),
  ];
  return [
    for (var i = 0; i < 4; i++) hand.pose(eyes: PoseEyes.up, props: [wall(0)]),
    ...coat(1, 3),
    // Pingou no nariz.
    for (var i = 0; i < 4; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        props: [
          wall(3),
          hand.prop(PropKind.drops, 61, 74, size: 1, beat: i),
        ],
      ),
    ...hand.shake([wall(3)]),
    ...hand.think([wall(3)], eyes: PoseEyes.up),
    ...coat(4, 6),
    ...held(hand.joy([wall(6)], 104, 26)),
    ...hand.puff(64, 60, 58, before: [wall(6)], after: [wall(0)]),
  ];
}

/// Toca junto ao fogo; o sapo entra no coro, e passa uma cadente.
List<PixelPose> campfireSong(StoryHand hand) {
  PixelProp night(int beat) =>
      hand.prop(PropKind.night, 64, 64, size: 62, beat: beat);
  PixelProp fire(int i) =>
      hand.prop(PropKind.campfire, 20, 0, beat: i ~/ 2 % 4);
  PixelProp frog(bool sing, [int dx = 0, int dy = 0]) => hand.thing(
    sing ? Thing.frogSing : Thing.frog,
    50 + dx,
    126 + dy,
    cell: 2,
  );
  List<PixelPose> play(int beats, {required bool guest}) => [
    for (var i = 0; i < beats; i++)
      hand.pose(
        tip: hand.off(0, i % 8 < 4 ? -2 : 4),
        lean: i % 16 < 8 ? -2 : 2,
        eyes: guest ? PoseEyes.happy : PoseEyes.down,
        props: [
          night(10),
          fire(i),
          if (guest) frog(i % 8 < 4),
          hand.thing(Thing.note, 114, 70 - i % 8 * 6, cell: 2),
        ],
      ),
  ];
  return [
    ...play(16, guest: false),
    // Pulo a pulo.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.down,
        props: [
          night(10),
          fire(i),
          frog(false, 60 - i * 12, i.isEven ? 0 : -8),
        ],
      ),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.down,
        lean: -2,
        props: [night(10), fire(i), frog(false)],
      ),
    ...play(16, guest: true),
    for (var i = 0; i < 9; i++)
      hand.pose(eyes: PoseEyes.up, props: [night(i), fire(i), frog(false)]),
    for (var i = 0; i < 8; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        props: [
          night(10),
          fire(i),
          frog(false),
          hand.thing(Thing.heart, 58, 112 - i * 2, cell: 2),
        ],
      ),
    for (var i = 1; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.down,
        props: [night(10), fire(i), frog(false, i * 18, i.isEven ? 0 : -8)],
      ),
  ];
}

/// Desenha uma flor; ela sai do papel, e uma borboleta acredita.
List<PixelPose> bloom(StoryHand hand) {
  final done = sheetProp(hand, 12, sketch: true);
  final blank = sheetProp(hand, 0, sketch: true);
  PixelProp rose(int up) => hand.thing(Thing.rose, 40, 116 - up, cell: 5);
  PixelProp fly(int i, int x, int y) => hand.thing(
    i % 6 < 3 ? Thing.butterfly : Thing.butterflyShut,
    x,
    y,
    cell: 3,
  );
  return [
    ...scribble(hand, 12, sketch: true),
    ...hand.think([done], eyes: PoseEyes.down),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.crossed,
        squash: age < 2 ? 6 : 0,
        props: [
          age < 2 ? done : blank,
          if (age > 1) rose(age),
          hand.prop(PropKind.smoke, 44, 106, size: 20, beat: age),
        ],
      ),
    for (var i = 0; i < 6; i++)
      hand.pose(eyes: PoseEyes.left, lean: -2, props: [blank, rose(6)]),
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.left,
        props: [
          blank,
          rose(6),
          fly(i, 2 + i * 3, 60 + i * 3 + (i % 4 < 2 ? 0 : 4)),
        ],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lean: swing(i) ? -2 : 2,
        props: [blank, rose(6), fly(i, 30, 86)],
      ),
    ...hand.puff(40, 100, 24, before: [blank, rose(6)], after: [blank]),
  ];
}
