import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Kraken: oito braços, oito tarefas, um nó.
final eightArmsTale = DuoTale(
  'oito-bracos',
  'Oito braços',
  'Faz oito coisas ao mesmo tempo até dar um nó. Depois faz uma só.',
  (r) {
    // De onde sai cada tentáculo e onde ele trabalha.
    const work = [
      (16, 74, 9, 50, -9),
      (22, 74, 12, 27, -12),
      (30, 74, 27, 9, -14),
      (62, 74, 65, 9, 14),
      (70, 74, 80, 27, 12),
      (76, 74, 83, 50, 9),
    ];

    void item(DuoScene k, int n, num x, num y, {double turn = 0, int i = 0}) =>
        k.stage.put(
          switch (n) {
            0 => k.stage.mug,
            1 => k.stage.quill,
            2 => () => k.stage.loupe(null, r: 6),
            3 => () => k.stage.flag(_Art.red, i),
            4 => k.stage.stamp,
            _ => k.stage.letter,
          },
          x: x,
          y: y,
          turn: turn,
        );

    // A lupa se desenha em volta da lente; deitada, ela apoia no tampo.
    num floor(int n) => n == 2 ? 65 : 74;

    (num, num) busy(int n, int i) => switch (n) {
      0 => (0, sin(i * .3) * 3),
      1 => (sin(i * 1.1) * 3, 0),
      2 => (cos(i * .35) * 4, sin(i * .35) * 3),
      3 => (sin(i * .6) * 5, 0),
      4 => (0, i % 10 < 3 ? 5 : 0),
      _ => (sin(i * .4) * 2, cos(i * .4) * 2),
    };

    void limb(DuoScene k, int n, num x, num y, int i, {num? bow}) {
      final (x0, y0, _, _, b) = work[n];
      k.stage.tentacle(
        x0,
        y0,
        x,
        y,
        k.face.paw,
        bow: bow ?? b,
        beat: i + n * 5,
        width: 6,
      );
    }

    void cup(DuoScene k, num y) => k
      ..stage.put(() => k.stage.cup(.8), x: 45, y: y, scale: .9)
      ..arm(Side.left, 37, y - 4)
      ..arm(Side.right, 54, y - 4);

    r
      ..open(null, -2)
      ..act(42, (k, t, i) {
        // Um por um, cada braço volta com alguma coisa.
        k.sit(
          y: -2,
          eyes: DuoEyes.happy,
          mouth: i > 24 ? DuoMouth.open : DuoMouth.grin,
          look: (i ~/ 6 % 2 == 0 ? -2 : 2, 0),
        );
        for (var n = 0; n < 6; n++) {
          final up = ease(span(i, n * 5, n * 5 + 9));
          if (up <= 0) continue;
          final (x0, y0, x, y, _) = work[n];
          final px = mix(x0, x, up), py = mix(y0 + 16, y, up);
          limb(k, n, px, py, i);
          item(k, n, px, py, i: i);
        }
        k.counter();
        if (i > 32) cup(k, mix(92, 72, ease(span(i, 32, 40))));
      })
      ..act(44, (k, t, i) {
        k.sit(
          y: -2,
          eyes: i % 17 < 2 ? DuoEyes.shut : DuoEyes.open,
          look: (
            const [-3, 0, 3, 0][i ~/ 9 % 4],
            const [0, -2, 0, 1][i ~/ 9 % 4],
          ),
          mouth: DuoMouth.line,
        );
        for (var n = 0; n < 6; n++) {
          final (_, _, x, y, _) = work[n];
          final (dx, dy) = busy(n, i);
          limb(k, n, x + dx, y + dy, i);
          item(k, n, x + dx, y + dy, turn: dx * .05, i: i);
          if (n == 4 && i % 10 == 2) k.stage.knock(x, y + 6, 0, r: 6);
        }
        k.counter();
        cup(k, 72 + sin(i * .3));
        for (final (n, x) in const [(0, 14), (1, 80)]) {
          final age = ((i + n * 9) % 18) / 18;
          k.stage.float(
            DuoSign.yes,
            _Art.greenLight,
            x,
            20 - age * 10,
            alpha: 1 - age,
          );
        }
      })
      ..act(26, (k, t, i) {
        // Trocou um, trocou outro… cruzou.
        k.sit(
          y: -2,
          eyes: DuoEyes.wide,
          mouth: DuoMouth.wavy,
          look: (i % 8 < 4 ? -2 : 2, i % 6 < 3 ? 1 : -1),
          x: i > 14 ? (i.isEven ? 1 : -1) : 0,
        );
        for (var n = 0; n < 6; n++) {
          final (_, _, x, y, _) = work[n];
          final (_, _, tx, ty, _) = work[(n + 3) % 6];
          final go = ease(t) * .62;
          final px = mix(x, tx, go), py = mix(y, ty, go) + sin(i * .5 + n) * 3;
          limb(k, n, px, py, i, bow: sin(i * .3 + n) * 16);
          item(k, n, px, py, turn: sin(i * .4 + n) * .5, i: i);
        }
        k.counter();
        cup(k, 72);
      })
      ..act(22, (k, t, i) {
        // Pronto: um novelo.
        final pull = i > 9 ? (i.isEven ? 2 : -2) : 0;
        k.sit(
          y: -2,
          eyes: i < 9 ? DuoEyes.half : DuoEyes.tight,
          mouth: i < 9 ? DuoMouth.line : DuoMouth.big,
          x: pull / 2,
        );
        k.counter();
        final color = k.face.paw;
        for (var n = 0; n < 6; n++) {
          final (x0, y0, _, _, b) = work[n];
          k.stage.tentacle(
            x0,
            y0,
            46 + pull,
            60,
            color,
            bow: b * 1.6,
            beat: i + n,
            width: 6,
          );
        }
        k.stage.put(
          () {
            k.stage.disc(0, 0, 14, 11, color);
            final dark = duoMix(color, _Art.ink, .4),
                light = duoMix(color, _Art.bright, .25);
            for (var n = 0; n < 5; n++) {
              final a = n * 1.26;
              k.stage
                ..ring(cos(a) * 5, sin(a) * 4, 6, 1.2, dark)
                ..disc(cos(a) * 8, sin(a) * 6, 1.6, 1.2, light);
            }
          },
          x: 46 + pull,
          y: 60,
        );
        if (i > 3 && i < 12) {
          k.stage.float(DuoSign.alert, _Art.redLight, 78, 20, cell: 2);
        }
      })
      ..act(34, (k, t, i) {
        // Estala, voa tudo, e cada coisa cai no seu lugar.
        k.sit(
          y: i < 5 ? -8 : -2,
          eyes: i < 24 ? DuoEyes.wide : DuoEyes.shut,
          mouth: i < 24 ? DuoMouth.open : DuoMouth.line,
          look: i < 24 ? (0, -2) : (0, 0),
        );
        const spots = [12, 22, 33, 60, 70, 81];
        for (var n = 0; n < 6; n++) {
          final land = 14 + n * 3;
          final (x, y) = route(i, [
            (0, 46, 58),
            (6, 46 + (n - 2.5) * 15, 6),
            (land, spots[n], floor(n)),
            (33, spots[n], floor(n)),
          ]);
          item(
            k,
            n,
            x,
            y - (i == land + 1 ? 2 : 0),
            turn: i < land ? (i - land) * .35 : 0,
            i: i,
          );
          if (i >= land) k.stage.knock(spots[n], 70, i - land, r: 7);
        }
        if (i < 6) k.stage.knock(46, 58, i, r: 18);
      })
      ..act(30, (k, t, i) {
        // Uma coisa de cada vez.
        final sip = min(span(i, 6, 11), 1 - span(i, 20, 25));
        k.sit(
          y: -2,
          eyes: sip > .5 ? DuoEyes.shut : DuoEyes.happy,
          mouth: sip > .9 ? DuoMouth.small : DuoMouth.grin,
          blush: span(i, 16, 22),
        );
        const spots = [12, 22, 33, 60, 70, 81];
        for (var n = 0; n < 6; n++) {
          item(k, n, spots[n], floor(n), i: i);
        }
        final y = 72 - sip * 24;
        k
          ..stage.put(() => k.stage.cup(.8), x: 46, y: y, scale: .9)
          ..arm(Side.right, 54, y - 4);
        k.stage.steam(45, y - 14, i, alpha: .5);
      })
      ..close((k) {
        const spots = [12, 22, 33, 60, 70, 81];
        for (var n = 0; n < 6; n++) {
          item(k, n, spots[n], floor(n) + k.sink);
        }
      }, -2);
  },
);

