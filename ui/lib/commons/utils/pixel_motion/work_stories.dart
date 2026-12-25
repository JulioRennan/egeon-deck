import 'dart:math';

import 'pixel_canvas.dart';
import 'pixel_pose.dart';
import 'pixel_props.dart';
import 'pixel_sprite.dart';
import 'stories_art.dart';
import 'stories_critters.dart';
import 'stories_craft.dart';
import 'stories_lore.dart';
import 'stories_magic.dart';
import 'stories_stage.dart';
import 'stories_trail.dart';
import 'stories_workshop.dart';
import 'story_hand.dart';

/// O trabalho contado em cena, com começo, meio e fim, e a pose que o resume
/// parado.
///
/// Um quadro diferente custa 64 KB na placa de vídeo, e a folha tem de caber
/// numa textura de 8192: até 64 por história. Repetir pose é de graça.
({List<PixelPose> poses, int still}) storyOf(SpriteRig rig) {
  // Sem ferramenta marcada só os bichinhos têm história.
  if (rig.tool == null && !_handless.contains(rig.craft)) {
    return (poses: _hop(), still: 2);
  }
  final hand = StoryHand(rig);
  return switch (rig.craft) {
    Craft.strike => (poses: _forge(hand), still: 2),
    Craft.carve => (poses: _quarry(hand), still: 2),
    Craft.wand => (poses: _summon(hand), still: 34),
    Craft.brew => (poses: _potion(hand), still: 2),
    Craft.orb => (poses: _vision(hand), still: 20),
    Craft.wrench => (poses: plumb(hand), still: 2),
    Craft.spin => (poses: tinker(hand), still: 12),
    Craft.hologram => (poses: debug(hand), still: 10),
    Craft.clock => (poses: windClock(hand), still: 2),
    Craft.photo => (poses: shoot(hand), still: 5),
    Craft.paint => (poses: paint(hand), still: 28),
    Craft.write => (poses: write(hand), still: 4),
    Craft.knit => (poses: knit(hand), still: 4),
    Craft.baton => (poses: conduct(hand), still: 12),
    Craft.strum => (poses: strum(hand), still: 20),
    Craft.juggle => (poses: juggle(hand), still: 6),
    Craft.chart => (poses: chartStars(hand), still: 30),
    Craft.map => (poses: followMap(hand), still: 12),
    Craft.review => (poses: review(hand), still: 8),
    Craft.read => (poses: readTale(hand), still: 20),
    Craft.inspect => (poses: track(hand), still: 4),
    Craft.patrol => (poses: patrol(hand), still: 14),
    Craft.weigh => (poses: judge(hand), still: 4),
    Craft.gulp => (poses: gulp(hand), still: 2),
    Craft.castle => (poses: buildCastle(hand), still: 36),
    Craft.swim => (poses: swim(hand), still: 4),
    Craft.roll => (poses: rollBall(hand), still: 6),
    Craft.sprout => (poses: sproutOut(hand), still: 32),
    Craft.flame => (poses: lightCandle(hand), still: 58),
    Craft.haunt => (poses: haunt(hand), still: 26),
    Craft.rain => (poses: rainFlower(hand), still: 46),
    Craft.hat => (poses: hatTrick(hand), still: 76),
    Craft.starfall => (poses: catchStars(hand), still: 53),
    Craft.grow => (poses: growTree(hand), still: 64),
    Craft.storm => (poses: brewStorm(hand), still: 22),
    Craft.frost => (poses: freezeRose(hand), still: 36),
    Craft.portal => (poses: openPortal(hand), still: 28),
    Craft.nest => (poses: hatch(hand), still: 57),
    Craft.sculpt => (poses: sculptCat(hand), still: 61),
    Craft.whittle => (poses: whittle(hand), still: 74),
    Craft.choir => (poses: conductBirds(hand), still: 18),
    Craft.metronome => (poses: tameMetronome(hand), still: 4),
    Craft.tint => (poses: tintBird(hand), still: 47),
    Craft.mural => (poses: paintMural(hand), still: 87),
    Craft.mix => (poses: mixGold(hand), still: 80),
    Craft.campfire => (poses: campfireSong(hand), still: 37),
    Craft.chase => (poses: chase(hand), still: 53),
    Craft.quench => (poses: quench(hand), still: 27),
    Craft.robot => (poses: buildRobot(hand), still: 51),
    Craft.snail => (poses: meetSnail(hand), still: 17),
    Craft.voyage => (poses: voyage(hand), still: 25),
    Craft.wheel => (poses: fixWheel(hand), still: 51),
    Craft.launch => (poses: launch(hand), still: 13),
    Craft.fireflies => (poses: fireflies(hand), still: 33),
    Craft.bloom => (poses: bloom(hand), still: 85),
    Craft.stack => (poses: tidyStack(hand), still: 6),
    Craft.conjure => (poses: _hop(), still: 2),
  };
}

