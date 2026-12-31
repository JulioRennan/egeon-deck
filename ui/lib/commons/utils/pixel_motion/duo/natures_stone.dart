import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Yeti: faz um amigo, literalmente.
final snowmanTale = DuoTale(
  'boneco-de-neve',
  'Boneco de neve',
  'Rola três bolas, dá o cachecol e abraça forte demais. Conserta com um sopro.',
  (r) {
    const at = 71;

    void ball(DuoScene k, num x, num y, num radius, {double roll = 0}) =>
        k.stage.put(
          () {
            k.stage
              ..disc(0, 0, radius, radius, _Art.snow)
              ..disc(
                -radius * .25,
                -radius * .25,
                radius * .7,
                radius * .7,
                _Art.white,
              );
            for (var n = 0; n < 4; n++) {
              final a = n * 1.6 + roll;
              k.stage.dot(
                cos(a) * radius * .6,
                sin(a) * radius * .6,
                _Art.snowDark,
              );
            }
          },
          x: x,
          y: y,
        );

    // O boneco até onde já foi montado; [head] solta a cabeça do lugar.
    void snowman(
      DuoScene k, {
      int balls = 3,
      bool dressed = true,
      (num, num)? head,
      double roll = 0,
      double wave = 0,
      bool alive = false,
      num lean = 0,
    }) {
      final sink = k.sink;
      k.shade(at, 11);
      if (dressed) {
        for (final side in [-1, 1]) {
          final up = side > 0 ? wave : 0;
          k.stage.put(
            () => k.stage
              ..line(0, 0, side * 9, -4 - up * 7, _Art.woodDark, width: 1.6)
              ..line(
                side * 6,
                -3 - up * 4,
                side * 9,
                1 - up * 6,
                _Art.woodDark,
              ),
            x: at + side * 6 + lean,
            y: 48 + sink,
          );
        }
      }
      ball(k, at, 64 + sink, 10);
      if (balls > 1) ball(k, at + lean / 2, 49 + sink, 7.5);
      if (balls > 2) {
        final (hx, hy) = head ?? (at + lean, 37 + sink);
        ball(k, hx, hy, 6, roll: roll);
        if (dressed) {
          k.stage.put(
            () {
              final s = k.stage;
              if (alive) {
                s
                  ..rect(-4, -3, 2, 3, _Art.ink)
                  ..rect(2, -3, 2, 3, _Art.ink)
                  ..line(-2, 3, 2, 3, _Art.ink);
              } else {
                s
                  ..disc(-3, -1.5, .9, .9, _Art.ink)
                  ..disc(3, -1.5, .9, .9, _Art.ink);
              }
              s.poly(const [(-1, 0), (1, 2), (-8, 2)], _Art.ember);
            },
            x: hx,
            y: hy,
            turn: roll,
            outline: false,
          );
        }
      }
      if (dressed) {
        k.stage.put(
          () => k.stage
            ..rect(-6, -1, 12, 3, _Art.red)
            ..rect(2, 2, 3, 6, _Art.red)
            ..rect(-6, -1, 12, 1, _Art.redLight)
            ..rect(2, 6, 3, 1, _Art.redLight),
          x: at + lean * .7,
          y: 43 + sink,
        );
      }
    }

    void left(DuoScene k) => k.arm(Side.left, 14, 71, paw: DuoPaw.flat);

    // Rola uma bola até o lugar dela e a põe na pilha.
    void roll(int n, num radius, num lands) => r.act(20, (k, t, i) {
      final rolled = ease(span(i, 0, 11));
      final x = mix(16, 50, rolled), grown = mix(3, radius, rolled);
      final (bx, by) = i < 12
          ? (x, 73 - grown)
          : route(i, [
              (12, 50, 73 - radius),
              (15, 58, lands - 9),
              (19, at, lands),
            ]);
      k.stage.snow(k.frame);
      k.sit(
        x: -13,
        y: -2,
        eyes: i < 12 ? DuoEyes.happy : DuoEyes.half,
        look: (2, 2),
        mouth: i < 12 ? DuoMouth.open : DuoMouth.line,
        turn: i < 12 ? sin(i * .8) : 1,
      );
      if (n > 0) snowman(k, balls: n, dressed: false);
      ball(k, bx, by, i < 12 ? grown : radius, roll: x / 5);
      // Cada braço só ajuda enquanto alcança.
      final near = i < 12 ? x - grown - 1 : bx - radius;
      near < 38
          ? k.arm(Side.left, near, by, paw: DuoPaw.flat, bend: 6)
          : left(k);
      final helps = ease(span(bx, 28, 42));
      k.arm(
        Side.right,
        mix(51, bx + (i < 12 ? 1 : 3), helps),
        mix(71, by - (i < 12 ? grown : 2), helps),
        paw: DuoPaw.flat,
        bend: 6,
      );
    });

    r.open(
      (k) => k.stage.snow(k.frame, alpha: .8 * (1 - k.sink / 64)),
      -2,
      -13,
    );
    roll(0, 10, 64);
    roll(1, 7.5, 49);
    roll(2, 6, 37);
    r
      ..act(24, (k, t, i) {
        // Olhos, nariz, e o cachecol.
        final dressed = i > 13;
        k.stage.snow(k.frame);
        k.sit(
          x: -13,
          y: -2,
          look: (2, 0),
          eyes: dressed ? DuoEyes.star : DuoEyes.open,
          mouth: dressed ? DuoMouth.open : DuoMouth.line,
        );
        snowman(k, dressed: dressed);
        left(k);
        final (x, y) = route(i, [
          (0, 50, 80),
          (8, 60, 40),
          (13, 62, 42),
          (23, 48, 71),
        ]);
        if (!dressed) {
          k.stage.put(
            () => k.stage.rect(-4, -2, 9, 5, _Art.red),
            x: x + 3,
            y: y - 2,
          );
        }
        k.arm(
          Side.right,
          x,
          y,
          bend: 7,
          paw: i > 18 ? DuoPaw.flat : DuoPaw.fist,
        );
        if (dressed) k.stage.twinkle(84, 30, span(i, 14, 23));
      })
      ..act(20, (k, t, i) {
        // Abraço de yeti.
        final squeeze = ease(i / 6);
        k.stage.snow(k.frame);
        k.sit(
          x: -13 + squeeze * 8,
          y: -2,
          tilt: .1 * squeeze,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.grin,
          blush: 1,
        );
        final off = i > 12;
        snowman(
          k,
          lean: squeeze * 2,
          head: off
              ? route(i, [(13, at + 1, 32), (16, 80, 34), (19, 79, 56)])
              : null,
          roll: off ? (i - 12) * .5 : 0,
        );
        k
          ..arm(Side.left, 14, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 80, 53, bend: 3, drop: 6);
        if (i > 3 && i < 13) {
          k.stage.float(DuoSign.heart, _Art.redLight, 58, 26 - i * .7);
        }
        if (off) k.stage.knock(at + 1, 40, i - 13, r: 8);
      })
      ..act(16, (k, t, i) {
        k.stage.snow(k.frame);
        k.sit(
          x: -10,
          y: -2 - (i < 5 ? 3 : 0),
          eyes: DuoEyes.wide,
          mouth: DuoMouth.small,
          look: i < 8 ? (2, 2) : (0, 0),
        );
        snowman(k, head: (79, 66), roll: 1.7);
        k
          ..arm(Side.left, 22, 52, paw: DuoPaw.open)
          ..arm(Side.right, 54, 52, paw: DuoPaw.open);
        k.stage.float(DuoSign.alert, _Art.redLight, 54, 14, cell: 2);
      })
      ..act(26, (k, t, i) {
        // Põe de volta e sela com um bafo.
        final (hx, hy) = route(i, [(0, 79, 66), (8, at, 34), (10, at, 37)]);
        final blow = i > 12;
        k.stage.snow(k.frame);
        k.sit(
          x: -12,
          y: -2,
          eyes: blow ? DuoEyes.shut : DuoEyes.half,
          mouth: blow ? DuoMouth.blow : DuoMouth.line,
          look: (2, 1),
          turn: blow ? 2 : 0,
        );
        snowman(k, head: (hx, hy), roll: 1.7 * (1 - ease(i / 9)));
        left(k);
        final done = ease(span(i, 11, 17));
        k.arm(
          Side.right,
          mix(hx - 2, 48, done),
          mix(hy + 5, 71, done),
          bend: 7,
          paw: done > .8 ? DuoPaw.flat : DuoPaw.fist,
        );
        final (mx, my) = k.mouth;
        for (var n = 0; n < 5; n++) {
          final age = span(i, 13 + n, 21 + n);
          k.stage.puff(
            mx + 5 + age * 26,
            my - age * 3,
            age,
            color: _Art.frost,
            size: 6,
          );
        }
        if (i > 17) k.stage.twinkle(at + 5, 33, span(i, 17, 25));
      })
      ..act(32, (k, t, i) {
        // Obrigado.
        final hi = i > 8;
        k.stage.snow(k.frame);
        k.sit(
          x: -13,
          y: -2 - (i > 16 && i % 8 < 4 ? 2 : 0),
          eyes: hi && i < 17 ? DuoEyes.wide : DuoEyes.happy,
          mouth: hi ? DuoMouth.open : DuoMouth.grin,
          look: (2, 0),
          blush: i > 16 ? 1 : 0,
        );
        snowman(
          k,
          alive: hi && i % 13 > 1,
          wave: hi ? .6 + sin(i * .9) * .5 : 0,
        );
        left(k);
        i > 16
            ? k.arm(
                Side.right,
                50 + sin(i * .9) * 2,
                40,
                paw: DuoPaw.open,
                bend: 7,
              )
            : k.arm(Side.right, 48, 71, paw: DuoPaw.flat);
      })
      ..close((k) => snowman(k, alive: true), -2, -13);
  },
);

