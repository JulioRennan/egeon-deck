import 'dart:math';
import 'dart:typed_data';

import '../../widgets/eg/status.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_sprite.dart';
import 'work_stories.dart';

/// A animação de um estado: a sequência de poses, sem desenho nenhum.
class PixelClip {
  const PixelClip(
    this.poses, {
    this.step = const Duration(milliseconds: 100),
    this.loops = true,
    this.restFrom,
    this.still = 0,
  });

  final List<PixelPose> poses;

  /// Quanto dura cada pose. Pixel art se anima a uns 10 quadros por segundo.
  final Duration step;

  /// `false`: toca uma vez e fica na última pose, ou repetindo de [restFrom]
  /// em diante.
  final bool loops;

  /// Onde começa o descanso de quem toca uma vez: congelado no fim, parecia
  /// travado.
  final int? restFrom;

  /// A pose que representa o estado com o movimento reduzido.
  final int still;

  int get last => poses.length - 1;

  bool endedAt(Duration elapsed) =>
      !loops && _raw(elapsed) >= (restFrom ?? last);

  int indexAt(Duration elapsed) {
    final i = _raw(elapsed);
    if (loops) return i % poses.length;
    final rest = restFrom;
    if (rest == null || i < rest) return i.clamp(0, last);
    return rest + (i - rest) % (poses.length - rest);
  }

  int _raw(Duration elapsed) => elapsed.inMicroseconds ~/ step.inMicroseconds;
}

/// Um clipe desenhado: as poses diferentes, e qual delas vai em cada passo.
class BakedPixels {
  const BakedPixels(this.frames, this.frameOf);

  final List<Uint8List> frames;
  final List<int> frameOf;
}

BakedPixels bakeClip(PixelSprite sprite, PixelClip clip, int tint) {
  final frames = <Uint8List>[];
  final seen = <Object, int>{};
  final frameOf = [
    for (final pose in clip.poses)
      seen.putIfAbsent(pose.key, () {
        frames.add(renderPose(sprite, pose, tint));
        return frames.length - 1;
      }),
  ];
  return BakedPixels(frames, frameOf);
}

/// Uma animação por estado. Só "precisa de você" vem até a tela: é a única que
/// chama. As que contam uma passagem (terminou, falhou, encerrado) tocam uma
/// vez; as duas primeiras seguem respirando, e só o encerrado para.
PixelClip clipOf(Status status, SpriteRig rig) =>
    status == Status.running ? _working(rig) : _clips[status]!;

/// Trabalhar é uma história do ofício.
PixelClip _working(SpriteRig rig) {
  final (:poses, :still) = storyOf(rig);
  return PixelClip(poses, still: still);
}

final _clips = {
  Status.attention: PixelClip(
    _calling(),
    step: const Duration(milliseconds: 160),
    still: 13,
  ),
  Status.success: _thenRests(_celebrating(), _breathing(), still: 14),
  Status.background: PixelClip(
    _phasing(),
    step: const Duration(milliseconds: 150),
    still: 8,
  ),
  Status.waiting: PixelClip(
    _lookingAround(),
    step: const Duration(milliseconds: 200),
    still: 4,
  ),
  Status.retrying: PixelClip(
    _tryingAgain(),
    step: const Duration(milliseconds: 120),
    still: 22,
  ),
  Status.danger: _thenRests(_breaking(), _aching(), still: 12),
  Status.ready: PixelClip(_breathing(), step: breathStep),
  Status.idle: PixelClip(_sleeping(), step: breathStep, still: 4),
  Status.dead: PixelClip(_vanishing(), loops: false, still: 15),
};

/// O passo de tudo o que fica parado na tela. Um só: fora da mesma batida, a
/// janela repintava o dobro.
const breathStep = Duration(milliseconds: 200);

