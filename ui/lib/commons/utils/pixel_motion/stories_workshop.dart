import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// Do bloco sai um gato, e o gato acorda.
List<PixelPose> sculptCat(StoryHand hand) {
  const x = 84;
  PixelProp block(int cut) => hand.prop(PropKind.stone, x, 94, size: cut);
  PixelProp cat(Thing stage, [int dx = 0, int dy = 0]) => hand.prop(
    PropKind.thingTable,
    x + dx,
    126 + dy,
    size: stage.index,
    beat: 5,
  );
  final rest = hand.off(6, -8);
  List<PixelPose> reveal(PixelProp from, PixelProp to) => [
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: rest,
        turn: hand.upright,
        eyes: PoseEyes.closed,
        props: [
          age < 2 ? from : to,
          hand.prop(PropKind.smoke, x, 106, size: 26, beat: age),
        ],
      ),
  ];
  PixelPose look(PixelProp what, PoseEyes eyes, {int lean = 4}) => hand.pose(
    tip: rest,
    turn: hand.upright,
    eyes: eyes,
    lean: lean,
    props: [what],
  );
  return [
    for (var i = 0; i < 2; i++)
      ...hand.hit(x, 88, before: [block(i)], after: [block(i + 1)], chips: 1),
    ...reveal(block(2), cat(Thing.catRough)),
    ...hand.think(
      [cat(Thing.catRough)],
      tip: rest,
      turn: hand.upright,
      eyes: PoseEyes.right,
    ),
    for (var i = 0; i < 2; i++)
      ...hand.hit(
        x,
        84,
        before: [cat(Thing.catRough)],
        after: [cat(Thing.catRough)],
        chips: 1,
      ),
    ...reveal(cat(Thing.catRough), cat(Thing.catStone)),
    for (var i = 0; i < 5; i++) look(cat(Thing.catStone), PoseEyes.happy),
    // Mexeu?
    for (var i = 0; i < 6; i++)
      look(cat(Thing.catStone, swing(i) ? -2 : 2), PoseEyes.crossed),
    ...reveal(cat(Thing.catStone), cat(Thing.catAlive)),
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: rest,
        turn: hand.upright,
        eyes: PoseEyes.happy,
        lean: swing(i) ? 4 : 2,
        props: [
          cat(Thing.catAlive, 0, swing(i) ? 0 : -4),
          if (i < 8) hand.thing(Thing.heart, 114, 74 - i * 5, cell: 2),
        ],
      ),
    // Pula fora, e entra outro bloco.
    for (var i = 1; i < 6; i++)
      hand.pose(
        tip: rest,
        turn: hand.upright,
        eyes: PoseEyes.left,
        props: [
          cat(Thing.catAlive, -i * 22, const [0, -14, -20, -14, 0, 8][i]),
        ],
      ),
    for (final y in const [126, 110, 98])
      hand.pose(
        tip: rest,
        turn: hand.upright,
        eyes: PoseEyes.down,
        props: [hand.prop(PropKind.stone, x, y)],
      ),
  ];
}

/// Tira pedra demais a cada golpe; do que sobra, faz um peão.
List<PixelPose> whittle(StoryHand hand) {
  const x = 78;
  const sides = [48, 38, 28, 18];
  PixelProp block(int side) => hand.prop(PropKind.block, x, 0, size: side);
  final rest = hand.off(4, -10);
  final pawn = hand.thing(Thing.pawn, x - 14, 124, cell: 4);
  PixelPose look(
    PoseEyes eyes,
    List<PixelProp> props, {
    int lean = 0,
    int squash = 0,
  }) => hand.pose(
    tip: rest,
    turn: hand.upright,
    eyes: eyes,
    lean: lean,
    squash: squash,
    props: props,
  );
  return [
    for (var i = 0; i < 3; i++) ...[
      ...hand.hit(
        x,
        122 - sides[i] * 5 ~/ 6,
        before: [block(sides[i])],
        after: [block(sides[i + 1])],
        chips: 1,
      ),
      // Ops.
      for (var k = 0; k < 5; k++)
        look(PoseEyes.crossed, [block(sides[i + 1])], lean: 2 + i * 2),
    ],
    ...hand.shake([block(18)], tip: rest, turn: hand.upright),
    ...hand.think(
      [block(18)],
      tip: rest,
      turn: hand.upright,
      eyes: PoseEyes.down,
    ),
    // Com jeitinho.
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: (x + (swing(i) ? 2 : 8), 104),
        turn: swing(i) ? -88 : -76,
        squash: 8,
        lean: -2,
        eyes: PoseEyes.down,
        props: [
          block(18),
          if (swing(i))
            hand.prop(PropKind.chips, x, 112, size: 1, beat: 2 + i % 2),
        ],
      ),
    for (var age = 0; age < 6; age++)
      look(PoseEyes.closed, [
        age < 2 ? block(18) : pawn,
        hand.prop(PropKind.smoke, x - 6, 112, size: 18, beat: age),
      ]),
    ...held(hand.joy([pawn], x - 8, 98, tip: rest, turn: hand.upright)),
    for (var i = 1; i < 5; i++)
      look(PoseEyes.left, [
        hand.thing(Thing.pawn, x - 14 - i * 18, 124, cell: 4),
      ]),
    for (final side in const [12, 28, 48]) look(PoseEyes.down, [block(side)]),
  ];
}

