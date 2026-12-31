import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_quirks.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Grifo: metade águia, metade gato. Ganhou o gato.
final lightDotTale = DuoTale(
  'pontinho-de-luz',
  'Pontinho de luz',
  'Caça um pontinho vermelho pelo balcão, até ele parar no próprio bico.',
  (r) {
    void light(DuoScene k, num x, num y, int i) => k.stage
      ..disc(x, y, 6.4, 5, _Art.laser, alpha: .3)
      ..disc(x, y, 4, 3.4, _Art.laser, alpha: .5)
      ..disc(x, y, 2.4, 2.4, _Art.laserLight)
      ..disc(x, y, 1, 1, _Art.white, alpha: i % 4 < 2 ? 1 : .7);

    void hands(DuoScene k, {num left = 71, num right = 71}) => k
      ..arm(Side.left, 24, left, paw: DuoPaw.flat)
      ..arm(Side.right, 68, right, paw: DuoPaw.flat);

    // O tapa: a pata sobe, desce no ponto, e o ponto já não está.
    void slap(DuoScene k, Side side, num x, num i) => k.arm(
      side,
      x,
      keys(i, [(0, 60), (2, 52), (4, 73), (9, 73)]),
      paw: DuoPaw.flat,
      bend: 7,
    );

    r
      ..open(null, -6)
      ..act(20, (k, t, i) {
        final x = 78 + sin(i * .8) * 1.4;
        final seen = i > 8;
        k.sit(
          eyes: seen ? DuoEyes.wide : DuoEyes.half,
          look: seen ? (3, 2) : (-1, 0),
          turn: seen ? 1 : 0,
        );
        hands(k);
        if (i > 3) light(k, x, 74, i);
      })
      ..act(24, (k, t, i) {
        // O rebolado antes do bote.
        final (x, y) = route(i, [
          (0, 78, 74),
          (8, 50, 75),
          (15, 58, 74),
          (23, 54, 75),
        ]);
        k.sit(
          y: -3,
          x: i > 11 ? (i % 4 < 2 ? 2 : -2) : 0,
          eyes: DuoEyes.wide,
          look: (((x - 46) / 9).round(), 2),
          nod: i > 11 ? 3 : 1,
          bend: wings(i > 11 ? (i % 4 < 2 ? 2 : 0) : 0),
        );
        light(k, x, y, i);
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 66, 71, paw: DuoPaw.flat);
      });
    // Quatro botes, nenhum acerto.
    const hits = [
      (54, 22, Side.right),
      (22, 70, Side.left),
      (70, 34, Side.right),
      (34, 60, Side.left),
    ];
    for (final (n, (from, to, side)) in hits.indexed) {
      r.act(9, (k, t, i) {
        final x = i < 4 ? from.toDouble() : mix(from, to, ease((i - 3) / 3));
        k.sit(
          y: -4,
          nod: i > 3 ? 3 : 0,
          x: (from - 46) / 12,
          eyes: i > 3 ? DuoEyes.tight : DuoEyes.wide,
          look: (((x - 46) / 9).round(), 2),
          bend: wings(n.isOdd ? 4 : 2),
        );
        light(k, x, 75, i);
        slap(k, side, from, i);
        side == Side.left
            ? k.arm(Side.right, 70, 71, paw: DuoPaw.flat)
            : k.arm(Side.left, 22, 71, paw: DuoPaw.flat);
        if (i > 3) k.stage.knock(from, 72, i - 4, r: 8);
      });
    }
    r
      ..act(22, (k, t, i) {
        // Pegou? Espia embaixo da pata.
        final lift = i > 10 ? 6 * ease((i - 10) / 4) : 0;
        k.sit(
          y: -3,
          nod: 3,
          eyes: i < 11 ? DuoEyes.happy : DuoEyes.wide,
          look: (1, 2),
          tilt: i > 11 ? .05 : 0,
        );
        k
          ..arm(Side.left, 40, 71 - lift, paw: DuoPaw.flat)
          ..arm(Side.right, 58, 71 - lift, paw: DuoPaw.flat);
        if (i > 14) k.stage.float(DuoSign.ask, _Art.goldLight, 74, 18, cell: 2);
      })
      ..act(24, (k, t, i) {
        // Está no bico.
        k.sit(
          eyes: i < 8 ? DuoEyes.open : DuoEyes.wide,
          look: i < 8 ? (-2, 0) : (0, 3),
          mouth: DuoMouth.rest,
        );
        hands(k);
        final (mx, my) = k.mouth;
        light(k, mx, my - 1, i);
        if (i > 9 && i < 20) {
          k.stage.float(DuoSign.alert, _Art.redLight, 74, 18, cell: 2);
        }
      })
      ..act(26, (k, t, i) {
        final hit = i > 3;
        k.sit(
          eyes: hit ? (i < 7 ? DuoEyes.tight : DuoEyes.dizzy) : DuoEyes.wide,
          nod: hit && i < 7 ? 3 : 0,
          turn: i > 7 ? sin(i * .7) * 2 : 0,
          bend: wings(hit && i < 9 ? 6 : 0),
        );
        final (mx, my) = k.mouth;
        final down = ease(span(i, 7, 13));
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 3 ? 72 : mix(mx + 2, 68, down),
            i < 3 ? 40 : mix(my, 71, down),
            paw: DuoPaw.flat,
            bend: 9,
          );
        if (hit) k.stage.knock(mx, my, i - 4, r: 12);
        final (cx, cy) = k.crown;
        for (var n = 0; n < 3; n++) {
          final a = i * .45 + n * 2.1;
          if (i > 7) {
            k.stage.twinkle(cx + cos(a) * 19, cy + 5 + sin(a) * 4, .45);
          }
        }
      })
      ..act(34, (k, t, i) {
        // Não aconteceu. Ajeita as penas e olha para o outro lado.
        final (x, y) = route(i, [
          (0, 82, 40),
          (14, 78, 60),
          (24, 74, 75),
          (33, 90, 78),
        ]);
        final peek = i > 16 && i < 28;
        k.sit(
          eyes: DuoEyes.half,
          look: peek ? (3, 1) : (-2, -1),
          nod: -1,
          turn: peek ? 0 : -1,
        );
        final pat = sin(i * .7) * 2;
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 15 ? 56 + pat : 68,
            i < 15 ? 60 + pat : 71,
            paw: DuoPaw.flat,
          );
        light(k, x, y, i);
        if (i < 14) {
          k.stage.float(
            DuoSign.note,
            _Art.goldLight,
            26 - i * .4,
            22 - i * .7,
            alpha: 1 - t,
          );
        }
      })
      ..close(null, -6);
  },
);

