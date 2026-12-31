import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Espera o seu sim: as únicas em que ele vem até a tela e olha para você.
final askingTales = [_window, _sign, _hands];

final _window = DuoTale(
  'vidro',
  'Bate no vidro',
  'Chega perto, bate no vidro, embaça e desenha uma interrogação com o dedo.',
  (r) {
    // A interrogação, ponto a ponto, no embaçado.
    const mark = [
      (56, 29), (58, 25), (62, 23), (66, 24), (69, 28), (68, 32), (65, 35), //
      (62, 38), (62, 42),
    ];

    void fog(DuoScene k, double thick, double drawn, {double drip = 0}) {
      if (thick <= 0) return;
      final s = k.stage;
      bool clear(int x, int y) {
        for (var n = 0; n < mark.length * drawn; n++) {
          final (ax, ay) = mark[n];
          final (bx, by) = n + 1 < mark.length && n + 1 < mark.length * drawn
              ? mark[n + 1]
              : mark[n];
          for (var j = 0; j <= 4; j++) {
            final px = mix(ax, bx, j / 4), py = mix(ay, by, j / 4);
            if ((x - px) * (x - px) + (y - py) * (y - py) < 3.4) return true;
          }
        }
        if (drawn >= 1 && (x - 62) * (x - 62) + (y - 48) * (y - 48) < 3.4) {
          return true;
        }
        // O que escorre do desenho.
        return drip > 0 &&
            ((x == 62 && y > 49 && y < 49 + drip * 12) ||
                (x == 69 && y > 29 && y < 29 + drip * 9));
      }

      for (var y = 12; y < 62; y++) {
        for (var x = 38; x < 88; x++) {
          final dx = (x - 62) / 21, dy = (y - 36) / 20;
          final far =
              sqrt(dx * dx + dy * dy) + (duoNoise(x ~/ 2, y ~/ 2) - .5) * .16;
          if (far > thick || clear(x, y)) continue;
          s.dot(x, y, _Art.white, .5 * min(1, (thick - far) * 4) + .08);
        }
      }
    }

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 0),
      num x = -12,
      num y = 7,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double held = 0,
    }) => k.me(
      x: x,
      y: y,
      eyes: eyes,
      mouth: mouth,
      look: look,
      nod: nod,
      tilt: tilt,
      lean: lean,
      held: held,
      stool: false,
    );

    /// A pata espalmada no vidro, maior porque está na frente.
    void palm(DuoScene k, Side side, num x, num y) =>
        k.arm(side, x, y, paw: DuoPaw.open, bend: 6);

    r
      ..act(14, (k, t, i) {
        final go = ease(t);
        me(
          k,
          x: -12 * go,
          y: 7 * go,
          held: 1 - ease(t * 1.6),
          eyes: i > 9 ? DuoEyes.wide : DuoEyes.open,
        );
        if (i > 8) {
          palm(k, Side.left, 14, mix(78, 62, (i - 8) / 5));
          palm(k, Side.right, 56, mix(78, 62, (i - 8) / 5));
        }
      })
      ..act(26, (k, t, i) {
        // Toc, toc, toc.
        final knock = i > 5 && i < 22 && (i - 6) % 6 < 2;
        me(
          k,
          eyes: DuoEyes.open,
          mouth: i < 22 ? DuoMouth.rest : DuoMouth.small,
          lean: .02,
        );
        palm(k, Side.left, 14, 62);
        k.arm(Side.right, knock ? 60 : 62, knock ? 40 : 44, bend: 7);
        if (i > 5 && i < 22) {
          final beat = (i - 6) % 6;
          if (beat < 4) k.stage.knock(60, 38, beat, r: 6);
        }
      })
      ..act(24, (k, t, i) {
        // Procura você de um lado e do outro.
        final gaze = keys(i, [
          (0, 0),
          (4, -2),
          (9, -2),
          (13, 2),
          (18, 2),
          (22, 0),
        ]);
        me(
          k,
          look: (gaze, 0),
          lean: gaze * .012,
          eyes: i > 20 ? DuoEyes.wide : DuoEyes.open,
          mouth: DuoMouth.line,
        );
        palm(k, Side.left, 14, 62);
        k.arm(Side.right, 52, 60, paw: DuoPaw.flat, bend: 6);
      })
      ..act(16, (k, t, i) {
        // Bafora no vidro.
        me(k, mouth: DuoMouth.big, eyes: DuoEyes.happy, lean: .1, nod: -1);
        final (mx, my) = k.mouth;
        k.stage.puff(
          mix(mx, 62, .4),
          my - 3,
          t * .8,
          size: 8,
          color: _Art.white,
        );
        fog(k, ease((i - 3) / 12) * 1.05, 0);
        palm(k, Side.left, 14, 62);
      })
      ..act(28, (k, t, i) {
        // Desenha.
        final drawn = keys(i, [(3, 0), (20, .99), (21, .99), (24, 1)]);
        final at = (drawn * (mark.length - 1)).floor().clamp(
          0,
          mark.length - 1,
        );
        final dot = i > 21;
        final (hx, hy) = dot ? (62, 48) : mark[at];
        me(
          k,
          look: ((hx - 50) / 9, (hy - 38) / 9),
          lean: .04,
          mouth: DuoMouth.small,
          eyes: DuoEyes.open,
        );
        fog(k, 1.05, dot ? (i > 23 ? 1 : .99) : drawn);
        palm(k, Side.left, 14, 62);
        k.arm(
          Side.right,
          mix(52, hx + 1, ease(i / 3)),
          mix(60, hy + 6, ease(i / 3)),
          paw: DuoPaw.point,
          bend: 7,
        );
      })
      ..act(34, (k, t, i) {
        // Aponta e espera.
        final point = i % 10 < 5;
        me(
          k,
          tilt: keys(i, [(4, 0), (9, .1), (26, .1), (31, 0)]),
          eyes: i > 14 && i < 24 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.rest,
        );
        fog(k, 1.05, 1, drip: t);
        palm(k, Side.left, 14, 62);
        k.arm(
          Side.right,
          52,
          point ? 62 : 60,
          paw: DuoPaw.point,
          turn: .5,
          bend: 5,
        );
      })
      ..act(30, (k, t, i) {
        // O embaçado some. Ele continua ali.
        final knock = i > 14 && (i - 15) % 6 < 2;
        me(
          k,
          look: i < 10 ? (2, 0) : (0, 0),
          mouth: i < 14 ? DuoMouth.line : DuoMouth.small,
          eyes: i > 8 && i < 14 ? DuoEyes.low : DuoEyes.open,
        );
        fog(k, 1.05 * (1 - ease(i / 13)), 1, drip: 1);
        palm(k, Side.left, 14, 62);
        k.arm(
          Side.right,
          knock ? 60 : 62,
          knock ? 40 : mix(60, 44, ease((i - 8) / 6)),
          bend: 7,
        );
        if (i > 14) {
          final beat = (i - 15) % 6;
          if (beat < 4) k.stage.knock(60, 38, beat, r: 6);
        }
      })
      ..act(16, (k, t, i) {
        me(k, eyes: DuoEyes.happy, mouth: DuoMouth.grin, tilt: .05);
        palm(k, Side.left, 14, 62 + (i % 6 < 3 ? 1 : 0));
        palm(k, Side.right, 56, 62 - (i % 6 < 3 ? 1 : 0));
      })
      ..act(12, (k, t, i) {
        final back = ease((i - 1) / 9);
        me(
          k,
          x: -12 * (1 - back),
          y: 7 * (1 - back),
          held: back,
          eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
        );
      });
  },
);

