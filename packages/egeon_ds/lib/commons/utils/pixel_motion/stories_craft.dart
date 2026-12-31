import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_things.dart';
import 'story_hand.dart';

/// O cano vaza: aperta, leva um jato, aperta mais, e o ponteiro sobe.
List<PixelPose> plumb(StoryHand hand) {
  const px = 44, py = 100;
  PixelProp pipe(int needle, {bool leak = false}) =>
      hand.prop(PropKind.pipe, px, py, size: needle, beat: leak ? 1 : 0);
  List<PixelPose> pull(int from, {required bool leak}) => [
    for (var i = 0; i < 3; i++)
      for (final (k, turn) in const [
        -20.0,
        -20.0,
        -44.0,
        -68.0,
        -84.0,
        -84.0,
      ].indexed)
        hand.pose(
          tip: (px + 26, py + 6),
          turn: turn,
          lean: -k * 3 ~/ 5,
          squash: 2 + k,
          eyes: k > 2 ? PoseEyes.closed : PoseEyes.down,
          props: [pipe(from + (k > 2 ? i + 1 : i), leak: leak && k < 3)],
        ),
  ];
  return [
    ...pull(0, leak: true),
    // O jato na cara.
    for (var age = 0; age < 6; age++)
      hand.pose(
        lean: 4,
        squash: age < 2 ? 8 : 0,
        eyes: age < 4 ? PoseEyes.crossed : PoseEyes.closed,
        props: [
          pipe(1, leak: true),
          hand.prop(PropKind.smoke, 60, 90, size: 20, beat: age),
        ],
      ),
    ...hand.shake([pipe(1, leak: true)]),
    ...hand.think([pipe(1)], eyes: PoseEyes.down),
    ...pull(3, leak: false),
    ...hand.joy([pipe(6)], px - 14, py - 6),
  ];
}

/// Põe a engrenagem no eixo; a máquina engasga; tenta de novo e ela anda.
List<PixelPose> tinker(StoryHand hand) {
  const mx = 34, my = 90;
  const axle = (mx + 14, my + 12);
  final home = hand.home;
  PixelProp machine(int lamp, [int jolt = 0]) =>
      hand.prop(PropKind.machine, mx + jolt, my, size: lamp);
  PixelPose carry(double t, int lamp) => hand.pose(
    tip: mixPoint(home, axle, t),
    eyes: t > 0.5 ? PoseEyes.left : PoseEyes.down,
    lean: -(t * 4).round(),
    props: [machine(lamp)],
  );
  return [
    // Confere os dentes.
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(0, -4),
        turn: i * 15.0,
        eyes: PoseEyes.right,
        props: [machine(0)],
      ),
    for (final t in const [0.35, 0.7, 1.0]) carry(t, 0),
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: axle,
        turn: i * 22.0,
        eyes: PoseEyes.left,
        lean: -2,
        props: [machine(i < 3 ? 0 : 1, i % 4 < 2 ? 0 : 2)],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: axle,
        turn: 110,
        lean: 4,
        squash: age < 2 ? 8 : 0,
        eyes: PoseEyes.crossed,
        props: [
          machine(1),
          hand.prop(PropKind.smoke, mx + 6, my, size: 22, beat: age),
        ],
      ),
    for (final t in const [0.7, 0.35, 0.0]) carry(t, 0),
    ...hand.think([machine(0)], tip: home),
    // A ideia: era só virar.
    for (var i = 0; i < 3; i++)
      hand.pose(
        tip: hand.off(0, -4),
        turn: -30.0 * i,
        eyes: PoseEyes.up,
        props: [machine(0), hand.thing(Thing.bulb, 104, 26, cell: 3)],
      ),
    for (final t in const [0.35, 0.7, 1.0]) carry(t, 0),
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: axle,
        turn: -i * 30.0,
        eyes: PoseEyes.happy,
        lift: swing(i) ? 0 : 2,
        props: [
          machine(2, i % 4 < 2 ? 0 : 2),
          hand.prop(PropKind.smoke, mx - 14, my - 24, size: 8, beat: i % 6),
        ],
      ),
    for (final t in const [0.7, 0.35]) carry(t, 0),
  ];
}

