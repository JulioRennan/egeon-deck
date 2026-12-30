import 'dart:math';

import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_sprite.dart';
import 'pixel_things.dart';

/// As histórias são escritas para quem segura com a mão da direita da tela; o
/// canhoto recebe as posições espelhadas. O desenho do objeto não vira: os
/// ofícios de [mirrored] foram conferidos; outro precisa de ajuste antes.
class StoryHand {
  static const mirrored = {Craft.wand, Craft.carve};

  StoryHand(this.rig) : flip = (rig.tool?.$1 ?? 64) < 56;

  final SpriteRig rig;
  final bool flip;

  int x(int v) => flip ? PixelSprite.size - v : v;

  PixelProp prop(PropKind kind, int px, int py, {int size = 0, int beat = 0}) =>
      (kind: kind, x: x(px), y: py, size: size, beat: beat);

  /// O deslocamento que leva a ponta da ferramenta, girada, a (tx, ty).
  (int, int) reach(int tx, int ty, double turn) {
    final (gx, gy) = rig.grip!;
    final a = (flip ? -turn : turn) * pi / 180;
    final px = rig.tool!.$1 - gx, py = rig.tool!.$2 - gy;
    return (
      pixelSnap(x(tx) - gx - (px * cos(a) - py * sin(a))),
      pixelSnap(ty - gy - (px * sin(a) + py * cos(a))),
    );
  }

  PixelPose pose({
    (int, int)? tip,
    double turn = 0,
    double glow = 0,
    int lift = 0,
    int squash = 0,
    int lean = 0,
    PoseEyes eyes = PoseEyes.open,
    int? orbit,
    PoseGlyph? glyph,
    int sparks = 0,
    bool sparksFromTool = true,
    List<PixelProp> props = const [],
  }) => PixelPose(
    // Inteiro: o ruído de um seno faria de dois quadros iguais dois desenhos.
    toolTurn: (flip ? -turn : turn).roundToDouble(),
    toolShift: tip == null || rig.shapes.isEmpty
        ? (0, 0)
        : reach(tip.$1, tip.$2, turn),
    toolGlow: glow,
    lift: lift,
    squash: squash,
    lean: flip ? -lean : lean,
    eyes: switch (eyes) {
      PoseEyes.left when flip => PoseEyes.right,
      PoseEyes.right when flip => PoseEyes.left,
      _ => eyes,
    },
    orbit: orbit,
    glyph: glyph,
    glyphAt: (flip ? 6 : 92, 6),
    sparks: sparks,
    sparksFromTool: sparksFromTool,
    props: props,
  );

  /// O giro que põe a ferramenta de pé, com a ponta bem acima da mão.
  double get upright {
    final (gx, gy) = rig.grip!;
    final dx = (rig.tool!.$1 - gx) * (flip ? -1 : 1);
    return -atan2(dx, gy - rig.tool!.$2) * 180 / pi;
  }

  /// Um golpe de cima para baixo em (tx, ty), em seis quadros.
  List<PixelPose> hit(
    int tx,
    int ty, {
    required List<PixelProp> before,
    required List<PixelProp> after,
    int chips = 0,
  }) => [
    pose(tip: (108, 70), turn: -30, eyes: PoseEyes.down, props: before),
    pose(tip: (114, 54), turn: -4, squash: -4, lean: 2, props: before),
    pose(tip: (116, 50), turn: 8, squash: -6, lean: 4, props: before),
    pose(
      tip: (tx, ty),
      turn: -95,
      squash: 8,
      lean: -4,
      eyes: PoseEyes.closed,
      props: [
        ...after,
        prop(PropKind.chips, tx, ty + 8, size: chips, beat: 1),
      ],
    ),
    pose(
      tip: (tx, ty),
      turn: -92,
      squash: 4,
      lean: -2,
      eyes: PoseEyes.down,
      props: [
        ...after,
        prop(PropKind.chips, tx, ty + 8, size: chips, beat: 2),
      ],
    ),
    pose(
      tip: (tx + 8, ty - 8),
      turn: -70,
      eyes: PoseEyes.down,
      props: [
        ...after,
        prop(PropKind.chips, tx, ty + 8, size: chips, beat: 3),
      ],
    ),
  ];

  /// A ponta da ferramenta parada, do lado de quem segura à direita.
  (int, int) get home => (x(rig.tool!.$1), rig.tool!.$2);

  (int, int) off(int dx, int dy) => (home.$1 + dx, home.$2 + dy);

  PixelProp thing(Thing thing, int px, int py, {int cell = 2}) =>
      prop(PropKind.thing, px, py, size: thing.index, beat: cell);

  /// Olha para a obra e pensa.
  List<PixelPose> think(
    List<PixelProp> props, {
    (int, int)? tip,
    double turn = 0,
    PoseEyes eyes = PoseEyes.left,
  }) => [
    for (final glyph in const [PoseGlyph.dot1, PoseGlyph.dot2, PoseGlyph.dot3])
      for (var hold = 0; hold < 2; hold++)
        pose(
          tip: tip,
          turn: turn,
          lean: -2,
          eyes: eyes,
          glyph: glyph,
          props: props,
        ),
  ];

  /// Não, não é isso.
  List<PixelPose> shake(
    List<PixelProp> props, {
    (int, int)? tip,
    double turn = 0,
  }) => [
    for (final lean in const [4, 4, 4, 0, -4, -4, -4, 0, 4, 4, 4, 0])
      pose(
        tip: tip,
        turn: turn,
        lean: lean,
        eyes: PoseEyes.closed,
        props: props,
      ),
  ];

  /// Deu certo: pula, com um brilho em (gx, gy).
  List<PixelPose> joy(
    List<PixelProp> props,
    int gx,
    int gy, {
    (int, int)? tip,
    double turn = 0,
  }) => [
    for (var i = 0; i < 8; i++)
      pose(
        tip: tip,
        turn: turn,
        lift: const [0, 4, 6, 2, 0, 0, 0, 0][i],
        squash: const [6, -4, -4, 0, 4, 0, 0, 0][i],
        eyes: PoseEyes.happy,
        props: [
          ...props,
          if (i < 6)
            prop(PropKind.glint, gx, gy, size: const [4, 8, 12, 12, 8, 4][i]),
        ],
      ),
  ];

  /// A fumaça troca [before] por [after].
  List<PixelPose> puff(
    int px,
    int py,
    int size, {
    List<PixelProp> before = const [],
    List<PixelProp> after = const [],
    (int, int)? tip,
    PoseEyes eyes = PoseEyes.down,
  }) => [
    for (var age = 0; age < 6; age++)
      pose(
        tip: tip,
        eyes: eyes,
        props: [
          ...age < 2 ? before : after,
          prop(PropKind.smoke, px, py, size: size, beat: age),
        ],
      ),
  ];
}

/// O lado do vaivém no passo [i]: 0,3 s em cada um. Trocando a cada passo, a
/// cabeça e a mão tremiam em vez de balançar.
bool swing(int i) => i % 6 < 3;

/// Segura cada pose por [steps] passos.
List<PixelPose> held(List<PixelPose> poses, [int steps = 2]) => [
  for (final pose in poses)
    for (var i = 0; i < steps; i++) pose,
];

(int, int) mixPoint((int, int) a, (int, int) b, double t) =>
    (a.$1 + ((b.$1 - a.$1) * t).round(), a.$2 + ((b.$2 - a.$2) * t).round());