/// Água-viva: apaga a sala e leva o fundo do mar para o balcão.
final deepLightTale = DuoTale(
  'luz-do-fundo',
  'Luz do fundo',
  'Escurece tudo e acende por dentro. Os peixinhos vêm dançar em volta.',
  (r) {
    void water(DuoScene k, double deep, int i) {
      k.stage.rect(0, 0, 92, 92, _Art.deep, .86 * deep);
      for (var n = 0; n < 9; n++) {
        final y = 92 - ((i * .7 + n * 23) % 96);
        k.stage.disc(
          8 + duoNoise(n, 51) * 76 + sin(i * .1 + n) * 3,
          y,
          1 + n % 2,
          1 + n % 2,
          _Art.glass,
          alpha: .5 * deep,
        );
      }
    }

    void small(
      DuoScene k,
      num x,
      num y,
      int beat, {
      bool left = false,
      int color = _Art.ember,
    }) => k.stage.put(
      () {
        final flip = left ? -1 : 1, tail = beat % 4 < 2 ? 1 : 0;
        k.stage
          ..disc(0, 0, 3.6, 2.4, color)
          ..poly([
            (-3 * flip, 0),
            (-7 * flip, -3 + tail),
            (-7 * flip, 3 - tail),
          ], color)
          ..dot(2 * flip, -1, _Art.ink)
          ..dot(0, -1, _Art.white);
      },
      x: x,
      y: y,
    );

    // A pulsação dela, que é o que ilumina o resto.
    double pulse(int i) => .5 + sin(i * .2) * .5;

    void glow(DuoScene k, double strong) => k.stage
      ..disc(
        44,
        34,
        44 * strong,
        40 * strong,
        _Art.blueLight,
        alpha: .12 * strong,
      )
      ..disc(44, 34, 32 * strong, 30 * strong, _Art.glass, alpha: .16 * strong);

    DuoBend drift(int i) =>
        (x, y) => y > 48 ? (sin(i * .22 + y * .22) * 2.4, 0) : (0, 0);

    void hands(DuoScene k, {num up = 0}) => k
      ..arm(
        Side.left,
        22 - up * .3,
        71 - up,
        paw: up > 6 ? DuoPaw.open : DuoPaw.flat,
      )
      ..arm(
        Side.right,
        68 + up * .3,
        71 - up,
        paw: up > 6 ? DuoPaw.open : DuoPaw.flat,
      );

    // Do balcão só fica a penumbra, para ela ser a única luz.
    void dusk(DuoScene k, double deep) =>
        k.stage.rect(0, 71, 92, 21, _Art.deep, .5 * deep);

    r
      ..open(null, -2)
      ..act(24, (k, t, i) {
        final deep = ease(span(i, 4, 23));
        water(k, deep, i);
        k.sit(
          y: -2,
          eyes: i < 16 ? DuoEyes.shut : DuoEyes.half,
          mouth: DuoMouth.rest,
          bend: drift(i),
        );
        dusk(k, deep);
        hands(k);
      })
      ..act(24, (k, t, i) {
        // Acende.
        water(k, 1, i + 24);
        glow(k, ease(t) * (.7 + pulse(i) * .3));
        k.sit(
          y: -2 - ease(t) * 3,
          eyes: i < 12 ? DuoEyes.shut : DuoEyes.happy,
          mouth: DuoMouth.grin,
          bend: drift(i),
        );
        dusk(k, 1);
        hands(k);
        for (var n = 0; n < 5; n++) {
          k.stage.dot(30 + n * 7, 20 + (n * 5) % 9, _Art.white, ease(t));
        }
      })
      ..act(64, (k, t, i) {
        // Vêm três, depois o cardume inteiro.
        water(k, 1, i + 48);
        glow(k, .7 + pulse(i) * .4);
        final count = i < 18 ? 3 : 8;
        void school(bool behind) {
          for (var n = 0; n < count; n++) {
            final a = i * .1 + n * 2 * pi / count + (n < 3 ? 0 : .3);
            final far = sin(a) < 0;
            if (far != behind) continue;
            final come = ease(span(i, n < 3 ? 0 : 18, n < 3 ? 14 : 30));
            final rx = mix(70, 36, come);
            small(
              k,
              45 + cos(a) * rx,
              40 + sin(a) * 13 + sin(i * .3 + n) * 2,
              i + n,
              left: sin(a) > 0,
              color: const [_Art.ember, _Art.goldLight, _Art.pink][n % 3],
            );
          }
        }

        school(true);
        k.sit(
          y: -5 + sin(i * .2) * 1.5,
          eyes: i < 20 ? DuoEyes.wide : DuoEyes.happy,
          mouth: i < 20 ? DuoMouth.small : DuoMouth.open,
          look: (((i ~/ 5) % 3) - 1, 0),
          blush: span(i, 20, 26),
          bend: drift(i),
        );
        dusk(k, 1);
        hands(k, up: i > 24 ? 16 + sin(i * .35) * 6 : 0);
        school(false);
      })
      ..act(26, (k, t, i) {
        // Um para no nariz dela. Beijinho.
        water(k, 1, i + 112);
        glow(k, .8 + pulse(i + 64) * .3);
        final (x, y) = route(i, [
          (0, 84, 46),
          (12, 71, 37),
          (18, 70, 37),
          (25, 96, 22),
        ]);
        k.sit(
          y: -5,
          eyes: i < 12 ? DuoEyes.open : DuoEyes.happy,
          look: (1, 0),
          mouth: i > 10 && i < 18 ? DuoMouth.blow : DuoMouth.grin,
          blush: 1,
          bend: drift(i),
        );
        dusk(k, 1);
        hands(k);
        small(k, x, y, i, left: i < 19);
        final age = span(i, 13, 25);
        if (age > 0 && age < 1) {
          k.stage.float(
            DuoSign.heart,
            _Art.redLight,
            77,
            25 - age * 13,
            alpha: 1 - span(age, .7, 1),
          );
        }
      })
      ..act(24, (k, t, i) {
        final deep = 1 - ease(t);
        water(k, deep, i + 138);
        glow(k, .8 * deep);
        k.sit(
          y: -2,
          eyes: i < 12 ? DuoEyes.shut : DuoEyes.open,
          mouth: i < 12 ? DuoMouth.open : DuoMouth.rest,
          bend: drift(i),
        );
        dusk(k, deep);
        hands(k);
      })
      ..close(null, -2);
  },
);