const _handless = {
  Craft.gulp,
  Craft.castle,
  Craft.swim,
  Craft.roll,
  Craft.sprout,
  Craft.flame,
  Craft.haunt,
  Craft.rain,
};

/// Quica com luzes em volta.
List<PixelPose> _hop() => [
  for (var i = 0; i < 16; i++)
    PixelPose(
      lift: const [0, 4, 8, 10, 8, 4, 0, 0][i % 8],
      squash: const [6, -2, -4, 0, 0, 0, 6, 10][i % 8],
      lean: pixelSnap((i < 8 ? 3 : -3) * sin(i * pi / 4)),
      eyes: i % 8 == 7 ? PoseEyes.closed : PoseEyes.open,
      orbit: i % 8,
    ),
];

/// Bate, ergue a lâmina para conferir, não gosta, volta a bater até ela brilhar.
List<PixelPose> _forge(StoryHand hand) {
  List<PixelProp> bench(int beaten, int heat) => [
    hand.prop(PropKind.anvil, 84, 104),
    hand.prop(PropKind.blade, 84, 104, size: beaten, beat: heat),
  ];
  final anvil = hand.prop(PropKind.anvil, 84, 104);
  PixelPose hold(
    int y,
    int beaten,
    int heat, {
    PoseEyes eyes = PoseEyes.left,
    int lean = 0,
    int squash = 0,
    PoseGlyph? glyph,
    int glint = 0,
  }) => hand.pose(
    tip: (106, 92),
    eyes: eyes,
    lean: lean,
    squash: squash,
    glyph: glyph,
    props: [
      anvil,
      hand.prop(PropKind.heldBlade, 24, y, size: beaten, beat: heat),
      if (glint > 0) hand.prop(PropKind.glint, 26, y - 30, size: glint),
    ],
  );
  List<PixelPose> hits(int from, List<int> heats) => [
    for (final (i, heat) in heats.indexed)
      ...hand.hit(
        84,
        88,
        before: bench(from + i, heat),
        after: bench(from + i + 1, max(1, heat - 1)),
      ),
  ];
  return [
    ...hits(0, const [3, 3, 2]),
    hold(116, 3, 1, eyes: PoseEyes.down),
    hold(98, 3, 1),
    hold(90, 3, 1, lean: -4),
    hold(90, 3, 1, lean: -4),
    hold(90, 3, 1, lean: -4, glyph: PoseGlyph.dot1),
    hold(90, 3, 1, lean: -4, glyph: PoseGlyph.dot2),
    hold(90, 3, 1, lean: -4, glyph: PoseGlyph.dot3),
    // Não: ainda falta.
    hold(90, 3, 1, lean: 2, eyes: PoseEyes.closed),
    hold(90, 3, 1, lean: -2, eyes: PoseEyes.closed),
    hold(90, 3, 1, lean: 2, eyes: PoseEyes.closed),
    hold(116, 3, 1, eyes: PoseEyes.down),
    ...hits(3, const [3, 3, 2]),
    hold(116, 6, 0, eyes: PoseEyes.down),
    hold(98, 6, 0),
    for (final glint in const [4, 8, 12, 8, 4, 0])
      hold(90, 6, 0, eyes: PoseEyes.happy, lean: -2, squash: -2, glint: glint),
    hold(116, 6, 0, eyes: PoseEyes.down),
  ];
}

