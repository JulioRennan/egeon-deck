import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Levanta as pontas das asas; [up] em pontos da grade.
DuoBend wings(num up, {int left = 26, int right = 66}) => (x, y) {
  final out = x < left
      ? (left - x) / 18
      : x > right
      ? (x - right) / 18
      : 0;
  return (0, -up * out);
};

double _pulse(num i, num a, num b) =>
    i <= a || i >= b ? 0 : sin(span(i, a, b) * pi);

/// A mania de cada bicho: às vezes, no meio do que estiver fazendo.
final duoQuirks = <String, DuoQuirk>{
  'dragao': DuoQuirk(
    'espirro-de-fogo',
    'Espirro de fogo',
    'O nariz coça, ele segura, não dá: tosta o que estiver no balcão.',
    (k, i) => DuoMood(
      eyes: i < 10
          ? DuoEyes.half
          : i < 41
          ? DuoEyes.tight
          : i < 54
          ? DuoEyes.wide
          : DuoEyes.open,
      mouth: i < 9
          ? DuoMouth.wavy
          : i < 25
          ? DuoMouth.open
          : i < 41
          ? DuoMouth.big
          : i < 54
          ? DuoMouth.small
          : DuoMouth.grin,
      nod: keys(i, [(6, 0), (20, -4), (24, -4), (27, 5), (39, 3), (47, 0)]),
      look: i < 41
          ? (0, 0)
          : i < 54
          ? (1, 2)
          : (-1, 0),
      blush: i > 50 ? 1 - span(i, 60, 64) : 0,
    ),
    (k, i) {
      final burn = keys(i, [(28, 0), (36, 1), (50, 1), (62, 0)]);
      if (burn > 0) {
        k.things(
          66,
          64,
          36,
          (c, x, y, near) =>
              duoNoise(x, y) < near * 2 * burn ? duoMix(c, _Art.soot, .8) : c,
        );
      }
      final (mx, my) = k.mouth;
      k.stage.flame(
        mx + 1,
        my + 1,
        36,
        20,
        i,
        power: keys(i, [(24, 0), (28, 1.55), (36, 1.35), (43, 0)]),
      );
      for (var n = 0; n < 5; n++) {
        if (i > 38 && i < 56) {
          k.stage.dot(56 + n * 6, 70 - (i * (n + 2) % 5), _Art.ember, burn);
        }
        k.stage.puff(
          56 + n * 6,
          62 - span(i, 40 + n, 62) * 18,
          span(i, 40 + n, 62),
          color: _Art.smokeDark,
          size: 5,
        );
      }
    },
  ),
  'hidra': DuoQuirk(
    'cada-cabeca-uma-ideia',
    'Cada cabeça, uma ideia',
    'Uma diz que sim, a outra diz que não, e a do meio põe ordem.',
    (k, i) {
      final fight = i >= 24 && i < 42;
      final shake = fight ? (i % 4 < 2 ? 2 : -1) : 0;
      const calm = DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.grin);
      return DuoMood(
        heads: i > 53
            ? const [calm, calm, calm]
            : i > 42
            ? const [
                DuoHead(eyes: DuoEyes.wide, mouth: DuoMouth.big),
                DuoHead(
                  eyes: DuoEyes.wide,
                  mouth: DuoMouth.small,
                  look: (1, -1),
                ),
                DuoHead(
                  eyes: DuoEyes.wide,
                  mouth: DuoMouth.small,
                  look: (-1, -1),
                ),
              ]
            : [
                DuoHead(
                  eyes: i < 24 ? DuoEyes.open : DuoEyes.half,
                  mouth: DuoMouth.line,
                  look: (i ~/ 6 % 2 == 0 ? -1 : 1, 0),
                ),
                DuoHead(
                  eyes: fight
                      ? DuoEyes.tight
                      : i < 6
                      ? DuoEyes.open
                      : DuoEyes.happy,
                  mouth: fight && i % 6 < 3 ? DuoMouth.big : DuoMouth.open,
                  look: (1, 0),
                ),
                DuoHead(
                  eyes: fight ? DuoEyes.tight : DuoEyes.half,
                  mouth: fight && i % 6 > 2 ? DuoMouth.big : DuoMouth.sad,
                  look: (-1, 0),
                ),
              ],
        necks: DuoNecks(
          (shake + (fight ? 1 : 0), 0),
          (0, -keys(i, [(41, 0), (44, 3), (50, 3), (54, 0)])),
          (-shake - (fight ? 1 : 0), 0),
        ),
      );
    },
    (k, i) {
      final show = keys(i, [(4, 0), (8, 1), (38, 1), (42, 0)]);
      if (show > 0) {
        k.stage
          ..float(
            DuoSign.yes,
            _Art.greenLight,
            17,
            23 - show * 3,
            cell: 2,
            alpha: show,
          )
          ..float(
            DuoSign.no,
            _Art.redLight,
            77,
            23 - show * 3,
            cell: 2,
            alpha: show,
          );
      }
      if (i >= 43 && i < 49) k.stage.knock(46, 28, i - 43, r: 17);
    },
  ),
  'unicornio': DuoQuirk(
    'soluco-de-arco-iris',
    'Soluço de arco-íris',
    'Três soluços, três arco-íris. Tapa a boca e finge que não foi.',
    (k, i) {
      final since = i < 8
          ? 99
          : i < 24
          ? i - 8
          : i < 40
          ? i - 24
          : i - 40;
      return DuoMood(
        eyes: since < 6
            ? DuoEyes.wide
            : i > 52
            ? DuoEyes.happy
            : DuoEyes.open,
        mouth: since < 5
            ? DuoMouth.open
            : i > 52
            ? DuoMouth.grin
            : DuoMouth.small,
        y: since < 6 ? -4 * sin(since / 6 * pi) : 0,
        look: since < 12 ? (i < 24 ? 1 : -1, 0) : (0, 0),
        blush: i > 8 ? .9 * (1 - span(i, 60, 64)) : 0,
      );
    },
    (k, i) {
      final (mx, my) = k.mouth;
      for (final (n, (start, side, r)) in const [
        (8, 1, 13),
        (24, -1, 13),
        (40, 1, 19),
      ].indexed) {
        final age = i - start;
        if (age < 0 || age > 20) continue;
        final grow = span(age, 0, 7), gone = span(age, 11, 20);
        k.stage.put(
          () => k.stage.rainbow(
            r,
            from: side > 0 ? gone : 1 - grow,
            to: side > 0 ? grow : 1 - gone,
            band: n == 2 ? 2 : 1.5,
          ),
          x: mx + side * (r - 1),
          y: my,
          outline: false,
        );
        final tip = (mx + side * (r * 2 - 4), my);
        if (age > 6) k.stage.twinkle(tip.$1, tip.$2 - 2, span(age, 6, 16));
      }
    },
  ),
  'kitsune': DuoQuirk(
    'fogo-de-raposa',
    'Fogo de raposa',
    'Três chaminhas azuis saem do nada e dançam em volta dela.',
    (k, i) => DuoMood(
      eyes: i < 8
          ? DuoEyes.shut
          : i > 50
          ? DuoEyes.happy
          : DuoEyes.open,
      mouth: i > 44 && i < 52
          ? DuoMouth.blow
          : i > 8
          ? DuoMouth.grin
          : DuoMouth.line,
      look: i < 44
          ? ((cos(i * .16) * 2).round(), (sin(i * .16)).round())
          : (0, 0),
      bend: (x, y) => y < 24
          ? (i ~/ 3 % 4 == 0 ? (x < 45 ? -1 : 1) : 0, 0)
          : (x < 22 || x > 68)
          ? (sin(i * .35 + y * .08) * 2.5, 0)
          : (0, 0),
    ),
    (k, i) {
      final size = keys(i, [(4, 0), (12, 1), (46, 1), (52, 0)]);
      for (var n = 0; n < 3; n++) {
        final a = i * .16 + n * 2.09,
            x = 46 + cos(a) * 32,
            y = 36 + sin(a) * 13;
        if (size > .05) {
          k.stage.put(
            () => k.stage.wisp(i + n * 4),
            x: x,
            y: y + 5,
            scale: size * (.9 + sin(a) * .25),
            outline: false,
          );
        }
        if (i >= 48) {
          k.stage.puff(x, y, span(i, 48, 60), color: _Art.blueLight, size: 5);
        }
      }
    },
  ),
  'grifo': DuoQuirk(
    'pena-solta',
    'Pena solta',
    'Se sacode todo, e uma pena teima em pousar no bico.',
    (k, i) => DuoMood(
      eyes: i < 16
          ? DuoEyes.shut
          : i < 38
          ? DuoEyes.open
          : i < 48
          ? DuoEyes.wide
          : i < 54
          ? DuoEyes.tight
          : DuoEyes.half,
      mouth: i > 47 && i < 54 ? DuoMouth.blow : DuoMouth.rest,
      look: i < 38 ? (1, i < 26 ? -1 : 0) : (0, 2),
      turn: i < 16 ? (i % 4 < 2 ? 2 : -2) : 0,
      nod: i > 47 && i < 54 ? 2 : 0,
      bend: wings(i < 18 ? (sin(i * 1.3) * 5).abs() : 0),
    ),
    (k, i) {
      const start = [
        (12, 20.0, 1),
        (22, 6.0, -1),
        (74, 10.0, 1),
        (82, 26.0, -1),
      ];
      for (final (n, (x, y, s)) in start.indexed) {
        final age = span(i, 6 + n * 2, 40 + n * 3);
        if (age <= 0 || age >= 1) continue;
        k.stage.put(
          k.stage.feather,
          x: x + sin(i * .25 + n) * 7,
          y: y + age * 58,
          turn: sin(i * .25 + n) * .9 * s,
          alpha: 1 - span(age, .85, 1),
        );
      }
      final (mx, my) = k.mouth;
      final (fx, fy) = route(i, [
        (12, 60, -6),
        (20, 70, 8),
        (28, 54, 20),
        (38, mx, my - 2),
        (48, mx, my - 2),
        (54, mx + 16, my - 26),
        (62, mx + 34, my - 48),
      ]);
      if (i > 11 && i < 62) {
        k.stage.put(
          k.stage.feather,
          x: fx,
          y: fy,
          turn: i < 38
              ? sin(i * .3)
              : i < 48
              ? 1.5
              : i * .5,
        );
      }
      if (i > 47 && i < 56) {
        k.stage.puff(mx + 7, my - 8, span(i, 48, 56), size: 5);
      }
    },
  ),
  'kraken': DuoQuirk(
    'jato-de-tinta',
    'Jato de tinta',
    'Leva um susto e suja a sua tela. Limpa com um tentáculo.',
    (k, i) => DuoMood(
      eyes: i < 30
          ? DuoEyes.wide
          : i < 52
          ? DuoEyes.open
          : DuoEyes.happy,
      mouth: i < 14
          ? DuoMouth.small
          : i < 52
          ? DuoMouth.line
          : DuoMouth.grin,
      look: i < 30 ? (0, 0) : ((i - 30) ~/ 6 - 2, 0),
      y: i < 8 ? -3 * sin(span(i, 0, 8) * pi) : 0,
      blush: i > 14 ? .9 * (1 - span(i, 60, 64)) : 0,
    ),
    (k, i) {
      if (i < 8) k.stage.float(DuoSign.alert, _Art.redLight, 76, 22, cell: 2);
      final wipe = keys(i, [(32, -6), (52, 98)]);
      const splats = [
        (28, 26, 12, 3),
        (66, 44, 14, 5),
        (36, 62, 10, 8),
        (72, 16, 8, 2),
        (14, 46, 8, 6),
        (52, 82, 9, 4),
      ];
      if (i > 7 && i < 53) {
        k.stage.put(
          () {
            for (final (n, (x, y, r, seed)) in splats.indexed) {
              final grow = span(i, 8 + n, 12 + n);
              if (grow > 0) {
                k.stage.ink(
                  x - 46,
                  y - 46,
                  r * grow,
                  seed,
                  drip: span(i, 14, 46) * 12,
                );
              }
            }
          },
          x: 46,
          y: 46,
          outline: false,
          keep: (x, y) => x > wipe + sin(y * .3) * 3,
        );
      }
      if (i > 29 && i < 56) {
        k.stage.tentacle(
          96,
          104,
          wipe + 2,
          40 + sin(i * 1.1) * 22,
          k.face.paw,
          bow: 6,
          beat: i,
          width: 11,
        );
        k.stage.put(
          () => k.stage.rect(-6, -5, 12, 10, _Art.paper),
          x: wipe + 2,
          y: 40 + sin(i * 1.1) * 22,
          turn: sin(i * .8) * .3,
        );
      }
    },
  ),
  'fenix': DuoQuirk(
    'fagulha',
    'Fagulha',
    'Uma fagulha escapa da crista e põe fogo no balcão. Assopra correndo.',
    (k, i) => DuoMood(
      eyes: i < 16
          ? DuoEyes.open
          : i < 36
          ? DuoEyes.wide
          : i < 46
          ? DuoEyes.tight
          : i < 54
          ? DuoEyes.half
          : DuoEyes.happy,
      mouth: i < 16
          ? DuoMouth.rest
          : i < 30
          ? DuoMouth.open
          : i < 36
          ? DuoMouth.big
          : i < 46
          ? DuoMouth.blow
          : DuoMouth.rest,
      look: i < 14
          ? (1, -1)
          : i < 46
          ? (1, 2)
          : (0, 0),
      nod: i > 29 && i < 36
          ? -3
          : i > 35 && i < 46
          ? 3
          : 0,
      turn: i > 29 && i < 46 ? 2 : 0,
      bend: (x, y) => y < 34
          ? (
              sin(i * .7 + y * .3) * (34 - y) * .1,
              -_pulse(i, 0, 14) * (34 - y) * .25,
            )
          : (0, 0),
    ),
    (k, i) {
      final (sx, sy) = route(i, [(4, 52, 6), (9, 64, 2), (18, 70, 72)]);
      if (i > 3 && i < 19) {
        k.stage.disc(sx, sy, 1.6, 1.6, i.isEven ? _Art.emberLight : _Art.ember);
      }
      final burn = keys(i, [(20, 0), (34, 1), (46, 1), (60, 0)]);
      if (burn > 0) {
        k.things(
          70,
          68,
          22,
          (c, x, y, near) =>
              duoNoise(x, y) < near * 2 * burn ? duoMix(c, _Art.soot, .8) : c,
        );
      }
      final size = keys(i, [(18, 0), (32, 8), (36, 8), (44, 0)]);
      if (size > 1) {
        k.stage
          ..put(
            () => k.stage.fire(i, size: size),
            x: 70,
            y: 74,
            turn: i > 36 ? .5 : 0,
            outline: false,
          )
          ..put(
            () => k.stage.fire(i + 5, size: size * .6),
            x: 61,
            y: 74,
            turn: i > 36 ? .5 : 0,
            outline: false,
          );
      }
      if (i > 35 && i < 46) {
        final (mx, my) = k.mouth;
        k.stage.puff(
          mx + 8 + (i - 36) * 1.4,
          my + 4 + (i - 36),
          span(i, 36, 46),
          size: 5,
        );
      }
      for (var n = 0; n < 3; n++) {
        k.stage.puff(
          63 + n * 6,
          64 - span(i, 44 + n * 2, 62) * 16,
          span(i, 44 + n * 2, 62),
          color: _Art.smokeDark,
          size: 5,
        );
      }
    },
  ),
  'pegaso': DuoQuirk(
    'vento-nas-asas',
    'Vento nas asas',
    'As asas batem sozinhas, ele sai do chão e a papelada voa.',
    (k, i) {
      final beat = i > 6 && i < 44 ? (sin((i - 6) * .75) * 9).abs() : 0;
      return DuoMood(
        eyes: i > 6 && i < 44
            ? DuoEyes.wide
            : i < 50
            ? DuoEyes.tight
            : DuoEyes.happy,
        mouth: i > 6 && i < 44 ? DuoMouth.open : DuoMouth.grin,
        look: i > 6 && i < 44 ? (0, 2) : (0, 0),
        y:
            -keys(i, [(6, 0), (18, 8), (38, 9), (44, 0)]) +
            (i > 18 && i < 38 ? sin(i * .75) * 2 : 0),
        blush: i > 46 ? .9 * (1 - span(i, 60, 64)) : 0,
        bend: wings(beat, left: 24, right: 67),
      );
    },
    (k, i) {
      for (var n = 0; n < 9; n++) {
        final age = span(i, 9 + n * 2, 34 + n * 2);
        if (age <= 0 || age >= 1) continue;
        final side = n.isEven ? 1 : -1;
        k.stage.put(
          () => n % 3 == 2
              ? k.stage.feather(_Art.white)
              : k.stage.rect(-3, -3, 6, 7, _Art.paper),
          x: 46 + side * (6 + age * 44),
          y: 68 - sin(age * pi) * (26 + n * 3) + age * 6,
          turn: age * 7 * side,
        );
      }
      if (i > 8 && i < 42) {
        for (var n = 0; n < 4; n++) {
          final y = 62 + n * 4, x = (i * 5 + n * 23) % 46;
          k.stage
            ..rect(46 + x, y, 7, 1, _Art.white, .5)
            ..rect(40 - x, y, 7, 1, _Art.white, .5);
        }
      }
      if (i >= 44) k.stage.knock(46, 74, i - 44, r: 22);
    },
  ),
  'cerbero': DuoQuirk(
    'au',
    'Au!',
    'Ouviram um barulho. Latem um por vez, e depois os três juntos.',
    (k, i) {
      bool bark(int head) =>
          i >= 34 && i < 42 || i >= 14 + head * 7 && i < 19 + head * 7;
      return DuoMood(
        heads: [
          for (final head in [0, 1, 2])
            i > 46
                ? const DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.open)
                : DuoHead(
                    eyes: i < 14
                        ? DuoEyes.wide
                        : bark(head)
                        ? DuoEyes.tight
                        : DuoEyes.open,
                    mouth: bark(head) ? DuoMouth.big : DuoMouth.line,
                    look: (2, i < 14 ? -1 : 0),
                  ),
        ],
        y: i > 46 ? (i % 6 < 3 ? -1 : 0) : 0,
        necks: DuoNecks.pack(
          (0, bark(1) ? -3 : 0),
          (
            0,
            bark(0)
                ? -3
                : i < 14
                ? -2
                : 0,
          ),
          (0, bark(2) ? -3 : 0),
        ),
      );
    },
    (k, i) {
      if (i > 2 && i < 13) {
        k.stage.float(DuoSign.alert, _Art.goldLight, 68, 13, cell: 2);
      }
      for (final (head, (x, y)) in const [
        (56, 38),
        (32, 46),
        (82, 46),
      ].indexed) {
        for (final start in [14 + head * 7, 34]) {
          if (i >= start && i < start + 6) {
            k.stage.knock(x, y - 6, i - start, r: 8);
          }
        }
      }
    },
  ),
  'minotauro': DuoQuirk(
    'bufada',
    'Bufada',
    'Prende o ar, e o vapor sai pelo nariz. O balcão treme junto.',
    (k, i) => DuoMood(
      eyes: i < 18
          ? DuoEyes.half
          : i < 48
          ? DuoEyes.tight
          : DuoEyes.half,
      mouth: i < 48 ? DuoMouth.line : DuoMouth.grin,
      nod: keys(i, [
        (4, 0),
        (16, -4),
        (19, 3),
        (32, 2),
        (36, -2),
        (39, 2),
        (48, 0),
      ]),
      x: i > 18 && i < 32 ? (i.isEven ? 1 : -1) : 0,
      wide: 1 + _pulse(i, 6, 20) * .06,
    ),
    (k, i) {
      final shake = i > 18 && i < 32 || i > 38 && i < 46;
      if (shake) k.hop(i % 4 < 2 ? 2 : 0);
      final (nx, ny) = k.spot(46, 48);
      for (final side in [-1, 1]) {
        for (var n = 0; n < 7; n++) {
          for (final start in [18, 38]) {
            final age = span(
              i,
              start + n * (start == 18 ? 2 : 1),
              start + 13 + n * (start == 18 ? 2 : 1),
            );
            k.stage.puff(
              nx + side * (5 + age * 34),
              ny + 2 + age * 16,
              age,
              size: start == 18 ? 8 : 5,
            );
          }
        }
      }
      if (shake) k.stage.knock(14, 80, i % 6, r: 6);
      if (shake) k.stage.knock(78, 80, i % 6, r: 6);
    },
  ),
  'coruja-lunar': DuoQuirk(
    'vira-a-cabeca',
    'Vira a cabeça',
    'A cabeça dá uma volta inteira. Ela volta tonta, mas digna.',
    (k, i) => DuoMood(
      eyes: i < 44
          ? DuoEyes.open
          : i < 56
          ? DuoEyes.dizzy
          : DuoEyes.happy,
      spin: keys(i, [(6, 0), (18, .5), (30, .5), (42, 1)]),
      turn: i > 43 && i < 56 ? sin(i * .8) * 3 : 0,
    ),
    (k, i) {
      if (i > 17 && i < 32) {
        k.stage.float(
          DuoSign.ask,
          _Art.goldLight,
          72,
          26,
          cell: 2,
          alpha: _pulse(i, 16, 33).clamp(0, .5) * 2,
        );
      }
      if (i > 43 && i < 57) {
        final (cx, cy) = k.crown;
        for (var n = 0; n < 3; n++) {
          final a = i * .4 + n * 2.1;
          k.stage.twinkle(cx + cos(a) * 20, cy + 4 + sin(a) * 5, .4 + (n * .1));
        }
      }
    },
  ),
  'esfinge': DuoQuirk(
    'enigma',
    'Enigma',
    'Fecha os olhos, três símbolos acendem, e ela não conta o que são.',
    (k, i) => DuoMood(
      eyes: i < 44
          ? DuoEyes.shut
          : i < 56
          ? DuoEyes.half
          : DuoEyes.happy,
      mouth: i < 44 ? DuoMouth.line : DuoMouth.grin,
      nod: i > 12 && i < 40 ? sin(i * .3) : 0,
    ),
    (k, i) {
      const glyphs = [
        [
          '..#####..',
          '.#.....#.',
          '#..###..#',
          '.#.###.#.',
          '..#####..',
          '...#..#..',
          '...#...##',
        ],
        [
          '....#....',
          '.#..#..#.',
          '..#####..',
          '###...###',
          '..#####..',
          '.#..#..#.',
          '....#....',
        ],
        [
          '.##...##.',
          '#..#.#..#',
          '#...#...#',
          '.........',
          '.##...##.',
          '#..#.#..#',
          '#...#...#',
        ],
      ];
      for (final (n, (x, y)) in const [(16, 28), (46, 9), (76, 28)].indexed) {
        final show = min(
          span(i, 6 + n * 7, 12 + n * 7),
          1 - span(i, 46 + n * 3, 54 + n * 3),
        );
        if (show <= 0) continue;
        final up = y + sin(i * .2 + n) * 1.5;
        k.stage.disc(x, up, 10 * show, 10 * show, _Art.goldLight, alpha: .22);
        k.stage.put(
          () => k.stage.art([
            for (final row in glyphs[n]) row.replaceAll('#', 'Y'),
          ], y: 3),
          x: x,
          y: up,
          alpha: show,
        );
      }
      for (var n = 0; n < 14; n++) {
        final age = (i * .05 + duoNoise(n, 2)) % 1;
        if (i > 8 && i < 54) {
          k.stage.dot(10 + duoNoise(n, 1) * 72, age * 72, _Art.gold, .8);
        }
      }
    },
  ),
  'yeti': DuoQuirk(
    'bafo-gelado',
    'Bafo gelado',
    'Boceja, e congela tudo no balcão com as mãos dentro.',
    (k, i) => DuoMood(
      eyes: i < 20
          ? DuoEyes.shut
          : i < 34
          ? DuoEyes.wide
          : i < 50
          ? DuoEyes.tight
          : DuoEyes.happy,
      mouth: i > 3 && i < 20
          ? DuoMouth.big
          : i < 34
          ? DuoMouth.small
          : i < 50
          ? DuoMouth.wavy
          : DuoMouth.grin,
      nod: keys(i, [(0, 0), (8, -3), (14, 2), (20, 0)]),
      look: i > 19 && i < 50 ? (0, 2) : (0, 0),
      x: i > 35 && i < 50 ? (i % 4 < 2 ? 2 : -2) : 0,
      blush: i > 50 ? 1 - span(i, 60, 64) : 0,
    ),
    (k, i) {
      final cold = min(span(i, 12, 20), 1 - span(i, 50, 52));
      if (cold > 0) {
        k.things(
          46,
          64,
          52,
          (c, x, y, near) => duoMix(c, _Art.cold, .45 * cold),
        );
        k.stage.put(
          () => k.stage.ice(62, 24 * span(i, 12, 20), crack: span(i, 36, 50)),
          x: 46 + (i > 35 ? (i % 4 < 2 ? 1 : -1) : 0),
          y: 75,
        );
      }
      final (mx, my) = k.mouth;
      for (var n = 0; n < 8; n++) {
        final age = span(i, 8 + n, 18 + n);
        k.stage.puff(
          mx + (n - 4) * 3 * age * 2,
          my + 3 + age * 20,
          age,
          color: _Art.frost,
          size: 6,
        );
      }
      k.stage.shards(46, 64, span(i, 50, 63), _Art.ice, count: 18, far: 44);
    },
  ),
  'gargula': DuoQuirk(
    'vira-pedra',
    'Vira pedra',
    'Endurece no meio do gesto. Só se mexe quando o passarinho vai embora.',
    (k, i) => DuoMood(
      eyes: i > 5 && i < 52 ? DuoEyes.open : DuoEyes.shut,
      mouth: DuoMouth.line,
      look: i > 30 && i < 48 ? (1, -1) : (0, 0),
      stone: keys(i, [(1, 0), (8, 1), (52, 1), (57, 0)]),
      x: i > 51 && i < 58 ? (i.isEven ? 1 : -1) : 0,
    ),
    (k, i) {
      final (cx, cy) = k.crown;
      final (bx, by) = route(i, [
        (10, 100, 2),
        (20, cx + 1, cy + 1),
        (42, cx + 1, cy + 1),
        (52, -14, -4),
      ]);
      if (i > 9 && i < 52) {
        k.stage.put(
          () => k.stage.bird(i, flying: i < 20 || i > 42),
          x: bx,
          y: by - (i > 20 && i < 42 && i % 8 < 2 ? 1 : 0),
        );
      }
      if (i > 24 && i < 40) {
        k.stage.float(
          DuoSign.note,
          _Art.goldLight,
          cx - 14,
          cy - 2 - (i - 24) * .4,
          alpha: 1 - span(i, 34, 40),
        );
      }
      k.stage.shards(
        46,
        44,
        span(i, 52, 63),
        _Art.stoneDark,
        count: 16,
        far: 36,
        fall: 34,
      );
    },
  ),
  'cocatriz': DuoQuirk(
    'olhar-de-pedra',
    'Olhar de pedra',
    'Olha firme demais, e o que está no balcão vira pedra. Com as mãos.',
    (k, i) => DuoMood(
      eyes: i < 8
          ? DuoEyes.half
          : i < 26
          ? DuoEyes.wide
          : i < 40
          ? DuoEyes.wide
          : i < 52
          ? DuoEyes.tight
          : DuoEyes.happy,
      mouth: i < 26
          ? DuoMouth.rest
          : i < 40
          ? DuoMouth.small
          : DuoMouth.rest,
      look: i < 40 ? (0, 2) : (0, 0),
      x: i > 40 && i < 52 ? (i % 4 < 2 ? 2 : -2) : 0,
      blush: i > 30 ? .9 * (1 - span(i, 60, 64)) : 0,
    ),
    (k, i) {
      final hard = min(span(i, 11, 24), 1 - span(i, 50, 53));
      if (hard > 0) {
        k.things(46, 66, 50, (c, x, y, near) {
          final g = duoGray((c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff);
          return duoMix(c, g << 16 | g << 8 | g + 4, hard);
        });
      }
      final glow = keys(i, [(6, 0), (11, 1), (22, 1), (27, 0)]);
      if (glow > 0) {
        for (final (ex, ey, w, h) in k.face.rig.eyes) {
          final (x, y) = k.spot(ex + w / 2, ey + h / 2);
          k.stage
            ..poly(
              [
                (x - 1, y),
                (x + 1, y),
                (x + (x < 42 ? 6 : 22), 74),
                (x - (x < 42 ? 22 : 6), 74),
              ],
              _Art.goldLight,
              alpha: .4 * glow,
            )
            ..disc(x, y, 4.5, 4.5, _Art.goldLight, alpha: .6 * glow)
            ..disc(x, y, 2, 2.6, _Art.white, alpha: glow);
        }
      }
      k.stage.shards(46, 64, span(i, 50, 62), _Art.stone, count: 16, far: 40);
    },
  ),
  'jackalope': DuoQuirk(
    'pe-nervoso',
    'Pé nervoso',
    'O pé dispara a bater, e tudo no balcão pula junto.',
    (k, i) {
      final on = i > 5 && i < 46, down = i % 5 < 2;
      return DuoMood(
        eyes: on
            ? DuoEyes.wide
            : i < 52
            ? DuoEyes.shut
            : DuoEyes.happy,
        mouth: on ? DuoMouth.wavy : DuoMouth.grin,
        look: on ? (i ~/ 10 % 2 == 0 ? 2 : -2, 0) : (0, 0),
        y: on && down ? 2 : 0,
        blush: i > 46 ? .8 * (1 - span(i, 60, 64)) : 0,
        bend: (x, y) => y < 36 && (x < 38 || x > 56)
            ? ((on && down ? 2 : 0) * (x < 45 ? -1 : 1) * (36 - y) / 18, 0)
            : (0, 0),
      );
    },
    (k, i) {
      if (i <= 5 || i >= 46) return;
      final down = i % 5;
      k.hop(
        down == 2
            ? 3
            : down == 3
            ? 4
            : down == 4
            ? 2
            : 0,
      );
      k.stage
        ..knock(20, 84, down, r: 7)
        ..knock(72, 84, down, r: 7);
    },
  ),
  'caranguejo': DuoQuirk(
    'tique-tique',
    'Tique-tique',
    'Anda de lado cortando o ar. Sempre sobra papel picado.',
    (k, i) {
      final snip = i % 6 < 3;
      return DuoMood(
        eyes: DuoEyes.happy,
        mouth: i % 12 < 6 ? DuoMouth.open : DuoMouth.grin,
        x: keys(i, [(2, 0), (14, 12), (22, 12), (38, -12), (46, -12), (60, 0)]),
        y: i > 2 && i < 60 ? (i % 4 < 2 ? -1 : 0) : 0,
        bend: (x, y) => y < 48 && snip
            ? (
                x < 21
                    ? -2
                    : x < 34
                    ? 1
                    : x > 72
                    ? 2
                    : x > 60
                    ? -1
                    : 0,
                0,
              )
            : (0, 0),
      );
    },
    (k, i) {
      for (final (x, y) in [k.spot(22, 32), k.spot(71, 32)]) {
        if (i > 3 && i < 58) k.stage.knock(x, y - 5, i % 6, r: 7);
      }
      const colors = [_Art.paper, _Art.white, _Art.pinkLight, _Art.blueLight];
      for (var n = 0; n < 20; n++) {
        final age = (i - n * 2.4) / 22;
        if (age <= 0 || age >= 1) continue;
        k.stage.put(
          () => k.stage.rect(-1, -1, 3, 2, colors[n % 4]),
          x:
              (n.isEven ? 22 : 70) +
              (duoNoise(n) - .5) * 30 +
              sin(age * 9 + n) * 3,
          y: 18 + age * 56,
          turn: age * 6 + n,
        );
      }
    },
  ),
  'slime': DuoQuirk(
    'derrete',
    'Derrete',
    'Boceja e escorre até virar poça. Volta com um pulo.',
    (k, i) {
      final tall = keys(i, [
        (8, 1),
        (26, .5),
        (42, .46),
        (47, 1.28),
        (52, .88),
        (57, 1.05),
        (62, 1),
      ]);
      return DuoMood(
        eyes: i < 8
            ? DuoEyes.shut
            : i < 22
            ? DuoEyes.half
            : i < 43
            ? DuoEyes.happy
            : i < 52
            ? DuoEyes.wide
            : DuoEyes.open,
        mouth: i < 9
            ? DuoMouth.big
            : i < 43
            ? DuoMouth.wavy
            : i < 52
            ? DuoMouth.open
            : DuoMouth.rest,
        tall: tall,
        wide: keys(i, [
          (8, 1),
          (26, 1.32),
          (42, 1.36),
          (47, .84),
          (52, 1.12),
          (57, .97),
          (62, 1),
        ]),
        // O pé dele fica acima da borda da grade: sem isto, derreter o afunda.
        y: -20 * (1 - tall),
        bend: (x, y) =>
            (sin(y * .35 + i * .35) * (1 - tall).clamp(0, 1) * 4, 0),
      );
    },
    (k, i) {
      if (i > 24 && i < 42) {
        for (var n = 0; n < 3; n++) {
          final age = span(i, 24 + n * 5, 34 + n * 5);
          if (age > 0 && age < 1) {
            k.stage.put(
              () => k.stage.bubble(2 + n % 2),
              x: 34 + n * 12,
              y: 60 - age * 18,
              outline: false,
            );
          }
        }
      }
    },
  ),
  'agua-viva': DuoQuirk(
    'choquinho',
    'Choquinho',
    'Um soluço, uma faísca. Dá um choque em tudo e fica sem graça.',
    (k, i) {
      final zap = i > 8 && i < 16 || i > 24 && i < 32 || i > 38 && i < 48;
      return DuoMood(
        eyes: zap
            ? DuoEyes.tight
            : i < 48
            ? DuoEyes.wide
            : DuoEyes.happy,
        mouth: zap
            ? DuoMouth.wavy
            : i < 48
            ? DuoMouth.small
            : DuoMouth.grin,
        y: zap ? -2 : 0,
        blush: i > 48 ? 1 - span(i, 60, 64) : 0,
        bend: (x, y) =>
            y > 50 ? (sin(i * (zap ? 1.7 : .3) + y * .4) * 2, 0) : (0, 0),
      );
    },
    (k, i) {
      final light = max(
        _pulse(i, 6, 20),
        max(_pulse(i, 22, 36), _pulse(i, 36, 54)),
      );
      if (light > 0) {
        k.stage.disc(44, 28, 40, 34, _Art.goldLight, alpha: .16 * light);
        k.things(
          46,
          64,
          48,
          (c, x, y, near) => duoMix(c, _Art.goldLight, .35 * light),
        );
      }
      for (final (start, stop, bolts) in const [
        (8, 16, 2),
        (24, 32, 3),
        (38, 48, 4),
      ]) {
        if (i <= start || i >= stop) continue;
        for (var n = 0; n < bolts; n++) {
          final side = n.isEven ? 1 : -1;
          k.stage.bolt(
            44 + side * 20,
            34 + n * 3,
            44 + side * (34 - n * 5),
            72,
            start + n * 3 + (i - start) ~/ 3,
          );
        }
      }
    },
  ),
  'nuvem-maga': DuoQuirk(
    'chuvinha',
    'Chuvinha',
    'Fica sentida por nada e chove no balcão. Passa, e abre o sol.',
    (k, i) => DuoMood(
      eyes: i < 42 ? DuoEyes.low : DuoEyes.happy,
      mouth: i < 42 ? DuoMouth.sad : DuoMouth.grin,
      tall: 1 + (i > 6 && i < 42 ? sin(i * .5) * .02 : 0),
      nod: i < 42 ? 1 : 0,
    ),
    (k, i) {
      final wet = min(span(i, 10, 30), 1 - span(i, 48, 62));
      k.stage.disc(44, 74, 34 * wet, 2.4 * wet, _Art.blueLight, alpha: .85);
      if (i > 5 && i < 44) {
        k.stage.rain(18, 72, 52, 73, i, count: i < 10 || i > 38 ? 7 : 17);
      }
      final sun = min(span(i, 44, 52), 1 - span(i, 59, 64));
      if (sun > 0) {
        k.stage.put(
          () => k.stage.rainbow(34, to: span(i, 44, 54)),
          x: 44,
          y: 74,
          alpha: .9 * sun,
          outline: false,
        );
      }
    },
  ),
  'besouro': DuoQuirk(
    'zumbido',
    'Zumbido',
    'Abre as asas, plana um pouco e pousa com um baque.',
    (k, i) {
      final up = keys(i, [(6, 0), (9, -2), (18, 10), (36, 10), (42, 0)]);
      return DuoMood(
        eyes: i < 8
            ? DuoEyes.half
            : i < 42
            ? DuoEyes.happy
            : i < 50
            ? DuoEyes.tight
            : DuoEyes.open,
        mouth: i > 8 && i < 42 ? DuoMouth.open : DuoMouth.rest,
        y: -up + (i > 14 && i < 40 ? sin(i * .9) * 1.5 : 0),
        x: i > 16 && i < 38 ? sin((i - 16) * .28) * 7 : 0,
      );
    },
    (k, i) {
      final open = min(span(i, 7, 13), 1 - span(i, 41, 46));
      if (open > 0) {
        final (x, y) = k.spot(44, 46);
        for (final side in [-1, 1]) {
          for (final (long, down) in const [(26, -8), (19, 4)]) {
            final beat = i.isEven ? 1 : -1;
            k.stage.put(
              () => k.stage
                ..disc(side * long / 2, 0, long / 2, 5, _Art.glass, alpha: .6)
                ..line(0, 0, side * (long - 3), 0, _Art.white, alpha: .7),
              x: x + side * 14,
              y: y + down,
              turn: side * (-.35 + beat * .16),
              scale: open,
              outline: false,
            );
          }
        }
      }
      if (i >= 42) {
        k.hop(
          i == 43 || i == 44
              ? 3
              : i == 45
              ? 1
              : 0,
        );
        k.stage.knock(46, 74, i - 42, r: 24);
      }
    },
  ),
  'cogumelo': DuoQuirk(
    'esporos',
    'Esporos',
    'Sacode o chapéu, e nascem cogumelinhos no balcão.',
    (k, i) => DuoMood(
      eyes: i < 20
          ? DuoEyes.shut
          : i < 34
          ? DuoEyes.open
          : DuoEyes.happy,
      mouth: i < 20
          ? DuoMouth.line
          : i < 34
          ? DuoMouth.small
          : DuoMouth.grin,
      look: i > 19 && i < 34 ? (0, 2) : (0, 0),
      bend: (x, y) =>
          y < 45 && i < 20 ? (sin(i * 1.5) * 2.4 * (45 - y) / 30, 0) : (0, 0),
    ),
    (k, i) {
      for (var n = 0; n < 26; n++) {
        final age = span(i, 3 + n * .6, 30 + n * .6);
        if (age <= 0 || age >= 1) continue;
        k.stage.disc(
          10 + duoNoise(n, 1) * 72 + sin(i * .2 + n) * 3,
          30 + age * 42,
          1.2,
          1.2,
          n.isEven ? _Art.greenLight : _Art.white,
          alpha: 1 - span(age, .8, 1),
        );
      }
      for (final (n, (x, color)) in const [
        (12, _Art.red),
        (27, _Art.blue),
        (64, _Art.gold),
        (79, _Art.purple),
      ].indexed) {
        final up = keys(i, [
          (24 + n * 3, 0),
          (31 + n * 3, 1.25),
          (34 + n * 3, 1),
          (54 + n, 1),
          (62, 0),
        ]);
        if (up > .08) {
          k.on(
            () => k.stage.sprout(color),
            x,
            scale: up,
            turn: sin(i * .4 + n) * .1,
          );
        }
      }
    },
  ),
  'fantasminha': DuoQuirk(
    'atravessa',
    'Atravessa',
    'Esquece que é fantasma, se apoia no balcão e passa direto.',
    (k, i) => DuoMood(
      eyes: i < 10
          ? DuoEyes.half
          : i < 34
          ? DuoEyes.wide
          : i < 50
          ? DuoEyes.half
          : DuoEyes.happy,
      mouth: i < 10
          ? DuoMouth.rest
          : i < 34
          ? DuoMouth.open
          : i < 50
          ? DuoMouth.line
          : DuoMouth.grin,
      look: i < 10 ? (1, 1) : (0, 0),
      y: keys(i, [(8, 0), (18, 27), (34, 27), (48, 0)]),
      tilt: keys(i, [(8, 0), (18, .12), (34, .12), (46, 0)]),
      blush: i > 34 ? 1 - span(i, 60, 64) : 0,
    ),
    (k, i) {
      if (i > 8 && i < 48) k.again((x, y) => y >= 71 ? .55 : 0);
      if (i > 17 && i < 32) {
        k.stage
          ..float(DuoSign.ask, _Art.pinkLight, 72, 30, cell: 2)
          ..twinkle(20, 34, span(i, 18, 28));
      }
    },
  ),
  'dragaozinho': DuoQuirk(
    'quase-fogo',
    'Quase fogo',
    'Puxa todo o ar do mundo, e sai uma fumacinha. Fica orgulhoso igual.',
    (k, i) => DuoMood(
      eyes: i < 24
          ? DuoEyes.shut
          : i < 42
          ? DuoEyes.wide
          : DuoEyes.happy,
      mouth: i < 18
          ? DuoMouth.open
          : i < 24
          ? DuoMouth.line
          : i < 32
          ? DuoMouth.blow
          : i < 42
          ? DuoMouth.small
          : DuoMouth.open,
      nod: keys(i, [(2, 0), (18, -4), (23, -4), (26, 3), (32, 0)]),
      wide: 1 + _pulse(i, 4, 30) * .09,
      look: i > 30 && i < 42 ? (1, -1) : (0, 0),
      blush: i > 14 && i < 26 ? 1 : 0,
      y: i > 42 && i < 60 ? (i % 8 < 4 ? -2 : 0) : 0,
      bend: wings(
        i > 42 && i < 60 ? (i % 8 < 4 ? 5 : 0) : 0,
        left: 26,
        right: 60,
      ),
    ),
    (k, i) {
      final (mx, my) = k.mouth;
      final age = span(i, 25, 50);
      if (age > 0 && age < 1) {
        final r = 2 + age * 5;
        k.stage.put(
          () => k.stage.ring(0, 0, r, 2, _Art.smoke),
          x: mx + 6 + age * 20,
          y: my + 2 - age * 24,
          alpha: 1 - span(age, .6, 1),
        );
      }
      if (i > 24 && i < 31) {
        k.stage.disc(mx + 4 + (i - 24) * 1.5, my + 1, 1.4, 1.4, _Art.ember);
      }
      if (i > 42 && i < 60) {
        k.stage
          ..twinkle(14, 26, span(i, 43, 54))
          ..twinkle(76, 20, span(i, 48, 60));
      }
    },
  ),
};
