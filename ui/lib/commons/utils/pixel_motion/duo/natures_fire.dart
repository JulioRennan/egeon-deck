import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_quirks.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Dragão: assa marshmallow no próprio fogo.
final marshmallowTale = DuoTale(
  'marshmallow',
  'Marshmallow',
  'Assa no próprio fogo. O primeiro vira carvão, o segundo fica no ponto.',
  (r) {
    // 0 é cru, 1 é dourado, 2 é carvão.
    int color(double toast) => toast <= 1
        ? duoMix(_Art.white, _Art.toast, toast * .85)
        : duoMix(_Art.toastDark, _Art.soot, toast - 1);

    void sweet(
      DuoScene k,
      num x,
      num y,
      double toast, {
      double turn = 0,
      double scale = 1,
    }) => k.stage.put(
      () {
        final c = color(toast),
            light = duoMix(c, _Art.bright, toast > 1.5 ? .15 : .6);
        k.stage
          ..rect(-4, -4, 9, 9, c)
          ..rect(-3, -5, 7, 11, c)
          ..rect(-3, -4, 2, 5, light);
      },
      x: x,
      y: y,
      turn: turn,
      scale: scale,
    );

    void hold(
      DuoScene k,
      num x,
      num y,
      double toast, {
      bool empty = false,
      double turn = 0,
    }) {
      k.stage.put(
        () => k.stage.line(4, 5, -8, -11, _Art.woodLight, width: 1.6),
        x: x,
        y: y,
      );
      if (!empty) sweet(k, x - 10, y - 14, toast, turn: turn);
      k.arm(Side.right, x, y, bend: 8);
    }

    void rest(DuoScene k) => k.arm(Side.left, 24, 71, paw: DuoPaw.flat);

    r
      ..open(null, -6)
      ..act(20, (k, t, i) {
        final (x, y) = route(i, [(0, 76, 92), (11, 74, 58), (19, 73, 57)]);
        k.sit(
          look: (1, i < 9 ? 2 : 0),
          mouth: i > 12 ? DuoMouth.open : DuoMouth.rest,
          eyes: i > 12 ? DuoEyes.happy : DuoEyes.open,
        );
        rest(k);
        hold(k, x, y, 0);
      })
      ..act(16, (k, t, i) {
        // Ar demais: já dá para ver que vai dar errado.
        k.sit(
          nod: -4 * ease(t),
          eyes: DuoEyes.shut,
          mouth: DuoMouth.open,
          wide: 1 + ease(t) * .05,
          blush: t,
        );
        rest(k);
        hold(k, 73, 57, 0);
      })
      ..act(18, (k, t, i) {
        k.sit(
          nod: keys(i, [(0, -4), (3, 4), (17, 2)]),
          eyes: DuoEyes.tight,
          mouth: DuoMouth.big,
          turn: 1,
        );
        rest(k);
        hold(k, 73, 57, keys(i, [(4, 0), (11, 2)]));
        final (mx, my) = k.mouth;
        k.stage.flame(
          mx + 2,
          my,
          40,
          -5,
          i,
          power: keys(i, [(1, 0), (4, 1.9), (13, 1.7), (17, 0)]),
        );
      })
      ..act(26, (k, t, i) {
        k.sit(
          eyes: i % 13 < 2 ? DuoEyes.shut : DuoEyes.wide,
          mouth: DuoMouth.small,
          soot: .95,
          look: i < 13 ? (0, 0) : (1, 1),
        );
        rest(k);
        hold(k, 73, 57, 2);
        if (i < 18) {
          k.stage.put(
            () => k.stage.fire(i, size: 5 * (1 - t * .6)),
            x: 63,
            y: 39,
            outline: false,
          );
        }
        k.stage
          ..steam(63, 36, i, rise: 18)
          ..puff(38, 24 - t * 12, t, color: _Art.smokeDark, size: 6);
      })
      ..act(20, (k, t, i) {
        // Joga por cima do ombro e sacode a fuligem.
        final (x, y) = route(i, [
          (0, 63, 43),
          (5, 58, 18),
          (12, 22, 4),
          (17, -8, 26),
        ]);
        k.sit(
          eyes: i < 7 ? DuoEyes.half : DuoEyes.shut,
          mouth: DuoMouth.line,
          soot: .95 * (1 - span(i, 7, 17)),
          turn: i > 6 && i < 17 ? (i % 4 < 2 ? 2 : -2) : 0,
        );
        rest(k);
        hold(
          k,
          73 - 4 * sin(min(1, i / 6) * pi),
          57 - 8 * sin(min(1, i / 6) * pi),
          2,
          empty: true,
        );
        if (i < 17) sweet(k, x, y, 2, turn: -i * .6);
        for (var n = 0; n < 9; n++) {
          final age = span(i, 7 + n * .6, 15 + n * .6);
          if (age > 0 && age < 1) {
            k.stage.dot(46 + (n - 4) * (4 + age * 5), 32 + age * 30, _Art.soot);
          }
        }
      })
      ..act(16, (k, t, i) {
        final (x, y) = route(i, [
          (0, 73, 57),
          (4, 78, 92),
          (6, 78, 92),
          (13, 73, 57),
        ]);
        k.sit(eyes: DuoEyes.half, look: (1, 1), mouth: DuoMouth.line);
        rest(k);
        hold(k, x, y, 0, empty: i < 5);
      })
      ..act(38, (k, t, i) {
        // Agora com um foguinho, virando de um lado e do outro.
        k.sit(eyes: DuoEyes.half, look: (1, 0), mouth: DuoMouth.blow, turn: 1);
        rest(k);
        hold(k, 73, 57 + sin(i * .3), ease(t), turn: sin(i * .35) * .5);
        final (mx, my) = k.mouth;
        k.stage.flame(
          mx + 2,
          my,
          11,
          -2,
          i,
          power: .42 * min(span(i, 0, 5), 1 - span(i, 32, 37)),
        );
      })
      ..act(14, (k, t, i) {
        k.sit(eyes: DuoEyes.star, mouth: DuoMouth.big, y: -6 - 2 * sin(t * pi));
        rest(k);
        hold(k, 73, 57, 1);
        k.stage
          ..twinkle(54, 34, span(i, 1, 9))
          ..twinkle(72, 38, span(i, 5, 13));
      })
      ..act(32, (k, t, i) {
        final (x, y) = route(i, [
          (0, 73, 57),
          (7, 58, 61),
          (12, 58, 61),
          (18, 76, 74),
          (31, 74, 71),
        ]);
        k.sit(
          eyes: i < 10 ? DuoEyes.shut : DuoEyes.happy,
          mouth: i < 9
              ? DuoMouth.open
              : i < 26
              ? DuoMouth.chew
              : DuoMouth.grin,
          blush: span(i, 10, 14),
        );
        rest(k);
        if (i < 18) {
          hold(k, x, y, 1, empty: i > 9);
        } else {
          k.arm(Side.right, x, y, paw: DuoPaw.flat);
        }
        for (var n = 0; n < 3; n++) {
          final age = span(i, 13 + n * 4, 26 + n * 4);
          if (age > 0 && age < 1) {
            k.stage.float(
              DuoSign.heart,
              _Art.redLight,
              26 + n * 20,
              26 - age * 14,
              alpha: 1 - span(age, .7, 1),
            );
          }
        }
      })
      ..close(null, -6);
  },
);

