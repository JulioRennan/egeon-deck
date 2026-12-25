import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// O passarinho faz ninho no ombro; ele nem respira, aquece o ovo, e nasce.
List<PixelPose> hatch(StoryHand hand) {
  const x = 106, y = 54;
  final nest = hand.thing(Thing.nest, x, y, cell: 3);
  PixelProp bird(int i, int px, int py) =>
      hand.thing(i % 4 < 2 ? Thing.birdUp : Thing.bird, px, py, cell: 3);
  PixelProp egg(Thing stage, [int dx = 0]) =>
      hand.thing(stage, x + dx, y - 6, cell: 3);
  return [
    for (var i = 0; i < 7; i++)
      hand.pose(eyes: PoseEyes.up, props: [bird(i, 20 + i * 14, 20 + i * 4)]),
    // Não se mexe.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: i < 3 ? PoseEyes.right : PoseEyes.open,
        props: [hand.thing(Thing.bird, x, y, cell: 3)],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: PoseEyes.right,
        props: [
          if (age > 1) ...[egg(Thing.egg), nest],
          hand.prop(PropKind.smoke, x, y - 8, size: 14, beat: age),
        ],
      ),
    // O coração de pedra esquenta.
    for (var i = 0; i < 16; i++)
      hand.pose(
        glow: const [0.1, 0.3, 0.5, 0.6, 0.6, 0.5, 0.3, 0.1][i % 8],
        eyes: PoseEyes.closed,
        squash: i % 8 < 4 ? 0 : 2,
        orbit: i % 8,
        props: [egg(Thing.egg), nest],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        glow: 0.3,
        eyes: PoseEyes.right,
        props: [
          egg(i < 6 ? Thing.egg : Thing.eggCracked, swing(i) ? -2 : 2),
          nest,
        ],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: age < 2 ? PoseEyes.crossed : PoseEyes.happy,
        props: [
          egg(age < 2 ? Thing.eggCracked : Thing.chick),
          nest,
          hand.prop(PropKind.smoke, x, y - 12, size: 12, beat: age),
        ],
      ),
    for (var i = 0; i < 15; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lean: i % 12 < 6 ? 2 : 0,
        props: [
          hand.thing(Thing.chick, x, y - (swing(i) ? 6 : 10), cell: 3),
          nest,
          if (i < 8) hand.thing(Thing.heart, 84, 40 - i * 4, cell: 2),
        ],
      ),
    ...hand.puff(
      x,
      y - 8,
      20,
      before: [egg(Thing.chick), nest],
      eyes: PoseEyes.right,
    ),
  ];
}