/// Gárgula: fica tão parada que vira poleiro.
final dovecoteTale = DuoTale(
  'pombal',
  'Pombal',
  'Vira pedra para descansar e enche de passarinho. Até o nariz coçar.',
  (r) {
    // De onde vem, onde pousa e quando.
    const perches = [
      (-14, 6, 45, 17, 4),
      (106, 20, 74, 46, 14),
      (-14, 34, 17, 46, 23),
      (106, 50, 62, 74, 32),
      (-14, 60, 28, 74, 40),
      (46, -14, 45, 69, 48),
    ];

    void bird(
      DuoScene k,
      num x,
      num y,
      int i, {
      bool flying = false,
      bool right = false,
      double alpha = 1,
    }) => k.stage.put(
      () => k.stage.bird(i, flying: flying),
      x: x,
      y: y,
      scaleX: right ? -1 : 1,
      alpha: alpha,
    );

    void flock(DuoScene k, int i, {bool sing = false, num shake = 0}) {
      for (final (n, (fx, fy, x, y, late)) in perches.indexed) {
        final come = span(i, late, late + 10);
        if (come <= 0) continue;
        final landed = come >= 1;
        final px = mix(fx, x, ease(come)), py = mix(fy, y, ease(come));
        final hop = landed && (i + n * 7) % 19 < 3 ? 2 : 0;
        bird(k, px + shake, py - hop, i + n, flying: !landed, right: x < 46);
        if (sing && (i + n * 9) % 27 < 13) {
          final age = ((i + n * 9) % 27) / 13;
          k.stage.float(
            DuoSign.note,
            _Art.goldLight,
            x + (x < 46 ? 10 : -10),
            y - 14 - age * 8,
            alpha: 1 - age,
          );
        }
      }
    }

    void hands(DuoScene k) => k
      ..arm(Side.left, 40, 71, paw: DuoPaw.flat)
      ..arm(Side.right, 50, 71, paw: DuoPaw.flat);

    r
      ..open(null, -2)
      ..act(16, (k, t, i) {
        k.sit(
          y: -2,
          eyes: i < 9 ? DuoEyes.shut : DuoEyes.half,
          mouth: i < 9 ? DuoMouth.big : DuoMouth.line,
          stone: ease(span(i, 8, 15)),
        );
        hands(k);
      })
      ..act(74, (k, t, i) {
        // Só os olhos se mexem.
        final look = i < 14
            ? (0, 0)
            : i < 24
            ? (0, -3)
            : i < 34
            ? (3, 0)
            : i < 44
            ? (-3, 0)
            : i < 60
            ? (2, 2)
            : (0, 0);
        k.sit(
          y: -2,
          eyes: i % 29 < 2 ? DuoEyes.shut : DuoEyes.open,
          mouth: i > 60 ? DuoMouth.rest : DuoMouth.line,
          look: look,
          stone: 1,
        );
        hands(k);
        flock(k, i, sing: i > 50);
      })
      ..act(30, (k, t, i) {
        // Uma pena bem no nariz.
        final (mx, my) = k.mouth;
        final (x, y) = route(i, [
          (0, 60, 2),
          (7, 40, 16),
          (14, 47, 30),
          (16, mx, my - 6),
        ]);
        final itch = i > 16;
        k.sit(
          y: -2,
          eyes: itch
              ? (i % 6 < 3 ? DuoEyes.half : DuoEyes.tight)
              : DuoEyes.open,
          mouth: itch ? DuoMouth.wavy : DuoMouth.line,
          look: (0, itch ? 2 : -1),
          stone: itch ? 1 - span(i, 17, 29) * .5 : 1,
          nod: i > 23 ? -3 : 0,
          x: i > 23 ? (i.isEven ? 1 : -1) : 0,
        );
        hands(k);
        flock(k, 90 + i, shake: i > 23 ? (i.isEven ? 1 : -1) : 0);
        k.stage.put(
          k.stage.feather,
          x: x,
          y: y,
          turn: itch ? 1.5 + sin(i * .9) * .2 : sin(i * .5),
        );
      })
      ..act(14, (k, t, i) {
        // Atchim.
        k.sit(
          y: -2,
          nod: keys(i, [(0, -3), (2, 6), (13, 2)]),
          eyes: i < 7 ? DuoEyes.tight : DuoEyes.wide,
          mouth: i < 7 ? DuoMouth.big : DuoMouth.small,
        );
        hands(k);
        for (final (n, (_, _, x, y, _)) in perches.indexed) {
          final a = atan2(y - 60, x - 46 + (n - 2.5));
          bird(
            k,
            x + cos(a) * i * 9,
            y - 8 + sin(a) * i * 8,
            i + n,
            flying: true,
            right: x > 46,
          );
        }
        final (mx, my) = k.mouth;
        k.stage
          ..shards(
            46,
            40,
            span(i, 0, 13),
            _Art.stone,
            count: 20,
            far: 48,
            fall: 34,
          )
          ..knock(mx, my, i, r: 14);
      })
      ..act(24, (k, t, i) {
        k.sit(
          y: -2,
          eyes: i < 8 ? DuoEyes.wide : DuoEyes.low,
          mouth: i < 8 ? DuoMouth.small : DuoMouth.sad,
          look: i < 8 ? (i < 4 ? -2 : 2, -1) : (0, 2),
        );
        hands(k);
        for (var n = 0; n < 4; n++) {
          final age = span(i, n * 2, 20 + n * 2);
          if (age > 0 && age < 1) {
            k.stage.put(
              () => k.stage.feather(_Art.blueLight),
              x: 16 + n * 20 + sin(age * 8 + n) * 5,
              y: 12 + age * 58,
              turn: sin(age * 8 + n),
            );
          }
        }
      })
      ..act(28, (k, t, i) {
        // Um voltou.
        final (x, y) = route(i, [(4, 106, 6), (14, 69, 45), (27, 69, 45)]);
        final here = i > 13;
        k.sit(
          y: -2,
          eyes: here
              ? DuoEyes.happy
              : i > 5
              ? DuoEyes.wide
              : DuoEyes.low,
          mouth: here ? DuoMouth.grin : DuoMouth.small,
          look: (2, i < 14 ? -2 : 0),
          blush: here ? 1 : 0,
        );
        k.arm(Side.left, 32, 71, paw: DuoPaw.flat);
        k.arm(
          Side.right,
          mix(58, 69, ease(i / 9)),
          mix(71, 48, ease(i / 9)),
          paw: DuoPaw.flat,
          bend: 7,
        );
        if (i > 4) {
          bird(k, x, y - (here && i % 9 < 2 ? 2 : 0), i, flying: !here);
        }
        if (here) {
          k.stage.float(
            DuoSign.note,
            _Art.goldLight,
            54,
            32 - (i - 14) * .8,
            alpha: 1 - span(i, 22, 27),
          );
        }
      })
      ..close((k) {
        // Vai embora com um pulinho quando ele volta à pose.
        final gone = (k.sink / 64).clamp(0, 1);
        bird(k, 69 + gone * 34, 43 - gone * 50, k.frame, flying: gone > 0);
      }, -2);
  },
);