/// Fênix: apaga, vira cinza e volta.
final ashesTale = DuoTale(
  'cinza',
  'Vira cinza e volta',
  'O fogo vai baixando até sobrar um montinho com dois olhos. Aí reacende.',
  (r) {
    void pile(
      DuoScene k, {
      double up = 1,
      bool eyes = true,
      num look = 0,
      double glow = 0,
      num x = 0,
    }) => k.on(
      () {
        final s = k.stage;
        s
          ..disc(0, -2, 17, 4, _Art.ashDeep)
          ..disc(0, -5, 12, 5, _Art.ashDark)
          ..disc(1, -9, 7, 5, _Art.ash);
        for (var n = 0; n < 26; n++) {
          s.dot(
            (duoNoise(n, 1) - .5) * 26,
            -duoNoise(n, 2) * 9,
            n.isEven ? _Art.ashLight : _Art.cinder,
          );
        }
        if (glow > 0) {
          s
            ..disc(0, -6, 11 * glow, 6 * glow, _Art.ember, alpha: .8 * glow)
            ..disc(0, -6, 6 * glow, 4 * glow, _Art.emberLight, alpha: glow);
        }
        if (eyes) {
          for (final side in [-5, 3]) {
            s
              ..rect(side + look, -9, 3, 4, _Art.ink)
              ..rect(side + look, -9, 1, 2, _Art.white);
          }
        }
      },
      46 + x,
      scale: max(.05, up),
    );

    // A crista encolhe quando o fogo baixa.
    DuoBend low(double t, int i) =>
        (x, y) => y < 36
        ? (sin(i * .6 + y * .3) * (36 - y) * .08, (36 - y) * .55 * t)
        : (0, 0);

    void hands(DuoScene k) => k
      ..arm(Side.left, 26, 71, paw: DuoPaw.flat)
      ..arm(Side.right, 66, 71, paw: DuoPaw.flat);

    r
      ..open(null, -6)
      ..act(28, (k, t, i) {
        final cough = i % 13 > 3 && i % 13 < 8;
        k.sit(
          eyes: cough ? DuoEyes.tight : DuoEyes.half,
          mouth: cough ? DuoMouth.open : DuoMouth.wavy,
          nod: cough ? 2 : 0,
          bend: low(t * .5, i),
        );
        k.arm(Side.left, 26, 71, paw: DuoPaw.flat);
        final (mx, my) = k.mouth;
        k.arm(
          Side.right,
          cough ? mx + 7 : 62,
          cough ? my + 6 : 70,
          paw: cough ? DuoPaw.fist : DuoPaw.flat,
          bend: 9,
        );
        for (final start in [4, 17]) {
          k.stage.puff(
            mx + 8 + (i - start) * 1.3,
            my - (i - start) * .7,
            span(i, start, start + 11),
            color: _Art.smokeDark,
            size: 7,
          );
        }
      })
      ..act(24, (k, t, i) {
        k.sit(
          y: -6 + 3 * ease(t),
          eyes: i < 14 ? DuoEyes.half : DuoEyes.shut,
          mouth: i > 6 && i < 14 ? DuoMouth.big : DuoMouth.line,
          stone: .6 * ease(t),
          bend: low(.5 + t * .5, i),
        );
        hands(k);
        k.stage.steam(46, 24, i, alpha: .5 * t, rise: 14);
      })
      ..act(12, (k, t, i) {
        k.sit(
          y: -3,
          eyes: DuoEyes.shut,
          mouth: DuoMouth.line,
          stone: .6 + t * .4,
          bend: low(1, i),
          veil: (x, y) => duoNoise(x, y) < t * 1.05 || y < 72 * t * .8 ? 0 : 1,
        );
        pile(k, up: ease(t), eyes: false);
        for (var n = 0; n < 40; n++) {
          final age = (t * 1.4 - duoNoise(n, 4) * .4).clamp(0, 1).toDouble();
          if (age > 0 && age < 1) {
            k.stage.dot(
              24 + duoNoise(n, 5) * 44,
              24 + duoNoise(n, 6) * 20 + age * 30,
              n.isEven ? _Art.ash : _Art.ember,
            );
          }
        }
      })
      ..act(34, (k, t, i) {
        k.counter();
        final hic = i > 23 && i < 28;
        pile(
          k,
          eyes: i > 5 && i % 15 > 1,
          look: i < 12
              ? -2
              : i < 21
              ? 2
              : 0,
          up: hic ? 1.12 : 1,
        );
        if (i > 23) {
          k.stage.disc(
            46 + (i - 24) * 1.5,
            60 - sin(span(i, 24, 33) * pi) * 12,
            1.3,
            1.3,
            _Art.ember,
          );
        }
        k.stage.steam(46, 60, i, alpha: .45);
      })
      ..act(20, (k, t, i) {
        k.counter();
        k.stage.disc(46, 66, 34 * t, 24 * t, _Art.ember, alpha: .2 * t);
        pile(
          k,
          glow: ease(t),
          eyes: i % 10 > 1,
          x: i > 9 ? (i.isEven ? 1 : -1) : 0,
        );
        for (var n = 0; n < 8; n++) {
          final age = (i * .07 + n / 8) % 1;
          k.stage.dot(34 + n * 3.4, 62 - age * 34, _Art.emberLight, t);
        }
      })
      ..act(16, (k, t, i) {
        final back = span(i, 5, 12);
        k.sit(
          eyes: DuoEyes.shut,
          mouth: DuoMouth.open,
          veil: (x, y) => duoNoise(x, y) < back ? 1 : 0,
          bend: (x, y) => y < 40 ? (0, -(40 - y) * .3 * (1 - t)) : (0, 0),
        );
        pile(k, up: 1 - t * .5, eyes: false, glow: 1 - t);
        k.stage.flame(
          46,
          74,
          0,
          -72,
          i,
          power: keys(i, [(0, .4), (4, 2.6), (9, 2.4), (15, 0)]),
        );
      })
      ..act(30, (k, t, i) {
        final up = keys(i, [(0, 0), (8, 1), (22, 1), (29, 0)]);
        k.stage.rays(46, 36, i, .7 * up);
        k.sit(
          y: -6 - 3 * up,
          eyes: DuoEyes.star,
          mouth: DuoMouth.big,
          bend: (x, y) => y < 34
              ? (sin(i * .7 + y * .3) * (34 - y) * .12, -(34 - y) * .2 * up)
              : (0, 0),
        );
        pile(k, up: .5, eyes: false);
        k
          ..arm(Side.left, 24 - up * 8, 71 - up * 28, paw: DuoPaw.open)
          ..arm(Side.right, 68 + up * 8, 71 - up * 28, paw: DuoPaw.open);
        for (var n = 0; n < 4; n++) {
          k.stage.twinkle(
            const [14, 78, 22, 70][n],
            const [26, 22, 12, 10][n],
            span(i, 3 + n * 4, 14 + n * 4),
          );
        }
      })
      ..act(22, (k, t, i) {
        // Sopra o que sobrou do balcão, como quem limpa a mesa.
        final blow = i > 5 && i < 16;
        k.sit(
          eyes: blow ? DuoEyes.shut : DuoEyes.happy,
          mouth: blow ? DuoMouth.blow : DuoMouth.grin,
          nod: blow ? 3 : 0,
        );
        pile(k, up: .5 * (1 - span(i, 7, 15)), eyes: false);
        hands(k);
        for (var n = 0; n < 7; n++) {
          k.stage.puff(
            50 + span(i, 7 + n * .6, 20) * (22 + n * 4),
            70 - span(i, 7, 20) * n * 2,
            span(i, 7 + n * .6, 20),
            color: _Art.ash,
            size: 6,
          );
        }
      })
      ..close(null, -6);
  },
);