/// Abre o mapa, e pousa uma borboleta: adeus, mapa.
List<PixelPose> chase(StoryHand hand) {
  PixelProp map(int half, int route) =>
      hand.prop(PropKind.map, 62, 88, size: half, beat: route);
  PixelProp fly(int i, int x, int y) => hand.thing(
    i % 6 < 3 ? Thing.butterfly : Thing.butterflyShut,
    x,
    y,
    cell: 3,
  );
  const path = [
    (118, 40), (110, 48), (102, 44), (94, 56), //
    (88, 72), (78, 84), (70, 94), (62, 104),
  ];
  return [
    for (final half in const [8, 20, 32, 42])
      hand.pose(eyes: PoseEyes.down, props: [map(half, 0)]),
    for (var route = 1; route <= 3; route++)
      for (var i = 0; i < 4; i++)
        hand.pose(eyes: PoseEyes.down, lean: -2, props: [map(42, route)]),
    for (final (i, (x, y)) in path.indexed)
      hand.pose(
        eyes: i < 5 ? PoseEyes.right : PoseEyes.down,
        lean: i < 5 ? 4 : 0,
        props: [map(42, 3), fly(i, x, y)],
      ),
    // Os olhos não largam; o corpo se prepara.
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.down,
        squash: 4 + i ~/ 3 * 2,
        lean: swing(i) ? -2 : 2,
        props: [map(42, 3), fly(i, 62, 104)],
      ),
    for (var i = 0; i < 4; i++)
      hand.pose(
        eyes: PoseEyes.open,
        lift: const [10, 14, 8, 0][i],
        squash: const [-10, -8, 0, 14][i],
        props: [map(42, 3), fly(i, 62, 98 - i * 6)],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: PoseEyes.closed,
        squash: age < 2 ? 12 : 4,
        props: [
          if (age < 2) map(42, 3),
          hand.prop(PropKind.smoke, 62, 104, size: 32, beat: age),
        ],
      ),
    // Cadê? No nariz.
    for (var i = 0; i < 6; i++)
      hand.pose(eyes: i < 3 ? PoseEyes.left : PoseEyes.right),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: i < 6 ? 0 : 2,
        props: [fly(i, 60, 76)],
      ),
    for (var i = 1; i < 7; i++)
      hand.pose(eyes: PoseEyes.up, props: [fly(i, 60 + i * 11, 76 - i * 12)]),
    for (final half in const [8, 20, 32, 42])
      hand.pose(eyes: PoseEyes.down, props: [map(half, 5)]),
    for (var route = 6; route <= 8; route++)
      for (var i = 0; i < 3; i++)
        hand.pose(eyes: PoseEyes.down, lean: 2, props: [map(42, route)]),
    ...hand.joy([map(42, 9)], 92, 102),
    for (final half in const [32, 20, 8])
      hand.pose(eyes: PoseEyes.down, props: [map(half, 0)]),
  ];
}

/// Na lente, um caracol; ele se assusta, espera, oferece uma folha, e é amigo.
List<PixelPose> meetSnail(StoryHand hand) {
  final ground = hand.prop(PropKind.tracks, 0, 108);
  PixelProp small(int x, [Thing what = Thing.snail]) =>
      hand.thing(what, x, 112);
  final loupe = hand.prop(PropKind.loupe, 26, 92);
  PixelProp big(Thing what, [int dx = 0]) =>
      hand.thing(what, 26 + dx, 102, cell: 4);
  PixelPose peer(
    List<PixelProp> props, {
    PoseEyes eyes = PoseEyes.left,
    int lean = -4,
    PoseGlyph? glyph,
  }) => hand.pose(
    // Embaixo do círculo: a lente é a mesma, vista de perto.
    tip: const (30, 96),
    turn: -50,
    lean: lean,
    squash: 4,
    eyes: eyes,
    glyph: glyph,
    props: [ground, loupe, ...props],
  );
  return [
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: i < 6 ? PoseEyes.right : PoseEyes.left,
        props: [ground, small(6 + i ~/ 2 * 4)],
      ),
    for (final t in const [0.35, 0.7, 1.0])
      hand.pose(
        tip: mixPoint(hand.home, const (30, 96), t),
        turn: -50 * t,
        eyes: PoseEyes.left,
        lean: -(t * 4).round(),
        props: [ground, small(28)],
      ),
    for (var i = 0; i < 9; i++) peer([big(Thing.snail, swing(i) ? 0 : 2)]),
    // Que olho grande!
    for (var i = 0; i < 9; i++)
      peer(
        [big(Thing.snailShy, i < 6 && swing(i) ? 0 : 2)],
        eyes: PoseEyes.crossed,
        lean: 2,
      ),
    for (final glyph in const [PoseGlyph.dot1, PoseGlyph.dot2, PoseGlyph.dot3])
      for (var i = 0; i < 4; i++) peer([big(Thing.snailShy)], glyph: glyph),
    // Uma folhinha.
    for (var i = 0; i < 5; i++)
      peer([
        big(Thing.snailShy),
        hand.thing(Thing.sprig, 70 - i * 5, 116 - i * 2, cell: 3),
      ]),
    for (var i = 0; i < 9; i++)
      peer([
        big(Thing.snail),
        if (i < 6) hand.thing(Thing.sprig, 48, 108, cell: i < 3 ? 3 : 2),
      ], lean: swing(i) ? -4 : -2),
    for (var i = 0; i < 8; i++)
      peer([
        big(Thing.snail),
        hand.thing(Thing.heart, 20, 66 - i * 5, cell: 3),
      ], eyes: PoseEyes.happy),
    for (var i = 0; i < 8; i++)
      hand.pose(eyes: PoseEyes.happy, props: [ground, small(28 - i * 5)]),
  ];
}

