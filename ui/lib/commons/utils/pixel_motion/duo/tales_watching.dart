import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Acompanhando a bancada: é onde ele passa mais tempo, então tem mais
/// histórias.
final watchingTales = [_ball, _tea, _fishing, _cards];

final _ball = DuoTale(
  'bola',
  'Bola de cristal',
  'Olha o time trabalhando dentro da bola e acode quem se enrola.',
  (r) {
    const x = 65, y = 51, size = 13;

    void inside(DuoScene k, int who, int i, bool trouble) {
      final s = k.stage;
      bool within(int px, int py) =>
          (px - x) * (px - x) + (py - y) * (py - y) < 11.6 * 11.6;
      void put(void Function() draw, num dx, num dy, [double turn = 0]) =>
          s.put(draw, x: x + dx, y: y + dy + k.sink, turn: turn, keep: within);
      s.disc(x, y + 9, 10, 3, duoMix(_Art.night, _Art.gold, .5), keep: within);
      final hit = i % 8 < 4;
      switch (who) {
        case 0:
          put(
            () {
              s
                ..rect(-3, -4, 7, 2, _Art.steelLight)
                ..rect(-1, -2, 3, 2, _Art.steel);
            },
            6,
            9,
          );
          put(() => s.helper(0, arm: !hit), -3, 9);
          put(
            () => s
              ..line(0, 0, 0, -5, _Art.woodLight)
              ..rect(-2, -7, 4, 2, _Art.steelLight),
            hit ? 3 : 1,
            hit ? 6 : 1,
            hit ? 1.2 : -.3,
          );
          if (i % 8 < 2) {
            for (var n = 0; n < 4; n++) {
              s.dot(
                x + 5 + n * 2 - 3,
                y + 2 - n % 2 * 2 - i % 8,
                _Art.goldLight,
              );
            }
          }
        case 1:
          put(() => s.helper(1, arm: hit), -4, 9);
          put(() => s.rect(-4, -4, 9, 4, _Art.woodLight), 5, 10);
          put(() => s.rect(-3, -1, 6, 1, _Art.paper), 5, 6);
          put(() => s.line(0, 0, 2, -4, _Art.white), 3 + i ~/ 3 % 4, 4);
        default:
          put(() => s.helper(2, scared: trouble, arm: trouble && hit), -5, 9);
          put(
            () {
              s
                ..disc(0, -4, 5, 4, _Art.steelDark)
                ..rect(-5, -8, 10, 2, _Art.steel);
            },
            5,
            10,
          );
          for (var n = 0; n < (trouble ? 9 : 3); n++) {
            final up = (i * (trouble ? 1.2 : .5) + n * 2.3) % (trouble ? 9 : 5);
            s.disc(
              x + 1 + n % 5 * 2,
              y + 1 - up,
              1.3,
              1.3,
              trouble ? _Art.redLight : _Art.greenLight,
              keep: within,
            );
          }
      }
    }

    void ball(
      DuoScene k, {
      double mist = .25,
      int tint = _Art.purple,
      int who = -1,
      int i = 0,
      bool trouble = false,
      double glow = 1,
    }) {
      final s = k.stage;
      if (glow > 0 && k.sink == 0) {
        s
          ..disc(x, y, 25, 25, tint, alpha: .1 * glow)
          ..disc(x, y, 19, 19, tint, alpha: .14 * glow);
      }
      k
        ..shade(x, 12)
        ..on(s.ballStand, x);
      s.put(
        () => s.ballGlass(size, tint, k.frame, who < 0 ? mist : 0),
        x: x,
        y: y + k.sink,
      );
      if (who >= 0) {
        inside(k, who, i, trouble);
        if (mist > .3) {
          s.disc(x, y, 12, 12, tint, alpha: (mist - .3).clamp(0, 1));
        }
      }
      s.put(() => s.ballShine(size), x: x, y: y + k.sink, outline: false);
    }

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      num look = 2,
      double lean = .06,
      num nod = 0,
      num x = -14,
      double blush = 0,
      double tilt = 0,
    }) => k
      ..me(
        x: x,
        lean: lean,
        nod: nod,
        eyes: eyes,
        mouth: mouth,
        look: (look, 1),
        blush: blush,
        tilt: tilt,
      )
      ..counter();

    r
      ..act(10, (k, t, i) {
        k
          ..me(x: -14 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t))
          ..on(() => k.stage.cloth(1), x);
      })
      ..act(14, (k, t, i) {
        // A mão vai até o pano e o puxa para fora.
        final pull = keys(i, [(6, 0), (13, 1)]);
        me(k, lean: .06 + pull * -.05);
        ball(k, mist: 1, glow: pull);
        final (hx, hy) = route(i, [(0, 40, 68), (5, 60, 48), (13, 40, 60)]);
        k
          ..on(
            () => k.stage.cloth(1 - pull * .7),
            x - pull * 26,
            up: sin(pull * pi) * 6,
            turn: -pull * 1.2,
            alpha: 1 - max(0, pull - .8) * 5,
          )
          ..arm(Side.right, hx, hy);
      })
      ..act(22, (k, t, i) {
        me(k, eyes: i < 8 ? DuoEyes.shut : DuoEyes.open, mouth: DuoMouth.grin);
        ball(k, mist: 1, glow: t, tint: duoMix(_Art.purple, _Art.gold, t * .3));
        k
          ..arm(
            Side.left,
            46 + sin(i * .55) * 4,
            50 + cos(i * .55) * 5,
            paw: DuoPaw.open,
          )
          ..arm(
            Side.right,
            66 + sin(i * .55 + 2) * 5,
            34 + cos(i * .55 + 2) * 2,
            paw: DuoPaw.open,
            bend: 9,
          );
        for (var n = 0; n < 3; n++) {
          k.stage.twinkle(50 + n * 13, 30 + n * 5 % 9, (t * 3 + n * .3) % 1);
        }
      })
      ..act(34, (k, t, i) {
        me(
          k,
          eyes: i > 24 ? DuoEyes.happy : DuoEyes.open,
          nod: i > 22 && i % 6 < 3 ? 2 : 0,
        );
        ball(
          k,
          who: 0,
          i: i,
          tint: _Art.ember,
          mist: keys(i, [(0, 1), (6, 0), (30, 0), (33, 1)]),
        );
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 46, 71, paw: DuoPaw.flat);
      })
      ..act(30, (k, t, i) {
        me(k, tilt: keys(i, [(8, 0), (13, .1), (26, .1), (29, 0)]));
        ball(
          k,
          who: 1,
          i: i,
          tint: _Art.blue,
          mist: keys(i, [(0, 1), (6, 0), (26, 0), (29, 1)]),
        );
        final (hx, hy) = route(i, [
          (6, 46, 71),
          (12, 44, 60),
          (26, 44, 60),
          (29, 46, 71),
        ]);
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, hx, hy, paw: i > 8 ? DuoPaw.fist : DuoPaw.flat);
      })
      ..act(16, (k, t, i) {
        me(k);
        ball(
          k,
          who: 2,
          i: i,
          tint: _Art.green,
          mist: keys(i, [(0, 1), (6, 0)]),
        );
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 46, 71, paw: DuoPaw.flat);
      })
      ..act(14, (k, t, i) {
        final jump = keys(i, [(0, 0), (2, 5), (5, 0)]);
        k
          ..me(
            x: -14 - jump * .4,
            y: -jump,
            lean: .02,
            eyes: DuoEyes.wide,
            mouth: DuoMouth.open,
            look: (2, 1),
          )
          ..counter();
        ball(k, who: 2, i: i, trouble: true, tint: _Art.red);
        k
          ..arm(Side.left, 28, 58, paw: DuoPaw.open)
          ..arm(Side.right, 46, 58, paw: DuoPaw.open);
        k.stage.float(DuoSign.alert, _Art.red, x, 24 - jump * .6, cell: 2);
      })
      ..act(24, (k, t, i) {
        // Toc, toc no vidro: o cozinheiro escuta e abaixa o fogo.
        final tap = i < 18 && i % 6 < 2;
        me(
          k,
          eyes: DuoEyes.wide,
          mouth: i < 18 ? DuoMouth.small : DuoMouth.line,
          lean: .12,
        );
        ball(
          k,
          who: 2,
          i: i,
          trouble: i < 17,
          tint: duoMix(_Art.red, _Art.green, keys(i, [(14, 0), (22, 1)])),
        );
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            tap ? 53 : 48,
            tap ? 47 : 50,
            paw: DuoPaw.point,
            turn: .9,
          );
        if (i < 18 && i % 6 < 4) k.stage.knock(55, 45, i % 6, r: 3);
      })
      ..act(20, (k, t, i) {
        me(
          k,
          eyes: DuoEyes.shut,
          mouth: i < 12 ? DuoMouth.blow : DuoMouth.rest,
          nod: keys(i, [(0, 0), (8, 3), (19, 0)]),
          lean: .03,
        );
        ball(k, who: 2, i: i, tint: duoMix(_Art.green, _Art.gold, t));
        final (hx, hy) = route(i, [
          (0, 48, 50),
          (5, 44, 27),
          (9, 33, 27),
          (13, 44, 27),
          (19, 46, 71),
        ]);
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, hx, hy);
        final (mx, my) = k.mouth;
        if (i < 14) k.stage.puff(mx + 6, my + 2, i / 14, size: 4);
      })
      ..act(44, (k, t, i) {
        // O queixo na pata, vendo os três de uma vez.
        final (mx, my) = (k..me(x: -14)).mouth;
        k.stage.clear();
        me(
          k,
          tilt: .1,
          nod: 3,
          eyes: i % 22 > 15 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.grin,
          blush: .7,
        );
        ball(
          k,
          who: i ~/ 15 % 3,
          i: i,
          tint: _Art.gold,
          mist: i % 15 < 4 ? 1 - i % 15 / 4 : 0,
        );
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, mx + 7, my + 8);
        k.stage.twinkle(x + 9, y - 12, (t * 4) % 1);
      })
      ..act(12, (k, t, i) {
        me(k, eyes: DuoEyes.happy, blush: .4);
        ball(k, mist: 1, tint: _Art.gold);
        final (hx, hy) = route(i, [(0, 46, 71), (5, 46, 40), (10, 62, 30)]);
        final drop = keys(i, [(5, 26), (11, 0)]);
        if (i > 3) k.on(() => k.stage.cloth(1), x, up: drop);
        k
          ..arm(Side.left, 32, 71, paw: DuoPaw.flat)
          ..arm(Side.right, hx, hy, bend: 8);
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(
            x: -14 * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up)
          ..on(() => k.stage.cloth(1), x);
      });
  },
);

