import 'dart:math';

import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// Pinta para si, com a tela de costas para nós; vira para mostrar, acha que
/// falta algo, desvira, mexe e mostra de novo, até gostar.
List<PixelPose> paint(StoryHand hand) {
  const ex = 30, ey = 84;
  PixelProp front(int done, [int turn = 0]) =>
      hand.prop(PropKind.easel, ex, ey, size: done, beat: turn);
  PixelProp back([int turn = 0]) =>
      hand.prop(PropKind.easelBack, ex, ey, beat: turn);
  const strokes = [(54, 98), (48, 106), (56, 102), (46, 110)];
  List<PixelPose> work(int times) => held([
    for (var k = 0; k < times; k++)
      for (final (i, (x, y)) in strokes.indexed)
        hand.pose(
          // Pela beirada da tela: a mão fica à vista e a ponta, atrás.
          tip: (x, y),
          turn: -112,
          eyes: i == 3 ? PoseEyes.down : PoseEyes.left,
          lean: i.isEven ? -4 : -2,
          props: [back()],
        ),
  ], 3);
  List<PixelPose> show(int done) => [
    hand.pose(squash: 4, eyes: PoseEyes.left, props: [back(1)]),
    hand.pose(squash: 2, eyes: PoseEyes.left, props: [back(2)]),
    hand.pose(squash: -2, eyes: PoseEyes.happy, props: [front(done, 1)]),
    for (var i = 0; i < 5; i++)
      hand.pose(
        lift: i == 0 ? 2 : 0,
        eyes: PoseEyes.happy,
        props: [front(done)],
      ),
  ];
  List<PixelPose> hide(int done) => [
    hand.pose(eyes: PoseEyes.left, props: [front(done, 1)]),
    hand.pose(squash: 2, eyes: PoseEyes.left, props: [back(2)]),
    hand.pose(squash: 2, eyes: PoseEyes.left, props: [back(1)]),
  ];
  return [
    ...work(2),
    ...show(3),
    ...hand.think([front(3)]),
    ...hand.shake([front(3)]),
    ...hide(3),
    // Molha o pincel.
    for (var i = 0; i < 9; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 4 : 0),
        squash: swing(i) ? 4 : 2,
        eyes: PoseEyes.right,
        props: [back()],
      ),
    ...work(2),
    ...show(5),
    for (final lean in const [2, 4, 4, 2])
      hand.pose(lean: lean, eyes: PoseEyes.left, props: [front(5)]),
    ...hide(5),
    ...work(1),
    ...show(6),
    ...hand.joy([front(6)], ex + 16, ey + 8),
    // Desvira: a próxima tela já está em branco.
    ...hide(6),
  ];
}

const _sheet = (52, 100);

/// A folha com [done] de 12 traços: linhas, ou uma flor se [sketch].
PixelProp sheetProp(
  StoryHand hand,
  int done, {
  int dy = 0,
  bool sketch = false,
}) => hand.prop(
  PropKind.sheet,
  _sheet.$1,
  _sheet.$2 + dy,
  size: done,
  beat: sketch ? 1 : 0,
);

/// A pena vai até o traço [to].
List<PixelPose> scribble(StoryHand hand, int to, {bool sketch = false}) {
  final (sx, sy) = _sheet;
  (int, int) nib(int done, int wag) => sketch
      ? (
          pixelSnap(sx + 9 * cos(done * 1.1)) + wag,
          pixelSnap(sy + 10 + 7 * sin(done * 1.1)),
        )
      : (sx - 22 + (done % 4) * 13 + wag, sy + 4 + done ~/ 4 * 7);
  return held([
    for (var done = 0; done < to; done++)
      for (final wag in const [0, 6])
        hand.pose(
          tip: nib(done, wag),
          turn: wag == 0 ? -4 : 2,
          squash: 2,
          lean: -2,
          eyes: PoseEyes.down,
          props: [sheetProp(hand, wag == 0 ? done : done + 1, sketch: sketch)],
        ),
  ]);
}

