import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Jackalope: todo mundo vê, menos ele.
final lostPencilTale = DuoTale(
  'cade-o-lapis',
  'Cadê o lápis?',
  'Coça a cabeça e esquece o lápis na galhada. Procura em tudo, menos lá.',
  (r) {
    void pencil(DuoScene k, num x, num y, double turn) => k.stage.put(
      () => k.stage
        ..rect(-7, -1, 12, 3, _Art.gold)
        ..rect(-7, -1, 12, 1, _Art.goldLight)
        ..rect(-9, -1, 3, 3, _Art.pink)
        ..poly(const [(5, -1), (5, 2), (9, 1)], _Art.paper)
        ..dot(8, 0, _Art.ink),
      x: x,
      y: y,
      turn: turn,
    );

    // Preso entre os galhos.
    void stuck(DuoScene k, {num y = -3}) {
      final (x, py) = k.spot(48, 20);
      pencil(k, x, py, -.35);
    }

    void sheet(DuoScene k, int lines, {num up = 0, double turn = 0}) => k.on(
      () {
        k.stage
          ..rect(-18, -9, 36, 10, _Art.paper)
          ..rect(-18, -9, 36, 1, _Art.white);
        for (var n = 0; n < lines; n++) {
          k.stage.rect(
            -15 + (n ~/ 3) * 16,
            -7 + n % 3 * 3,
            12 - n % 2 * 4,
            1,
            _Art.steelDark,
          );
        }
      },
      42,
      up: up,
      turn: turn,
    );

    void left(DuoScene k) => k.arm(Side.left, 18, 71, paw: DuoPaw.flat);

    void write(DuoScene k, int i, {int from = 0}) {
      final x = 34 + (i % 12) * 1.4;
      pencil(k, x + 7, 63, -2.5);
      k.arm(Side.right, x + 9, 62);
    }

    r
      ..open((k) => sheet(k, 0), -3)
      ..act(26, (k, t, i) {
        k.sit(y: -3, look: (0, 2), eyes: DuoEyes.half, mouth: DuoMouth.line);
        sheet(k, i ~/ 9);
        left(k);
        write(k, i);
      })
      ..act(24, (k, t, i) {
        // Pensa… e guarda o lápis no melhor lugar do mundo.
        final (px, py) = k.spot(48, 20);
        final (x, y) = route(i, [
          (0, 50, 62),
          (6, px + 5, py + 3),
          (15, px + 5, py + 3),
          (22, 62, 71),
        ]);
        final there = i > 14;
        k.sit(
          y: -3,
          look: (i < 16 ? 1 : 0, i < 16 ? -2 : 2),
          eyes: i > 16 ? DuoEyes.happy : DuoEyes.open,
          mouth: i > 16 ? DuoMouth.open : DuoMouth.line,
        );
        sheet(k, 3);
        left(k);
        there
            ? stuck(k)
            : pencil(
                k,
                x - 3 + (i > 6 ? sin(i * 1.3) * 2 : 0),
                y - 1,
                mix(-2.5, -.35, ease(i / 6)),
              );
        k.arm(
          Side.right,
          x + (i > 6 && !there ? sin(i * 1.3) * 2 : 0),
          y,
          bend: 10,
          paw: there ? DuoPaw.flat : DuoPaw.fist,
        );
        if (i > 16) k.stage.put(() => k.stage.bulb(true), x: 78, y: 28);
      })
      ..act(20, (k, t, i) {
        // Escreve com… nada.
        final notice = i > 10;
        k.sit(
          y: -3,
          look: notice ? (1, 1) : (0, 2),
          eyes: notice ? DuoEyes.wide : DuoEyes.half,
          mouth: notice ? DuoMouth.small : DuoMouth.line,
        );
        sheet(k, 3);
        stuck(k);
        left(k);
        final x = 34 + (i % 12) * 1.4;
        notice
            ? k.arm(Side.right, 60, 54, paw: DuoPaw.open, bend: 8)
            : k.arm(Side.right, x + 9, 64);
        if (i > 13) k.stage.float(DuoSign.ask, _Art.goldLight, 76, 36, cell: 2);
      })
      ..act(24, (k, t, i) {
        // Embaixo da folha não está.
        final lift = min(ease(i / 6), 1 - ease(span(i, 17, 23)));
        k.sit(
          y: -1,
          nod: 2 * lift,
          look: (i < 12 ? -2 : 2, 2),
          eyes: DuoEyes.open,
          mouth: DuoMouth.line,
        );
        sheet(k, 3, up: lift * 9, turn: -.25 * lift);
        stuck(k);
        k
          ..arm(Side.left, 25, 70 - lift * 4)
          ..arm(Side.right, 59, 70 - lift * 12);
      })
      ..act(34, (k, t, i) {
        // Nem debaixo do balcão: isso ele prova jogando tudo para cima.
        k.me(
          y: 1,
          nod: 3,
          x: i % 6 < 3 ? -1 : 1,
          look: (i % 12 < 6 ? -2 : 2, 3),
          eyes: DuoEyes.tight,
          mouth: DuoMouth.open,
        );
        stuck(k);
        final things = [
          k.stage.boot,
          k.stage.mug,
          () => k.stage.fish(i),
          k.stage.teapot,
          k.stage.cake,
        ];
        for (var n = 0; n < 5; n++) {
          final age = span(i, n * 5, n * 5 + 13);
          if (age <= 0 || age >= 1) continue;
          final side = n.isEven ? 1 : -1;
          k.stage.put(
            things[n],
            x: 46 + side * (14 + age * 26),
            y: 80 - sin(age * pi) * 58,
            turn: side * age * 6,
            scale: .85,
          );
        }
        k
          ..counter()
          ..arm(Side.left, 26, 74 + i % 3, paw: DuoPaw.flat)
          ..arm(Side.right, 62, 76 - i % 3, paw: DuoPaw.flat);
      })
      ..act(18, (k, t, i) {
        // Desiste.
        k.sit(
          y: -3 + 3 * ease(t),
          eyes: DuoEyes.low,
          mouth: DuoMouth.sad,
          bend: (x, y) => y < 34 && (x < 38 || x > 57)
              ? ((x < 45 ? -1 : 1) * (34 - y) * .22 * t, -(34 - y) * .14 * t)
              : (0, 0),
        );
        sheet(k, 3);
        stuck(k);
        left(k);
        k.arm(Side.right, 66, 71, paw: DuoPaw.flat);
      })
      ..act(20, (k, t, i) {
        // Bate a testa no balcão. Tlec.
        final hit = i > 4;
        k.sit(
          y: 0,
          nod: keys(i, [(0, 0), (5, 9), (9, 7), (19, 5)]),
          eyes: i < 9 ? DuoEyes.shut : DuoEyes.wide,
          mouth: DuoMouth.line,
          look: (2, 2),
        );
        sheet(k, 3);
        left(k);
        final (px, py) = k.spot(48, 20);
        final (x, y) = route(i, [
          (5, px, py),
          (10, 72, 44),
          (13, 76, 70),
          (15, 75, 66),
          (17, 75, 71),
        ]);
        hit ? pencil(k, x, y, -.35 + min(i - 5, 12) * .53) : stuck(k);
        if (hit) k.stage.knock(46, 62, i - 5, r: 15);
        if (i > 12) k.stage.knock(75, 70, i - 13, r: 6);
      })
      ..act(16, (k, t, i) {
        k.sit(
          y: -3,
          look: i < 9 ? (3, 2) : (0, 0),
          eyes: i < 9 ? DuoEyes.wide : DuoEyes.half,
          mouth: DuoMouth.line,
          blush: span(i, 9, 13),
        );
        sheet(k, 3);
        left(k);
        pencil(k, 75, 71, 6.0);
        k.arm(Side.right, 62, 71, paw: DuoPaw.flat);
      })
      ..act(28, (k, t, i) {
        k.sit(y: -3, look: (0, 2), eyes: DuoEyes.happy, mouth: DuoMouth.grin);
        sheet(k, 3 + i ~/ 9);
        left(k);
        final x = 50 + (i % 10) * 1.2;
        pencil(k, x + 7, 63, -2.5);
        k.arm(Side.right, x + 9, 62);
      })
      ..close((k) {
        sheet(k, 6);
        pencil(k, 75, 71 + k.sink, 6.0);
      }, -3);
  },
);