/// Pégaso: vai ali e já volta.
final flyAroundTale = DuoTale(
  'voltinha',
  'Voltinha',
  'Sai voando por cima, passa pequenininho ao longe e volta com uma nuvem na cabeça.',
  (r) {
    void cloud(
      DuoScene k,
      num x,
      num y, {
      double scale = 1,
      double alpha = 1,
    }) => k.stage.put(
      () => k.stage
        ..disc(-8, 0, 7, 5, _Art.white)
        ..disc(8, 0, 7, 5, _Art.white)
        ..disc(0, -4, 9, 7, _Art.white)
        ..rect(-12, 1, 25, 4, _Art.white)
        ..rect(-10, 3, 21, 2, _Art.smoke),
      x: x,
      y: y,
      scale: scale,
      alpha: alpha,
    );

    DuoBend flap(int i, [double strong = 1]) =>
        wings(6 + sin(i * 1.1) * 9 * strong, left: 24, right: 67);

    // Ele de longe, entre as nuvens.
    void far(
      DuoScene k,
      int i,
      num x,
      num y,
      double scale, {
      double turn = 0,
    }) => k.stage.put(
      () => k.me(
        x: -46,
        y: -46,
        stool: false,
        eyes: DuoEyes.happy,
        mouth: DuoMouth.open,
        bend: flap(i),
      ),
      x: x,
      y: y,
      scale: scale,
      turn: turn,
      outline: false,
    );

    void feathers(DuoScene k, int i, {int from = 0}) {
      for (var n = 0; n < 4; n++) {
        final age = span(i, from + n * 3, from + 34 + n * 3);
        if (age <= 0 || age >= 1) continue;
        k.stage.put(
          () => k.stage.feather(_Art.white),
          x: 24 + n * 15 + sin(age * 9 + n) * 6,
          y: 4 + age * 70,
          turn: sin(age * 9 + n),
          alpha: 1 - span(age, .85, 1),
        );
      }
    }

    r
      ..open(null, -4)
      ..act(20, (k, t, i) {
        // Olha para cima, dobra as pernas.
        final crouch = ease(span(i, 9, 18));
        k.sit(
          y: -4 + crouch * 7,
          look: (0, -2),
          eyes: i > 9 ? DuoEyes.tight : DuoEyes.open,
          mouth: i > 9 ? DuoMouth.line : DuoMouth.grin,
          bend: wings(-3 * crouch, left: 24, right: 67),
        );
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 68, 71, paw: DuoPaw.flat);
      })
      ..act(12, (k, t, i) {
        k.sit(
          y: 3 - t * t * 108,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          bend: flap(i),
          stool: false,
        );
        if (i < 6) {
          k.stage.knock(46, 74, i, r: 22);
          for (final s in [-1, 1]) {
            k.stage.puff(46 + s * (12 + i * 5), 72, i / 7, size: 9);
          }
        }
      })
      ..act(18, (k, t, i) {
        k.counter();
        feathers(k, i);
      })
      ..act(34, (k, t, i) {
        // Passa longe, da direita para a esquerda, com um rodopio na volta.
        cloud(k, 76 + i * .2, 15, scale: .8);
        cloud(k, 14 + i * .3, 47);
        far(k, i, 104 - t * 116, 34 - sin(t * pi) * 10, .36, turn: -.15);
        k.counter();
        feathers(k, i + 18);
      })
      ..act(36, (k, t, i) {
        cloud(k, 82 + i * .2, 15, scale: .8);
        cloud(k, 24 + i * .3, 47);
        final spin = i > 11 && i < 25 ? (i - 11) / 14 * pi * 2 : 0.0;
        far(k, i, -14 + t * 122, 38 - sin(t * pi) * 12, .54, turn: .12 + spin);
        k.counter();
        if (i > 11 && i < 28) {
          k.stage.float(DuoSign.note, _Art.goldLight, 58, 12, alpha: .9);
        }
      })
      ..act(12, (k, t, i) {
        k.counter();
        // A sombra dele chega antes.
        k.stage.disc(46, 76, 4 + t * 26, 2, _Art.woodDeep, alpha: .2 + t * .3);
      })
      ..act(14, (k, t, i) {
        final y = i < 5
            ? -100 + (i / 4) * 102
            : 2 - sin(span(i, 5, 13) * pi) * 5;
        k.sit(
          y: y,
          eyes: DuoEyes.tight,
          mouth: DuoMouth.wavy,
          tall: i == 5 ? .92 : 1,
          wide: i == 5 ? 1.08 : 1,
          bend: wings(i < 5 ? 14 : 3, left: 24, right: 67),
        );
        cloud(k, 48, i < 5 ? y + 12 : 13 + (y - 2));
        if (i < 5) {
          // Outra por baixo: sem ela aparece onde o retrato termina.
          for (var n = -3; n <= 3; n++) {
            k.stage.disc(46 + n * 11, y + 86, 9, 8, _Art.white);
          }
        }
        if (i > 3) {
          k.stage.knock(46, 74, i - 4, r: 26);
          for (final s in [-1, 1]) {
            k.stage.puff(
              46 + s * (16 + (i - 4) * 4),
              71,
              span(i, 4, 13),
              size: 10,
            );
          }
        }
      })
      ..act(24, (k, t, i) {
        // A nuvem veio junto. E está garoando.
        k.sit(
          y: 1,
          eyes: i < 14 ? DuoEyes.open : DuoEyes.wide,
          look: i < 14 ? (i < 7 ? -1 : 1, 0) : (0, -3),
          mouth: DuoMouth.small,
        );
        cloud(k, 48, 11);
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 68, 71, paw: DuoPaw.flat);
        k.stage.rain(38, 60, 17, 40, i, count: 6);
      })
      ..act(30, (k, t, i) {
        // Se sacode, a nuvem vira pó e ele fica todo contente.
        final shake = i < 12;
        k.sit(
          y: 1 - (i > 13 ? (i % 8 < 4 ? 2 : 0) : 0),
          eyes: shake ? DuoEyes.tight : DuoEyes.happy,
          mouth: shake ? DuoMouth.line : DuoMouth.open,
          turn: shake ? (i % 4 < 2 ? 3 : -3) : 0,
          blush: i > 12 ? 1 : 0,
          bend: wings(shake ? 0 : 3, left: 24, right: 67),
        );
        if (i < 9) cloud(k, 48 + (i % 4 < 2 ? 5 : -5), 11, alpha: 1 - i / 9);
        for (var n = 0; n < 7; n++) {
          final a = n / 7 * pi * 2, age = span(i, 5, 17);
          k.stage.puff(
            48 + cos(a) * age * 30,
            12 + sin(a) * age * 16,
            age,
            color: _Art.white,
            size: 8,
          );
        }
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 68, 71, paw: DuoPaw.flat);
      })
      ..close(null, 1);
  },
);