final _tea = DuoTale(
  'cha',
  'Chá com biscoito',
  'Toma um chá enquanto as lamparinas do time acendem. O biscoito não aguenta.',
  (r) {
    /// Uma lamparina por agente: acende quando ele termina a parte dele.
    void lamps(DuoScene k, int lit, [double fresh = 1]) {
      final s = k.stage, lift = k.sink * .8;
      for (var n = 0; n < 3; n++) {
        final on = n < lit;
        final px = 12 + n * 7, py = 26 - n * 3 - lift;
        if (on) {
          s.disc(px, py + 4, 7, 7, _Art.goldLight, alpha: .22);
        }
        if (py > 0) s.line(px, 0, px, py, _Art.ink, alpha: .7);
        s.put(
          () {
            s
              ..rect(-2, 0, 5, 2, _Art.goldDark)
              ..rect(-2, 2, 5, 5, on ? _Art.goldLight : _Art.steelDark)
              ..rect(-2, 7, 5, 1, _Art.goldDark);
            if (on) s.rect(-1, 3, 3, 3, _Art.white);
          },
          x: px,
          y: py,
        );
        if (on && n == lit - 1 && fresh < 1) s.twinkle(px, py + 4, fresh);
      }
    }

    void table(
      DuoScene k, {
      bool pot = true,
      int cookies = 2,
      num? cup = 30,
      double fill = 1,
    }) {
      final s = k.stage;
      if (pot) k.on(s.teapot, 72);
      if (cup != null) {
        k
          ..on(s.saucer, cup)
          ..on(() => s.cup(fill), cup, up: 2);
        if (fill > .3 && k.sink == 0) s.steam(cup, 56, k.frame);
      }
      if (cookies > 0) {
        k.on(s.plate, 50);
        if (cookies > 1) k.on(s.cookie, 53, up: 7);
        k.on(s.cookie, 48, up: 7);
      }
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(held: 1 - ease(t), still: true)
          ..counter(ease(t));
        lamps(k, 0);
        table(k, fill: 0);
      })
      ..act(24, (k, t, i) {
        // Serve o chá.
        final (px, py) = route(i, [
          (0, 72, 0),
          (6, 56, 22),
          (18, 56, 22),
          (23, 72, 0),
        ]);
        final tip = keys(i, [(5, 0), (8, -.6), (16, -.6), (19, 0)]);
        k
          ..me(look: (i < 20 ? -1 : 0, 2), lean: -.03, mouth: DuoMouth.rest)
          ..counter();
        lamps(k, 0);
        table(k, pot: false, fill: keys(i, [(8, 0), (17, 1)]));
        k.on(() => k.stage.teapot(), px, up: py, turn: tip, scaleX: -1);
        if (tip < -.4) {
          k.stage
            ..line(35, 52, 31, 63, _Art.brew, width: 2)
            ..dot(29 + i % 3 * 2, 61, _Art.brewLight);
        }
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, px + 9, 66 - py, bend: 7);
      })
      ..act(16, (k, t, i) {
        // Pega um biscoito e cheira.
        final (hx, hy) = route(i, [(0, 70, 68), (5, 54, 62), (12, 50, 56)]);
        k
          ..me(
            eyes: i > 9 ? DuoEyes.happy : DuoEyes.open,
            look: (0, 2),
            nod: i > 9 ? 1 : 0,
          )
          ..counter();
        lamps(k, 0);
        table(k, cookies: i < 5 ? 2 : 1);
        if (i >= 5) k.stage.put(k.stage.cookie, x: hx - 2, y: hy - 5);
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, hx, hy);
      })
      ..act(34, (k, t, i) {
        // Molha uma, duas, três vezes: na terceira demora demais.
        final dip = keys(i, [
          (0, 0), (4, 1), (7, 0), (10, 1), (13, 0), (16, 1), (33, 1), //
        ]);
        final lit = i > 24 ? 1 : 0;
        final gaze = i > 22 && i < 32;
        k
          ..me(
            look: gaze ? (-2, -1) : (-1, 2),
            turn: gaze ? -1 : 0,
            lean: -.04,
            mouth: gaze ? DuoMouth.small : DuoMouth.rest,
          )
          ..counter();
        lamps(k, lit, (i - 24) / 9);
        final s = k.stage;
        final hx = mix(44, 33, ease(i / 4)), hy = 48 + dip * 9;
        k.on(s.saucer, 30);
        s.put(s.cookie, x: hx - 3, y: hy + 6);
        k.on(() => s.cup(1), 30, up: 2);
        k.on(s.plate, 50);
        k.on(s.cookie, 48, up: 7);
        k.on(s.teapot, 72);
        s.steam(26, 56, k.frame, alpha: .4);
        if (dip > .9 && i % 6 < 3) {
          s.ring(30, 61, 4, 1, _Art.brewLight, alpha: .6);
        }
        k
          ..arm(Side.right, 66, 71, paw: DuoPaw.flat)
          ..arm(Side.left, hx - 3, hy + 1, bend: 7);
      })
      ..act(12, (k, t, i) {
        // Ploft.
        final up = keys(i, [(0, 9), (4, -2)]);
        k
          ..me(
            eyes: DuoEyes.wide,
            mouth: DuoMouth.open,
            look: (-1, 1),
            y: i > 3 && i < 6 ? -2 : 0,
          )
          ..counter();
        lamps(k, 1);
        table(k, cookies: 1);
        final s = k.stage;
        s.put(() => s.cookie(half: true), x: 31, y: 46 + up + 3);
        if (i > 1 && i < 10) {
          for (var n = 0; n < 6; n++) {
            final a = -pi / 2 + (n - 2.5) * .45;
            final d = (i - 1) * 2.0;
            s.disc(
              30 + cos(a) * d,
              60 + sin(a) * d + (i - 1) * (i - 1) * .22,
              1.2,
              1.2,
              _Art.brew,
            );
          }
        }
        k
          ..arm(Side.right, 66, 71, paw: DuoPaw.flat)
          ..arm(Side.left, 28, 48 + up, bend: 7);
      })
      ..act(22, (k, t, i) {
        k
          ..me(
            eyes: i < 12 ? DuoEyes.open : DuoEyes.low,
            mouth: DuoMouth.sad,
            look: (-1, i < 6 ? 2 : 0),
            nod: keys(i, [(8, 0), (14, 3)]),
            tilt: -.05,
          )
          ..counter();
        lamps(k, 1);
        table(k, cookies: 1);
        k.stage.put(() => k.stage.cookie(half: true), x: 31, y: 47);
        k
          ..arm(Side.right, 66, 71, paw: DuoPaw.flat)
          ..arm(Side.left, 28, 46, bend: 7);
        if (i > 12) {
          k.stage.disc(27, 40 + (i - 12) * .9, 1, 1.4, _Art.blueLight);
        }
      })
      ..act(24, (k, t, i) {
        // Come a metade que sobrou.
        final (mx, my) = (k..me(lean: -.02)).mouth;
        k.stage.clear();
        final eaten = i > 7;
        k
          ..me(
            lean: -.02,
            eyes: i > 9 ? DuoEyes.happy : DuoEyes.open,
            mouth: eaten ? DuoMouth.chew : DuoMouth.big,
            blush: eaten ? .5 : 0,
          )
          ..counter();
        lamps(k, i > 12 ? 2 : 1, i > 12 ? (i - 12) / 10 : 1);
        table(k, cookies: 1);
        final (hx, hy) = route(i, [
          (0, 28, 46),
          (7, mx - 4, my + 5),
          (12, 24, 71),
        ]);
        if (!eaten) {
          k.stage.put(() => k.stage.cookie(half: true), x: hx + 3, y: hy - 1);
        } else if (i < 18) {
          for (var n = 0; n < 4; n++) {
            k.stage.dot(
              mx - 3 + n * 2,
              my + 4 + (i - 8 + n * 2) % 9,
              _Art.woodLight,
            );
          }
        }
        k
          ..arm(Side.right, 66, 71, paw: DuoPaw.flat)
          ..arm(Side.left, hx, hy, bend: 7);
      })
      ..act(34, (k, t, i) {
        // Bebe com as duas mãos.
        final drink = i >= 9 && i < 27;
        final (mx, my) = (k..me(nod: drink ? -2 : 0)).mouth;
        k.stage.clear();
        k
          ..me(
            nod: drink ? -2 : 0,
            eyes: drink ? DuoEyes.shut : DuoEyes.open,
            mouth: DuoMouth.line,
          )
          ..counter();
        lamps(k, 2);
        table(k, cup: null, cookies: 1);
        final (cx, cy) = route(i, [
          (0, 30, 70), (9, mx, my + 13), (27, mx, my + 13), (33, 30, 70), //
        ]);
        k
          ..on(k.stage.saucer, 30)
          ..stage.put(
            () => k.stage.cup(drink ? 1 - (i - 9) / 18 : 1),
            x: cx,
            y: cy,
            turn: drink ? .12 : 0,
          )
          ..arm(Side.left, cx - 7, cy - 5, bend: 6)
          ..arm(Side.right, cx + 8, cy - 5, bend: 6);
        k.stage.steam(cx, cy - 13, k.frame, alpha: .5);
      })
      ..act(16, (k, t, i) {
        k
          ..me(eyes: DuoEyes.happy, mouth: DuoMouth.blow, blush: 1, nod: 1)
          ..counter();
        lamps(k, 2);
        table(k, cookies: 1, fill: 0);
        final (mx, my) = k.mouth;
        k.stage.puff(mx + 9, my, t, size: 7, color: _Art.white);
        k
          ..arm(Side.left, 28, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 62, 71, paw: DuoPaw.flat);
      })
      ..act(26, (k, t, i) {
        // A terceira acende: brinda ao time.
        final up = keys(i, [(4, 0), (9, 1), (20, 1), (25, 0)]);
        k
          ..me(
            eyes: i > 7 && i < 22 ? DuoEyes.happy : DuoEyes.open,
            mouth: DuoMouth.grin,
            look: (-2, -1),
            y: i > 8 && i < 20 ? -(i % 6 < 3 ? 2 : 0) : 0,
          )
          ..counter();
        lamps(k, 3, i / 12);
        table(k, cup: null, cookies: 1);
        k.on(k.stage.saucer, 30);
        k.on(
          () => k.stage.cup(0),
          30 - up * 4,
          up: 2 + up * 20,
          turn: -up * .2,
        );
        k
          ..arm(Side.left, 24 - up * 4, 68 - up * 20, bend: 6)
          ..arm(Side.right, 62, 71, paw: DuoPaw.flat);
        if (i > 8) {
          for (var n = 0; n < 3; n++) {
            k.stage.twinkle(
              12 + n * 7,
              32 - n * 3,
              ((i - 8) / 14 + n * .2) % 1,
            );
          }
        }
      })
      ..close((k) {
        lamps(k, 3);
        table(k, fill: 0, cookies: 1);
      });
  },
);