/// Cogumelo: jardineiro de si mesmo.
final gardenTale = DuoTale(
  'jardim',
  'Jardim',
  'Planta três cogumelinhos e rega um demais. Ele cresce e vira gente.',
  (r) {
    const beds = [20, 42, 66], colors = [_Art.red, _Art.gold, _Art.blue];

    void soil(DuoScene k) => k.on(() {
      k.stage
        ..rect(-36, -7, 72, 8, _Art.woodDark)
        ..rect(-36, -7, 72, 1, _Art.woodLight)
        ..rect(-34, -9, 68, 3, _Art.soil);
      for (var n = 0; n < 18; n++) {
        k.stage.dot(-33 + duoNoise(n, 71) * 66, -9 + n % 2, _Art.soilLight);
      }
    }, 44);

    void grow(DuoScene k, int n, double size, {double turn = 0, double? wide}) {
      if (size > .06) {
        k.on(
          () => k.stage.sprout(colors[n]),
          beds[n],
          up: 8,
          scale: size,
          scaleX: wide ?? size,
          turn: turn,
        );
      }
    }

    // O regador, com a água caindo do bico.
    void can(DuoScene k, num x, num y, int i, {bool pour = true}) {
      if (pour) k.stage.rain(x - 19, x - 12, y, 64, i, count: 6);
      k.stage.put(
        () => k.stage
          ..ring(6, -2, 5, 1.6, _Art.steelDark)
          ..rect(-6, -6, 11, 11, _Art.steel)
          ..rect(-6, -6, 3, 11, _Art.steelLight)
          ..line(-6, 2, -13, -5, _Art.steel, width: 2.4)
          ..rect(-16, -7, 4, 3, _Art.steelLight),
        x: x,
        y: y,
        turn: pour ? -.45 : 0,
      );
      k.arm(Side.right, x + 9, y - 1, bend: 7);
    }

    void left(DuoScene k) => k.arm(Side.left, 14, 66, paw: DuoPaw.flat);

    // O do meio, quando já é um colega: ganha olhos e balança.
    void friend(
      DuoScene k,
      double size,
      int i, {
      bool shut = false,
      double turn = 0,
      bool smile = false,
    }) {
      k.on(
        () => k.stage.sprout(_Art.blue),
        beds[2],
        up: 8,
        scale: size,
        turn: turn,
      );
      if (size < 2) return;
      final x = beds[2] - 1 - size * .5 - turn * 8, y = 66 - size * 1.9;
      for (final side in [-3, 2]) {
        shut
            ? k.stage.rect(x + side - 1, y + 1, 3, 1, _Art.ink)
            : k.stage.rect(x + side, y - 1, 2, 4, _Art.ink);
      }
      if (smile) {
        k.stage
          ..rect(x - 1, y + 4, 3, 1, _Art.ink)
          ..rect(x - 5, y + 3, 2, 1, _Art.pink)
          ..rect(x + 5, y + 3, 2, 1, _Art.pink);
      }
    }

    r
      ..open((k) => soil(k), -3)
      ..act(24, (k, t, i) {
        // Uma sementinha em cada cova.
        final n = min(2, i ~/ 8), into = i % 8;
        k.sit(
          y: -3,
          look: (n - 1, 2),
          eyes: DuoEyes.half,
          mouth: DuoMouth.rest,
        );
        soil(k);
        left(k);
        final x = beds[n];
        k.arm(
          Side.right,
          x + 5,
          55 + (into > 3 ? 3 : 0),
          paw: DuoPaw.point,
          turn: pi,
          bend: 8,
        );
        if (into > 3) {
          k.stage.disc(x, 56 + (into - 3) * 2.4, 1.2, 1.5, colors[n]);
        }
      })
      ..act(34, (k, t, i) {
        final x = mix(36, 84, ease(t));
        k.sit(
          y: -3,
          look: (((x - 58) / 14).round(), 2),
          eyes: DuoEyes.happy,
          mouth: DuoMouth.grin,
        );
        soil(k);
        left(k);
        can(k, x, 46, i);
      })
      ..act(28, (k, t, i) {
        // Ploc, ploc, ploc.
        k.sit(
          y: -3 - (i > 18 && i % 6 < 3 ? 1 : 0),
          look: (min(2, i ~/ 7) - 1, 2),
          eyes: i > 18 ? DuoEyes.happy : DuoEyes.wide,
          mouth: i > 18 ? DuoMouth.open : DuoMouth.small,
        );
        soil(k);
        for (var n = 0; n < 3; n++) {
          final from = 2 + n * 7;
          grow(
            k,
            n,
            keys(i, [(from, 0), (from + 4, 1.7), (from + 7, 1.4)]),
            turn: sin(i * .4 + n) * .08,
          );
          if (i >= from) k.stage.knock(beds[n], 56, i - from, r: 7);
        }
        left(k);
      })
      ..act(24, (k, t, i) {
        // Só mais um pouquinho no azul.
        k.sit(
          y: -3,
          x: -4 * ease(t),
          look: (2, 2),
          eyes: DuoEyes.happy,
          mouth: DuoMouth.grin,
        );
        soil(k);
        grow(k, 0, 1.4);
        grow(k, 1, 1.4);
        grow(k, 2, 1.4 + ease(span(i, 10, 23)) * .5);
        left(k);
        can(k, 83, 38, i, pour: i > 4);
      })
      ..act(26, (k, t, i) {
        // Ops.
        final size = keys(i, [
          (0, 1.9),
          (6, 2.5),
          (9, 2.3),
          (15, 3.4),
          (18, 3.1),
          (24, 4),
        ]);
        k.sit(
          y: -3,
          x: -4 - ease(t) * 12,
          look: (3, i > 14 ? -1 : 1),
          eyes: DuoEyes.wide,
          mouth: i > 12 ? DuoMouth.open : DuoMouth.small,
        );
        soil(k);
        grow(k, 0, 1.4);
        grow(k, 1, 1.4 - ease(t) * .2);
        friend(k, size, i, shut: true, turn: sin(i * .9) * .07);
        k.arm(Side.left, 8, 66, paw: DuoPaw.flat);
        for (var n = 0; n < 3; n++) {
          k.stage.twinkle(
            60 + n * 10,
            24 + n % 2 * 8,
            span(i, 6 + n * 5, 16 + n * 5),
          );
        }
      })
      ..act(40, (k, t, i) {
        // Oi.
        final awake = i > 6;
        final sway = sin(i * .35);
        k.sit(
          y: -3,
          x: -16,
          tilt: i > 16 ? sway * .06 : 0,
          look: (2, 0),
          eyes: i < 14 ? DuoEyes.wide : DuoEyes.happy,
          mouth: i < 14 ? DuoMouth.small : DuoMouth.open,
          blush: i > 14 ? 1 : 0,
        );
        soil(k);
        grow(k, 0, 1.4, turn: i > 16 ? sway * .2 : 0);
        grow(k, 1, 1.2, turn: i > 16 ? -sway * .2 : 0);
        friend(
          k,
          4,
          i,
          shut: !awake || i % 15 < 2,
          turn: i > 16 ? sway * .1 : 0,
          smile: i > 10,
        );
        k.arm(Side.left, 8, 66, paw: DuoPaw.flat);
        for (var n = 0; n < 2; n++) {
          final age = ((i + n * 10) % 20) / 20;
          if (i > 16) {
            k.stage.float(
              DuoSign.note,
              _Art.goldLight,
              44 + n * 32,
              22 - age * 12,
              alpha: 1 - age,
            );
          }
        }
      })
      ..act(20, (k, t, i) {
        // Murcha de volta, pffff.
        final size = keys(i, [(0, 4), (4, 4.2), (14, 1.4), (19, 1.4)]);
        k.sit(
          y: -3,
          x: -16 + ease(t) * 16,
          look: (2, 2),
          eyes: i < 12 ? DuoEyes.open : DuoEyes.happy,
          mouth: DuoMouth.grin,
        );
        soil(k);
        grow(k, 0, 1.4);
        grow(k, 1, 1.2 + ease(t) * .2);
        friend(
          k,
          size,
          i,
          shut: true,
          turn: i > 4 && i < 14 ? sin(i * 2) * .18 : 0,
        );
        left(k);
        for (var n = 0; n < 4; n++) {
          k.stage.puff(
            66 + n * 5,
            44 - n * 6,
            span(i, 4 + n * 2, 14 + n * 2),
            size: 7,
          );
        }
      })
      ..close((k) {
        soil(k);
        for (var n = 0; n < 3; n++) {
          grow(k, n, 1.4);
        }
      }, -3);
  },
);