/// Caranguejo: com duas tesouras de nascença, papel não dura.
final paperChainTale = DuoTale(
  'corrente-de-papel',
  'Corrente de papel',
  'Dobra, corta, corta, corta e abre: uma ciranda de caranguejinhos.',
  (r) {
    const colors = [
      _Art.redLight,
      _Art.goldLight,
      _Art.blueLight,
      _Art.greenLight,
      _Art.pinkLight,
    ];

    // As pinças de cima abrem e fecham.
    DuoBend snip(bool shut) =>
        (x, y) => y < 48 && shut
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
        : (0, 0);

    void scraps(DuoScene k, int count) {
      for (var n = 0; n < count; n++) {
        k.stage.rect(
          24 + duoNoise(n, 61) * 44,
          71 + n % 3 + k.sink,
          2,
          1,
          n.isEven ? _Art.paper : _Art.white,
        );
      }
    }

    // Um caranguejinho recortado; [open] de 0 a 1 é a sanfona.
    void doll(DuoScene k, num x, num y, int color, double open) => k.stage.put(
      () => k.stage
        ..disc(0, 0, 4, 3, color)
        ..rect(-6, -4, 2, 3, color)
        ..rect(4, -4, 2, 3, color)
        ..rect(-7, 0, 14, 1, color)
        ..rect(-3, 3, 1, 2, color)
        ..rect(2, 3, 1, 2, color)
        ..dot(-2, -1, _Art.ink)
        ..dot(1, -1, _Art.ink),
      x: x,
      y: y,
      scale: 1.35,
      scaleX: 1.35 * max(.12, open),
    );

    void chain(DuoScene k, double open, num y, {double sway = 0}) {
      for (var n = 0; n < 5; n++) {
        final far = (n - 2) * 16 * open;
        doll(
          k,
          46 + far,
          y -
              (4 - (n - 2) * (n - 2)) * -1.2 * open +
              sin(sway + n) * (sway == 0 ? 0 : 1.4),
          colors[n],
          open,
        );
      }
    }

    void paperAt(DuoScene k, num y, double folded, {int cuts = 0}) =>
        k.stage.put(
          () {
            final w = mix(26, 9, folded);
            k.stage
              ..rect(-w / 2, -8, w, 16, _Art.paper)
              ..rect(-w / 2, -8, w, 1, _Art.white)
              ..rect(w / 2 - 1, -8, 1, 16, _Art.paperDark);
            for (var q = 0; q < 3; q++) {
              if (folded > .3) {
                k.stage.rect(-w / 2 + 2 + q * 2, -7, 1, 14, _Art.paperDeep, .5);
              }
            }
            // O que já foi embora.
            const holes = [
              (-5, -8, 3, 4),
              (3, -8, 3, 4),
              (-5, 4, 3, 4),
              (3, 4, 3, 4),
              (-5, -1, 2, 2),
              (4, -1, 2, 2),
            ];
            for (final (x, py, hw, hh) in holes.take(cuts)) {
              k.stage.rect(x, py, hw, hh, k.face.paw);
            }
          },
          x: 46,
          y: y,
        );

    void pinch(DuoScene k, num y, {num gap = 10}) => k
      ..arm(Side.left, 46 - gap, y)
      ..arm(Side.right, 46 + gap, y);

    r
      ..open(null, -2)
      ..act(18, (k, t, i) {
        final y = mix(94, 60, ease(i / 10));
        k.sit(
          y: -2,
          eyes: i > 11 ? DuoEyes.happy : DuoEyes.open,
          look: (0, 2),
          mouth: i > 11 ? DuoMouth.grin : DuoMouth.rest,
        );
        paperAt(k, y, 0);
        pinch(k, y, gap: 15);
      })
      ..act(18, (k, t, i) {
        k.sit(
          y: -2,
          eyes: DuoEyes.half,
          look: (0, 2),
          mouth: DuoMouth.line,
          nod: i % 6 < 3 ? 1 : 0,
        );
        paperAt(k, 60, ease(t));
        pinch(k, 60, gap: mix(15, 7, ease(t)));
      })
      ..act(48, (k, t, i) {
        // Concentração total.
        final shut = i % 6 < 3;
        k.sit(
          y: -2,
          eyes: DuoEyes.half,
          look: (0, 2),
          mouth: DuoMouth.line,
          turn: sin(i * .26) * 1.4,
          bend: snip(shut),
        );
        scraps(k, i ~/ 3);
        paperAt(k, 60, 1, cuts: i ~/ 8);
        pinch(k, 60 + (shut ? 1 : 0), gap: 7);
        for (final (x, y) in [k.spot(22, 32), k.spot(71, 32)]) {
          k.stage.knock(x, y - 5, i % 6, r: 7);
        }
        for (var n = 0; n < 7; n++) {
          final age = ((i + n * 3) % 21) / 21;
          k.stage.put(
            () =>
                k.stage.rect(-1, -1, 3, 2, n.isEven ? _Art.paper : _Art.white),
            x: 46 + (n - 3) * (3 + age * 7),
            y: 52 + age * 20,
            turn: age * 7,
          );
        }
      })
      ..act(14, (k, t, i) {
        k.sit(
          y: -2,
          eyes: DuoEyes.shut,
          mouth: DuoMouth.line,
          x: i > 5 ? (i.isEven ? 1 : -1) : 0,
        );
        scraps(k, 16);
        paperAt(k, 60, 1, cuts: 6);
        pinch(k, 60, gap: 6);
      })
      ..act(16, (k, t, i) {
        // Tcharam.
        final open = ease(t);
        k.sit(y: -2 - sin(t * pi) * 3, eyes: DuoEyes.star, mouth: DuoMouth.big);
        scraps(k, 16);
        chain(k, open, 57);
        k
          ..arm(Side.left, 46 - 5 - open * 31, 60 - open * 3)
          ..arm(Side.right, 46 + 5 + open * 31, 60 - open * 3);
        k.stage.knock(46, 58, i - 4, r: 24);
      })
      ..act(38, (k, t, i) {
        // E eles dançam.
        k.sit(
          x: sin(i * .4) * 3,
          y: -2 - (i % 6 < 3 ? 2 : 0),
          eyes: DuoEyes.happy,
          mouth: i % 12 < 6 ? DuoMouth.open : DuoMouth.grin,
          blush: 1,
          bend: snip(i % 8 < 4),
        );
        scraps(k, 16);
        chain(k, 1, 57, sway: 1 + i * .5);
        k
          ..arm(Side.left, 10, 57 + sin(i * .5) * 2)
          ..arm(Side.right, 82, 57 - sin(i * .5) * 2);
        for (var n = 0; n < 2; n++) {
          final age = ((i + n * 11) % 22) / 22;
          k.stage.float(
            DuoSign.note,
            _Art.goldLight,
            38 + n * 17,
            18 - age * 12,
            alpha: 1 - age,
          );
        }
      })
      ..close((k) => chain(k, 1, 57 + k.sink), -2);
  },
);