final _sign = DuoTale(
  'plaquinha',
  'Plaquinha',
  'Acha uma plaquinha embaixo do balcão, levanta e vira: sim ou não?',
  (r) {
    const x = 66;

    void paddle(
      DuoScene k,
      int side, {
      num up = 0,
      double turn = 0,
      double wide = 1,
      num at = x,
    }) {
      k.stage.put(
        () => k.stage.paddle(side),
        x: at,
        y: 48 - up,
        turn: turn,
        scaleX: wide,
      );
      k.arm(Side.right, at + sin(turn) * -8, 62 - up, bend: 5);
    }

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 0),
      num at = -14,
      num y = 0,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double blush = 0,
    }) => k.me(
      x: at,
      y: y,
      eyes: eyes,
      mouth: mouth,
      look: look,
      nod: nod,
      tilt: tilt,
      lean: lean,
      blush: blush,
    );

    r
      ..open()
      ..act(24, (k, t, i) {
        // Some atrás do balcão e revira tudo.
        final down = keys(i, [(1, 0), (7, 44), (17, 44), (23, 0)]);
        me(
          k,
          at: keys(i, [(0, 0), (7, -3), (23, -14)]),
          y: down + (i > 7 && i < 17 && i % 4 < 2 ? 1 : 0),
          eyes: i > 18 ? DuoEyes.happy : DuoEyes.open,
          look: (0, 2),
        );
        if (i > 17) paddle(k, 0, up: keys(i, [(17, -44), (23, 0)]));
        k.counter();
        if (i > 7 && i < 18) {
          for (var n = 0; n < 3; n++) {
            final age = ((i - 7 + n * 4) % 11) / 11;
            final px = 30 + n * 14 + age * (n - 1) * 14;
            final py = 72 - sin(age * pi) * 26;
            k.stage.put(
              () {
                switch (n) {
                  case 0:
                    k.stage.disc(0, 0, 3, 3, _Art.purple);
                  case 1:
                    k.stage.rect(-4, -1, 8, 3, _Art.paper);
                  default:
                    k.stage.rect(-2, -3, 4, 6, _Art.gold);
                }
              },
              x: px,
              y: py,
              turn: age * 6,
            );
          }
          k.stage.puff(46, 68, (i % 6) / 6, size: 8);
          k.counter();
        }
      })
      ..act(30, (k, t, i) {
        final wag = sin(i * .7) * .12;
        me(
          k,
          eyes: i % 20 > 13 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.grin,
          tilt: wag * .3,
        );
        k.counter();
        paddle(k, 0, turn: wag, up: i % 8 < 4 ? 1 : 0);
        k.arm(Side.left, 24, 71, paw: DuoPaw.flat);
      })
      ..act(8, (k, t, i) {
        // Vira.
        final wide = cos(t * pi);
        me(k, look: (2, 0), mouth: DuoMouth.small);
        k.counter();
        paddle(k, wide > 0 ? 0 : 1, wide: wide.abs() < .08 ? .08 : wide.abs());
        k.arm(Side.left, 24, 71, paw: DuoPaw.flat);
      })
      ..act(40, (k, t, i) {
        // Aponta um lado, aponta o outro, olha para você.
        final side = i < 13
            ? -1
            : i < 26
            ? 1
            : 0;
        final tap = i % 6 < 3 ? 1 : 0;
        me(
          k,
          look: side == 0 ? (0, 0) : (2, 0),
          mouth: side == 0 ? DuoMouth.rest : DuoMouth.small,
          eyes: i > 31 ? DuoEyes.wide : DuoEyes.open,
          lean: side == 0 ? 0 : .04,
          tilt: side == 0 ? .07 : 0,
        );
        k.counter();
        paddle(k, 1);
        k.arm(
          Side.left,
          side == 0 ? mix(66, 26, ease((i - 26) / 4)) : 64 + side * 6 + tap,
          side == 0 ? mix(46, 71, ease((i - 26) / 4)) : 47 - tap,
          paw: side == 0 ? DuoPaw.flat : DuoPaw.point,
          turn: side == 0 ? 0 : .5,
          bend: 2,
        );
      })
      ..act(34, (k, t, i) {
        // Apoia o queixo e espera.
        final (mx, my) = (k..me(x: -14, nod: 2)).mouth;
        k.stage.clear();
        me(
          k,
          nod: 2,
          tilt: -.07,
          eyes: i % 17 > 11 ? DuoEyes.half : DuoEyes.open,
          mouth: DuoMouth.line,
          look: (i % 17 > 11 ? 2 : 0, 0),
        );
        k.counter();
        paddle(k, 1, turn: sin(i * .2) * .04);
        k.arm(Side.left, mx - 8, my + 7, bend: 5);
      })
      ..act(8, (k, t, i) {
        final wide = cos(t * pi);
        me(k, look: (2, 0), mouth: DuoMouth.small);
        k.counter();
        paddle(k, wide > 0 ? 1 : 0, wide: wide.abs() < .08 ? .08 : wide.abs());
        k.arm(Side.left, 24, 71, paw: DuoPaw.flat);
      })
      ..act(24, (k, t, i) {
        // Aproxima a pergunta de você.
        final near = keys(i, [(0, 0), (7, 1), (17, 1), (23, 0)]);
        me(
          k,
          eyes: DuoEyes.wide,
          mouth: DuoMouth.grin,
          y: near * 3,
          lean: near * .05,
        );
        k.counter();
        k.stage.put(
          () => k.stage.paddle(0),
          x: 65,
          y: 48 + near * 5,
          scale: 1 + near * .25,
          turn: sin(i * .8) * .05,
        );
        k
          ..arm(Side.right, 65, 63 + near * 7, bend: 5)
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat);
      })
      ..act(12, (k, t, i) {
        me(k, eyes: DuoEyes.happy, mouth: DuoMouth.grin, at: mix(-14, 0, t));
        paddle(k, 0, up: -ease(t) * 46);
        k
          ..counter()
          ..arm(Side.left, mix(24, 30, t), 71, paw: DuoPaw.flat);
      })
      ..close();
  },
);