/// Pinga, explode; pinga outra cor, chacoalha, e vira ouro.
List<PixelPose> mixGold(StoryHand hand) {
  const x = 30;
  PixelProp glass(int level, int brew, [int dx = 0]) =>
      hand.prop(PropKind.beaker, x + dx, 0, size: level, beat: brew);
  List<PixelPose> pour(int level, int brew, int next) => [
    for (var i = 0; i < 10; i++)
      hand.pose(
        tip: const [
          (72, 78), (58, 74), (48, 74), (48, 74), (48, 74), //
          (48, 74), (48, 74), (48, 74), (58, 74), (72, 78),
        ][i],
        turn: const [
          -30.0,
          -60.0,
          -84.0,
          -84.0,
          -84.0,
          -84.0,
          -84.0,
          -84.0,
          -60.0,
          -30.0,
        ][i],
        eyes: PoseEyes.down,
        lean: -2,
        props: [
          glass(i < 5 ? level : level + 1, i < 5 ? brew : next),
          if (i > 1 && i < 8)
            hand.prop(PropKind.drops, 40, 72, size: 1, beat: i),
        ],
      ),
  ];
  return [
    ...pour(1, 0, 1),
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: -4,
        props: [glass(2, 1, swing(i) ? -2 : 2)],
      ),
    // Bum.
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.crossed,
        squash: age < 2 ? 12 : 0,
        lean: 6,
        props: [
          glass(age < 2 ? 2 : 0, 1),
          hand.prop(PropKind.smoke, x + 6, 84, size: 34, beat: age),
        ],
      ),
    ...hand.shake([glass(0, 0)]),
    ...hand.think([glass(0, 0)], eyes: PoseEyes.up),
    ...pour(1, 2, 2),
    ...pour(2, 2, 2),
    // Chacoalha.
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.closed,
        lean: swing(i) ? -4 : 4,
        squash: 4,
        props: [glass(3, i < 8 ? 2 : 3, swing(i) ? -4 : 4)],
      ),
    for (var i = 0; i < 4; i++)
      hand.pose(
        eyes: PoseEyes.left,
        props: [
          hand.thing(Thing.ingot, x, 108 - i * 10, cell: 3),
          glass(3 - i ~/ 2, 3),
        ],
      ),
    ...held(
      hand.joy(
        [glass(1, 3), hand.thing(Thing.ingot, x, 78, cell: 3)],
        x + 10,
        66,
      ),
    ),
    ...hand.puff(
      x,
      92,
      26,
      before: [glass(1, 3), hand.thing(Thing.ingot, x, 78, cell: 3)],
      after: [glass(1, 0)],
    ),
  ];
}