/// O cubo abre um painel; uma barra fica vermelha; ele acha e conserta.
List<PixelPose> debug(StoryHand hand) {
  const px = 28, py = 80;
  final orb = hand.off(0, -4);
  PixelPose at(
    int bars,
    int state,
    int i, {
    PoseEyes eyes = PoseEyes.left,
    int lean = 0,
    int squash = 0,
  }) => hand.pose(
    tip: (orb.$1, orb.$2 - (i % 4 < 2 ? 0 : 2)),
    glow: i % 4 < 2 ? 0.3 : 0.15,
    eyes: eyes,
    lean: lean,
    squash: squash,
    props: [hand.prop(PropKind.panel, px, py, size: bars, beat: state)],
  );
  final off = [
    for (var i = 0; i < 6; i++)
      hand.pose(
        tip: hand.off(0, -i ~/ 2 * 2),
        glow: i / 12,
        eyes: PoseEyes.down,
        orbit: i,
      ),
  ];
  return [
    ...off,
    for (var i = 0; i < 12; i++) at(i ~/ 2, 0, i),
    for (var i = 0; i < 6; i++)
      at(
        6,
        swing(i) ? 1 : 0,
        i,
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 2 : -2,
      ),
    ...hand.think([
      hand.prop(PropKind.panel, px, py, size: 6, beat: 1),
    ], tip: orb),
    // Digita no cubo.
    for (var i = 0; i < 8; i++)
      at(
        6 - (i < 4 ? i : 7 - i),
        i < 4 ? 1 : 0,
        i,
        eyes: PoseEyes.down,
        squash: swing(i) ? 2 : 4,
      ),
    ...hand.joy(
      [
        hand.prop(PropKind.panel, px, py, size: 6, beat: 2),
        hand.thing(Thing.check, px, py + 30, cell: 4),
      ],
      px + 20,
      py + 6,
      tip: orb,
    ),
    ...off.reversed,
  ];
}

/// Dá corda, a mola pula, ele encaixa de volta, e bate a hora certa.
List<PixelPose> windClock(StoryHand hand) {
  const dx = 32, dy = 98;
  PixelProp dial(int minute) => hand.prop(
    PropKind.dial,
    dx,
    dy,
    size: minute ~/ 12 % 360,
    beat: minute % 360,
  );
  return [
    for (var i = 0; i < 8; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 0 : -4),
        turn: swing(i) ? -10 : 10,
        eyes: PoseEyes.down,
        props: [dial(i * 30)],
      ),
    for (var i = 0; i < 8; i++)
      hand.pose(
        tip: hand.off(swing(i) ? 0 : 2, -4),
        eyes: swing(i) ? PoseEyes.left : PoseEyes.right,
        lean: swing(i) ? -2 : 2,
        props: [dial(240 + i * 100)],
      ),
    for (var i = 0; i < 7; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: 4,
        squash: i < 2 ? 8 : 0,
        props: [
          dial(300),
          hand.prop(
            PropKind.spring,
            dx - 8,
            dy - 6,
            size: const [14, 40, 52, 36, 48, 40, 44][i],
          ),
        ],
      ),
    ...hand.think([
      dial(300),
      hand.prop(PropKind.spring, dx - 8, dy - 6, size: 44),
    ]),
    for (final long in const [30, 16, 6])
      hand.pose(
        eyes: PoseEyes.closed,
        lean: -4,
        squash: 6,
        props: [
          dial(300),
          hand.prop(PropKind.spring, dx - 8, dy - 6, size: long),
        ],
      ),
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 0 : -2),
        eyes: PoseEyes.left,
        lean: swing(i) ? -2 : 0,
        props: [dial(300 + i ~/ 2 * 10)],
      ),
    ...hand.joy([dial(360)], dx, dy - 24),
  ];
}

/// Enquadra, dispara (um clarão só na câmera: nada de piscar o card), e a foto se revela na mão dele.
List<PixelPose> shoot(StoryHand hand) {
  final face = (64, hand.rig.eyes.first.$2 + 6);
  PixelProp finder(int r) => hand.prop(PropKind.finder, 64, 62, size: r);
  PixelProp photo(Thing stage, int y, [int dx = 0]) =>
      hand.thing(stage, 26 + dx, y, cell: 4);
  return [
    for (final t in const [0.0, 0.3, 0.6, 0.9])
      hand.pose(tip: mixPoint(hand.home, face, t), eyes: PoseEyes.open),
    for (final r in const [58, 54, 50, 46, 42, 46, 44, 44])
      hand.pose(
        tip: face,
        lean: r.isEven && r > 48 ? 2 : 0,
        squash: r < 47 ? 4 : 0,
        props: [finder(r)],
      ),
    for (final r in const [8, 18, 26, 20, 10])
      hand.pose(
        tip: face,
        squash: 4,
        props: [hand.prop(PropKind.flash, face.$1, face.$2, size: r)],
      ),
    for (final t in const [0.6, 0.3, 0.0])
      hand.pose(tip: mixPoint(hand.home, face, t), eyes: PoseEyes.down),
    for (final y in const [150, 138, 126])
      hand.pose(eyes: PoseEyes.left, props: [photo(Thing.polaroidBlank, y)]),
    // Sacode para revelar.
    for (var i = 0; i < 12; i++)
      hand.pose(
        eyes: PoseEyes.left,
        lean: swing(i) ? -2 : 2,
        props: [
          photo(
            i < 6 ? Thing.polaroidBlank : Thing.polaroidFaint,
            122,
            swing(i) ? -4 : 4,
          ),
        ],
      ),
    ...hand.think([photo(Thing.polaroidFaint, 122)]),
    ...hand.joy([photo(Thing.polaroid, 122)], 40, 92),
    for (final y in const [132, 146])
      hand.pose(eyes: PoseEyes.down, props: [photo(Thing.polaroid, y)]),
  ];
}