/// Escreve, não gosta, amassa e joga fora; recomeça e chega ao fim.
List<PixelPose> write(StoryHand hand) {
  final (sx, sy) = _sheet;
  PixelProp sheet(int done, [int dy = 0]) => sheetProp(hand, done, dy: dy);
  List<PixelPose> lines(int to) => scribble(hand, to);
  return [
    ...lines(6),
    ...hand.think([sheet(6)], eyes: PoseEyes.up),
    ...hand.shake([sheet(6)]),
    // Lá vai a bola de papel.
    for (var i = 0; i < 7; i++)
      hand.pose(
        lean: i < 2 ? -4 : 4,
        squash: i < 2 ? 6 : 0,
        eyes: i < 2 ? PoseEyes.closed : PoseEyes.left,
        props: [
          sheet(0, i < 3 ? 40 : 0),
          hand.thing(
            Thing.paperBall,
            const [52, 50, 38, 26, 14, 2, -12][i],
            const [112, 110, 84, 66, 60, 70, 92][i],
            cell: 3,
          ),
        ],
      ),
    ...lines(12),
    ...hand.joy([sheet(12)], sx + 20, sy + 6),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lean: swing(i) ? -2 : 2,
        props: [
          sheet(12),
          hand.thing(
            Thing.heart,
            18 + (swing(i) ? 0 : 4),
            94 - i * 12,
            cell: 2,
          ),
        ],
      ),
  ];
}

/// Tricota; o fio embola; desfaz o nó e termina o cachecol.
List<PixelPose> knit(StoryHand hand) {
  const kx = 36, ky = 98;
  final (sx, sy) = hand.home;
  List<PixelProp> work(int rows, int cross) => [
    hand.prop(PropKind.knit, kx, ky, size: rows, beat: cross),
    hand.prop(PropKind.thread, sx - 4, sy, size: kx + 12, beat: ky + 4),
  ];
  List<PixelPose> stitch(int from) => [
    for (var i = 0; i < 18; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 0 : -2),
        turn: swing(i) ? -8 : 8,
        lean: swing(i) ? -2 : 0,
        squash: swing(i) ? 2 : 0,
        eyes: PoseEyes.down,
        props: work(from + i ~/ 6, swing(i) ? 0 : 1),
      ),
  ];
  return [
    ...stitch(0),
    for (var i = 0; i < 9; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 4 : -4,
        props: [
          ...work(3, 0),
          hand.prop(PropKind.tangle, 62, 100, beat: i ~/ 3),
        ],
      ),
    ...hand.think([...work(3, 0), hand.prop(PropKind.tangle, 62, 100)]),
    // Um puxão só.
    for (var i = 0; i < 4; i++)
      hand.pose(
        tip: hand.off(i * 2, -i * 2),
        lean: 4,
        squash: 6 - i * 2,
        eyes: PoseEyes.closed,
        props: [
          ...work(3, 0),
          if (i < 2) hand.prop(PropKind.tangle, 62, 100, beat: i * 2),
        ],
      ),
    ...stitch(3),
    ...hand.joy(work(6, 0), kx, ky + 14),
    ...hand.puff(kx, ky + 14, 26, before: work(6, 0), after: work(0, 0)),
  ];
}