/// Dragãozinho: volta para dentro da casca.
final shellTale = DuoTale(
  'casca',
  'De volta para a casca',
  'Ouve um barulho e se esconde no ovo. Era só uma borboleta.',
  (r) {
    // A cabeça desce por trás da casca, que continua na frente.
    void tuck(
      DuoScene k,
      double hide, {
      DuoEyes eyes = DuoEyes.wide,
      (num, num) look = (0, 0),
      num x = 0,
      DuoMouth mouth = DuoMouth.small,
    }) {
      k
        ..me(
          x: x,
          y: -6,
          nod: hide * 25,
          eyes: eyes,
          look: look,
          mouth: mouth,
          // As asas só reaparecem quando ele já está quase todo para fora.
          veil: (px, py) {
            final fold = 17 * min(1, hide / .3);
            return py < 66 && px >= fold + x && px <= 86 - fold + x ? 1 : 0;
          },
        )
        ..part((px, py, c) => py > 43 && (c >> 16) > 172, x: x, y: -6)
        ..counter();
    }

    void cap(DuoScene k, num x, num y, {double turn = 0}) => k.stage.put(
      () {
        final s = k.stage;
        s.disc(0, 0, 17, 13, _Art.shell, keep: (px, py) => py <= 0);
        for (var n = -4; n <= 4; n++) {
          s.poly([
            (n * 4 - 2, 0),
            (n * 4 + 2, 0),
            (n * 4, n.isEven ? 4 : 2),
          ], _Art.shell);
        }
        s
          ..disc(-7, -6, 3, 2.4, _Art.shellSpot)
          ..disc(6, -4, 2.4, 2, _Art.shellSpot)
          ..disc(1, -10, 2, 1.4, _Art.shellSpot)
          ..rect(-10, -8, 4, 1, _Art.white);
      },
      x: x,
      y: y,
      turn: turn,
    );

    r
      ..open(null, -6)
      ..act(18, (k, t, i) {
        final loud = i > 7;
        k.sit(
          eyes: loud ? DuoEyes.wide : DuoEyes.happy,
          mouth: loud ? DuoMouth.small : DuoMouth.rest,
          y: loud && i < 13 ? -10 : -6,
          look: loud ? (2, 0) : (0, 0),
        );
        if (loud) {
          k.stage
            ..knock(88, 40, i - 8, r: 10)
            ..float(DuoSign.alert, _Art.redLight, 72, 16, cell: 2);
        }
      })
      ..act(8, (k, t, i) => tuck(k, ease(t), look: (2, 0)))
      ..act(
        26,
        (k, t, i) => tuck(
          k,
          1,
          eyes: DuoEyes.shut,
          x: i < 20 ? (i % 4 < 2 ? 1 : -1) : 0,
        ),
      )
      ..act(30, (k, t, i) {
        tuck(
          k,
          keys(i, [(0, 1), (8, .5), (24, .5), (29, .9)]),
          eyes: i > 25 ? DuoEyes.tight : DuoEyes.open,
          look: i < 14 ? (-2, 0) : (2, 0),
        );
      })
      ..act(34, (k, t, i) {
        // O susto tinha asas pequenas e cor-de-rosa.
        final (bx, by) = route(i, [
          (0, 96, 30),
          (10, 70, 14),
          (20, 58, 26),
          (26, 45, 33),
          (33, 45, 33),
        ]);
        tuck(
          k,
          keys(i, [(6, .9), (16, .35), (26, 0)]),
          look: i < 22 ? (2, -1) : (0, 1),
          eyes: i < 22 ? DuoEyes.open : DuoEyes.wide,
        );
        k.stage.put(
          () => k.stage.butterfly(i),
          x: bx,
          y: by + sin(i * .6) * (i < 26 ? 2 : 0),
        );
      })
      ..act(22, (k, t, i) {
        k.sit(
          eyes: i < 6 ? DuoEyes.wide : DuoEyes.happy,
          mouth: i < 6 ? DuoMouth.rest : DuoMouth.open,
          blush: span(i, 6, 10),
          bend: wings(i > 6 && i % 6 < 3 ? 4 : 0, right: 60),
        );
        final (bx, by) = route(i, [(0, 45, 33), (8, 45, 33), (21, 98, -8)]);
        k.stage.put(() => k.stage.butterfly(i), x: bx, y: by);
      })
      ..act(34, (k, t, i) {
        // Por via das dúvidas, capacete.
        final on = i > 14;
        final (cx, cy) = k.crown;
        final y = keys(i, [(0, 96), (9, 6), (11, 6), (15, cy + 4)]);
        k.sit(
          eyes: i > 14 && i < 19
              ? DuoEyes.tight
              : i > 18
              ? DuoEyes.happy
              : DuoEyes.open,
          mouth: i > 18 ? DuoMouth.grin : DuoMouth.rest,
          look: i < 14 ? (0, -2) : (0, 0),
          y: i == 15 || i == 16 ? -4 : -6,
        );
        cap(k, cx, i < 15 ? y : cy + 4, turn: i > 18 ? .12 : 0);
        if (on) k.stage.knock(cx, cy - 4, i - 15, r: 16);
        k
          ..arm(
            Side.left,
            i < 15 ? cx - 15 : 20,
            i < 15 ? min(y + 3, 70) : 71,
            paw: i < 15 ? DuoPaw.fist : DuoPaw.flat,
          )
          ..arm(
            Side.right,
            i < 15
                ? cx + 15
                : i < 24
                ? 72
                : 62,
            i < 15
                ? min(y + 3, 70)
                : i < 24
                ? 71
                : 28,
            paw: i < 24 ? DuoPaw.flat : DuoPaw.open,
          );
        if (i > 22) k.stage.twinkle(78, 18, span(i, 23, 33));
      })
      ..act(14, (k, t, i) {
        final (cx, cy) = k.crown;
        k.sit(eyes: DuoEyes.happy, mouth: DuoMouth.grin);
        cap(
          k,
          cx - ease(t) * 34,
          cy + 4 + t * t * 90 - sin(t * pi) * 12,
          turn: .12 - t * 2,
        );
      })
      ..close(null, -6);
  },
);
