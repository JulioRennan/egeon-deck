import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// Bate na cartola: sai um peixe, sai um passarinho, e enfim o coelho.
List<PixelPose> hatTrick(StoryHand hand) {
  const x = 26;
  final hat = hand.thing(Thing.hat, x, 126, cell: 4);
  final tap = [
    for (final (tip, turn, glow) in [
      (hand.off(0, -4), 0.0, 0.2),
      (hand.off(0, -8), 6.0, 0.4),
      (const (64, 96), -40.0, 0.6),
      (const (54, 100), -54.0, 0.8),
    ])
      hand.pose(
        tip: tip,
        turn: turn,
        glow: glow,
        eyes: turn < 0 ? PoseEyes.left : PoseEyes.closed,
        lean: turn < 0 ? -4 : 0,
        props: [hat],
      ),
  ];
  List<PixelPose> out(Thing what) => [
    ...held(tap),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: PoseEyes.left,
        squash: age < 2 ? 6 : 0,
        props: [
          if (age > 1) hand.thing(what, x, 116 - age * 4, cell: 3),
          hat,
          hand.prop(PropKind.smoke, x, 90, size: 16, beat: age),
        ],
      ),
  ];
  return [
    ...out(Thing.fish),
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 4 : -2,
        props: [
          hand.thing(Thing.fish, x + (swing(i) ? 0 : 4), 96, cell: 3),
          hat,
        ],
      ),
    ...out(Thing.bird),
    // Vai embora voando.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: i < 3 ? PoseEyes.left : PoseEyes.up,
        props: [
          hand.thing(
            i % 4 < 2 ? Thing.birdUp : Thing.bird,
            x - i * 3,
            92 - i * 18,
            cell: 3,
          ),
          hat,
        ],
      ),
    ...hand.shake([hat]),
    ...out(Thing.bunny),
    ...held(
      hand.joy([hand.thing(Thing.bunny, x, 96, cell: 3), hat], x + 14, 74),
    ),
    for (final y in const [104, 114])
      hand.pose(
        eyes: PoseEyes.happy,
        props: [hand.thing(Thing.bunny, x, y, cell: 3), hat],
      ),
  ];
}

/// As estrelas caem de sono; ele acorda uma por uma e as devolve ao céu.
List<PixelPose> catchStars(StoryHand hand) {
  final night = hand.prop(PropKind.night, 64, 64, size: 62, beat: 10);
  const spots = [(16, 66), (20, 32), (108, 34)];
  PixelProp star(int x, int y, [int cell = 2]) =>
      hand.thing(Thing.starling, x, y, cell: cell);
  return [
    for (final r in const [18, 34, 50])
      hand.pose(
        eyes: PoseEyes.up,
        props: [hand.prop(PropKind.night, 64, 64, size: r, beat: 10)],
      ),
    for (final (k, (tx, ty)) in spots.indexed) ...[
      for (var i = 0; i < 5; i++)
        hand.pose(
          eyes: i < 3 ? PoseEyes.up : PoseEyes.left,
          squash: i == 4 ? 6 : 0,
          props: [
            night,
            for (final (x, y) in spots.take(k)) star(x, y),
            star(
              const [6, 12, 18, 24, 30][i],
              const [30, 58, 86, 112, 124][i],
              3,
            ),
          ],
        ),
      // Um toque da varinha, e ela acende.
      for (var i = 0; i < 6; i++)
        hand.pose(
          tip: const (58, 100),
          turn: -46,
          glow: i < 3 ? 0.2 : 0.7,
          eyes: PoseEyes.left,
          lean: -4,
          props: [
            night,
            for (final (x, y) in spots.take(k)) star(x, y),
            star(30, 124, 3),
            if (i > 2) hand.prop(PropKind.glint, 40, 98, size: 8),
          ],
        ),
      for (var i = 1; i < 5; i++)
        hand.pose(
          tip: hand.off(0, -4 * i),
          glow: 0.4,
          eyes: PoseEyes.up,
          props: [
            night,
            for (final (x, y) in spots.take(k)) star(x, y),
            star(
              30 + (tx - 30) * i ~/ 4,
              124 + (ty - 124) * i ~/ 4,
              i < 3 ? 3 : 2,
            ),
          ],
        ),
    ],
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 4,
        props: [
          night,
          for (final (x, y) in spots) star(x, y - (swing(i) ? 0 : 4)),
        ],
      ),
    for (final r in const [50, 34, 18])
      hand.pose(
        eyes: PoseEyes.closed,
        props: [hand.prop(PropKind.night, 64, 64, size: r, beat: 11)],
      ),
  ];
}