/// Toca [poses] uma vez, a 100 ms, e segue em [rest] no passo da respiração.
PixelClip _thenRests(
  List<PixelPose> poses,
  List<PixelPose> rest, {
  required int still,
}) {
  final once = [...poses, if (poses.length.isOdd) poses.last];
  return PixelClip(
    [
      ...once,
      for (final pose in rest) ...[pose, pose],
    ],
    loops: false,
    restFrom: once.length,
    still: still,
  );
}

/// Uma respiração, em altura: solta, enche e solta. Menos que isto some no
/// retrato de 36 px.
const _breath = [10, 9, 7, 4, 1, -2, -4, -4, -4, -3, -1, 2, 5, 7, 9, 10];

/// Chega perto, bate duas vezes na tela, espera olhando e recua, sem pressa. O
/// "!" fica parado e os olhos, abertos: nada aqui pisca.
List<PixelPose> _calling() {
  PixelPose at(double zoom, {double turn = 0, int up = 0}) => PixelPose(
    zoom: zoom,
    toolTurn: turn,
    toolShift: (0, -up),
    glyph: PoseGlyph.bang,
    glyphAt: (108, 8),
  );
  final knock = [
    at(1.14, turn: -14, up: 6),
    at(1.14, turn: -14, up: 6),
    at(1.22, turn: 8, up: 2),
    at(1.18, turn: 2, up: 2),
  ];
  return [
    for (var i = 0; i < 8; i++) at(1),
    at(1.04),
    at(1.08, up: 2),
    at(1.12, turn: -6, up: 4),
    ...knock,
    ...knock,
    for (var i = 0; i < 8; i++) at(1.14),
    at(1.1),
    at(1.06),
    at(1.02),
  ];
}

/// Pula com confete e olhos de contente, e volta ao retrato de sempre.
List<PixelPose> _celebrating() => [
  const PixelPose(squash: 10),
  const PixelPose(lift: 10, squash: -6, eyes: PoseEyes.happy),
  for (final (i, lift) in const [14, 12, 6].indexed)
    PixelPose(
      lift: lift,
      eyes: PoseEyes.happy,
      sparks: i + 1,
      sparksFromTool: false,
    ),
  const PixelPose(squash: 8, eyes: PoseEyes.happy),
  const PixelPose(lift: 6, eyes: PoseEyes.happy),
  for (final i in const [1, 2, 3])
    PixelPose(
      lift: i == 1 ? 8 : 0,
      squash: i == 2 ? 6 : 0,
      eyes: PoseEyes.happy,
      sparks: i,
      sparksFromTool: false,
    ),
  for (var i = 0; i < 8; i++) const PixelPose(eyes: PoseEyes.happy),
  const PixelPose(),
];

/// Flutua, e uma faixa translúcida o atravessa: está aqui e em outro lugar.
List<PixelPose> _phasing() => [
  for (var i = 0; i < 16; i++)
    PixelPose(
      lift: const [0, 2, 4, 4, 4, 2, 0, 0][i % 8],
      wave: -0.3 + i * 0.1,
      eyes: PoseEyes.closed,
    ),
];

/// Olha para um lado e para o outro, com as reticências contando.
List<PixelPose> _lookingAround() => [
  for (final (eyes, lean) in const [(PoseEyes.left, -4), (PoseEyes.right, 4)])
    for (final glyph in const [
      null,
      PoseGlyph.dot1,
      PoseGlyph.dot2,
      PoseGlyph.dot3,
      PoseGlyph.dot3,
    ])
      PixelPose(eyes: eyes, lean: lean, glyph: glyph, glyphAt: (90, 8)),
];

