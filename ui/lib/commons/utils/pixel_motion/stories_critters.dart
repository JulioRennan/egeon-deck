import 'dart:math';

import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// Engole biscoitos, treme todo, e solta um filhote.
List<PixelPose> gulp(StoryHand hand) {
  const mouth = 88;
  return [
    for (var meal = 0; meal < 3; meal++) ...[
      for (var i = 0; i < 4; i++)
        hand.pose(
          eyes: PoseEyes.up,
          squash: i == 3 ? -8 : -2,
          props: [
            hand.thing(Thing.cookie, 62, const [12, 34, 58, 80][i], cell: 4),
          ],
        ),
      for (final squash in const [14, 14, 8, 8, 12, 12, 4])
        hand.pose(eyes: PoseEyes.closed, squash: squash + meal * 2),
      hand.pose(eyes: PoseEyes.happy, squash: -meal * 4),
    ],
    // Cheio demais.
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 6 : -6,
        squash: swing(i) ? 8 : -6,
      ),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: i < 2 ? PoseEyes.closed : PoseEyes.right,
        squash: const [16, -8, 0, 0, 0, 0][i],
        props: [
          hand.thing(
            Thing.slimelet,
            const [80, 90, 100, 106, 108, 108][i],
            const [100, 72, 66, 90, 118, 122][i],
            cell: 3,
          ),
        ],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 6,
        squash: i % 6 == 0 ? 6 : 0,
        props: [hand.thing(Thing.slimelet, 108, swing(i) ? 112 : 122, cell: 3)],
      ),
    // Volta para dentro.
    for (var i = 0; i < 3; i++)
      hand.pose(
        eyes: PoseEyes.right,
        squash: i * 4,
        props: [
          hand.thing(Thing.slimelet, 100 - i * 14, mouth + 14 - i * 4, cell: 3),
        ],
      ),
    hand.pose(eyes: PoseEyes.closed, squash: 10),
    hand.pose(),
  ];
}

/// Ergue o castelo, enfeita, admira, e a onda leva tudo.
List<PixelPose> buildCastle(StoryHand hand) {
  const cx = 100;
  PixelProp castle(int stage) => hand.thing(
    const [Thing.castle1, Thing.castle2, Thing.castle3][stage],
    cx,
    126,
    cell: 4,
  );
  List<PixelPose> dig(int stage) => [
    for (var i = 0; i < 9; i++)
      hand.pose(
        lean: swing(i) ? 6 : 2,
        squash: swing(i) ? 6 : 0,
        lift: swing(i) ? 0 : 4,
        eyes: PoseEyes.right,
        props: [
          if (stage > 0) castle(stage - 1),
          hand.prop(PropKind.chips, cx, 122, size: 1, beat: 1 + i % 3),
        ],
      ),
    hand.pose(eyes: PoseEyes.right, props: [castle(stage)]),
    hand.pose(eyes: PoseEyes.right, props: [castle(stage)]),
  ];
  PixelProp wave(int y, int beat) => hand.prop(PropKind.wave, 0, y, beat: beat);
  return [
    ...dig(0),
    ...dig(1),
    ...dig(2),
    ...hand.joy([castle(2)], cx, 82),
    for (final (i, y) in const [122, 112, 98, 86, 84, 92, 104, 116].indexed)
      hand.pose(
        lift: i > 1 && i < 6 ? 10 : 0,
        lean: -4,
        eyes: i < 2 ? PoseEyes.right : PoseEyes.crossed,
        props: [if (i < 4) castle(2), wave(y, i)],
      ),
    ...hand.think(const [], eyes: PoseEyes.right),
    ...hand.shake(const []),
  ];
}

/// Nada entre as bolhas, e um cardume de um só dá a volta nela.
List<PixelPose> swim(StoryHand hand) {
  PixelProp bubbles(int i) => hand.prop(PropKind.bubbles, 0, 0, beat: i % 12);
  PixelPose stroke(int i, PoseEyes eyes, List<PixelProp> props) => hand.pose(
    lift: const [0, 4, 10, 14, 10, 6][i % 6],
    squash: const [12, -4, -10, -6, 0, 6][i % 6],
    lean: pixelSnap(4 * sin(i * pi / 6)),
    eyes: eyes,
    props: [bubbles(i), ...props],
  );
  return [
    for (var i = 0; i < 12; i++) stroke(i, PoseEyes.open, const []),
    // O peixe passa por trás e volta pela frente.
    for (var i = 0; i < 24; i++)
      () {
        final a = i * pi / 12;
        final front = sin(a) > 0;
        return stroke(i, cos(a) > 0 ? PoseEyes.right : PoseEyes.left, [
          hand.prop(
            front ? PropKind.thing : PropKind.thingBehind,
            pixelSnap(64 + 50 * cos(a)),
            pixelSnap(84 + 26 * sin(a)),
            size: Thing.fish.index,
            beat: 3,
          ),
        ]);
      }(),
    for (var i = 0; i < 12; i++)
      stroke(i, PoseEyes.happy, [
        if (i < 8) hand.thing(Thing.heart, 104, 70 - i * 7, cell: 3),
      ]),
  ];
}