/// Fantasminha: a assombração menos temida do reino.
final booTale = DuoTale(
  'buu',
  'Buu!',
  'Tenta assustar o gato, e o gato nem liga. Um miado resolve quem assusta quem.',
  (r) {
    void cat(
      DuoScene k,
      int i, {
      num x = 70,
      int pose = 0,
      num paw = 0,
      bool shut = false,
      int look = 0,
      num up = 0,
      double? flip,
    }) => k
      ..shade(x, 9)
      ..on(
        () => k.stage.cat(pose, i, paw: paw, shut: shut, look: look),
        x,
        up: up,
        scale: 1.15,
        scaleX: flip,
      );

    void hands(DuoScene k, {num up = 0, double wide = 0, num tremble = 0}) => k
      ..arm(
        Side.left,
        16 - wide * 6 + tremble,
        71 - up,
        paw: up > 8 ? DuoPaw.open : DuoPaw.flat,
      )
      ..arm(
        Side.right,
        56 + wide * 8 + tremble,
        71 - up,
        paw: up > 8 ? DuoPaw.open : DuoPaw.flat,
      );

    // Um susto: some atrás do balcão e sobe de uma vez.
    void boo(int n) {
      r
        ..act(16, (k, t, i) {
          final down = ease(span(i, 4, 14));
          k.sit(
            x: -6,
            y: -4 + down * 84,
            eyes: DuoEyes.half,
            mouth: DuoMouth.grin,
            look: (2, 1),
          );
          cat(k, i, look: 0, shut: i % 13 < 2);
          if (down < .1) hands(k);
        })
        ..act(8, (k, t, i) {
          k.counter();
          cat(k, i + 16, look: n == 0 ? 0 : 1);
        })
        ..act(26, (k, t, i) {
          final up = keys(i, [(0, 80), (3, -10), (6, -4), (25, -4)]);
          final fierce = i < 19;
          k.sit(
            x: -6,
            y: up,
            wide: fierce ? 1.08 + n * .06 : 1,
            tall: fierce ? 1.06 + n * .06 : 1,
            eyes: fierce
                ? (n == 0 ? DuoEyes.wide : DuoEyes.tight)
                : DuoEyes.open,
            mouth: fierce ? DuoMouth.big : DuoMouth.small,
            look: (2, 0),
          );
          cat(
            k,
            i + 24,
            shut: n == 1 ? i > 6 : i % 13 < 2,
            paw: n == 0 && i > 11 ? (i % 6 < 3 ? 5 : 2) : 0,
          );
          // Os braços só depois do corpo, senão chegam primeiro.
          if (i > 2) {
            hands(
              k,
              up: fierce ? 34 + sin(i * .8) * 3 : 34 * (1 - span(i, 19, 25)),
              wide: fierce ? 1 : 0,
            );
          }
          if (i > 1 && i < 12) k.stage.knock(40, 34, i - 2, r: 36);
          if (n == 1 && i > 12) {
            k.stage.float(
              DuoSign.sleep,
              _Art.blueLight,
              78 + (i - 12) * .3,
              44 - (i - 12) * .7,
            );
          }
        });
    }

    r
      ..open((k) => cat(k, 0), -4)
      ..act(14, (k, t, i) {
        k.sit(
          x: -6 * ease(t),
          y: -4,
          eyes: i > 6 ? DuoEyes.half : DuoEyes.open,
          look: (2, 1),
          mouth: i > 6 ? DuoMouth.grin : DuoMouth.rest,
        );
        cat(k, i);
        hands(k);
      });
    boo(0);
    boo(1);
    r
      ..act(22, (k, t, i) {
        k.sit(
          x: -6,
          y: -4 + 3 * ease(t),
          eyes: DuoEyes.low,
          mouth: DuoMouth.sad,
          look: (-2, 2),
          turn: -1,
        );
        cat(k, i, look: 0, shut: i < 6);
        hands(k);
      })
      ..act(16, (k, t, i) {
        // Miau.
        final fright = i > 2;
        k.sit(
          x: -6,
          y: fright ? keys(i, [(3, -1), (6, -15), (11, -8), (15, -10)]) : -1,
          tall: fright ? 1.14 : 1,
          wide: fright ? .93 : 1,
          eyes: fright ? DuoEyes.wide : DuoEyes.low,
          mouth: fright ? DuoMouth.big : DuoMouth.sad,
          look: (2, 1),
        );
        cat(k, i, up: i < 5 ? 2 : 0);
        if (fright) hands(k, up: 40, wide: 1);
        k.stage.knock(68, 50, i, r: 13);
        if (i < 11) {
          k.stage.float(DuoSign.alert, _Art.goldLight, 68, 36, cell: 2);
        }
      })
      ..act(18, (k, t, i) {
        // Quem é o fantasma aqui, afinal?
        final shake = i.isEven ? 1 : -1;
        k.sit(
          x: -9 + shake,
          y: 16,
          eyes: i < 10 ? DuoEyes.tight : DuoEyes.wide,
          mouth: DuoMouth.wavy,
          look: (2, 0),
        );
        cat(k, i, shut: i % 9 < 2);
        hands(k, tremble: shake);
      })
      ..act(34, (k, t, i) {
        // O gato vem, encosta e ronrona.
        final x = keys(i, [(0, 70), (12, 50)]);
        final close = i > 13;
        k.sit(
          x: -9 + ease(t) * 5,
          y: 16 - 20 * ease(span(i, 8, 20)),
          eyes: close ? DuoEyes.happy : DuoEyes.wide,
          mouth: close ? DuoMouth.grin : DuoMouth.small,
          look: (1, 2),
          blush: close ? 1 : 0,
        );
        cat(k, i, x: x, pose: i < 12 ? 1 + i ~/ 2 % 2 : 3, shut: close);
        k
          ..arm(Side.left, 14, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            close ? 50 + sin(i * .6) * 4 : 62,
            close ? 62 : 71,
            paw: DuoPaw.flat,
            bend: 6,
          );
        for (var n = 0; n < 2; n++) {
          final age = span(i, 16 + n * 6, 30 + n * 4);
          if (age > 0 && age < 1) {
            k.stage.float(
              DuoSign.heart,
              _Art.redLight,
              62 + n * 10,
              52 - age * 16,
              alpha: 1 - span(age, .7, 1),
            );
          }
        }
      })
      ..close((k) => cat(k, 40, x: 50, pose: 3, shut: true), -4, -4);
  },
);

