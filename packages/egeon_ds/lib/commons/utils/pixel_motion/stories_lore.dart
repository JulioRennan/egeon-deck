import 'dart:math';

import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// Gira o astrolábio, o céu se abre, e ela liga estrela por estrela.
List<PixelPose> chartStars(StoryHand hand) {
  PixelProp night(int r, int beat) =>
      hand.prop(PropKind.night, 64, 64, size: r, beat: beat);
  PixelProp stars(int lit) =>
      hand.prop(PropKind.constellation, 0, 0, size: lit);
  return [
    for (var i = 0; i < 8; i++)
      hand.pose(
        turn: i * 45.0,
        eyes: PoseEyes.down,
        squash: swing(i) ? 0 : 2,
        glow: i / 40,
      ),
    for (final r in const [18, 34, 50, 60])
      hand.pose(tip: hand.off(0, -4), glow: 0.3, props: [night(r, 10)]),
    for (var lit = 0; lit <= 9; lit++)
      for (final turn in const [0.0, 20.0])
        hand.pose(
          tip: hand.off(0, -4),
          turn: turn + lit * 40,
          glow: 0.2,
          eyes: lit < 4
              ? PoseEyes.left
              : (lit < 6 ? PoseEyes.up : PoseEyes.right),
          lean: lit < 4 ? -2 : (lit < 6 ? 0 : 2),
          props: [night(62, 10), stars(lit)],
        ),
    for (var i = 0; i < 8; i++)
      hand.pose(
        tip: hand.off(0, -4),
        glow: 0.4,
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 2,
        props: [
          night(62, i % 4),
          stars(9),
          if (i < 6)
            hand.prop(
              PropKind.glint,
              110,
              30,
              size: const [4, 8, 12, 12, 8, 4][i],
            ),
        ],
      ),
    for (final r in const [56, 42, 26, 12])
      hand.pose(eyes: PoseEyes.closed, squash: 4, props: [night(r, 11)]),
    hand.pose(squash: 6, eyes: PoseEyes.closed),
    hand.pose(),
  ];
}

/// Abre o mapa, segue os passos, se perde, vira a cabeça e acha o xis.
List<PixelPose> followMap(StoryHand hand) {
  PixelProp map(int half, int route) =>
      hand.prop(PropKind.map, 62, 84, size: half, beat: route);
  return [
    for (final dy in const [0, -4, -8])
      hand.pose(tip: hand.off(0, dy), eyes: PoseEyes.right),
    for (final half in const [8, 20, 32, 42])
      hand.pose(eyes: PoseEyes.down, props: [map(half, 0)]),
    for (var route = 1; route <= 5; route++)
      for (final squash in const [0, 0, 2, 2])
        hand.pose(
          eyes: route < 3 ? PoseEyes.left : PoseEyes.down,
          lean: route < 3 ? -2 : 0,
          squash: squash,
          props: [map(42, route)],
        ),
    // Peraí, para onde?
    for (final (i, eyes) in const [
      PoseEyes.left,
      PoseEyes.left,
      PoseEyes.right,
      PoseEyes.right,
      PoseEyes.up,
      PoseEyes.up,
    ].indexed)
      hand.pose(
        eyes: eyes,
        lean: const [-4, -4, 4, 4, 0, 0][i],
        props: [map(42, 5)],
      ),
    ...hand.think([map(42, 5)], eyes: PoseEyes.down),
    for (var route = 6; route <= 8; route++)
      for (final squash in const [0, 0, 2, 2])
        hand.pose(
          eyes: PoseEyes.right,
          lean: 2,
          squash: squash,
          props: [map(42, route)],
        ),
    ...hand.joy([map(42, 9)], 92, 98),
    for (final half in const [32, 20, 8])
      hand.pose(eyes: PoseEyes.down, props: [map(half, 0)]),
  ];
}