final _fishing = DuoTale(
  'pescaria',
  'Pescaria',
  'Joga a linha e espera fisgar. Vem uma bota antes do peixe.',
  (r) {
    /// O barco no lugar do balcão, balançando na água.
    void afloat(
      DuoScene k,
      double up,
      void Function() captain, {
      double tip = 0,
      bool bucket = true,
    }) {
      final s = k.stage;
      final rock = sin(k.frame * .13) * 1.2 + (1 - up) * 26;
      captain();
      final roll = sin(k.frame * .13 + 1) * .025 + tip;
      s
        ..put(s.boat, x: 44, y: 74 + rock, turn: roll)
        ..sea(82 + (1 - up) * 14, k.frame);
    }

    /// A vara na mão direita e a linha até a boia.
    void rod(
      DuoScene k,
      num hx,
      num hy,
      double angle,
      num fx,
      num fy, {
      double bow = 0,
      bool line = true,
    }) {
      final s = k.stage;
      final tx = hx + cos(angle) * 30, ty = hy + sin(angle) * 30;
      final mx = (hx + tx) / 2 - sin(angle) * bow,
          my = (hy + ty) / 2 + cos(angle) * bow - bow;
      for (final (w, c) in [(3.0, _Art.woodDeep), (1.2, _Art.woodLight)]) {
        s.path(
          [
            (hx - cos(angle) * 5, hy - sin(angle) * 5),
            (mx, my),
            (tx, ty + bow),
          ],
          c,
          width: w,
        );
      }
      if (line) {
        final sag = (fx - tx).abs() * .2;
        s.path([
          (tx, ty + bow), ((tx + fx) / 2, (ty + fy) / 2 + sag), (fx, fy - 5), //
        ], _Art.white);
      }
    }

    double bob(int f) => sin(f * .28) * 1.1;

    r
      ..act(12, (k, t, i) {
        final up = ease(t);
        afloat(k, up, () => k.me(held: 1 - up, still: true));
      })
      ..act(18, (k, t, i) {
        // Leva a vara para trás e joga.
        final angle = keys(i, [(0, -.9), (6, -2.3), (10, -.6), (17, -1.05)]);
        final fly = keys(i, [(8, 0), (14, 1)]);
        afloat(
          k,
          1,
          () => k.me(
            lean: keys(i, [(0, 0), (6, -.09), (10, .08), (17, 0)]),
            look: (2, 0),
            eyes: i > 5 && i < 11 ? DuoEyes.tight : DuoEyes.open,
          ),
        );
        final tx = 56 + cos(angle) * 30, ty = 60 + sin(angle) * 30;
        final fx = mix(tx, 68, fly),
            fy = mix(ty + 8, 83, fly) - sin(fly * pi) * 20;
        rod(k, 56, 60, angle, fx, fy);
        k.stage.put(k.stage.bobber, x: fx, y: fy);
        if (i > 13) k.stage.knock(68, 83, i - 13, r: 2, color: _Art.glass);
        k.arm(Side.right, 56, 60, bend: 6);
      })
      ..act(30, (k, t, i) {
        // Espera. A borboleta chega.
        final (bx, by) = route(i, [
          (0, -6, 20),
          (10, 18, 40),
          (18, 70, 14),
          (29, 46, 24),
        ]);
        afloat(k, 1, () => k.me(look: i < 10 ? (2, 1) : ((bx - 46) / 14, -1)));
        rod(k, 56, 60, -1.05, 68, 83 + bob(i));
        k.stage.put(k.stage.bobber, x: 68, y: 83 + bob(i));
        k
          ..arm(Side.right, 56, 60, bend: 6)
          ..stage.put(
            () => k.stage.butterfly(i),
            x: bx,
            y: by + sin(i * .8) * 2,
          );
      })
      ..act(24, (k, t, i) {
        // Pousa na testa: ele fica vesgo e nem respira.
        late double cx, cy;
        afloat(k, 1, () {
          k.me(
            look: (0, -1),
            eyes: i > 12 ? DuoEyes.happy : DuoEyes.open,
            mouth: i > 12 ? DuoMouth.grin : DuoMouth.small,
            still: true,
            blush: i > 12 ? .7 : 0,
          );
          final (ex, ey, _, _) = k.face.rig.eyes.first;
          final spot = k.spot(k.face.rig.middle, ey - 7);
          (cx, cy) = (spot.$1, spot.$2);
          assert(ex >= 0);
        });
        rod(k, 56, 60, -1.05, 68, 83 + bob(i));
        k.stage.put(k.stage.bobber, x: 68, y: 83 + bob(i));
        k
          ..arm(Side.right, 56, 60, bend: 6)
          ..stage.put(
            () => k.stage.butterfly(i ~/ 3),
            x: mix(46, cx, ease(i / 4)),
            y: mix(24, cy, ease(i / 4)),
          );
      })
      ..act(24, (k, t, i) {
        // A boia afunda: ele puxa.
        final pull = keys(i, [(6, 0), (18, 1)]);
        final (bx, by) = route(i, [(0, 46, 30), (10, 20, 4), (12, 10, -10)]);
        afloat(
          k,
          1,
          () => k.me(
            lean: -pull * .12 + (i > 8 && i % 4 < 2 ? .02 : 0),
            eyes: i < 7 ? DuoEyes.wide : DuoEyes.tight,
            mouth: i < 7 ? DuoMouth.open : DuoMouth.wavy,
            look: (2, 1),
          ),
          tip: pull * .05,
        );
        final sinkY = i < 8 ? 80 + (i % 4 < 2 ? 4 : 0) : 86.0;
        rod(
          k,
          58,
          60,
          -1.05 - pull * .35,
          68 - pull * 4,
          sinkY + 4,
          bow: 4 + pull * 5,
        );
        if (i.isEven) {
          k.stage.knock(68 - pull * 4, 84, i % 4, r: 2, color: _Art.glass);
        }
        k
          ..arm(Side.right, 56, 60, bend: 6)
          ..arm(Side.left, 48, 63, bend: 4);
        if (i < 12) k.stage.put(() => k.stage.butterfly(i), x: bx, y: by);
        if (i < 7) {
          k.stage.float(DuoSign.alert, _Art.goldLight, 72, 22, cell: 2);
        }
      })
      ..act(30, (k, t, i) {
        // Uma bota.
        final up = keys(i, [(0, 0), (6, 1)]);
        final swing = sin(i * .5) * 5 * (1 - t);
        afloat(
          k,
          1,
          () => k.me(
            eyes: i < 9
                ? DuoEyes.star
                : i < 14
                ? DuoEyes.wide
                : DuoEyes.half,
            mouth: i < 9 ? DuoMouth.open : DuoMouth.line,
            look: (2, i < 14 ? 0 : 1),
            nod: i > 16 ? 1 : 0,
          ),
        );
        final fx = 68 + swing, fy = mix(86, 56, up);
        rod(k, 56, 60, -1.2, fx, fy, bow: 3);
        k.stage.put(k.stage.boot, x: fx, y: fy + 2, turn: swing * .05);
        for (var n = 0; n < 3; n++) {
          k.stage.disc(
            fx - 3 + n * 3,
            fy + 8 + (i * 1.6 + n * 5) % 18,
            .9,
            1.4,
            _Art.blueLight,
          );
        }
        k.arm(Side.right, 56, 60, bend: 6);
      })
      ..act(18, (k, t, i) {
        // Joga por cima do ombro.
        final fly = keys(i, [(6, 0), (17, 1)]);
        afloat(
          k,
          1,
          () => k.me(
            eyes: i > 8 ? DuoEyes.shut : DuoEyes.half,
            mouth: DuoMouth.line,
            lean: keys(i, [(0, 0), (5, .08), (9, -.05), (17, 0)]),
          ),
        );
        rod(k, 56, 60, -1.05, 0, 0, line: false);
        final (hx, hy) = route(i, [
          (0, 66, 52),
          (5, 70, 46),
          (9, 54, 20),
          (17, 58, 60),
        ]);
        final bx = mix(hx, 6, fly),
            by = mix(hy - 4, 60, fly) - sin(fly * pi) * 34;
        if (fly < .98) k.stage.put(k.stage.boot, x: bx, y: by, turn: -fly * 7);
        k.arm(Side.right, hx, hy, bend: 7);
        if (i > 15) k.stage.knock(6, 80, i - 15, r: 3, color: _Art.glass);
      })
      ..act(14, (k, t, i) {
        final angle = keys(i, [(0, -.9), (4, -2.3), (8, -.6), (13, -1.05)]);
        final fly = keys(i, [(6, 0), (12, 1)]);
        afloat(
          k,
          1,
          () => k.me(
            lean: keys(i, [(0, 0), (4, -.08), (8, .08), (13, 0)]),
            look: (2, 0),
          ),
        );
        final tx = 56 + cos(angle) * 30, ty = 60 + sin(angle) * 30;
        final fx = mix(tx, 68, fly),
            fy = mix(ty + 8, 83, fly) - sin(fly * pi) * 20;
        rod(k, 56, 60, angle, fx, fy);
        k.stage.put(k.stage.bobber, x: fx, y: fy);
        k.arm(Side.right, 56, 60, bend: 6);
      })
      ..act(26, (k, t, i) {
        // Quase dorme.
        final droop = keys(i, [(4, 0), (20, 6)]);
        afloat(
          k,
          1,
          () => k.me(
            eyes: i < 10 ? DuoEyes.half : DuoEyes.low,
            nod: droop,
            mouth: DuoMouth.line,
            tilt: droop * .012,
          ),
        );
        rod(k, 56, 60, -1, 68, 83 + bob(i));
        k.stage.put(k.stage.bobber, x: 68, y: 83 + bob(i));
        k.arm(Side.right, 56, 61, bend: 6);
        if (i > 10) {
          final up = (i - 10) % 12;
          k.stage.float(
            DuoSign.sleep,
            _Art.white,
            22 - up * .5,
            30 - up,
            alpha: 1 - up / 14,
          );
        }
      })
      ..act(30, (k, t, i) {
        // Agora é grande: o barco inclina.
        final pull = keys(i, [(4, 0), (26, 1)]);
        final jerk = i % 6 < 3 ? 1 : -1;
        afloat(
          k,
          1,
          () => k.me(
            x: jerk * .8 * pull,
            lean: -.05 - pull * .12,
            eyes: i < 5 ? DuoEyes.wide : DuoEyes.tight,
            mouth: i < 5 ? DuoMouth.big : DuoMouth.wavy,
          ),
          tip: .07 * pull + jerk * .015,
        );
        rod(k, 56, 60, -1.05 - pull * .3, 67 + jerk * 2, 86, bow: 9);
        k.stage.knock(67 + jerk * 2, 84, i % 5, r: 2, color: _Art.glass);
        k
          ..arm(Side.right, 56, 60, bend: 6)
          ..arm(Side.left, 48, 63, bend: 4);
        if (i > 8) {
          k.stage.disc(26 - (i % 8), 30 + i % 8, 1.2, 1.8, _Art.blueLight);
        }
      })
      ..act(16, (k, t, i) {
        // O peixe salta por cima.
        final fx = mix(70, 46, t), fy = mix(84, 60, t) - sin(t * pi) * 56;
        afloat(
          k,
          1,
          () => k.me(
            eyes: DuoEyes.star,
            mouth: DuoMouth.big,
            look: ((fx - 46) / 14, -1),
          ),
        );
        k.stage.put(
          () => k.stage.fish(i),
          x: fx,
          y: fy,
          turn: (.5 - t) * 2.2,
          scaleX: -1,
        );
        for (var n = 0; n < 6; n++) {
          final d = i * 1.8 + n;
          k.stage.disc(
            72 - n * 3 - i * .8,
            84 - d + d * d * .05,
            1,
            1.4,
            _Art.glass,
          );
        }
        k
          ..arm(Side.right, 66, 46, paw: DuoPaw.open, bend: 7)
          ..arm(Side.left, 26, 46, paw: DuoPaw.open, bend: 7);
      })
      ..act(34, (k, t, i) {
        // Segura o peixe no alto.
        final hop = i % 8 < 4 ? 1 : 0;
        afloat(k, 1, () {
          k.stage.rays(46, 60, i, 1);
          k.me(y: -hop, eyes: DuoEyes.happy, mouth: DuoMouth.big, blush: .8);
        });
        final wag = i % 4 < 2 ? .06 : -.06;
        k.stage.put(() => k.stage.fish(i), x: 46, y: 60 - hop, turn: wag);
        k
          ..arm(Side.right, 57, 63 - hop, bend: 6)
          ..arm(Side.left, 34, 63 - hop, bend: 6);
        for (var n = 0; n < 4; n++) {
          k.stage.twinkle(20 + n * 17, 20 + n % 2 * 22, (t * 3 + n * .27) % 1);
        }
      })
      ..act(12, (k, t, i) {
        final up = 1 - ease((i - 1) / 10);
        afloat(
          k,
          up,
          () => k.me(
            held: 1 - up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          ),
        );
      });
  },
);