/// O livro enche de mar: o barco passa, a tempestade balança, a baleia salva.
List<PixelPose> voyage(StoryHand hand) {
  PixelProp sea(int y, int i) =>
      hand.prop(PropKind.wave, 0, y, beat: i ~/ 2 % 8);
  PixelProp ship(int x, int y) => hand.thing(Thing.ship, x, y, cell: 3);
  final gaze = held([
    for (final eyes in const [PoseEyes.left, PoseEyes.down, PoseEyes.right])
      hand.pose(eyes: eyes, squash: 2),
  ], 4);
  return [
    ...gaze,
    for (final y in const [126, 122, 118, 114])
      hand.pose(eyes: PoseEyes.crossed, squash: -2, props: [sea(y, 0)]),
    for (var i = 0; i < 14; i++)
      hand.pose(
        eyes: i < 7 ? PoseEyes.left : PoseEyes.down,
        lean: i % 8 < 4 ? -2 : 2,
        props: [ship(-8 + i * 4, 116 - (i % 8 < 4 ? 0 : 2)), sea(114, i)],
      ),
    // Vira tempestade.
    for (var i = 0; i < 16; i++)
      hand.pose(
        eyes: i < 12 ? PoseEyes.crossed : PoseEyes.closed,
        lean: i % 8 < 4 ? -6 : 6,
        props: [
          ship(44 + (i % 8 < 4 ? -6 : 6), i % 8 < 4 ? 106 : 112),
          sea(i % 8 < 4 ? 104 : 110, i),
          if (i % 8 == 2 || i % 8 == 3) hand.thing(Thing.bolt, 14, 44, cell: 4),
        ],
      ),
    // Quem levanta o barco?
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.down,
        props: [
          ship(48, 110 - i * 3),
          hand.thing(Thing.whale, 48, 126 - i * 3, cell: 4),
          sea(114, i),
        ],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 2,
        props: [
          ship(48 + i * 7, 94),
          hand.thing(Thing.whale, 48 + i * 7, 110, cell: 4),
          sea(114, i),
        ],
      ),
    for (final y in const [118, 122, 126])
      hand.pose(eyes: PoseEyes.happy, props: [sea(y, 0)]),
    for (var i = 0; i < 4; i++) hand.pose(eyes: PoseEyes.closed, squash: 4),
  ];
}

/// Os vaga-lumes chegam um a um, dançam, e escrevem um coração.
List<PixelPose> fireflies(StoryHand hand) {
  final night = hand.prop(PropKind.night, 64, 64, size: 62, beat: 10);
  PixelProp flies(int count, int beat, [int gather = 0]) => hand.prop(
    PropKind.fireflies,
    28,
    92,
    size: count,
    beat: gather * 100 + beat % 24,
  );
  final up = hand.off(-4, -12);
  return [
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: i < 3 ? PoseEyes.left : PoseEyes.right,
        glow: 0.1,
        props: [night],
      ),
    for (var i = 0; i < 20; i++)
      hand.pose(
        eyes: i < 5
            ? PoseEyes.left
            : (i < 10
                  ? PoseEyes.up
                  : (i < 15 ? PoseEyes.right : PoseEyes.open)),
        lean: i < 10 ? -2 : 2,
        glow: 0.1,
        props: [night, flies(1 + i * 2 ~/ 3, i)],
      ),
    // Ergue a lanterna, e eles se juntam.
    for (var i = 0; i < 5; i++)
      hand.pose(
        tip: mixPoint(hand.home, up, i / 4),
        glow: 0.1 + i * 0.06,
        eyes: PoseEyes.left,
        props: [night, flies(14, 20, i)],
      ),
    for (var i = 0; i < 15; i++)
      hand.pose(
        tip: up,
        glow: swing(i) ? 0.35 : 0.2,
        eyes: PoseEyes.happy,
        lean: swing(i) ? -2 : 0,
        props: [night, flies(14, 20, 4)],
      ),
    for (var i = 3; i >= 0; i--)
      hand.pose(
        tip: mixPoint(hand.home, up, i / 4),
        glow: 0.15,
        eyes: PoseEyes.up,
        props: [night, flies(14, 20, i)],
      ),
    for (var i = 13; i > 0; i -= 2)
      hand.pose(
        eyes: PoseEyes.up,
        glow: 0.1,
        props: [night, flies(i, 27 - i ~/ 2)],
      ),
  ];
}