/// Abre a pedra, sopra o pó, olha de perto e acha a gema.
List<PixelPose> _quarry(StoryHand hand) {
  List<PixelProp> block(int cut, [List<PixelProp> more = const []]) => [
    hand.prop(PropKind.stone, 84, 94, size: cut),
    ...more,
  ];
  List<PixelPose> hits(int from) => [
    for (var i = 0; i < 3; i++)
      ...hand.hit(
        84,
        88,
        before: block(from + i),
        after: block(from + i + 1),
        chips: 1,
      ),
  ];
  PixelPose look(
    int cut, {
    PoseEyes eyes = PoseEyes.down,
    int lean = 4,
    int squash = 6,
    PoseGlyph? glyph,
    List<PixelProp> more = const [],
  }) => hand.pose(
    tip: (114, 74),
    turn: hand.upright,
    eyes: eyes,
    lean: lean,
    squash: squash,
    glyph: glyph,
    props: block(cut, more),
  );
  return [
    ...hits(0),
    look(3, lean: 2, squash: 2),
    for (var age = 0; age < 6; age++)
      look(
        3,
        eyes: PoseEyes.closed,
        more: [hand.prop(PropKind.smoke, 88, 100, size: 14, beat: age)],
      ),
    look(3, glyph: PoseGlyph.dot1),
    look(3, glyph: PoseGlyph.dot2),
    look(3, glyph: PoseGlyph.dot3),
    ...hits(3),
    for (final glint in const [4, 8, 12, 8, 4])
      look(
        6,
        eyes: PoseEyes.happy,
        lean: 2,
        squash: -2,
        more: [hand.prop(PropKind.glint, 90, 104, size: glint)],
      ),
    // A fumaça troca o bloco pelo próximo.
    for (var age = 0; age < 5; age++)
      look(
        age < 2 ? 6 : 0,
        lean: 0,
        squash: 0,
        more: [hand.prop(PropKind.smoke, 84, 110, size: 28, beat: age)],
      ),
  ];
}

/// Junta força, desenha no ar, abre o círculo, lança; na fumaça, o familiar.
List<PixelPose> _summon(StoryHand hand) {
  final (homeX, homeY) = hand.rig.tool!;
  final home = (hand.x(homeX), homeY);
  PixelProp circle(int r, int beat) =>
      hand.prop(PropKind.circle, 64, 62, size: r, beat: beat);
  PixelProp familiar(int x, int y, int beat) =>
      hand.prop(PropKind.familiar, x, y, beat: beat);
  // O familiar nasce do lado livre.
  const fx = 22, fy = 98;
  return [
    for (final glow in const [0.0, 0.15, 0.3, 0.45, 0.6])
      hand.pose(
        tip: (home.$1, home.$2 + 6),
        glow: glow,
        squash: 2 + (glow * 8).round(),
        eyes: PoseEyes.closed,
      ),
    // Duas voltas largas, com o rastro de luz atrás da ponta.
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: _orbit(i, home),
        turn: 18 * sin(i * pi / 3),
        glow: 0.6,
        lean: pixelSnap(4 * cos(i * pi / 3)),
        eyes: i % 6 < 3 ? PoseEyes.right : PoseEyes.up,
        props: [
          for (var back = min(i, 4); back > 0; back--)
            hand.prop(
              PropKind.spark,
              _orbit(i - back, home).$1,
              _orbit(i - back, home).$2,
              size: 4 - back,
            ),
          if (i > 5) circle((i - 5) * 9, i),
        ],
      ),
    // Ergue: o círculo está inteiro.
    for (var i = 0; i < 4; i++)
      hand.pose(
        tip: (home.$1, home.$2 - 26),
        turn: -6,
        glow: 0.8,
        lift: 4,
        squash: -4,
        eyes: PoseEyes.up,
        sparks: i,
        props: [circle(56, 12 + i)],
      ),
    // Lança: a luz sai da ponta e voa para o outro lado.
    for (var i = 0; i < 5; i++)
      hand.pose(
        tip: (home.$1 - 14, home.$2 - 6),
        turn: -34,
        squash: i == 0 ? 8 : 4,
        lean: -4,
        eyes: PoseEyes.left,
        props: [
          circle(56, 16 + i),
          hand.prop(
            PropKind.spark,
            home.$1 - 14 + (fx - home.$1 + 14) * i ~/ 4,
            home.$2 -
                6 +
                (fy - home.$2 + 6) * i ~/ 4 -
                (18 * sin(i * pi / 4)).round(),
            size: 4 + i * 2,
          ),
        ],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: (home.$1, home.$2),
        squash: age < 2 ? 6 : 0,
        lean: age < 2 ? 4 : 0,
        eyes: age < 2 ? PoseEyes.closed : PoseEyes.left,
        props: [
          if (age < 5) circle(56 - age * 10, 21 + age),
          if (age > 1) familiar(fx, fy, age),
          hand.prop(PropKind.smoke, fx, fy, size: 30, beat: age),
        ],
      ),
    // Ele dança; o dono gosta.
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: (home.$1, home.$2 - (i % 4 < 2 ? 0 : 4)),
        lean: i % 4 < 2 ? -2 : 2,
        eyes: i < 4 ? PoseEyes.left : PoseEyes.happy,
        props: [
          familiar(
            fx + (i % 4 < 2 ? 0 : 4),
            fy - const [0, 6, 8, 4][i % 4],
            i % 6,
          ),
        ],
      ),
    for (var age = 0; age < 6; age++)
      hand.pose(
        tip: home,
        eyes: age < 3 ? PoseEyes.left : PoseEyes.open,
        props: [
          if (age < 1) familiar(fx, fy, 0),
          hand.prop(PropKind.smoke, fx, fy, size: 26, beat: age),
        ],
      ),
  ];
}