final _cards = DuoTale(
  'cartas',
  'Castelo de cartas',
  'Monta o castelo sem respirar. Aí o nariz coça.',
  (r) {
    const base = 73;
    // Cada par encostado: o meio e o andar.
    const pairs = [(34, 0), (46, 0), (58, 0), (40, 1), (52, 1), (46, 2)];

    void tent(DuoScene k, num x, num floor, {num open = 5}) {
      final y = base - floor * 12;
      k.stage.put(
        () {
          k.stage
            ..card(-open, 0, -.5, -10)
            ..card(open, 0, .5, -10, color: _Art.blue);
        },
        x: x,
        y: y + k.sink,
      );
    }

    void castle(DuoScene k, int count, [double shiver = 0]) {
      for (var n = 0; n < count; n++) {
        final (x, floor) = pairs[n];
        final sway = shiver * sin(k.frame * 1.7 + n) * (floor + 1);
        tent(k, x + sway, floor);
      }
      for (final (from, need, x0, x1, floor) in const [
        (3, 3, 33, 59, 1), (5, 5, 39, 53, 2), //
      ]) {
        if (count >= need && count > from - 1) {
          k.stage.put(
            () => k.stage.card(x0 - 46, 0, x1 - 46, 0),
            x: 46,
            y: base - floor * 12 + 1 + k.sink,
          );
        }
      }
    }

    r.open();
    for (var n = 0; n < 6; n++) {
      final (x, floor) = pairs[n];
      final slow = floor == 0 ? 8 : 11 + floor * 3;
      r.act(slow, (k, t, i) {
        final come = ease(i / (slow - 3));
        final y = base - floor * 12;
        final shake = floor == 0 ? 0 : sin(i * 2.1) * floor * .5;
        k
          ..me(
            y: -4,
            x: -6,
            look: ((x - 40) / 9, floor == 2 ? 0 : 2),
            mouth: floor == 0 ? DuoMouth.rest : DuoMouth.line,
            eyes: floor == 2 ? DuoEyes.wide : DuoEyes.open,
            still: floor > 0,
          )
          ..counter();
        castle(k, n);
        final cy = mix(y - 22, y, come);
        tent(k, x + shake, (base - cy) / 12, open: mix(3, 5, come));
        k
          ..arm(Side.left, x - 7 + shake, cy - 5, bend: 5)
          ..arm(Side.right, x + 7 + shake, cy - 5, bend: 5);
        if (floor == 2) {
          k.stage.disc(24, 24 + i * .8, 1.2, 1.8, _Art.blueLight);
        }
      });
    }
    r
      ..act(22, (k, t, i) {
        k
          ..me(
            y: -4,
            x: -6,
            eyes: DuoEyes.star,
            mouth: DuoMouth.small,
            still: true,
          )
          ..counter();
        castle(k, 6);
        final off = keys(i, [(0, 0), (8, 1)]);
        k
          ..arm(
            Side.left,
            39 - off * 20,
            44 + off * 6,
            paw: DuoPaw.open,
            bend: 6,
          )
          ..arm(
            Side.right,
            53 + off * 18,
            44 + off * 6,
            paw: DuoPaw.open,
            bend: 6,
          );
        for (var n = 0; n < 3; n++) {
          k.stage.twinkle(30 + n * 16, 40 - n % 2 * 8, (t * 2.4 + n * .3) % 1);
        }
      })
      ..act(26, (k, t, i) {
        // Uma peninha desce até o focinho.
        late final (double, double) nose = k.mouth;
        k
          ..me(
            y: -4,
            x: -6,
            look: (i < 14 ? 1 : 0, i < 14 ? -1 : 1),
            still: true,
            mouth: DuoMouth.line,
          )
          ..counter();
        castle(k, 6);
        final (mx, my) = nose;
        final fx = mix(70, mx + 1, ease(t)) + sin(i * .5) * 7 * (1 - t);
        final fy = mix(4, my - 4, ease(t));
        k
          ..arm(Side.left, 20, 60, bend: 6)
          ..arm(Side.right, 72, 60, bend: 6);
        k.stage.put(
          () {
            k.stage
              ..disc(0, 0, 4, 1.4, _Art.white)
              ..line(-5, 1, 4, 0, _Art.smokeDark);
          },
          x: fx,
          y: fy,
          turn: sin(i * .5) * .5,
        );
      })
      ..act(26, (k, t, i) {
        // Segura o espirro com a pata.
        final hold = i > 5 && i < 18;
        k
          ..me(
            y: -4,
            x: -6,
            eyes: i < 5
                ? DuoEyes.wide
                : hold
                ? DuoEyes.tight
                : DuoEyes.open,
            mouth: DuoMouth.wavy,
            nod: hold ? (i % 4 < 2 ? 1 : 0) : 0,
            still: true,
            blush: hold ? 1 : .4,
          )
          ..counter();
        castle(k, 6, hold ? .25 : 0);
        final (mx, my) = k.mouth;
        final (hx, hy) = route(i, [
          (0, 72, 60),
          (5, mx + 5, my),
          (18, mx + 5, my),
          (24, 72, 60),
        ]);
        k
          ..arm(Side.left, 20, 60, bend: 6)
          ..arm(Side.right, hx, hy, bend: 7);
      })
      ..act(10, (k, t, i) {
        k
          ..me(
            y: -4,
            x: -6,
            eyes: DuoEyes.shut,
            mouth: DuoMouth.blow,
            still: true,
          )
          ..counter();
        castle(k, 6);
        final (mx, my) = k.mouth;
        k.stage.puff(mx + 8, my - 2, t, size: 4);
        k
          ..arm(Side.left, 20, 60, bend: 6)
          ..arm(Side.right, 72, 60, bend: 6);
      })
      ..act(9, (k, t, i) {
        // Não passou: a cabeça vai para trás…
        k
          ..me(
            y: -4 - t * 2,
            x: -6,
            nod: -t * 5,
            eyes: DuoEyes.tight,
            mouth: DuoMouth.big,
            still: true,
          )
          ..counter();
        castle(k, 6, .2);
        k
          ..arm(Side.left, 18, 52, paw: DuoPaw.open, bend: 6)
          ..arm(Side.right, 74, 52, paw: DuoPaw.open, bend: 6);
      })
      ..act(26, (k, t, i) {
        // …e atchim: carta para todo lado.
        k
          ..me(
            x: -6,
            nod: keys(i, [(0, 9), (3, 8), (10, 0)]),
            eyes: i < 8
                ? DuoEyes.tight
                : i < 16
                ? DuoEyes.wide
                : DuoEyes.half,
            mouth: i < 5 ? DuoMouth.open : DuoMouth.line,
          )
          ..counter();
        final (mx, my) = k.mouth;
        for (var n = 0; n < 3; n++) {
          k.stage.puff(
            mx + (n - 1) * 9,
            my + 4,
            (i + 1) / 9,
            size: 7,
            color: _Art.white,
          );
        }
        for (var n = 0; n < 12; n++) {
          final (x, floor) = pairs[n ~/ 2];
          final a = -pi / 2 + (n - 5.5) * .24;
          final speed = 3.4 + duoNoise(n, 2) * 2.2;
          final px = x + cos(a) * speed * i;
          final py = base - floor * 12 - 6 + sin(a) * speed * i + i * i * .26;
          if (n == 5 || py > 90) continue;
          k.stage.put(
            () => k.stage.cardFace(
              n.isEven ? DuoSign.heart : DuoSign.yes,
              n.isEven ? _Art.red : _Art.blue,
            ),
            x: px,
            y: py,
            turn: i * .4 * (n.isEven ? 1 : -1),
            scale: .8,
          );
        }
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 60, 70, paw: DuoPaw.flat);
      })
      ..act(24, (k, t, i) {
        // A última carta desce devagar e fica na cabeça dele.
        final fall = keys(i, [(0, 0), (13, 1)]);
        k
          ..me(
            x: -6,
            eyes: i < 13 ? DuoEyes.half : DuoEyes.shut,
            look: (0, i < 13 ? -1 : 0),
            mouth: DuoMouth.line,
            nod: i == 13 || i == 14 ? 2 : 0,
          )
          ..counter();
        final (cx, cy) = k.crown;
        k.stage.put(
          () => k.stage.cardFace(DuoSign.heart, _Art.red),
          x: cx + sin(i * .55) * 9 * (1 - fall),
          y: mix(-12, cy - 1, fall),
          turn: mix(sin(i * .55) * .5, 1.35, fall),
          scale: .8,
        );
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 60, 70, paw: DuoPaw.flat);
      })
      ..act(34, (k, t, i) {
        // Respira fundo e recomeça, com a carta na cabeça.
        final one = keys(i, [(8, 0), (15, 1)]),
            two = keys(i, [(17, 0), (24, 1)]);
        k
          ..me(
            x: -6,
            look: (i < 16 ? 0 : 2, 2),
            eyes: i > 27 ? DuoEyes.happy : DuoEyes.open,
            mouth: i > 27 ? DuoMouth.grin : DuoMouth.line,
            nod: i > 27 && i % 4 < 2 ? 2 : 0,
          )
          ..counter();
        final (cx, cy) = k.crown;
        k.stage.put(
          () => k.stage.cardFace(DuoSign.heart, _Art.red),
          x: cx,
          y: cy - 1,
          turn: 1.35,
          scale: .8,
        );
        if (i > 8) tent(k, 34, (1 - one) * 1.2);
        if (i > 17) tent(k, 46, (1 - two) * 1.2);
        final (hx, hy) = i < 16
            ? (34.0, 68 - (1 - one) * 14)
            : (46.0, 68 - (1 - two) * 14);
        k
          ..arm(Side.left, i < 8 ? 28 : hx - 7, i < 8 ? 70 : hy, bend: 5)
          ..arm(Side.right, i < 8 ? 60 : hx + 7, i < 8 ? 70 : hy, bend: 5);
      })
      ..close((k) {
        tent(k, 34, 0);
        tent(k, 46, 0);
      });
  },
);