/// Confere linha por linha; a terceira está errada; corrige e carimba.
List<PixelPose> review(StoryHand hand) {
  PixelProp proof(int done, [int mark = 0, int y = 84]) =>
      hand.prop(PropKind.proof, 50, y, size: done, beat: mark);
  List<PixelPose> check(int from, int to) => held([
    for (var done = from; done < to; done++)
      for (final eyes in const [PoseEyes.left, PoseEyes.down, PoseEyes.right])
        hand.pose(
          eyes: eyes,
          lean: eyes == PoseEyes.left ? -2 : (eyes == PoseEyes.right ? 2 : 0),
          props: [proof(eyes == PoseEyes.right ? done + 1 : done)],
        ),
  ]);
  return [
    for (final y in const [124, 108, 92])
      hand.pose(eyes: PoseEyes.down, props: [proof(0, 0, y)]),
    ...check(0, 2),
    // Opa.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 4 : -4,
        props: [proof(2, swing(i) ? 1 : 0)],
      ),
    ...hand.think([proof(2, 1)], eyes: PoseEyes.down),
    ...hand.shake([proof(2, 1)]),
    ...check(2, 5),
    for (final (y, mark) in const [
      (88, 0),
      (94, 0),
      (118, 2),
      (118, 2),
      (96, 2),
      (88, 2),
    ])
      hand.pose(
        squash: y > 100 ? 8 : 0,
        eyes: y > 100 ? PoseEyes.closed : PoseEyes.down,
        props: [proof(5, mark), hand.prop(PropKind.stamp, 72, y)],
      ),
    ...hand.joy([proof(5, 2)], 74, 112),
    for (final y in const [96, 112, 126])
      hand.pose(eyes: PoseEyes.down, props: [proof(5, 2, y)]),
  ];
}

/// Lê, vira a página, e a história se abre em volta dela.
List<PixelPose> readTale(StoryHand hand) {
  const gaze = [
    PoseEyes.left,
    PoseEyes.left,
    PoseEyes.down,
    PoseEyes.right,
    PoseEyes.right,
  ];
  List<PixelPose> lines(int count) => held([
    for (var line = 0; line < count; line++)
      for (final (i, eyes) in gaze.indexed)
        hand.pose(eyes: eyes, lean: const [-2, -2, 0, 2, 2][i], squash: 2),
  ]);
  final flip = [
    for (var i = 0; i < 5; i++)
      hand.pose(
        eyes: PoseEyes.down,
        squash: 2,
        props: [
          hand.thing(
            Thing.page,
            const [88, 78, 64, 50, 40][i],
            const [112, 104, 98, 104, 112][i],
            cell: 3,
          ),
        ],
      ),
  ];
  PixelProp tale(int r) => hand.prop(PropKind.tale, 0, 0, size: r);
  return [
    ...lines(2),
    ...flip,
    for (final r in const [16, 32, 46, 58])
      hand.pose(eyes: PoseEyes.up, squash: -2, props: [tale(r)]),
    for (var beat = 0; beat < 16; beat++)
      hand.pose(
        eyes: beat < 5
            ? PoseEyes.right
            : (beat < 9 ? PoseEyes.up : PoseEyes.left),
        lean: beat < 5 ? 2 : (beat < 9 ? 0 : -2),
        lift: swing(beat) ? 0 : 2,
        props: [
          tale(60),
          hand.thing(Thing.castle3, 16, 98 - min(beat, 4) * 4, cell: 3),
          // O dragão sai da página e cruza por cima dela.
          hand.thing(
            beat % 4 < 2 ? Thing.dragon : Thing.dragonDown,
            112 - max(0, beat - 7) * 9,
            88 - min(beat, 7) * 9,
            cell: 3,
          ),
        ],
      ),
    for (final r in const [50, 34, 16])
      hand.pose(eyes: PoseEyes.happy, props: [tale(r)]),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lean: swing(i) ? -2 : 2,
        props: [hand.thing(Thing.heart, 108, 60 - i * 8, cell: 3)],
      ),
    ...flip,
  ];
}