(int, int) _orbit(int i, (int, int) home) {
  final a = i * pi / 3;
  return (
    home.$1 + 4 + pixelSnap(10 * cos(a)),
    home.$2 - 18 + pixelSnap(16 * sin(a)),
  );
}

/// Mistura, prova, faz careta, acerta com o frasco, mistura de novo e aprova.
List<PixelPose> _potion(StoryHand hand) {
  const cx = 38, rim = 92;
  final eyes = hand.rig.eyes;
  final mouth = (
    hand.x((eyes.first.$1 + eyes.last.$3) ~/ 2),
    eyes.first.$4 + 12,
  );
  PixelProp pot(int recipe, int beat) =>
      hand.prop(PropKind.cauldron, cx, rim, size: recipe, beat: beat % 8);
  List<PixelPose> stir(int recipe) => [
    for (var i = 0; i < 16; i++)
      hand.pose(
        lean: pixelSnap(3 * cos(i * pi / 4)),
        squash: 2,
        eyes: PoseEyes.down,
        props: [
          pot(recipe, i),
          hand.prop(
            PropKind.stirrer,
            cx + pixelSnap(13 * cos(i * pi / 4)),
            rim + pixelSnap(3 * sin(i * pi / 4)),
          ),
        ],
      ),
  ];
  List<PixelPose> taste(int recipe) => [
    for (final (i, (x, y)) in [
      (cx + 6, rim - 12),
      ((cx + mouth.$1) ~/ 2, (rim + mouth.$2) ~/ 2),
      (mouth.$1 - 4, mouth.$2 + 4),
      mouth,
      mouth,
    ].indexed)
      hand.pose(
        eyes: i < 2 ? PoseEyes.down : PoseEyes.closed,
        squash: i > 2 ? 4 : 0,
        props: [
          pot(recipe, i),
          hand.prop(PropKind.ladle, x, y, size: i == 4 ? -1 : recipe),
        ],
      ),
  ];
  return [
    ...stir(0),
    ...taste(0),
    // Credo.
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.crossed,
        lean: swing(i) ? 4 : -4,
        squash: i < 2 ? 8 : 0,
        props: [
          pot(0, 5 + i),
          hand.prop(PropKind.smoke, mouth.$1, mouth.$2 + 4, size: 12, beat: i),
        ],
      ),
    // Falta um pouco disto.
    for (var i = 0; i < 7; i++)
      hand.pose(
        tip: const [
          (72, 82),
          (60, 80),
          (52, 80),
          (52, 80),
          (52, 80),
          (60, 80),
          (72, 82),
        ][i],
        turn: const [-30.0, -60.0, -84.0, -84.0, -84.0, -60.0, -30.0][i],
        eyes: PoseEyes.down,
        props: [
          pot(i < 4 ? 0 : 1, 11 + i),
          if (i > 1 && i < 5)
            hand.prop(PropKind.drops, 46, 76, size: 1, beat: i),
          if (i > 3)
            hand.prop(PropKind.smoke, cx, rim - 8, size: 18, beat: i - 2),
        ],
      ),
    ...stir(1),
    ...taste(1),
    for (var i = 0; i < 6; i++)
      hand.pose(
        eyes: PoseEyes.happy,
        lift: const [0, 6, 8, 4, 0, 0][i],
        squash: const [6, -4, -4, 0, 6, 0][i],
        sparks: i < 4 ? i : 0,
        sparksFromTool: false,
        props: [pot(1, 5 + i)],
      ),
    // Serve, e começa outra.
    for (var age = 0; age < 6; age++)
      hand.pose(
        eyes: PoseEyes.down,
        props: [
          pot(age < 2 ? 1 : 0, 11 + age),
          hand.prop(PropKind.smoke, cx, rim - 6, size: 26, beat: age),
        ],
      ),
  ];
}