/// Bate na estante, a música ondula atrás, cresce, corta, e chovem rosas.
List<PixelPose> conduct(StoryHand hand) {
  final stand = hand.prop(PropKind.stand, 28, 94);
  final (hx, hy) = hand.home;
  PixelProp staff(int swell, int beat) =>
      hand.prop(PropKind.staff, 0, 0, size: swell, beat: beat);
  List<PixelPose> wave(int beats, int swell, int reach) => [
    for (var i = 0; i < beats; i++)
      hand.pose(
        tip: (
          hx - 4 + pixelSnap(reach * sin(i * pi / 8)),
          hy - 6 - pixelSnap(reach * 0.8 * cos(i * pi / 4)),
        ),
        turn: -10 + 20 * sin(i * pi / 8),
        lean: pixelSnap(4 * sin(i * pi / 8)),
        squash: i % 8 == 4 || i % 8 == 5 ? 4 : 0,
        eyes: swell > 6 ? PoseEyes.closed : PoseEyes.open,
        props: [staff(swell, i % 8), stand],
      ),
  ];
  return [
    for (var i = 0; i < 3; i++)
      ...held([
        hand.pose(
          tip: (54, 78),
          turn: -40,
          eyes: PoseEyes.left,
          props: [stand],
        ),
        hand.pose(
          tip: (44, 90),
          turn: -56,
          eyes: PoseEyes.left,
          squash: 2,
          props: [stand, hand.prop(PropKind.chips, 44, 92, size: 1, beat: 2)],
        ),
      ]),
    for (var i = 0; i < 3; i++)
      hand.pose(
        tip: (hx, hy - 6 - i * 4),
        squash: -i * 2,
        eyes: PoseEyes.up,
        props: [stand],
      ),
    ...wave(16, 4, 8),
    ...wave(16, 12, 12),
    // Corta.
    for (var i = 0; i < 4; i++)
      hand.pose(
        tip: (hx, hy - 18),
        squash: -6,
        lift: 4,
        eyes: PoseEyes.closed,
        props: [if (i < 1) staff(12, 0), stand],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: hand.off(0, 6),
        squash: i < 6 ? const [4, 10, 16, 16, 10, 4][i] : 0,
        eyes: i < 6 ? PoseEyes.closed : PoseEyes.happy,
        props: [
          stand,
          for (var k = 0; k < 4; k++)
            if (i * 14 - k * 16 > 0)
              hand.thing(
                Thing.rose,
                const [14, 112, 58, 90][k],
                min(126, i * 14 - k * 16 + 10),
                cell: 3,
              ),
        ],
      ),
  ];
}

/// Afina, erra a nota, toca, e um passarinho vem dançar.
List<PixelPose> strum(StoryHand hand) {
  PixelProp bird(int i, [int x = 18, int y = 124]) =>
      hand.thing(i % 4 < 2 ? Thing.bird : Thing.birdUp, x, y, cell: 3);
  PixelProp note(int i, int k) => hand.thing(
    Thing.note,
    const [16, 112][k] + (i % 8 < 4 ? 0 : 4),
    78 - (i + k * 4) % 8 * 7,
    cell: 3,
  );
  List<PixelPose> play(int beats, {bool guest = false}) => [
    for (var i = 0; i < beats; i++)
      hand.pose(
        tip: hand.off(i % 8 < 4 ? 0 : 2, const [-4, 0, 4, 2][i ~/ 2 % 4]),
        turn: i % 8 < 4 ? -6 : 6,
        lean: pixelSnap(4 * sin(i * pi / 8)),
        squash: i % 8 == 4 || i % 8 == 5 ? 4 : 0,
        eyes: guest ? PoseEyes.happy : PoseEyes.down,
        props: [
          note(i % 8, 0),
          note(i % 8, 1),
          if (guest) bird(i, 18, i % 8 < 4 ? 124 : 118),
        ],
      ),
  ];
  return [
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 0 : 2),
        turn: swing(i) ? -8 : 0,
        eyes: PoseEyes.right,
        lean: 2,
      ),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 4 : -4,
        props: [hand.thing(Thing.badNote, 108, 44 - i * 4, cell: 4)],
      ),
    ...hand.think(const [], eyes: PoseEyes.right),
    ...play(16),
    for (var i = 0; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.left,
        props: [
          bird(i * 2, -6 + i * 6, const [50, 66, 90, 112, 124][i]),
        ],
      ),
    ...play(24, guest: true),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        props: [
          bird(0),
          hand.thing(
            Thing.heart,
            20 + (swing(i) ? 0 : 4),
            96 - i * 10,
            cell: 3,
          ),
        ],
      ),
    for (var i = 0; i < 4; i++)
      hand.pose(
        eyes: PoseEyes.left,
        props: [bird(i * 2, 14 - i * 8, 110 - i * 22)],
      ),
  ];
}