/// Faz força, dá errado numa fumaça, fica tonto, sacode a cabeça; as setas dão
/// uma volta por trás, os olhos vão junto, e ele toma fôlego para outra.
List<PixelPose> _tryingAgain() {
  PixelProp prop(PropKind kind, int y, int size, [int beat = 0]) =>
      (kind: kind, x: 64, y: y, size: size, beat: beat);
  return [
    for (var i = 0; i < 7; i++)
      PixelPose(
        squash: 2 + i,
        lean: i.isEven ? -2 : 2,
        eyes: PoseEyes.closed,
        props: [prop(PropKind.spark, 104, 2 + i)],
      ),
    for (var age = 0; age < 6; age++)
      PixelPose(
        squash: const [10, 6, 0, 0, 0, 0][age],
        lean: const [0, 0, -4, -2, 4, 2][age],
        eyes: PoseEyes.crossed,
        props: [prop(PropKind.smoke, 110, 18, age)],
      ),
    for (final lean in const [-4, 4, -4, 4])
      PixelPose(lean: lean, eyes: PoseEyes.closed),
    for (var i = 0; i < 14; i++)
      PixelPose(
        eyes: const [
          PoseEyes.left,
          PoseEyes.up,
          PoseEyes.right,
          PoseEyes.open,
        ][min(3, i ~/ 4)],
        props: [
          prop(
            PropKind.again,
            64,
            const [44, 52, 56][min(2, i)],
            (360 * _ease(i / 13)).round() + 200,
          ),
        ],
      ),
    const PixelPose(squash: 8, eyes: PoseEyes.closed),
    const PixelPose(squash: -4, lift: 4),
    const PixelPose(squash: 4),
    for (var i = 0; i < 4; i++) const PixelPose(),
  ];
}

double _ease(double t) => t * t * (3 - 2 * t);

/// Sai do lugar em fatias e fica caído, na cor da falha.
List<PixelPose> _breaking() => [
  for (var i = 1; i <= 8; i++)
    PixelPose(
      glitch: i.isOdd ? i : 0,
      tint: i.isOdd ? 0.55 : 0.15,
      eyes: PoseEyes.crossed,
    ),
  for (final squash in const [4, 10, 14, 10, 12])
    PixelPose(
      squash: squash,
      lean: -4,
      tint: 0.25,
      gray: 0.5,
      eyes: PoseEyes.crossed,
    ),
];

/// De pé e acordado: respira, pisca e às vezes olha para o lado.
List<PixelPose> _breathing() => [
  for (var i = 0; i < 48; i++)
    PixelPose(
      squash: _breath[i % 16],
      eyes: switch (i) {
        6 || 25 || 45 => PoseEyes.closed,
        >= 18 && < 24 => PoseEyes.left,
        >= 34 && < 40 => PoseEyes.right,
        _ => PoseEyes.open,
      },
    ),
];

/// Caído depois da falha, ainda respira.
List<PixelPose> _aching() => [
  for (final breath in _breath)
    PixelPose(
      squash: 9 + breath ~/ 2,
      lean: -4,
      tint: 0.25,
      gray: 0.5,
      eyes: PoseEyes.crossed,
    ),
];

/// Dorme: o "z" sobe enquanto ele respira devagar.
List<PixelPose> _sleeping() => [
  for (var i = 0; i < 16; i++)
    PixelPose(
      squash: 2 + _breath[i],
      eyes: PoseEyes.closed,
      gray: 0.25,
      glyph: i % 8 == 7 ? null : PoseGlyph.zed,
      // Dentro do disco: no retrato redondo o canto é cortado.
      glyphAt: (
        84 + const [0, 2, 4, 4, 2, 2, 4, 0][i % 8],
        36 - const [0, 2, 6, 8, 12, 14, 18, 20][i % 8],
      ),
    ),
];

/// Vira pó de cima para baixo e deixa a sombra.
List<PixelPose> _vanishing() => [
  for (var i = 0; i < 12; i++)
    PixelPose(gray: i / 11, dissolve: i / 11, eyes: PoseEyes.closed),
  for (final alpha in const [0.1, 0.2, 0.3, 0.4])
    PixelPose(gray: 1, alpha: alpha, eyes: PoseEyes.closed),
];