/// Maneja a esfera, a noite se abre atrás, o olho vê, e tudo volta para dentro.
List<PixelPose> _vision(StoryHand hand) {
  final rig = hand.rig;
  final (orbX, orbY) = rig.tool!;
  final orb = (hand.x(orbX), orbY);
  // Na venda de quem não tem olhos; nos outros, na testa.
  final eyes = rig.eyes;
  final eyeX = eyes.isEmpty
      ? hand.x(60)
      : hand.x((eyes.first.$1 + eyes.last.$3) ~/ 2);
  final eyeY = eyes.isEmpty ? 47 : eyes.first.$2 - 12;
  PixelProp eye(int open, [int look = 0]) =>
      hand.prop(PropKind.eye, eyeX, eyeY, size: open, beat: look);
  PixelProp night(int r, int beat) => hand.prop(
    PropKind.night,
    orb.$1 + (64 - orb.$1) * r ~/ 62,
    orb.$2 + (64 - orb.$2) * r ~/ 62,
    size: r,
    beat: beat,
  );
  return [
    // As mãos embalam a esfera, e ela acende.
    for (var i = 0; i < 12; i++)
      hand.pose(
        tip: (
          orb.$1 + pixelSnap(6 * sin(i * pi / 4)),
          orb.$2 - 4 + pixelSnap(4 * cos(i * pi / 2)),
        ),
        glow: i / 24,
        lean: pixelSnap(3 * sin(i * pi / 4)),
        eyes: PoseEyes.down,
        orbit: i % 8,
      ),
    for (var i = 0; i < 5; i++)
      hand.pose(
        tip: (orb.$1, orb.$2 - 6),
        glow: 0.6,
        squash: -2,
        eyes: PoseEyes.closed,
        props: [
          night(const [18, 34, 50, 60, 62][i], 0),
          if (i > 2) eye(i - 3),
        ],
      ),
    // A visão: o olho procura, para, e se arregala.
    for (var i = 0; i < 16; i++)
      hand.pose(
        tip: (orb.$1, orb.$2 - 6 - (i % 4 < 2 ? 0 : 2)),
        glow: i % 4 < 2 ? 0.6 : 0.45,
        lift: i % 4 < 2 ? 0 : 2,
        eyes: PoseEyes.closed,
        props: [
          night(62, i % 12),
          eye(
            i < 11 ? 2 : 3,
            const [0, -6, -6, -6, 0, 6, 6, 6, 0, 0, 0][min(i, 10)],
          ),
        ],
      ),
    for (var i = 0; i < 5; i++)
      hand.pose(
        tip: orb,
        glow: 0.7 - i * 0.1,
        squash: i * 2,
        eyes: PoseEyes.closed,
        sparks: i > 2 ? i - 2 : 0,
        props: [
          night(const [58, 48, 36, 24, 12][i], 11),
          if (i < 2) eye(1 - i),
        ],
      ),
    // Solta o ar.
    for (var i = 0; i < 4; i++)
      hand.pose(
        tip: orb,
        squash: const [10, 6, 2, 0][i],
        eyes: i < 2 ? PoseEyes.closed : PoseEyes.open,
      ),
  ];
}
