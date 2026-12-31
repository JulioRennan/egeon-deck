import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Entregou: a tarefa inteira passou.
final doneTales = [_chest, _fireworks, _cake];

final _chest = DuoTale(
  'bau',
  'Baú',
  'Sopra o pó, gira a chave e mostra o que ficou pronto.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num y = -7,
      num nod = 0,
      double tilt = 0,
      double blush = 0,
      double lit = 0,
    }) {
      if (lit > 0) {
        k.stage.rays(46, 56, k.frame, lit);
      }
      k
        ..me(
          y: y,
          eyes: eyes,
          mouth: mouth,
          look: look,
          nod: nod,
          tilt: tilt,
          blush: blush,
        )
        ..counter();
      if (lit > 0) {
        k.stage
          ..disc(46, 54, 24, 14, _Art.goldLight, alpha: .22 * lit)
          ..disc(46, 58, 17, 9, _Art.goldLight, alpha: .3 * lit);
      }
    }

    void chest(DuoScene k, double open, {double turn = 0, num up = 0}) {
      k
        ..shade(46, 18)
        ..on(() => k.stage.chest(open), 46, turn: turn, up: up);
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(y: -7 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        chest(k, 0);
      })
      ..act(28, (k, t, i) {
        // Tem pó: ele sopra e espirra um pouco.
        final blow = i > 9 && i < 18;
        me(
          k,
          nod: i < 9
              ? -ease(i / 8) * 3
              : blow
              ? 2
              : 0,
          eyes: i > 6 && i < 18
              ? DuoEyes.shut
              : i > 21
              ? DuoEyes.half
              : DuoEyes.open,
          mouth: i < 9
              ? DuoMouth.open
              : blow
              ? DuoMouth.blow
              : DuoMouth.line,
        );
        chest(k, 0);
        for (var n = 0; n < 16; n++) {
          final x = 31 + n * 2, y = 49 - n % 3;
          final fly = i < 11 ? 0.0 : (i - 11) * (1.2 + duoNoise(n) * 1.5);
          if (fly > 34) continue;
          final side = x < 46 ? -1 : 1;
          k.stage.dot(
            x + side * fly,
            y - fly * .35 + sin(i + n) * .6,
            _Art.smoke,
            1 - fly / 34,
          );
        }
        if (blow) {
          k.stage
            ..puff(32 - (i - 9) * 1.6, 50, (i - 9) / 9, size: 6)
            ..puff(60 + (i - 9) * 1.6, 50, (i - 9) / 9, size: 6);
        }
        k
          ..arm(Side.left, 22, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 70, 70, paw: DuoPaw.flat);
      })
      ..act(30, (k, t, i) {
        // A chave.
        final (hx, hy) = route(i, [
          (0, 74, 70),
          (6, 72, 48),
          (14, 62, 63),
          (18, 57, 63),
        ]);
        final spin = keys(i, [(19, 0), (23, 1.4), (25, 1.4), (28, 3)]);
        me(
          k,
          look: (i < 14 ? 1 : 0, i < 8 ? 0 : 2),
          mouth: i > 18 ? DuoMouth.small : DuoMouth.rest,
          eyes: i > 18 ? DuoEyes.wide : DuoEyes.open,
        );
        chest(k, 0, turn: i > 25 ? sin(i * 2.0) * .03 : 0);
        k.stage.put(k.stage.key, x: hx - 6, y: hy, scale: 1, turn: pi + spin);
        k
          ..arm(Side.left, 22, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hx + 1, hy + 1, bend: 7);
        if (i > 24) k.stage.knock(46, 62, i - 25, r: 6, color: _Art.goldLight);
      })
      ..act(26, (k, t, i) {
        // Abre devagar, e a luz sai primeiro.
        final open = keys(i, [(2, 0), (8, .15), (12, .15), (18, 1)]);
        me(
          k,
          lit: open,
          eyes: open > .5 ? DuoEyes.star : DuoEyes.wide,
          mouth: open > .5 ? DuoMouth.big : DuoMouth.small,
          y: -7 - open * 3,
        );
        chest(k, open);
        final up = 8 * open;
        k
          ..arm(
            Side.left,
            28 - open * 10,
            60 - up,
            paw: i < 18 ? DuoPaw.flat : DuoPaw.open,
            bend: 5,
          )
          ..arm(
            Side.right,
            64 + open * 10,
            60 - up,
            paw: i < 18 ? DuoPaw.flat : DuoPaw.open,
            bend: 5,
          );
      })
      ..act(58, (k, t, i) {
        // A joia sobe girando e para nas mãos dele.
        final up = keys(i, [(0, -4), (16, 17), (58, 17)]);
        final wide = i < 18 ? cos(i * .7) : 1.0;
        final got = i > 18;
        me(
          k,
          lit: 1,
          y: -10 + (got ? 3 - (i % 8 < 4 ? 2 : 0) : 0),
          eyes: got ? DuoEyes.happy : DuoEyes.star,
          mouth: DuoMouth.big,
          blush: got ? .8 : 0,
        );
        chest(k, 1);
        final gy = 59 - up;
        k.stage
          ..disc(46, gy - 7, 15, 15, _Art.glass, alpha: .3)
          ..put(
            k.stage.gem,
            x: 46,
            y: gy,
            scaleX: wide.abs() < .1 ? .1 : wide.abs(),
            scale: 1.15,
          );
        k
          ..arm(
            Side.left,
            got ? 36 : 20,
            got ? gy - 2 : 52,
            paw: got ? DuoPaw.fist : DuoPaw.open,
            bend: 7,
          )
          ..arm(
            Side.right,
            got ? 56 : 72,
            got ? gy - 2 : 52,
            paw: got ? DuoPaw.fist : DuoPaw.open,
            bend: 7,
          );
        for (var n = 0; n < 5; n++) {
          k.stage.twinkle(
            16 + n * 15,
            18 + n * 17 % 31,
            (i / 14 + n * .22) % 1,
          );
        }
      })
      ..act(36, (k, t, i) {
        // Oferece para você.
        final near = keys(i, [(0, 0), (8, 1)]);
        me(
          k,
          lit: .8,
          y: -7 + near * 3,
          look: (0, 0),
          eyes: i > 14 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.grin,
          blush: .8,
        );
        chest(k, 1);
        final gy = 42 + near * 20;
        k.stage
          ..disc(46, gy - 8, 17, 17, _Art.glass, alpha: .3)
          ..put(k.stage.gem, x: 46, y: gy, scale: 1.15 + near * .5);
        k
          ..arm(Side.left, 35 - near * 3, gy - 2, bend: 6)
          ..arm(Side.right, 57 + near * 3, gy - 2, bend: 6);
        k.stage
          ..twinkle(38, gy - 16, (i / 10) % 1)
          ..twinkle(56, gy - 6, (i / 10 + .5) % 1);
      })
      ..close((k) => chest(k, k.sink > 20 ? .4 : 1));
  },
);