/// Cocatriz: a primeira vítima do olhar é sempre ela.
final mirrorTale = DuoTale(
  'espelho',
  'Espelho',
  'Se arruma, capricha no olhar e se petrifica. A solução são óculos escuros.',
  (r) {
    void mirror(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      double stone = 0,
      bool shades = false,
      bool comb = true,
    }) => k.on(() {
      final s = k.stage;
      s
        ..rect(-5, -3, 10, 3, _Art.goldDark)
        ..rect(-1, -8, 3, 6, _Art.gold)
        ..disc(0, -21, 12, 14, _Art.gold)
        ..disc(0, -21, 10, 12, duoMix(_Art.glass, _Art.blueLight, .4));
      int tint(int c) => stone > 0 ? duoMix(c, _Art.stone, stone) : c;
      // Ela lá dentro, virada para cá.
      s
        ..disc(-1, -17, 6, 7, tint(_Art.moss))
        ..poly([
          (-5, -23),
          (-4, -29),
          (-1, -25),
          (1, -30),
          (3, -23),
        ], tint(_Art.red))
        ..poly([(-3, -17), (1, -17), (-1, -13)], tint(_Art.gold));
      if (shades) {
        s
          ..rect(-6, -21, 5, 3, _Art.ink)
          ..rect(0, -21, 5, 3, _Art.ink)
          ..rect(-6, -21, 11, 1, _Art.ink);
      } else if (eyes == DuoEyes.shut || eyes == DuoEyes.half) {
        s
          ..rect(-5, -20, 3, 1, _Art.ink)
          ..rect(1, -20, 3, 1, _Art.ink);
      } else {
        s
          ..rect(-4, -21, 2, 3, _Art.ink)
          ..rect(1, -21, 2, 3, _Art.ink);
      }
      for (var n = 0; n < 5; n++) {
        s.dot(5 + n * .7, -29 + n, _Art.white, .8);
      }
    }, 73);

    void shades(DuoScene k, num x, num y, {double turn = 0}) => k.stage.put(
      () {
        for (final side in [-1, 1]) {
          k.stage
            ..rect(side * 8 - 5, -3, 10, 7, _Art.ink)
            ..rect(side * 8 - 3, -2, 3, 1, _Art.white, .9)
            ..rect(side * 8 - 4, -1, 2, 1, _Art.white, .5);
        }
        k.stage.rect(-4, -2, 8, 2, _Art.ink);
      },
      x: x,
      y: y,
      turn: turn,
    );

    (num, num) nose(DuoScene k) => k.spot(41, 39);

    void left(DuoScene k) => k.arm(Side.left, 18, 71, paw: DuoPaw.flat);

    // A pata ajeitando a crista, que é a pose em que ela congela.
    void primp(DuoScene k, int i) {
      final (cx, cy) = k.crown;
      k.arm(
        Side.right,
        cx + 10 + sin(i * .9) * 2,
        cy + 8,
        paw: DuoPaw.flat,
        bend: 6,
        drop: 6,
      );
    }

    r
      ..open((k) => mirror(k), -2, -8)
      ..act(26, (k, t, i) {
        final wink = i > 14;
        k.sit(
          x: -8,
          y: -2,
          look: (2, 0),
          eyes: wink ? DuoEyes.half : DuoEyes.happy,
          mouth: DuoMouth.rest,
          turn: sin(i * .4),
        );
        mirror(k, eyes: wink ? DuoEyes.half : DuoEyes.open);
        left(k);
        primp(k, i);
        if (wink) k.stage.twinkle(62, 30, span(i, 15, 25));
      })
      ..act(14, (k, t, i) {
        // Caprichou demais.
        k.sit(
          x: -8,
          y: -2,
          look: (2, 0),
          eyes: DuoEyes.wide,
          stone: ease(span(i, 7, 13)),
        );
        mirror(k, stone: ease(span(i, 7, 13)));
        left(k);
        primp(k, 0);
        final beam = min(span(i, 1, 4), 1 - span(i, 9, 13));
        final (ex, ey) = k.spot(48, 38);
        k.stage
          ..poly(
            [(ex, ey - 1), (ex, ey + 2), (73, 60), (73, 42)],
            _Art.goldLight,
            alpha: .55 * beam,
          )
          ..disc(ex, ey, 4, 4, _Art.white, alpha: beam)
          ..disc(73, 51, 7 * beam, 9 * beam, _Art.white, alpha: .8 * beam);
        if (i > 4) {
          k.stage.poly(
            [(73, 44), (73, 58), (ex - 8, ey + 14), (ex - 8, ey - 14)],
            _Art.goldLight,
            alpha: .45 * beam,
          );
        }
      })
      ..act(44, (k, t, i) {
        // E fica. Passa uma borboleta. Passa uma mosca. Ninguém ajuda.
        k.sit(
          x: -8,
          y: -2,
          look: i > 22 ? (0, 2) : (2, 0),
          eyes: DuoEyes.wide,
          stone: 1,
        );
        mirror(k, stone: 1);
        left(k);
        primp(k, 0);
        final (nx, ny) = nose(k);
        final (x, y) = route(i, [
          (2, 100, 8),
          (12, 60, 14),
          (18, nx, ny + 4),
          (34, nx, ny + 4),
          (43, -10, 6),
        ]);
        k.stage.put(
          () => k.stage.butterfly(i ~/ (i > 18 && i < 34 ? 4 : 1)),
          x: x,
          y: y,
        );
      })
      ..act(18, (k, t, i) {
        final free = i > 9;
        k.sit(
          x: -8 + (free ? 0 : (i.isEven ? 1 : -1)),
          y: -2,
          eyes: free ? DuoEyes.tight : DuoEyes.wide,
          look: (2, 0),
          stone: free ? 0 : 1,
          turn: free ? (i % 4 < 2 ? 2 : -2) : 0,
        );
        mirror(k, stone: free ? 0 : 1);
        left(k);
        free ? k.arm(Side.right, 56, 71, paw: DuoPaw.flat) : primp(k, 0);
        k.stage.shards(
          38,
          40,
          span(i, 9, 17),
          _Art.stone,
          count: 20,
          far: 42,
          fall: 30,
        );
      })
      ..act(20, (k, t, i) {
        // Tá, ideia.
        k.sit(
          x: -8,
          y: -2,
          eyes: i < 8 ? DuoEyes.half : DuoEyes.open,
          look: (i < 8 ? 2 : 0, i < 8 ? 0 : 2),
          mouth: DuoMouth.rest,
          nod: i > 11 ? 3 : 0,
        );
        mirror(k, eyes: DuoEyes.shut);
        left(k);
        k.arm(Side.right, 54, i < 11 ? 71 : 90, paw: DuoPaw.flat);
        if (i > 3) {
          k.stage.put(() => k.stage.bulb(true), x: 56, y: 20, scale: 1.1);
        }
      })
      ..act(16, (k, t, i) {
        k.sit(
          x: -8,
          y: -2,
          eyes: i < 12 ? DuoEyes.open : DuoEyes.half,
          look: (0, i < 8 ? 2 : 0),
        );
        mirror(k, eyes: DuoEyes.shut);
        final (nx, ny) = nose(k);
        final (x, y) = route(i, [
          (0, 50, 92),
          (7, 46, 56),
          (12, nx, ny),
          (15, nx, ny),
        ]);
        shades(k, x, y, turn: (1 - ease(i / 12)) * .5);
        k
          ..arm(Side.left, x - 14, y + 2, bend: 7)
          ..arm(Side.right, x + 14, y + 2, bend: 7);
      })
      ..act(40, (k, t, i) {
        // Pode olhar à vontade.
        final nodding = i > 8;
        k.sit(
          x: -8,
          y: -2 + (nodding && i % 8 < 4 ? 1 : 0),
          eyes: DuoEyes.half,
          look: (2, 0),
          turn: sin(i * .4) * 2,
        );
        mirror(k, shades: true);
        final (nx, ny) = nose(k);
        shades(k, nx, ny);
        left(k);
        i < 12
            ? k.arm(Side.right, 60, 46, paw: DuoPaw.point, bend: 6)
            : k.arm(Side.right, 54, 71 - (i % 8 < 4 ? 2 : 0), paw: DuoPaw.flat);
        k.stage.twinkle(nx + 12, ny - 4, span(i, 2, 12));
        for (var n = 0; n < 2; n++) {
          final age = ((i + n * 11) % 22) / 22;
          if (nodding) {
            k.stage.float(
              DuoSign.note,
              _Art.goldLight,
              12 + n * 40,
              28 - age * 14,
              alpha: 1 - age,
            );
          }
        }
      })
      ..close((k) => mirror(k), -2, -8);
  },
);