/// Carimba a pilha; vem o vento e leva tudo; ela junta e termina.
List<PixelPose> tidyStack(StoryHand hand) {
  const x = 26;
  PixelProp pile(int count) => hand.prop(PropKind.pile, x, 0, size: count);
  PixelProp page(int px, int py) => hand.thing(Thing.page, px, py, cell: 3);
  List<PixelPose> stamp(int from, int to) => [
    for (var left = from; left > to; left--) ...[
      for (final (px, py) in const [(34, 92), (48, 104)])
        hand.pose(eyes: PoseEyes.left, props: [pile(left - 1), page(px, py)]),
      for (final y in const [84, 84, 108, 108, 108, 84])
        hand.pose(
          eyes: y > 100 ? PoseEyes.closed : PoseEyes.down,
          squash: y > 100 ? 6 : 0,
          props: [
            pile(left - 1),
            page(62, 118),
            hand.prop(PropKind.stamp, 62, y),
          ],
        ),
      for (var i = 1; i < 4; i++)
        hand.pose(
          eyes: PoseEyes.right,
          props: [
            pile(left - 1),
            page(62 + i * 22, 118 + i * 4),
            if (i < 3) hand.thing(Thing.check, 62, 100 - i * 4, cell: 2),
          ],
        ),
    ],
  ];
  const gust = [(20, 60), (6, 92), (40, 108), (112, 84), (104, 112)];
  List<PixelProp> swirl(int i, double spread) => [
    for (final (k, (gx, gy)) in gust.indexed)
      page(
        x + ((gx - x) * spread).round(),
        116 + ((gy - 116) * spread).round() + ((i + k) % 8 < 4 ? 0 : 4),
      ),
  ];
  return [
    ...stamp(8, 6),
    // Uuuu.
    for (var i = 0; i < 4; i++)
      hand.pose(eyes: PoseEyes.crossed, lean: 4, props: swirl(0, (i + 1) / 4)),
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: i < 4 ? PoseEyes.left : (i < 8 ? PoseEyes.up : PoseEyes.right),
        lean: i < 6 ? -4 : 4,
        props: swirl(i, 1),
      ),
    for (var i = 3; i > 0; i--)
      hand.pose(eyes: PoseEyes.closed, squash: 8, props: swirl(0, i / 4)),
    for (var i = 0; i < 6; i++)
      hand.pose(eyes: PoseEyes.closed, squash: i < 3 ? 6 : 0, props: [pile(6)]),
    // Agora vai no embalo.
    for (final left in const [4, 2])
      for (final y in const [92, 92, 108])
        hand.pose(
          eyes: PoseEyes.down,
          squash: y > 100 ? 6 : 0,
          props: [pile(left), page(62, 118), hand.prop(PropKind.stamp, 62, y)],
        ),
    ...stamp(2, 0),
    ...held(hand.joy(const [], x, 100)),
    // Mais trabalho.
    for (final y in const [2, 5, 8])
      hand.pose(
        eyes: y < 8 ? PoseEyes.left : PoseEyes.crossed,
        squash: y < 8 ? 0 : 6,
        props: [pile(y)],
      ),
    for (var i = 0; i < 4; i++)
      hand.pose(eyes: PoseEyes.crossed, props: [pile(8)]),
  ];
}