final _fireworks = DuoTale(
  'fogos',
  'Fogos',
  'Acende o pavio, tapa os ouvidos e assiste. O último desenha um certo no céu.',
  (r) {
    const x = 68;

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (2, 1),
      num at = -10,
      num y = 0,
      num nod = 0,
      double lean = 0,
      double blush = 0,
    }) => k
      ..me(
        x: at,
        y: y,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        lean: lean,
        blush: blush,
      )
      ..counter();

    void stand(DuoScene k) => k.on(() {
      k.stage
        ..rect(-5, -11, 11, 11, _Art.green)
        ..rect(-5, -11, 3, 11, _Art.greenLight)
        ..rect(-3, -15, 7, 4, _Art.greenDark);
    }, x);

    /// O pavio que sobra; [left] de 1 a 0.
    void fuse(DuoScene k, double left) {
      final s = k.stage;
      for (var n = 0; n < 14 * left; n++) {
        s.dot(x + 5 + n, 52 + sin(n * .5) * 3 + n * .5, _Art.paper);
      }
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(x: -10 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        k.on(() => k.stage.rocket(), x, up: 14);
        stand(k);
      })
      ..act(26, (k, t, i) {
        // Risca o fósforo e chega no pavio.
        final (hx, hy) = route(i, [
          (0, 52, 70),
          (5, 46, 62),
          (8, 54, 60),
          (12, 54, 52),
          (20, 76, 54),
        ]);
        final lit = i > 7;
        me(
          k,
          look: ((hx - 46) / 14, 1),
          mouth: i > 18 ? DuoMouth.small : DuoMouth.line,
          eyes: i > 18 ? DuoEyes.wide : DuoEyes.open,
          lean: keys(i, [(10, 0), (20, .05)]),
        );
        k.on(() => k.stage.rocket(), x, up: 14);
        stand(k);
        fuse(k, 1);
        if (lit) k.stage.disc(hx + 3, hy - 9, 8, 8, _Art.goldLight, alpha: .22);
        k.stage.put(
          () => k.stage.match(lit ? i : 0),
          x: hx + 3,
          y: hy - 6,
          turn: .3,
        );
        if (i == 7 || i == 8) {
          k.stage.knock(hx + 3, hy - 7, i - 7, r: 3, color: _Art.goldLight);
        }
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, hx + 6, hy + 2, bend: 7);
      })
      ..act(22, (k, t, i) {
        // O pavio corre; ele se abaixa e tapa os ouvidos.
        final duck = ease(i / 6);
        final left = 1 - t;
        final (cx, cy) = (k..me(x: -10, y: duck * 13)).spot(
          k.face.rig.middle,
          k.face.rig.eyes.first.$2,
        );
        k.stage.clear();
        me(
          k,
          y: duck * 13 + (i % 3 == 0 ? 1 : 0),
          eyes: i < 4 ? DuoEyes.wide : DuoEyes.tight,
          mouth: DuoMouth.wavy,
          look: (2, 0),
        );
        k.on(() => k.stage.rocket(), x + (i > 14 ? i % 2 : 0), up: 14);
        stand(k);
        fuse(k, left);
        final fx = x + 5 + 14 * left;
        for (var n = 0; n < 5; n++) {
          final a = n * 1.3 + i;
          k.stage.dot(
            fx + cos(a) * 3,
            52 + sin(fx - x - 5) * 1.4 + 7 * left + sin(a) * 3,
            n.isEven ? _Art.goldLight : _Art.ember,
          );
        }
        k
          ..arm(Side.left, cx - 15, cy + 1, paw: DuoPaw.flat, bend: 7)
          ..arm(Side.right, cx + 15, cy + 1, paw: DuoPaw.flat, bend: 7);
      })
      ..act(14, (k, t, i) {
        // Fiu…
        final up = i * i * .55;
        me(
          k,
          y: mix(13, 0, ease(i / 8)),
          look: (i < 7 ? 2 : 1, -2),
          eyes: DuoEyes.wide,
          mouth: DuoMouth.small,
        );
        stand(k);
        k.stage.put(
          () => k.stage.rocket(lit: true, beat: i),
          x: x - i * .4,
          y: 60 - up,
          turn: -.03 * i,
        );
        for (var n = 0; n < 9; n++) {
          final age = i - n * .8;
          if (age > 0) k.stage.puff(x - n * .6, 62 - n * 7, age / 9, size: 4);
        }
        k
          ..arm(Side.left, 24, 68, paw: DuoPaw.flat)
          ..arm(Side.right, 50, 68, paw: DuoPaw.flat);
      });
    void show(DuoScene k, List<(num, num, int, int, num)> fires, int i) {
      for (final (fx, fy, color, from, size) in fires) {
        final age = (i - from) / 20;
        if (age > 0 && age < .3) {
          k.stage.disc(fx, fy, 30, 30, color, alpha: .16);
        }
        k.stage.burst(fx, fy, age, color, size: size);
      }
    }

    const fires = [
      (22, 26, _Art.redLight, 0, 24), (70, 24, _Art.blueLight, 10, 26), //
      (46, 14, _Art.greenLight, 20, 25), (17, 36, _Art.purpleLight, 30, 22), //
      (76, 38, _Art.pink, 37, 22), (50, 16, _Art.goldLight, 46, 30),
    ];
    r
      ..act(68, (k, t, i) {
        // Um estouro atrás do outro, e a luz bate no rosto.
        final last = fires.lastWhere((f) => f.$4 <= i);
        show(k, [
          for (final (n, f) in fires.indexed)
            if (n.isEven) f,
        ], i);
        me(
          k,
          at: mix(-10, 0, ease(i / 10)),
          look: ((last.$1 - 46) / 14, -2),
          eyes: i % 20 > 10 ? DuoEyes.star : DuoEyes.wide,
          mouth: DuoMouth.big,
          y: 9 * ease(i / 10) - (i % 10 < 3 ? 2 : 0),
        );
        show(k, [
          for (final (n, f) in fires.indexed)
            if (n.isOdd) f,
        ], i);
        final since = i - last.$4;
        if (since < 4) {
          k.stage.disc(46, 44, 40, 40, last.$3, alpha: .16 - since * .04);
        }
        k
          ..arm(Side.left, 24, 58, paw: DuoPaw.open)
          ..arm(Side.right, 68, 58, paw: DuoPaw.open);
      })
      ..act(56, (k, t, i) {
        // O último desenha o "feito" no céu.
        final grown = ease(i / 9), fade = 1 - ease((i - 42) / 13);
        const path = [(-15, 0), (-5, 10), (16, -12)];
        k.stage.disc(46, 24, 34, 30, _Art.greenLight, alpha: .14 * fade);
        me(
          k,
          at: 0,
          look: (0, -2),
          y: 9 - (i > 12 && i % 8 < 4 ? 2 : 0),
          eyes: i > 14 ? DuoEyes.happy : DuoEyes.star,
          mouth: DuoMouth.big,
          blush: .7,
        );
        for (var n = 0; n < 24; n++) {
          final u = n / 23 * 2;
          final (x0, y0) = path[u.floor().clamp(0, 1)];
          final (x1, y1) = path[u.floor().clamp(0, 1) + 1];
          final v = u - u.floor().clamp(0, 1);
          final px = 46 + mix(x0, x1, v) * grown,
              py = 17 + mix(y0, y1, v) * grown + (1 - fade) * 9;
          k.stage
            ..disc(px, py, 1.8, 1.8, _Art.greenLight, alpha: fade * .8)
            ..dot(
              px,
              py,
              _Art.white,
              fade * (duoNoise(n, i ~/ 2) > .25 ? 1 : .4),
            );
        }
        final clap = i % 6 < 3;
        k
          ..arm(Side.left, clap ? 42 : 34, 62, paw: DuoPaw.open)
          ..arm(Side.right, clap ? 50 : 58, 62, paw: DuoPaw.open);
      })
      ..close(stand);
  },
);