/// Bate quente, tempera no barril, sobe o vapor, e a lâmina canta.
List<PixelPose> quench(StoryHand hand) {
  const x = 24;
  final anvil = hand.prop(PropKind.anvil, 84, 104);
  final barrel = hand.prop(PropKind.barrel, x, 0);
  List<PixelProp> bench(int beaten, int heat) => [
    anvil,
    hand.prop(PropKind.blade, 84, 104, size: beaten, beat: heat),
    barrel,
  ];
  PixelProp blade(int y, int size, int heat) =>
      hand.prop(PropKind.heldBlade, x, y, size: size, beat: heat);
  List<PixelPose> dip(int size, int heat) => [
    for (final y in const [84, 84, 92, 108, 124])
      hand.pose(
        tip: hand.off(0, 4),
        eyes: PoseEyes.left,
        props: [anvil, blade(y, size, heat), barrel],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: hand.off(0, 4),
        eyes: PoseEyes.closed,
        lean: 4,
        squash: age < 2 ? 4 : 0,
        props: [
          anvil,
          barrel,
          hand.prop(PropKind.smoke, x, 88, size: 24, beat: age),
        ],
      ),
  ];
  return [
    for (final (i, heat) in const [3, 2].indexed)
      ...hand.hit(
        84,
        88,
        before: bench(i * 2, heat),
        after: bench(i * 2 + 2, heat - 1),
      ),
    ...dip(3, 2),
    for (final y in const [112, 96, 84, 84, 84, 84])
      hand.pose(
        tip: hand.off(0, 4),
        eyes: PoseEyes.left,
        lean: y == 84 ? -4 : 0,
        props: [anvil, blade(y, 3, 1), barrel],
      ),
    // Ainda está mole.
    ...hand.shake([anvil, blade(84, 3, 1), barrel]),
    ...hand.hit(84, 88, before: bench(4, 3), after: bench(6, 2)),
    ...dip(6, 2),
    for (final y in const [112, 96])
      hand.pose(
        tip: hand.off(0, 4),
        eyes: PoseEyes.left,
        props: [anvil, blade(y, 6, 0), barrel],
      ),
    ...held(hand.joy([anvil, blade(88, 6, 0), barrel], x + 4, 50)),
    for (final y in const [104, 122])
      hand.pose(
        tip: hand.off(0, 4),
        eyes: PoseEyes.down,
        props: [anvil, blade(y, 6, 0), barrel],
      ),
  ];
}

/// Peça por peça sobe um robô; ele entra em pane, ela acerta, e ele acena.
List<PixelPose> buildRobot(StoryHand hand) {
  const x = 30, y = 126;
  PixelProp robot(int stage, [int mood = 0, int dy = 0, int dx = 0]) =>
      hand.prop(PropKind.robot, x + dx, y + dy, size: stage, beat: mood);
  final home = hand.home;
  const chest = (32, 104);
  List<PixelPose> fit(int from, int to, int mood) => [
    for (final (i, t) in const [0.35, 0.7, 1.0, 1.0, 1.0, 0.7, 0.35].indexed)
      hand.pose(
        tip: mixPoint(home, chest, t),
        turn: i > 1 && i < 5 ? (i - 1) * 30.0 : 0,
        eyes: PoseEyes.left,
        lean: -(t * 4).round(),
        props: [robot(i < 4 ? from : to, i < 4 ? 0 : mood)],
      ),
  ];
  return [
    ...fit(0, 1, 0),
    ...fit(1, 2, 0),
    ...fit(2, 3, 0),
    for (var i = 0; i < 4; i++)
      hand.pose(eyes: PoseEyes.left, props: [robot(3)]),
    // Ligou... errado.
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: 4,
        props: [robot(3, 1, 0, swing(i) ? -2 : 2)],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.left,
        props: [
          robot(3, age < 3 ? 1 : 0),
          hand.prop(PropKind.smoke, x, 70, size: 20, beat: age),
        ],
      ),
    ...hand.think([robot(3)]),
    ...fit(3, 3, 2),
    for (var i = 0; i < 18; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 4,
        props: [
          robot(3, swing(i) ? 2 : 3, swing(i) ? 0 : -4),
          if (i > 5 && i < 14)
            hand.thing(Thing.heart, 10, 60 - (i - 6) * 5, cell: 2),
        ],
      ),
    // Sai andando para a esquerda.
    for (var i = 1; i < 7; i++)
      hand.pose(
        eyes: PoseEyes.left,
        props: [robot(3, 2, i.isEven ? 0 : -2, -i * 10)],
      ),
  ];
}