/// Agita o ramo, a muda empaca, ela dança, e nasce uma árvore com passarinho.
List<PixelPose> growTree(StoryHand hand) {
  const x = 25;
  PixelProp tree(int stage) => hand.prop(PropKind.tree, x, 0, size: stage);
  List<PixelPose> coax(int from, int to) => [
    for (var stage = from; stage <= to; stage++)
      for (var i = 0; i < 6; i++)
        hand.pose(
          tip: hand.off(swing(i) ? -10 : 0, swing(i) ? -2 : -10),
          turn: swing(i) ? -22 : 4,
          glow: 0.3,
          lean: swing(i) ? -4 : 0,
          eyes: PoseEyes.left,
          props: [
            tree(i < 3 ? stage - 1 : stage),
            if (i == 3 || i == 4)
              hand.prop(PropKind.glint, x, 112 - stage * 7, size: i * 2),
          ],
        ),
  ];
  return [
    for (final squash in const [4, 8, 8, 4])
      hand.pose(squash: squash, eyes: PoseEyes.closed, props: [tree(0)]),
    ...coax(1, 2),
    ...hand.think([tree(2)]),
    // Dança para ela.
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 0 : -14),
        turn: swing(i) ? -14 : 14,
        lean: swing(i) ? -6 : 6,
        lift: i % 6 == 1 ? 4 : 0,
        eyes: PoseEyes.happy,
        props: [tree(2)],
      ),
    ...coax(3, 6),
    for (var i = 0; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.up,
        props: [
          tree(6),
          hand.thing(
            i.isEven ? Thing.bird : Thing.birdUp,
            const [-6, 2, 10, 18, 24][i],
            const [16, 22, 32, 42, 50][i],
          ),
        ],
      ),
    ...held(hand.joy([tree(6), hand.thing(Thing.bird, 24, 52)], x + 16, 76)),
    ...hand.puff(x, 96, 30, before: [tree(6)], after: [tree(0)]),
  ];
}

/// A nuvem cresce, cresce demais, e o raio cai ao lado dele.
List<PixelPose> brewStorm(StoryHand hand) {
  const x = 20;
  PixelProp cloud(int cell, [int dx = 0]) =>
      hand.thing(Thing.cloudling, x + dx, 84 + cell * 4, cell: cell);
  PixelProp rain(int i) => hand.prop(PropKind.rain, x, 100, beat: i % 5);
  List<PixelPose> stir(int cell) => [
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(swing(i) ? -12 : 2, swing(i) ? 4 : -4),
        turn: swing(i) ? -18 : 6,
        glow: 0.4,
        lean: swing(i) ? -2 : 2,
        eyes: PoseEyes.left,
        props: [cloud(i < 3 ? cell - 1 : cell)],
      ),
  ];
  return [
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: hand.off(-10, 0),
        turn: -20,
        glow: 0.5,
        eyes: PoseEyes.left,
        props: [
          if (age > 1) cloud(1),
          hand.prop(PropKind.smoke, x, 80, size: 14, beat: age),
        ],
      ),
    ...stir(2),
    ...stir(3),
    ...stir(4),
    for (var i = 0; i < 10; i++)
      hand.pose(
        eyes: i < 5 ? PoseEyes.happy : PoseEyes.left,
        props: [cloud(4), rain(i)],
      ),
    // Treme, e lá vem.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: 4,
        props: [cloud(4, swing(i) ? -2 : 2)],
      ),
    for (var i = 0; i < 4; i++)
      hand.pose(
        eyes: PoseEyes.closed,
        squash: 12,
        lean: 4,
        props: [cloud(4), hand.thing(Thing.bolt, 34, 127, cell: 5)],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: 2,
        props: [
          cloud(4),
          hand.prop(PropKind.smoke, 64, 26, size: 18, beat: age),
        ],
      ),
    ...hand.think([cloud(4)]),
    // Menos, menos.
    for (final cell in const [4, 3, 2])
      for (var i = 0; i < 3; i++)
        hand.pose(
          tip: hand.off(0, 8),
          turn: -10,
          squash: 4,
          eyes: PoseEyes.left,
          props: [cloud(cell)],
        ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lean: swing(i) ? -2 : 2,
        props: [
          cloud(2, swing(i) ? -4 : 4),
          if (i < 8) hand.thing(Thing.heart, 14, 66 - i * 5),
        ],
      ),
    ...hand.puff(x, 82, 14, before: [cloud(2)]),
  ];
}