final _cake = DuoTale(
  'bolo',
  'Bolo com vela',
  'Acende a velinha, faz um pedido, sopra e come a primeira fatia.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num y = -9,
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

    void cake(
      DuoScene k, {
      int flame = 0,
      bool candle = true,
      bool cut = false,
    }) {
      k
        ..shade(46, 18)
        ..on(() => k.stage.cake(cut: cut), 46);
      if (candle) {
        if (flame > 0) k.stage.disc(46, 45, 14, 14, _Art.goldLight, alpha: .2);
        k.on(() => k.stage.candle(flame), cut ? 40 : 46, up: 14);
      }
    }

    /// A tampa de vidro que cobre o bolo.
    void dome(DuoScene k, num up, double alpha, [num side = 0]) => k.on(
      () => k.stage
        ..disc(0, -10, 18, 16, _Art.steelLight, keep: (_, y) => y < 0)
        ..disc(-2, -11, 14, 12, _Art.white, keep: (x, y) => x < -4 && y < -6)
        ..rect(-18, -3, 36, 3, _Art.steel)
        ..disc(0, -28, 2.4, 2, _Art.gold),
      46 + side,
      up: up,
      alpha: alpha,
    );

    r
      ..act(10, (k, t, i) {
        k
          ..me(y: -9 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        dome(k, 0, 1);
      })
      ..act(22, (k, t, i) {
        // Levanta a tampa: surpresa.
        final up = keys(i, [(4, 0), (13, 34)]);
        final away = keys(i, [(12, 0), (21, 70)]);
        me(
          k,
          eyes: i > 9 ? DuoEyes.star : DuoEyes.open,
          mouth: i > 9 ? DuoMouth.big : DuoMouth.grin,
          y: -9,
        );
        cake(k);
        if (away < 66) dome(k, up, 1, away);
        k
          ..arm(Side.left, 24, 66, paw: DuoPaw.open)
          ..arm(
            Side.right,
            min(76, 46 + away),
            max(26, 44 - up + away * .3),
            bend: 8,
          );
        for (var n = 0; n < 4; n++) {
          k.stage.twinkle(30 + n * 11, 50 - n % 2 * 8, (i - 9 - n * 2) / 8);
        }
      })
      ..act(20, (k, t, i) {
        // Acende.
        final (hx, hy) = route(i, [
          (0, 72, 66),
          (9, 52, 44),
          (13, 52, 44),
          (19, 74, 68),
        ]);
        me(k, look: (0, 2), mouth: DuoMouth.line);
        cake(k, flame: i > 11 ? i : 0);
        k.stage.put(
          () => k.stage.match(i < 15 ? i + 1 : 0),
          x: hx - 3,
          y: hy - 2,
        );
        if (i > 15) k.stage.puff(hx - 3, hy - 5, (i - 15) / 5, size: 3);
        k
          ..arm(Side.left, 22, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hx + 5, hy + 6, bend: 7);
      })
      ..act(38, (k, t, i) {
        // O pedido, de olhos fechados.
        me(
          k,
          eyes: i > 3 && i < 33 ? DuoEyes.low : DuoEyes.open,
          mouth: i > 3 ? DuoMouth.rest : DuoMouth.line,
          nod: 1,
          tilt: sin(i * .2) * .04,
          blush: .5,
        );
        cake(k, flame: i + 1);
        k
          ..arm(Side.left, 24, 62, bend: 4)
          ..arm(Side.right, 68, 62, bend: 4);
        for (var n = 0; n < 3; n++) {
          final up = (i * .9 + n * 9) % 27;
          if (i > 5) {
            k.stage.float(
              n == 1 ? DuoSign.heart : DuoSign.note,
              n == 1 ? _Art.redLight : _Art.goldLight,
              const [14, 79, 21][n] + sin(i * .3 + n) * 2,
              40 - up,
              alpha: 1 - up / 27,
            );
          }
        }
      })
      ..act(20, (k, t, i) {
        // Enche o peito e sopra.
        final blow = i > 9;
        me(
          k,
          y: -9 - (blow ? 0 : ease(i / 9) * 3),
          nod: blow ? 4 : -ease(i / 9) * 3,
          eyes: DuoEyes.tight,
          mouth: blow ? DuoMouth.blow : DuoMouth.open,
          blush: blow ? 1 : .4,
        );
        cake(k, flame: i < 13 ? i + 1 : 0);
        if (blow) {
          for (var n = 0; n < 4; n++) {
            k.stage.line(
              43 + n * 2,
              40 + (i - 10) * 1.4 + n,
              43 + n * 2,
              43 + (i - 10) * 1.4 + n,
              _Art.white,
              alpha: 1 - (i - 10) / 11,
            );
          }
        }
        if (i > 12) k.stage.steam(46, 45, i, alpha: .9);
        k
          ..arm(Side.left, 24, 66, paw: DuoPaw.flat)
          ..arm(Side.right, 68, 66, paw: DuoPaw.flat);
      })
      ..act(40, (k, t, i) {
        me(
          k,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          blush: 1,
          look: (0, 0),
          y: -9 - (i % 8 < 4 ? 3 : 0),
        );
        cake(k);
        k
          ..arm(
            Side.left,
            20,
            44 + (i % 8 < 4 ? -4 : 0),
            paw: DuoPaw.open,
            bend: 7,
          )
          ..arm(
            Side.right,
            72,
            44 + (i % 8 < 4 ? -4 : 0),
            paw: DuoPaw.open,
            bend: 7,
          );
        k.stage.confetti(i + 6, count: 34);
      })
      ..act(44, (k, t, i) {
        // A primeira fatia é dele.
        final (mx, my) = (k..me(y: -9)).mouth;
        k.stage.clear();
        final eat = i > 14;
        me(
          k,
          eyes: eat ? DuoEyes.happy : DuoEyes.open,
          mouth: i > 11 && i < 15
              ? DuoMouth.big
              : eat
              ? DuoMouth.chew
              : DuoMouth.rest,
          blush: eat ? .8 : 0,
        );
        cake(k, cut: true, candle: false);
        final (hx, hy) = route(i, [
          (0, 56, 64),
          (4, 58, 60),
          (12, mx + 8, my + 11),
          (18, 70, 68),
        ]);
        if (!eat) {
          k.stage.put(
            () {
              k.stage
                ..poly([(-6, 0), (6, 0), (6, -7), (-6, -4)], _Art.cake)
                ..rect(-3, -4, 9, 2, _Art.red)
                ..poly([(-6, -4), (6, -7), (6, -9), (-6, -6)], _Art.pinkLight);
            },
            x: hx - 5,
            y: hy - 1,
          );
        }
        k
          ..arm(Side.left, 24, 68, paw: DuoPaw.flat)
          ..arm(Side.right, hx, hy, bend: 7);
        if (eat && i < 38) {
          // Sobrou cobertura no nariz.
          k.stage.disc(mx - 1, my - 5, 2, 1.6, _Art.pinkLight);
        }
        k.stage.confetti(i + 46, count: 34);
      })
      ..close((k) => cake(k, cut: true, candle: false));
  },
);