final _hands = DuoTale(
  'escolhas',
  'Uma em cada mão',
  'Mostra as duas opções, pesa uma contra a outra e espera você escolher.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 0),
      num y = -2,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double blush = 0,
    }) => k
      ..me(
        y: y,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        tilt: tilt,
        lean: lean,
        blush: blush,
      )
      ..counter();

    /// As duas opções, cada uma na sua mão, à altura [a] e [b].
    void both(
      DuoScene k,
      num a,
      num b, {
      double glowA = 0,
      double glowB = 0,
      num wide = 26,
    }) {
      final s = k.stage;
      for (final (side, up, color, glow) in [
        (Side.left, a, _Art.blue, glowA),
        (Side.right, b, _Art.ember, glowB),
      ]) {
        final x = 46 + side.sign * wide, y = 64 - up;
        if (glow > 0) {
          s.disc(
            x,
            y - 9,
            13,
            13,
            duoMix(color, _Art.bright, .4),
            alpha: glow * .35,
          );
        }
        s.put(() => s.orb(color, k.frame), x: x, y: y - 2);
        k.arm(side, x, y, paw: DuoPaw.flat, bend: 6);
        if (glow > .4) {
          for (var n = 0; n < 2; n++) {
            s.twinkle(
              x + (n.isEven ? -8 : 8),
              y - 13 + n * 7,
              (k.frame / 9 + n * .5) % 1,
            );
          }
        }
      }
    }

    r
      ..open()
      ..act(18, (k, t, i) {
        // Tira as duas de baixo do balcão.
        final up = keys(i, [(2, -26), (12, 6), (16, 3)]);
        k.me(
          y: keys(i, [(0, 0), (4, 5), (12, -2)]),
          eyes: i > 10 ? DuoEyes.happy : DuoEyes.open,
          look: (0, i < 10 ? 2 : 0),
        );
        both(k, up, up);
        k.counter();
        if (up > -2) both(k, up, up);
      });
    for (final side in Side.values) {
      r.act(26, (k, t, i) {
        // Apresenta uma, depois a outra.
        final lift = keys(i, [(0, 0), (7, 12), (20, 12), (25, 0)]);
        final a = 3 + (side == Side.left ? lift : -lift * .2);
        final b = 3 + (side == Side.right ? lift : -lift * .2);
        me(
          k,
          look: i < 12 ? (side.sign * 2, 0) : (0, 0),
          lean: side.sign * lift * .004,
          mouth: i > 11 && i < 20 ? DuoMouth.grin : DuoMouth.small,
          eyes: i > 11 && i < 20 ? DuoEyes.happy : DuoEyes.open,
        );
        both(
          k,
          a,
          b,
          glowA: side == Side.left ? lift / 12 : 0,
          glowB: side == Side.right ? lift / 12 : 0,
        );
      });
    }
    r
      ..act(40, (k, t, i) {
        // Pesa: ora uma, ora a outra.
        final swing = sin(i * .32) * 9 * (1 - t * .5);
        me(
          k,
          look: (
            swing > 2
                ? 2
                : swing < -2
                ? -2
                : 0,
            0,
          ),
          tilt: swing * -.008,
          mouth: DuoMouth.wavy,
          eyes: i % 20 > 15 ? DuoEyes.half : DuoEyes.open,
        );
        both(k, 5 - swing, 5 + swing);
      })
      ..act(16, (k, t, i) {
        // Não sabe. Quem sabe é você.
        final shrug = keys(i, [(0, 0), (4, 1), (12, 1), (15, 0)]);
        me(
          k,
          y: -2 - shrug * 2,
          nod: shrug * 4,
          eyes: DuoEyes.shut,
          mouth: DuoMouth.sad,
        );
        both(k, 5 + shrug * 5, 5 + shrug * 5, wide: 26 + shrug * 3);
      })
      ..act(24, (k, t, i) {
        // Oferece as duas para a frente.
        final near = keys(i, [(0, 0), (6, 1)]);
        me(
          k,
          eyes: i > 14 ? DuoEyes.happy : DuoEyes.wide,
          mouth: DuoMouth.grin,
          lean: 0,
          y: -2 + near * 3,
        );
        both(
          k,
          3 - near * 4,
          3 - near * 4,
          wide: 26 - near * 8,
          glowA: near * (i % 12 < 6 ? 1 : .3),
          glowB: near * (i % 12 < 6 ? .3 : 1),
        );
      })
      ..act(44, (k, t, i) {
        // Põe no balcão, apoia o queixo nas patas e espera.
        final (mx, my) = (k..me(y: 1, nod: 2)).mouth;
        k.stage.clear();
        final set = ease(i / 5);
        me(
          k,
          y: 1,
          nod: 2,
          tilt: sin(i * .14) * .05,
          eyes: i % 22 > 17 ? DuoEyes.happy : DuoEyes.open,
          blush: .5,
          look: (
            i > 24 && i < 34 ? (i < 29 ? -2 : 2) : 0,
            i > 24 && i < 34 ? 2 : 0,
          ),
        );
        for (final (x, color) in const [(16, _Art.blue), (76, _Art.ember)]) {
          k
            ..shade(x, 7)
            ..on(() => k.stage.orb(color, k.frame), x, up: (1 - set) * 5);
          k.stage.twinkle(x + 5, 57, (i / 12 + (x == 16 ? 0 : .5)) % 1);
        }
        k
          ..arm(Side.left, mix(28, mx - 9, set), mix(66, my + 7, set), bend: 7)
          ..arm(
            Side.right,
            mix(64, mx + 9, set),
            mix(66, my + 7, set),
            bend: 7,
          );
      })
      ..close((k) {
        for (final (x, color) in const [(16, _Art.blue), (76, _Art.ember)]) {
          k.on(() => k.stage.orb(color, k.frame), x);
        }
      });
  },
);