/// Aperta, gira torto, a roda foge; ela volta, aperta tudo, e agora sim.
List<PixelPose> fixWheel(StoryHand hand) {
  const x = 36, y = 98;
  PixelProp wheel(int bolts, [int degrees = 0, int dx = 0, int dy = 0]) => hand
      .prop(PropKind.wheel, x + dx, y + dy, size: bolts, beat: degrees % 360);
  List<PixelPose> pull(int bolts, int count) => [
    for (var i = 0; i < count; i++)
      for (final (k, turn) in const [
        -30.0, -30.0, -52.0, -74.0, -90.0, -90.0, //
      ].indexed)
        hand.pose(
          tip: (x + 14, y + 2),
          turn: turn,
          squash: 2 + k,
          lean: -k * 3 ~/ 5,
          eyes: k > 2 ? PoseEyes.closed : PoseEyes.left,
          props: [wheel(bolts + (k > 3 ? i + 1 : i))],
        ),
  ];
  return [
    ...pull(0, 2),
    // Bamba.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: i < 3 ? PoseEyes.left : PoseEyes.crossed,
        props: [wheel(2, i * 24, swing(i) ? 0 : 4)],
      ),
    for (var i = 1; i < 7; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: -4,
        props: [wheel(2, 144 - i * 40, -i * 12, i.isEven ? 0 : -4)],
      ),
    ...hand.think(const []),
    for (var i = 4; i >= 0; i--)
      hand.pose(
        eyes: PoseEyes.left,
        lean: 2,
        props: [wheel(2, -i * 40, -i * 12)],
      ),
    ...pull(2, 2),
    for (var i = 0; i < 15; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 2,
        props: [
          wheel(4, i % 6 * 15),
          if (i < 6)
            hand.prop(
              PropKind.glint,
              x + 16,
              y - 18,
              size: const [4, 8, 12, 12, 8, 4][i],
            ),
        ],
      ),
    ...hand.puff(x, y, 32, before: [wheel(4)], after: [wheel(0)]),
  ];
}

/// Conta três, o foguete engasga; conta de novo, e ele vai.
List<PixelPose> launch(StoryHand hand) {
  const x = 26;
  final orb = hand.off(0, -4);
  PixelProp rocket(int y, {bool lit = false, int dx = 0}) =>
      hand.thing(lit ? Thing.rocketLit : Thing.rocket, x + dx, y, cell: 4);
  final countdown = [
    for (final glyph in const [PoseGlyph.dot3, PoseGlyph.dot2, PoseGlyph.dot1])
      for (var i = 0; i < 4; i++)
        hand.pose(
          tip: orb,
          glow: 0.3,
          eyes: PoseEyes.left,
          glyph: glyph,
          props: [rocket(124)],
        ),
  ];
  return [
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(0, -i ~/ 2 * 2),
        glow: i / 12,
        eyes: PoseEyes.down,
        orbit: i,
      ),
    ...hand.puff(
      x,
      104,
      24,
      after: [rocket(124)],
      tip: orb,
      eyes: PoseEyes.left,
    ),
    ...countdown,
    // Sobe um dedo e cai.
    for (final y in const [120, 114, 112, 116, 124])
      hand.pose(tip: orb, eyes: PoseEyes.left, props: [rocket(y)]),
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: orb,
        eyes: PoseEyes.crossed,
        lean: 4,
        props: [
          rocket(124),
          hand.prop(PropKind.smoke, x, 120, size: 22, beat: age),
        ],
      ),
    ...hand.shake([rocket(124)], tip: orb),
    // Mexe no cubo.
    for (var i = 0; i < 9; i++)
      hand.pose(
        tip: orb,
        glow: 0.5,
        turn: swing(i) ? -12 : 12,
        eyes: PoseEyes.down,
        squash: 4,
        props: [rocket(124)],
      ),
    ...countdown,
    for (var i = 0; i < 9; i++)
      hand.pose(
        tip: orb,
        glow: 0.4,
        eyes: i < 4 ? PoseEyes.left : PoseEyes.up,
        squash: i < 3 ? 6 : 0,
        props: [
          rocket(const [128, 126, 120, 110, 96, 78, 54, 26, -6][i], lit: true),
          if (i < 6) hand.prop(PropKind.smoke, x, 124, size: 26, beat: i),
        ],
      ),
    ...held(hand.joy(const [], x, 24, tip: orb)),
  ];
}