/// Três gemas no ar; uma cai no chão; ele pega e termina com todas.
List<PixelPose> juggle(StoryHand hand) {
  const gems = [Thing.gem, Thing.rubyGem, Thing.violetGem];
  PixelProp gem(int k, double t) {
    // Sobe de uma mão, cruza por cima da cabeça, cai na outra.
    final u = t % 1;
    return hand.thing(
      gems[k],
      pixelSnap(14 + 100 * u),
      pixelSnap(100 - 340 * u * (1 - u)),
      cell: 3,
    );
  }

  List<PixelPose> round(int steps) => [
    for (var i = 0; i < steps; i++)
      hand.pose(
        tip: hand.off(0, swing(i) ? 0 : -4),
        lean: swing(i) ? -2 : 2,
        squash: swing(i) ? 0 : 2,
        eyes: const [
          PoseEyes.left,
          PoseEyes.up,
          PoseEyes.right,
          PoseEyes.up,
        ][i ~/ 3 % 4],
        props: [for (var k = 0; k < 3; k++) gem(k, i / 12 + k / 3)],
      ),
  ];
  return [
    ...round(24),
    // Uma escapa.
    for (var i = 0; i < 5; i++)
      hand.pose(
        lean: -4,
        eyes: i < 2 ? PoseEyes.up : PoseEyes.crossed,
        props: [
          hand.thing(Thing.gem, 14, const [60, 90, 124, 114, 124][i], cell: 3),
          if (i == 2) hand.prop(PropKind.chips, 14, 120, size: 1, beat: 1),
        ],
      ),
    ...hand.think([hand.thing(Thing.gem, 14, 124, cell: 3)]),
    for (var i = 0; i < 3; i++)
      hand.pose(
        squash: const [8, 10, 4][i],
        lean: -4,
        eyes: PoseEyes.left,
        props: [hand.thing(Thing.gem, 14 + i * 6, 124 - i * 6, cell: 3)],
      ),
    ...round(12),
    ...hand.joy(
      [
        hand.thing(Thing.gem, 20, 112, cell: 3),
        hand.thing(Thing.rubyGem, 38, 118, cell: 3),
        hand.thing(Thing.violetGem, 56, 122, cell: 3),
      ],
      24,
      98,
    ),
  ];
}

/// Pesa um lado, pesa o outro, pensa, e bate o martelo.
List<PixelPose> judge(StoryHand hand) {
  const gx = 28;
  PixelProp gavel(int y) => hand.thing(Thing.gavel, gx, y, cell: 4);
  final block = hand.prop(PropKind.ball, gx, 134, size: 14);
  List<PixelPose> tilt(double to, PoseEyes eyes) => [
    for (final k in const [0.4, 0.8, 1.1, 0.9, 1.0, 1.0])
      hand.pose(
        turn: to * k,
        eyes: eyes,
        lean: to.abs() < 10 ? 0 : to.sign.toInt() * 2,
      ),
  ];
  return [
    ...tilt(-16, PoseEyes.left),
    ...tilt(16, PoseEyes.right),
    ...tilt(-8, PoseEyes.left),
    ...tilt(6, PoseEyes.right),
    ...hand.think(const [], eyes: PoseEyes.up),
    for (final y in const [140, 118, 96, 84])
      hand.pose(eyes: PoseEyes.left, props: [block, gavel(y)]),
    for (var hit = 0; hit < 3; hit++) ...[
      for (var i = 0; i < 3; i++)
        hand.pose(eyes: PoseEyes.left, squash: -4, props: [block, gavel(80)]),
      hand.pose(
        turn: 5,
        eyes: PoseEyes.closed,
        squash: 8,
        props: [
          block,
          gavel(120),
          hand.prop(PropKind.chips, gx, 118, size: 1, beat: 1),
        ],
      ),
      for (var i = 0; i < 2; i++)
        hand.pose(
          turn: -4,
          eyes: PoseEyes.closed,
          squash: 4,
          props: [
            block,
            gavel(116),
            hand.prop(PropKind.chips, gx, 118, size: 1, beat: 2),
          ],
        ),
    ],
    ...hand.joy([block, gavel(116)], 88, 80),
    for (final y in const [128, 150])
      hand.pose(eyes: PoseEyes.down, props: [block, gavel(y)]),
  ];
}