/// Empurra a bola, que cresce até virar ouro, e começa outra.
List<PixelPose> rollBall(StoryHand hand) {
  PixelProp ball(int r, int beat, {bool gold = false, int dx = 0}) => hand.prop(
    PropKind.ball,
    26 + dx,
    124 - r,
    size: gold ? -r : r,
    beat: beat % 8,
  );
  return [
    for (var i = 0; i < 24; i++)
      hand.pose(
        lean: swing(i) ? -6 : -2,
        squash: swing(i) ? 6 : 2,
        eyes: i % 8 == 7 ? PoseEyes.closed : PoseEyes.left,
        props: [ball(8 + i ~/ 3 * 2, i, dx: swing(i) ? 0 : -2)],
      ),
    // Ufa.
    for (var i = 0; i < 6; i++)
      hand.pose(
        squash: swing(i) ? 8 : 2,
        eyes: PoseEyes.closed,
        props: [ball(22, 0)],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.left,
        props: [
          ball(22, 0, gold: age > 1),
          hand.prop(PropKind.smoke, 26, 102, size: 24, beat: age),
        ],
      ),
    ...hand.joy([ball(22, 0, gold: true)], 34, 92),
    for (var i = 1; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: -2,
        props: [ball(22, 8 - i, gold: true, dx: -i * 12)],
      ),
  ];
}

/// Se espreme, solta esporos, e nascem dois cogumelinhos.
List<PixelPose> sproutOut(StoryHand hand) {
  PixelProp kid(int x, int y) => hand.thing(Thing.toadlet, x, y, cell: 3);
  return [
    for (var i = 0; i < 8; i++)
      hand.pose(
        squash: 2 + i * 2,
        lean: swing(i) ? -2 : 2,
        eyes: PoseEyes.closed,
      ),
    for (var beat = 0; beat < 9; beat++)
      hand.pose(
        squash: const [-10, -8, -2, 0, 0, 0, 0, 0, 0][beat],
        lift: const [6, 8, 2, 0, 0, 0, 0, 0, 0][beat],
        eyes: beat < 3 ? PoseEyes.open : PoseEyes.down,
        props: [hand.prop(PropKind.spores, 0, 0, beat: beat)],
      ),
    ...hand.think(const [], eyes: PoseEyes.left),
    for (final (i, y) in const [146, 138, 130, 122, 126].indexed)
      hand.pose(
        eyes: PoseEyes.left,
        lean: -2,
        props: [kid(16, y), if (i > 2) kid(112, 150 - i * 4)],
      ),
    for (var i = 0; i < 18; i++)
      hand.pose(
        lift: swing(i) ? 0 : 6,
        squash: i % 6 == 0 ? 6 : 0,
        eyes: PoseEyes.happy,
        props: [kid(16, swing(i) ? 118 : 126), kid(112, swing(i) ? 126 : 118)],
      ),
    for (final y in const [134, 144])
      hand.pose(eyes: PoseEyes.down, props: [kid(16, y), kid(112, y)]),
  ];
}

/// Tenta acender a vela: fumaça, fumacinha, e na terceira sai fogo.
List<PixelPose> lightCandle(StoryHand hand) {
  const mx = 54, my = 60;
  PixelProp candle(bool lit) =>
      hand.thing(lit ? Thing.candleLit : Thing.candle, 14, 124, cell: 4);
  List<PixelPose> inhale(int deep) => [
    for (var i = 0; i < 4; i++)
      hand.pose(
        lean: i + 1,
        squash: -i * deep,
        eyes: PoseEyes.closed,
        props: [candle(false)],
      ),
  ];
  List<PixelPose> cough(int size) => [
    for (var age = 0; age < 6; age++)
      hand.pose(
        lean: -4,
        squash: age < 2 ? 8 : 0,
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.crossed,
        props: [
          candle(false),
          hand.prop(PropKind.smoke, mx - 16, my + 8, size: size, beat: age),
        ],
      ),
  ];
  return [
    ...inhale(1),
    ...cough(20),
    ...hand.shake([candle(false)]),
    ...inhale(2),
    ...cough(12),
    ...hand.think([candle(false)]),
    ...inhale(3),
    for (var i = 0; i < 9; i++)
      hand.pose(
        lean: -6,
        squash: 4,
        eyes: PoseEyes.closed,
        props: [
          candle(i > 4),
          hand.prop(
            PropKind.breath,
            mx,
            my,
            size: const [12, 24, 36, 44, 44, 44, 40, 28, 12][i],
            beat: i % 2,
          ),
        ],
      ),
    ...hand.joy([candle(true)], 14, 92),
    for (var i = 0; i < 4; i++)
      hand.pose(eyes: PoseEyes.happy, props: [candle(true)]),
    // Apaga e tenta de novo.
    ...hand.puff(14, 92, 10, before: [candle(true)], after: [candle(false)]),
  ];
}