/// Besouro: quem empurra bolinha a vida toda um dia acerta.
final sunBallTale = DuoTale(
  'bolinha-que-vira-sol',
  'Bolinha que vira sol',
  'Empurra uma bolinha de um lado para o outro. Ela cresce até nascer.',
  (r) {
    void ball(
      DuoScene k,
      num x,
      num radius,
      double roll, {
      num up = 0,
      double hot = 0,
    }) {
      k
        ..shade(x, radius * .8)
        ..on(
          () {
            final base = duoMix(_Art.clay, _Art.goldLight, hot);
            k.stage
              ..disc(0, 0, radius, radius, base)
              ..disc(
                -radius * .3,
                -radius * .3,
                radius * .5,
                radius * .5,
                duoMix(base, _Art.bright, .22),
              );
            for (var n = 0; n < 6; n++) {
              final a = n * 1.05 + roll;
              k.stage.disc(
                cos(a) * radius * .62,
                sin(a) * radius * .62,
                1.4,
                1.4,
                duoMix(duoMix(_Art.clayDark, _Art.ember, hot), base, .2),
              );
            }
          },
          x,
          up: radius + up,
        );
    }

    // Um empurrão: vai de um lado ao outro e volta maior.
    void push(num from, num to, num small, num big) => r.act(24, (k, t, i) {
      final x = mix(from, to, ease(t)), radius = mix(small, big, t);
      final right = to > from;
      k.sit(
        x: (x - 46) * .25,
        y: -4 - (i % 4 < 2 ? 1 : 0),
        lean: right ? .06 : -.06,
        eyes: DuoEyes.tight,
        mouth: DuoMouth.line,
        look: (right ? 2 : -2, 2),
      );
      ball(k, x, radius, (x - 46) / radius);
      final near = x - (right ? 1 : -1) * (radius + 2);
      // Só empurra a mão que alcança; a outra fica no balcão, longe da bola.
      for (final side in Side.values) {
        final from = 44 + side.sign * 20, rest = 44 + side.sign * 24;
        if ((near - from).abs() < 30) {
          k.arm(side, near, 73 - radius, paw: DuoPaw.flat);
        } else if ((x - rest).abs() > radius + 9) {
          k.arm(side, rest, 71, paw: DuoPaw.flat);
        }
      }
      for (var n = 0; n < 2; n++) {
        k.stage.puff(
          near - (right ? 5 : -5) - n * 4,
          72,
          ((i + n * 5) % 10) / 10,
          color: _Art.dust,
          size: 5,
        );
      }
    });

    r
      ..open((k) => ball(k, 22, 4, 0, up: k.sink * -1), -4)
      ..act(14, (k, t, i) {
        k.sit(y: -4, look: (-3, 2), eyes: DuoEyes.happy, mouth: DuoMouth.grin);
        ball(k, 22, 4, 0);
        k
          ..arm(Side.left, 34, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 62, 70, paw: DuoPaw.flat);
      });
    push(22, 68, 4, 8);
    push(68, 24, 8, 12);
    push(24, 46, 12, 15);
    r
      ..act(16, (k, t, i) {
        // Limpa o suor. É grande, hein?
        k.sit(
          y: -8,
          eyes: i < 10 ? DuoEyes.shut : DuoEyes.open,
          mouth: i < 10 ? DuoMouth.open : DuoMouth.small,
          look: (0, 2),
        );
        ball(k, 46, 15, 0);
        final (cx, cy) = k.crown;
        k
          ..arm(Side.left, 30, 60, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 10 ? cx + 12 + sin(i * .9) * 3 : 62,
            i < 10 ? cy + 17 : 60,
            paw: DuoPaw.flat,
            bend: 10,
          );
        if (i < 10) {
          k.stage.disc(cx + 20 + i, cy + 14 + i, 1.2, 1.6, _Art.blueLight);
        }
      })
      ..act(26, (k, t, i) {
        // Esquenta por dentro.
        final hot = ease(t), shake = i > 6 ? (i.isEven ? 1 : -1) : 0;
        k.stage.disc(
          46,
          60,
          40 * hot,
          34 * hot,
          _Art.goldLight,
          alpha: .22 * hot,
        );
        k.sit(
          y: -8,
          eyes: i < 12 ? DuoEyes.wide : DuoEyes.star,
          mouth: i < 12 ? DuoMouth.small : DuoMouth.big,
          look: (0, 2),
        );
        ball(k, 46 + shake, 15, 0, hot: hot);
        k
          ..arm(Side.left, 24, 66 - hot * 8, paw: DuoPaw.open)
          ..arm(Side.right, 68, 66 - hot * 8, paw: DuoPaw.open);
      })
      ..act(40, (k, t, i) {
        // E nasce: passa na frente dele, sobe e clareia tudo.
        final up = ease(span(i, 2, 34));
        final (x, y) = (46.0, 57 - up * 78);
        final dawn = min(up, 1 - span(i, 30, 39));
        k.stage
          ..rect(0, 0, 92, 72, _Art.emberLight, .24 * dawn)
          ..rays(x, max(4, y), i, .65 * (1 - span(i, 34, 39)))
          ..disc(x, y, 30, 30, _Art.goldLight, alpha: .22);
        k.sit(
          y: -8 + up * 4,
          eyes: i < 26 ? DuoEyes.star : DuoEyes.happy,
          mouth: DuoMouth.big,
          look: (0, -2),
          blush: 1,
        );
        k.stage.put(
          () {
            k.stage
              ..disc(0, 0, 15, 15, _Art.goldLight)
              ..disc(-4, -4, 7, 7, _Art.white, alpha: .5);
          },
          x: x,
          y: y,
        );
        k
          ..arm(Side.left, 22 - up * 4, 58 - up * 22, paw: DuoPaw.open)
          ..arm(Side.right, 70 + up * 4, 58 - up * 22, paw: DuoPaw.open);
      })
      ..close(null, -4);
  },
);