/// Sopra o frio da esfera: a rosa congela, racha, e voa uma borboleta.
List<PixelPose> freezeRose(StoryHand hand) {
  const x = 26;
  final orb = hand.off(0, -6);
  PixelProp rose(bool ice) =>
      hand.thing(ice ? Thing.iceRose : Thing.rose, x, 124, cell: 6);
  PixelProp snow(int i) => hand.prop(PropKind.snow, x, 70, beat: i);
  PixelProp fly(int i, int px, int py) => hand.thing(
    i % 4 < 2 ? Thing.butterfly : Thing.butterflyShut,
    px,
    py,
    cell: 3,
  );
  return [
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: i < 3 ? 0 : -2,
        props: [rose(false)],
      ),
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: orb,
        glow: i / 10,
        eyes: PoseEyes.closed,
        orbit: i,
        props: [rose(false)],
      ),
    for (var i = 0; i < 16; i++)
      hand.pose(
        tip: orb,
        glow: 0.5,
        lean: i % 8 < 4 ? -2 : 0,
        eyes: PoseEyes.left,
        props: [rose(i > 9), snow(i)],
      ),
    for (final glint in const [4, 8, 12, 8, 4])
      hand.pose(
        eyes: PoseEyes.happy,
        props: [
          rose(true),
          hand.prop(PropKind.glint, x + 6, 94, size: glint),
        ],
      ),
    // Estala.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: 4,
        props: [
          hand.thing(Thing.iceRose, x + (swing(i) ? -2 : 2), 124, cell: 6),
        ],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.left,
        squash: age < 2 ? 6 : 0,
        props: [
          if (age < 2) rose(true),
          if (age > 1) fly(0, x, 112),
          hand.prop(PropKind.smoke, x, 106, size: 22, beat: age),
        ],
      ),
    for (var i = 0; i < 14; i++)
      hand.pose(
        eyes: i < 7 ? PoseEyes.happy : PoseEyes.up,
        lift: i > 2 && i < 6 ? 2 : 0,
        props: [fly(i, x - 4 + (i % 8 < 4 ? 0 : 6), 110 - i * 8)],
      ),
    ...hand.puff(x, 110, 16, after: [rose(false)], eyes: PoseEyes.left),
  ];
}

/// Abre um portal; uma pata vem pedir biscoito, e paga com uma gema.
List<PixelPose> openPortal(StoryHand hand) {
  const x = 26, y = 96;
  final orb = hand.off(0, -6);
  PixelProp hole(int r, [int beat = 0]) =>
      hand.prop(PropKind.portal, x, y, size: r, beat: beat);
  PixelProp paw(int up) => hand.thing(Thing.paw, x, y + 14 - up, cell: 3);
  return [
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(0, -i),
        glow: i / 10,
        eyes: PoseEyes.down,
        orbit: i,
      ),
    for (final r in const [4, 10, 16, 20])
      hand.pose(
        tip: orb,
        glow: 0.6,
        eyes: PoseEyes.closed,
        squash: -2,
        props: [hole(r)],
      ),
    // Tem alguém aí?
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: orb,
        glow: 0.3,
        lean: i < 4 ? 0 : -4,
        eyes: PoseEyes.left,
        props: [hole(20, i ~/ 2)],
      ),
    for (final up in const [0, 6, 12])
      hand.pose(
        eyes: PoseEyes.crossed,
        squash: -6,
        lean: 6,
        props: [hole(20), paw(up)],
      ),
    // A pata acena.
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: 2,
        props: [hole(20), paw(swing(i) ? 12 : 6)],
      ),
    ...hand.think([hole(20), paw(6)]),
    for (var i = 0; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: -i,
        props: [
          hole(20),
          paw(6),
          hand.thing(Thing.cookie, 74 - i * 11, 112 - i * 3, cell: 3),
        ],
      ),
    for (final up in const [2, 0])
      hand.pose(eyes: PoseEyes.left, props: [hole(20), paw(up)]),
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: swing(i) ? -2 : 0,
        props: [
          hole(20, i % 8),
          if (i > 3)
            hand.thing(Thing.heart, x + 8, y - 14 - (i - 4) * 5, cell: 2),
        ],
      ),
    for (var i = 0; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.left,
        props: [
          hole(20),
          paw(i < 3 ? i * 4 : 8 - i),
          hand.thing(Thing.gem, x + i * 3, y - i * 2, cell: 3),
        ],
      ),
    ...held(
      hand.joy(
        [hole(20), hand.thing(Thing.gem, x + 14, y - 8, cell: 3)],
        50,
        76,
      ),
    ),
    for (final r in const [16, 10, 4])
      hand.pose(tip: orb, glow: 0.3, eyes: PoseEyes.happy, props: [hole(r)]),
  ];
}