/// Segue as pegadas com a lente, espia com um olho enorme, e acha a chave.
List<PixelPose> track(StoryHand hand) {
  PixelProp tracks(int count) =>
      hand.prop(PropKind.tracks, 0, 108, size: count, beat: hand.flip ? 1 : 0);
  final eye = (
    hand.x((hand.rig.eyes.last.$1 + hand.rig.eyes.last.$3) ~/ 2),
    (hand.rig.eyes.last.$2 + hand.rig.eyes.last.$4) ~/ 2,
  );
  PixelPose sweep(int count, int wag) => hand.pose(
    tip: (108 - count * 14 + wag, 104),
    turn: -10,
    lean: 4 - count,
    squash: 4,
    eyes: count < 3 ? PoseEyes.right : PoseEyes.left,
    props: [tracks(count)],
  );
  final hide = hand.thing(Thing.key, 20, 124, cell: 3);
  return [
    for (var count = 1; count <= 3; count++)
      for (final wag in const [6, 6, 0, -4, -4, 0]) sweep(count, wag),
    for (final t in const [0.4, 0.8])
      hand.pose(
        tip: mixPoint((66, 104), eye, t),
        eyes: PoseEyes.down,
        props: [tracks(3)],
      ),
    // Hmm, muito suspeito.
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: eye,
        lean: i < 4 ? 0 : (i < 8 ? -4 : 4),
        glyph: i < 6 ? null : PoseGlyph.dot3,
        props: [
          tracks(3),
          hand.prop(
            PropKind.lensEye,
            eye.$1,
            eye.$2,
            beat: i == 3 || i == 9 ? 0 : 1,
          ),
        ],
      ),
    for (final t in const [0.8, 0.4])
      hand.pose(
        tip: mixPoint((66, 104), eye, t),
        eyes: PoseEyes.down,
        props: [tracks(3)],
      ),
    for (var count = 4; count <= 5; count++)
      for (final wag in const [6, 6, 0, -4, -4, 0]) sweep(count, wag),
    ...hand.joy([tracks(5), hide], 26, 108),
    for (var i = 0; i < 4; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        props: [
          tracks(5),
          hand.thing(Thing.key, 20 + i * 8, 116 - i * 8, cell: 3),
        ],
      ),
  ];
}

/// Ronda de noite; a moita mexe; ergue a lanterna, e é só um coelho.
List<PixelPose> patrol(StoryHand hand) {
  final night = hand.prop(PropKind.night, 64, 64, size: 62, beat: 10);
  PixelProp bush(int dx, {bool eyes = false}) =>
      hand.prop(PropKind.bush, 26 + dx, 114, beat: eyes ? 1 : 0);
  List<PixelPose> walk(int beats) => [
    for (var i = 0; i < beats; i++)
      hand.pose(
        turn: 18 * sin(i * pi / 4),
        glow: 0.15,
        lean: pixelSnap(-2 * sin(i * pi / 4)),
        lift: i % 8 < 4 ? 0 : 2,
        eyes: i < beats ~/ 2 ? PoseEyes.right : PoseEyes.left,
        props: [night, bush(0)],
      ),
  ];
  final up = hand.off(-10, -18);
  return [
    ...walk(8),
    for (var i = 0; i < 8; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: 4,
        squash: i < 2 ? 6 : 0,
        props: [
          night,
          bush(i % 4 < 2 ? -2 : 2, eyes: i > 3),
        ],
      ),
    for (final t in const [0.4, 0.8, 1.0, 1.0])
      hand.pose(
        tip: mixPoint(hand.home, up, t),
        glow: 0.15 + t * 0.2,
        eyes: PoseEyes.left,
        lean: -2,
        props: [night, bush(0, eyes: true)],
      ),
    for (var i = 0; i < 14; i++)
      hand.pose(
        tip: up,
        glow: 0.35,
        lean: i < 3 ? 4 : -2,
        squash: i < 3 ? 6 : 0,
        eyes: i < 3 ? PoseEyes.crossed : PoseEyes.happy,
        props: [
          night,
          hand.thing(
            Thing.bunny,
            26,
            i < 3 ? const [112, 96, 90][i] : (swing(i) ? 98 : 92),
            cell: 3,
          ),
          bush(0),
          if (i > 7) hand.thing(Thing.heart, 38, 90 - (i - 8) * 8, cell: 2),
        ],
      ),
    for (final y in const [106, 118])
      hand.pose(
        tip: mixPoint(up, hand.home, 0.5),
        glow: 0.3,
        eyes: PoseEyes.left,
        props: [night, hand.thing(Thing.bunny, 26, y, cell: 3), bush(0)],
      ),
    ...walk(8),
  ];
}