/// Some, as coisas começam a voar, e ele reaparece rindo.
List<PixelPose> haunt(StoryHand hand) {
  const relics = [Thing.candleLit, Thing.book, Thing.key];
  List<PixelProp> flying(double turn, double wide) => [
    for (final (k, relic) in relics.indexed)
      () {
        final a = turn + k * 2 * pi / 3;
        return hand.prop(
          sin(a) > 0 ? PropKind.thing : PropKind.thingBehind,
          pixelSnap(64 + 50 * wide * cos(a)),
          pixelSnap(84 + 22 * wide * sin(a) - (1 - wide) * -36),
          size: relic.index,
          beat: 3,
        );
      }(),
  ];
  PixelPose ghost(
    double alpha,
    List<PixelProp> props, {
    PoseEyes eyes = PoseEyes.open,
    int lift = 0,
    int lean = 0,
  }) =>
      PixelPose(alpha: alpha, eyes: eyes, lift: lift, lean: lean, props: props);
  return [
    for (var i = 0; i < 6; i++)
      ghost(
        1,
        flying(0.5, 0.5 + i * 0.1),
        eyes: swing(i) ? PoseEyes.left : PoseEyes.right,
        lift: i * 2,
      ),
    for (final (i, alpha) in const [0.8, 0.5, 0.25, 0.1].indexed)
      ghost(alpha, flying(0.5 + i * pi / 12, 1), lift: 10),
    // Ninguém viu nada.
    for (var i = 4; i < 28; i++)
      ghost(
        i < 14 ? 0.1 : (i < 18 ? 0.4 : 1),
        flying(0.5 + i * pi / 12, 1),
        lift: swing(i) ? 10 : 6,
        lean: pixelSnap(4 * sin(i * pi / 8)),
        eyes: i < 18 ? PoseEyes.open : PoseEyes.happy,
      ),
    // Bu!
    for (final (i, zoom) in const [1.1, 1.25, 1.35, 1.35, 1.2, 1.05].indexed)
      PixelPose(
        zoom: zoom,
        lift: 6,
        eyes: i < 4 ? PoseEyes.open : PoseEyes.happy,
        props: flying(0.5, 1 - i * 0.08),
      ),
    for (var i = 0; i < 6; i++)
      ghost(1, flying(0.5, 0.5), eyes: PoseEyes.happy, lift: swing(i) ? 0 : 4),
  ];
}

/// Chove na muda, ela cresce, abre a flor, e vem o arco-íris.
List<PixelPose> rainFlower(StoryHand hand) {
  const px = 106;
  PixelProp plant(int stage) => hand.prop(PropKind.plant, px, 0, size: stage);
  PixelProp rain(int i) => hand.prop(PropKind.rain, px, 78, beat: i % 5);
  List<PixelPose> pour(int from, int to) => [
    for (var i = 0; i < (to - from) * 5; i++)
      hand.pose(
        lean: 4,
        squash: swing(i) ? 4 : 0,
        eyes: PoseEyes.right,
        props: [plant(from + i ~/ 5), rain(i)],
      ),
  ];
  return [
    for (final squash in const [2, 6, 10])
      hand.pose(squash: squash, eyes: PoseEyes.closed, props: [plant(0)]),
    ...pour(0, 3),
    // Cadê?
    ...hand.think([plant(3)], eyes: PoseEyes.right),
    for (final squash in const [6, 12, 8])
      hand.pose(squash: squash, eyes: PoseEyes.closed, props: [plant(3)]),
    ...pour(3, 5),
    for (var i = 0; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        squash: -2,
        props: [
          hand.prop(PropKind.rainbow, 0, 0, size: (i + 1) * 2),
          plant(5),
        ],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 4,
        props: [
          hand.prop(PropKind.rainbow, 0, 0, size: 10),
          plant(5),
          if (i < 6)
            hand.prop(
              PropKind.glint,
              px + 8,
              76,
              size: const [4, 8, 12, 12, 8, 4][i],
            ),
        ],
      ),
    ...hand.puff(
      px,
      100,
      24,
      before: [plant(5)],
      after: [plant(0)],
      eyes: PoseEyes.right,
    ),
  ];
}