/// Minotauro: se perde no próprio labirinto.
final mazeTale = DuoTale(
  'labirinto',
  'Labirinto',
  'Segue com o dedo, dá num beco, tenta de novo. Depois passa por cima.',
  (r) {
    const walls = [
      (2, 0, 2, 2),
      (3, 1, 3, 3),
      (3, 1, 5, 1),
      (6, 0, 6, 2),
      (4, 2, 6, 2),
      (3, 3, 7, 3), //
      (8, 2, 8, 4),
      (7, 1, 7, 2),
      (7, 1, 9, 1),
      (1, 3, 2, 3),
      (9, 2, 9, 3),
      (1, 1, 1, 2),
    ];
    const first = [(0.0, 2.5), (2.5, 2.5), (2.5, .5), (5.4, .5), (5.4, 1.4)];
    const second = [(0.0, 2.5), (2.5, 2.5), (2.5, 3.5), (7.5, 3.5), (7.5, 2.4)];
    (num, num) at((double, double) cell) =>
        (cell.$1 * 5.4 - 27, cell.$2 * 5.4 - 23.5);

    (num, num) along(List<(double, double)> way, double t) {
      final step = t * (way.length - 1), n = min(step.floor(), way.length - 2);
      return at((
        mix(way[n].$1, way[n + 1].$1, step - n),
        mix(way[n].$2, way[n + 1].$2, step - n),
      ));
    }

    void sheet(
      DuoScene k, {
      double one = 0,
      double two = 0,
      double ram = 0,
      num up = 0,
    }) => k.on(
      () {
        final s = k.stage;
        s
          ..rect(-31, -27, 62, 27, _Art.paper)
          ..rect(-31, -27, 62, 1, _Art.white)
          ..rect(-31, -3, 62, 3, _Art.paperDark);
        void wall((num, num) a, (num, num) b) =>
            s.line(a.$1, a.$2, b.$1, b.$2, _Art.woodDeep);
        wall(at((0, 0)), at((10, 0)));
        wall(at((0, 4)), at((10, 4)));
        wall(at((0, 0)), at((0, 2)));
        wall(at((0, 3)), at((0, 4)));
        wall(at((10, 0)), at((10, 1)));
        wall(at((10, 2)), at((10, 4)));
        for (final (a, b, c, d) in walls) {
          // Por onde ele passou não sobra parede.
          if (ram * 10 > a && b < 3 && d > 1 && a > 1) continue;
          wall(
            at((a.toDouble(), b.toDouble())),
            at((c.toDouble(), d.toDouble())),
          );
        }
        for (final (way, t, color) in [
          (first, one, _Art.red),
          (second, two, _Art.blue),
        ]) {
          for (var q = 0.0; q < t; q += .02) {
            final (x, y) = along(way, q);
            s.dot(x, y, color);
          }
          if (t >= 1) {
            final (x, y) = along(way, 1);
            s.sign(DuoSign.no, color, x: x, y: y);
          }
        }
        if (ram > 0) {
          final (ax, ay) = at((0, 2.4));
          final (bx, by) = at((10, 1.5));
          s.line(
            ax,
            ay,
            mix(ax, bx, ram),
            mix(ay, by, ram),
            _Art.red,
            width: 3,
          );
        }
      },
      46,
      up: up,
    );

    void trace(
      DuoScene k,
      List<(double, double)> way,
      double t, {
      num y = -9,
      DuoEyes eyes = DuoEyes.open,
      required void Function() draw,
    }) {
      final (x, py) = along(way, t);
      k.sit(
        y: y,
        look: ((x / 11).round(), 2),
        eyes: eyes,
        mouth: DuoMouth.line,
      );
      draw();
      k
        ..arm(Side.left, 13, 62, paw: DuoPaw.flat)
        ..arm(
          Side.right,
          46 + x + 2,
          74 + py + 6,
          paw: DuoPaw.point,
          turn: -.5,
          bend: 9,
        );
    }

    void grip(DuoScene k) => k
      ..arm(Side.left, 14, 60, paw: DuoPaw.flat)
      ..arm(Side.right, 78, 60, paw: DuoPaw.flat);

    r
      ..open((k) => sheet(k), -9)
      ..act(14, (k, t, i) {
        k.sit(y: -9, look: (i < 7 ? -1 : 1, 2));
        sheet(k);
        grip(k);
      })
      ..act(
        34,
        (k, t, i) =>
            trace(k, first, ease(t), draw: () => sheet(k, one: ease(t))),
      )
      ..act(16, (k, t, i) {
        k.sit(
          y: -9,
          eyes: i < 6 ? DuoEyes.wide : DuoEyes.half,
          mouth: i < 6 ? DuoMouth.small : DuoMouth.line,
          look: (0, 2),
        );
        sheet(k, one: 1);
        k.arm(Side.left, 14, 60, paw: DuoPaw.flat);
        final (cx, cy) = k.crown;
        k.arm(
          Side.right,
          cx + 12 + sin(i * 1.2) * 2,
          cy + 7,
          paw: DuoPaw.flat,
          bend: 12,
        );
      })
      ..act(
        34,
        (k, t, i) => trace(
          k,
          second,
          ease(t),
          eyes: DuoEyes.half,
          draw: () => sheet(k, one: 1, two: ease(t)),
        ),
      )
      ..act(26, (k, t, i) {
        // Respira fundo. Não adianta.
        final puff = i > 11;
        k.sit(
          y: -9,
          eyes: puff ? DuoEyes.tight : DuoEyes.low,
          mouth: DuoMouth.line,
          nod: puff ? 2 : -3 * ease(i / 10),
          x: puff ? (i.isEven ? 1 : -1) : 0,
        );
        sheet(k, one: 1, two: 1);
        grip(k);
        final (nx, ny) = k.spot(46, 48);
        for (final side in [-1, 1]) {
          for (var n = 0; n < 6; n++) {
            final age = span(i, 11 + n * 1.5, 22 + n * 1.5);
            k.stage.puff(
              nx + side * (5 + age * 32),
              ny - age * 6,
              age,
              size: 8,
            );
          }
        }
      })
      ..act(18, (k, t, i) {
        final ram = keys(i, [(3, 0), (10, 1)]);
        k.sit(
          y: keys(i, [(0, -9), (3, -13), (6, -5), (12, -6), (17, -9)]),
          x: keys(i, [(0, -3), (3, -6), (10, 7), (17, 0)]),
          eyes: DuoEyes.tight,
          mouth: DuoMouth.big,
        );
        sheet(k, one: 1, two: 1, ram: ram, up: i > 3 && i < 11 ? i % 2 * 2 : 0);
        grip(k);
        for (var n = 0; n < 3; n++) {
          k.stage.shards(
            34 + n * 14,
            60 - n * 2,
            span(i, 5 + n * 2, 16 + n),
            _Art.woodDark,
            count: 7,
            far: 14,
            fall: 14,
          );
        }
      })
      ..act(30, (k, t, i) {
        final up = min(span(i, 0, 6), 1 - span(i, 24, 29));
        k.sit(
          y: -9 - (i % 8 < 4 ? 2 * up : 0),
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
        );
        sheet(k, one: 1, two: 1, ram: 1);
        k
          ..arm(Side.left, 14, 60 - up * 24, paw: DuoPaw.fist)
          ..arm(Side.right, 78, 60 - up * 24, paw: DuoPaw.fist);
        k.stage.put(
          () => k.stage.flag(_Art.red, i),
          x: 74,
          y: 60,
          scale: ease(span(i, 0, 5)),
        );
        k.stage
          ..twinkle(24, 18, span(i, 4, 15))
          ..twinkle(70, 14, span(i, 10, 21));
      })
      ..close((k) => sheet(k, one: 1, two: 1, ram: 1), -9);
  },
);