/// Slime: quando o trabalho é muito, ele se divide.
final twoOfMeTale = DuoTale(
  'dois-de-mim',
  'Dois de mim',
  'Estica, racha e viram dois. Jogam par ou ímpar, brigam e se juntam.',
  (r) {
    // Cada metade é ele mesmo menor; a origem é o pé, no tampo.
    void half(
      DuoScene k,
      num x, {
      num up = 0,
      double scale = .62,
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 0),
      double squash = 1,
      double blush = 0,
    }) {
      k
        ..shade(x, 22 * scale)
        ..stage.put(
          () => k.me(
            x: -44,
            y: -66,
            stool: false,
            eyes: eyes,
            mouth: mouth,
            look: look,
            blush: blush,
            still: true,
          ),
          x: x,
          y: 74 - up,
          scale: scale * squash,
          scaleX: scale / squash,
          outline: false,
        );
    }

    // O fio de gosma que ainda liga as duas.
    void goo(DuoScene k, num x0, num x1, double thick) {
      if (thick <= 0) return;
      k.stage.put(
        () => k.stage.disc(0, 0, (x1 - x0) / 2, thick, k.face.paw),
        x: (x0 + x1) / 2,
        y: 66,
        outline: false,
      );
    }

    r
      ..open(null, -2)
      ..act(22, (k, t, i) {
        // Coça a cabeça: serviço demais para um.
        final (cx, cy) = k.crown;
        k.sit(
          y: -2,
          eyes: DuoEyes.half,
          look: (i < 11 ? -2 : 2, 1),
          mouth: DuoMouth.wavy,
        );
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            cx + 14 + sin(i * 1.2) * 2,
            cy + 8,
            paw: DuoPaw.flat,
            bend: 9,
          );
        if (i > 13) {
          k.stage.put(() => k.stage.bulb(true), x: 72, y: 24, scale: 1.1);
        }
      })
      ..act(22, (k, t, i) {
        final wide = 1 + ease(t) * .34,
            shake = i > 10 ? (i.isEven ? 1 : -1) : 0;
        k.sit(
          x: shake,
          y: -2 - 20 * (.16 * ease(t)),
          wide: wide,
          tall: 1 - .16 * ease(t),
          eyes: DuoEyes.tight,
          mouth: DuoMouth.line,
        );
        k.stage.line(
          46,
          40 + 18 * (1 - t),
          46,
          72,
          duoMix(k.face.paw, _Art.ink, .35),
          alpha: t,
        );
      })
      ..act(14, (k, t, i) {
        // Plop.
        final out = ease(t);
        k.counter();
        goo(k, 46 - 22 * out, 46 + 22 * out, 9 * (1 - t));
        half(
          k,
          46 - 23 * out,
          eyes: DuoEyes.wide,
          mouth: DuoMouth.small,
          look: (1, 0),
          up: sin(t * pi) * 9,
          squash: 1 + sin(t * pi * 2) * .14,
        );
        half(
          k,
          46 + 23 * out,
          eyes: DuoEyes.wide,
          mouth: DuoMouth.small,
          look: (-1, 0),
          up: sin(t * pi) * 9,
          squash: 1 - sin(t * pi * 2) * .14,
        );
        k.stage.knock(46, 58, i, r: 14);
      })
      ..act(24, (k, t, i) {
        // Se olham. Oi. Oi.
        final hop = i > 11 ? sin((i - 11) * .8).abs() * 5 : 0;
        final met = i > 9;
        k.counter();
        half(
          k,
          23,
          eyes: met ? DuoEyes.happy : DuoEyes.wide,
          mouth: met ? DuoMouth.open : DuoMouth.small,
          look: (2, 0),
          up: hop,
        );
        half(
          k,
          69,
          eyes: met ? DuoEyes.happy : DuoEyes.wide,
          mouth: met ? DuoMouth.open : DuoMouth.small,
          look: (-2, 0),
          up: hop,
        );
        if (met) {
          k.stage.float(
            DuoSign.heart,
            _Art.redLight,
            46,
            40 - (i - 10) * .6,
            cell: 2,
            alpha: 1 - span(i, 18, 23),
          );
        }
      })
      ..act(34, (k, t, i) {
        // Quem faz o quê? Um, dois… empate, de novo.
        final beat = i % 17, show = beat > 9;
        final pump = show ? 0 : sin(beat * 1.05).abs() * 4;
        final tie = i < 17;
        k.counter();
        half(
          k,
          23,
          up: pump,
          eyes: show ? (tie ? DuoEyes.half : DuoEyes.star) : DuoEyes.tight,
          mouth: show ? (tie ? DuoMouth.line : DuoMouth.big) : DuoMouth.open,
          look: (2, 0),
        );
        half(
          k,
          69,
          up: pump,
          eyes: show ? (tie ? DuoEyes.half : DuoEyes.low) : DuoEyes.tight,
          mouth: show ? (tie ? DuoMouth.line : DuoMouth.sad) : DuoMouth.open,
          look: (-2, 0),
        );
        if (show) {
          k.stage
            ..float(
              tie ? DuoSign.two : DuoSign.two,
              _Art.goldLight,
              38,
              42,
              cell: 2,
            )
            ..float(
              tie ? DuoSign.two : DuoSign.one,
              tie ? _Art.goldLight : _Art.redLight,
              56,
              42,
              cell: 2,
            );
        }
      })
      ..act(32, (k, t, i) {
        // Quem perdeu carrega o papel; quem ganhou carimba.
        k.counter();
        final slam = i % 12;
        final sy = keys(slam, [(0, 52), (4, 48), (6, 62), (8, 62), (11, 52)]);
        final from = i ~/ 12;
        half(
          k,
          20,
          eyes: DuoEyes.happy,
          mouth: slam == 6 ? DuoMouth.big : DuoMouth.grin,
          look: (2, 1),
          up: slam > 5 && slam < 8 ? 0 : 2,
        );
        half(
          k,
          72,
          eyes: DuoEyes.half,
          mouth: DuoMouth.line,
          look: (-2, 1),
          up: sin(i * .5).abs() * 3,
        );
        k.on(() {
          k.stage
            ..rect(-8, -3 - from, 17, 4 + from, _Art.paper)
            ..rect(-8, -3 - from, 17, 1, _Art.white);
          if (slam > 7) k.stage.rect(-2, -3 - from, 5, 1, _Art.green);
        }, 46);
        k.stage.put(k.stage.stamp, x: 46, y: sy + 8);
        if (slam == 6 || slam == 7) k.stage.knock(46, 68, slam - 6, r: 11);
      })
      ..act(16, (k, t, i) {
        // Junta tudo de novo, com impulso.
        k.counter();
        final near = ease(t);
        goo(k, 23 + 16 * near, 69 - 16 * near, 8 * near);
        half(
          k,
          23 + 18 * near,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.open,
          up: sin(t * pi) * 10,
        );
        half(
          k,
          69 - 18 * near,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.open,
          up: sin(t * pi) * 10,
        );
      })
      ..act(16, (k, t, i) {
        final tall = keys(i, [
          (0, .74),
          (5, 1.16),
          (9, .92),
          (13, 1.03),
          (15, 1),
        ]);
        k.sit(
          y: -2 - 20 * (1 - tall),
          tall: tall,
          wide: keys(i, [(0, 1.25), (5, .9), (9, 1.07), (13, .98), (15, 1)]),
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          blush: 1,
        );
        if (i < 7) k.stage.knock(46, 56, i, r: 24);
        k.stage
          ..twinkle(16, 34, span(i, 2, 12))
          ..twinkle(76, 30, span(i, 5, 15));
      })
      ..close(null, -2);
  },
);
