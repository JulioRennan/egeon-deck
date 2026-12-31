import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Unicórnio: a mira é boa, o alvo é que é o chifre.
final donutsTale = DuoTale(
  'rosquinha-no-chifre',
  'Rosquinha no chifre',
  'Joga para pegar com a boca. As três param no chifre, e ele não alcança.',
  (r) {
    const icing = [_Art.pink, _Art.chocolate, _Art.blueLight];

    void donut(
      DuoScene k,
      int n,
      num x,
      num y, {
      double flat = 1,
      double scale = 1,
      double turn = 0,
    }) => k.stage.put(
      () {
        final s = k.stage;
        s
          ..disc(0, 1 * flat, 6.6, 6.2 * flat, _Art.dough)
          ..disc(0, 0, 6, 5.4 * flat, icing[n]);
        if (flat > .8) s.disc(0, 0, 1.8, 1.8, _Art.crumb);
        for (var q = 0; q < 7; q++) {
          final a = q * .9 + n;
          s.dot(
            cos(a) * 4.2,
            sin(a) * 3.8 * flat,
            const [_Art.white, _Art.goldLight, _Art.red][q % 3],
          );
        }
      },
      x: x,
      y: y,
      turn: turn,
      scale: scale,
    );

    // As de trás do chifre: a rosquinha primeiro, o chifre por cima, e só a
    // metade da frente de novo.
    void onHorn(DuoScene k, int count, {num up = 0, num y = 2}) {
      final shift = y - 2;
      for (var n = 0; n < count; n++) {
        donut(k, n, 48, 25 - n * 5 - up + shift, flat: .5);
      }
      k.again(
        (x, py) =>
            (x - 48).abs() < 4 &&
                py < 23 - up + shift &&
                (py + n0(py, up, shift)) % 5 < 2
            ? 1
            : 0,
      );
    }

    void plate(DuoScene k, int left) {
      k.on(k.stage.plate, 74, scale: 1.2);
      for (var n = 0; n < left; n++) {
        donut(k, 2 - n, 74, 68 - n * 4 + k.sink, flat: .5);
      }
    }

    void rest(DuoScene k) => k.arm(Side.left, 24, 71, paw: DuoPaw.flat);

    void toss(int n) => r.act(18, (k, t, i) {
      final (x, y) = route(i, [
        (0, 72, 62),
        (3, 70, 44),
        (8, 58, -8),
        (13, 48, 25 - n * 5),
      ]);
      final landed = i > 12;
      k.sit(
        y: landed && i < 16 ? 3 : 2,
        look: i < 4
            ? (2, 1)
            : i < 9
            ? (1, -2)
            : (0, -2),
        eyes: landed ? (i < 16 ? DuoEyes.tight : DuoEyes.wide) : DuoEyes.open,
        mouth: i > 4 && !landed ? DuoMouth.big : DuoMouth.small,
      );
      plate(k, 2 - n);
      onHorn(k, landed ? n + 1 : n, y: landed && i < 16 ? 3 : 2);
      if (!landed) donut(k, n, x, y, flat: i > 10 ? .5 : 1, turn: i * .5);
      rest(k);
      k.arm(
        Side.right,
        i < 5 ? 70 : 72,
        i < 5 ? 62 - i * 5 : 40 + min(28, (i - 5) * 4),
        paw: DuoPaw.open,
      );
      if (landed) k.stage.knock(48, 22 - n * 5, i - 13, r: 9);
    });

    r.open((k) => plate(k, 3), 2);
    for (var n = 0; n < 3; n++) {
      toss(n);
    }
    r
      ..act(24, (k, t, i) {
        // Cadê? Aqui também não.
        k.sit(
          y: 2,
          eyes: DuoEyes.open,
          mouth: DuoMouth.small,
          look: (const [-2, 2, 0][i ~/ 8], i < 16 ? 1 : -2),
          turn: i < 8
              ? -1
              : i < 16
              ? 1
              : 0,
        );
        plate(k, 0);
        onHorn(k, 3);
        rest(k);
        k.arm(Side.right, 68, 71, paw: DuoPaw.flat);
        k.stage.float(
          DuoSign.ask,
          _Art.goldLight,
          76,
          26,
          cell: 2,
          alpha: min(1, i / 4),
        );
      })
      ..act(28, (k, t, i) {
        // O braço é curto. Pulando também.
        final hop = i > 11 ? (sin((i - 11) * .75) * 5).abs() : 0;
        k.sit(
          y: 2 - hop,
          eyes: DuoEyes.tight,
          mouth: i > 11 ? DuoMouth.open : DuoMouth.wavy,
        );
        plate(k, 0);
        onHorn(k, 3, y: 2 - hop);
        final reach = 33 - hop + sin(i * 1.4) * 2;
        k
          ..arm(Side.left, 32, reach, paw: DuoPaw.open, bend: 9)
          ..arm(Side.right, 64, reach, paw: DuoPaw.open, bend: 9);
      })
      ..act(34, (k, t, i) {
        // Ah, é: o chifre faz mágica.
        final glow = min(span(i, 0, 6), 1 - span(i, 26, 33));
        k.sit(
          y: 2,
          eyes: i < 8 ? DuoEyes.shut : DuoEyes.happy,
          mouth: i < 8 ? DuoMouth.line : DuoMouth.grin,
        );
        k.stage.disc(
          48,
          18,
          15 * glow,
          15 * glow,
          _Art.goldLight,
          alpha: .3 * glow,
        );
        plate(k, 0);
        if (i < 8) {
          onHorn(k, 3);
        } else {
          for (var n = 0; n < 3; n++) {
            final (x, y) = route(i, [
              (8, 48, 25 - n * 5),
              (13, 48, 6 - n * 3),
              (22 + n, 24 + n * 22, 30),
              (29 + n, 24 + n * 22, 66),
            ]);
            donut(
              k,
              n,
              x,
              y,
              flat: i < 14 ? .5 : 1,
              turn: i < 14 ? 0 : (30 + n - i) * .12,
            );
            if (i < 29) k.stage.twinkle(x + 7, y - 5, (i + n * 4) % 11 / 11);
          }
        }
        if (i > 29) {
          rest(k);
          k.arm(Side.right, 80, 71, paw: DuoPaw.flat);
        }
      })
      ..act(30, (k, t, i) {
        final (x, y) = route(i, [(0, 46, 66), (8, 48, 56), (13, 48, 56)]);
        k.sit(
          y: 2,
          eyes: DuoEyes.happy,
          mouth: i < 9
              ? DuoMouth.big
              : i < 25
              ? DuoMouth.chew
              : DuoMouth.grin,
          blush: span(i, 8, 12),
        );
        for (final n in [0, 2]) {
          donut(k, n, 24 + n * 22, 66);
        }
        if (i < 13) donut(k, 1, x, y, scale: 1 - span(i, 8, 13) * .5);
        k
          ..arm(
            Side.left,
            i < 14 ? x - 7 : 36,
            i < 14 ? y + 2 : 71,
            paw: i < 14 ? DuoPaw.fist : DuoPaw.flat,
          )
          ..arm(
            Side.right,
            i < 14 ? x + 7 : 56,
            i < 14 ? y + 2 : 71,
            paw: i < 14 ? DuoPaw.fist : DuoPaw.flat,
          );
        for (var n = 0; n < 2; n++) {
          final age = span(i, 11 + n * 6, 25 + n * 5);
          if (age > 0 && age < 1) {
            k.stage.float(
              DuoSign.heart,
              _Art.redLight,
              22 + n * 48,
              40 - age * 16,
              alpha: 1 - span(age, .7, 1),
            );
          }
        }
      })
      ..close((k) {
        for (final n in [0, 2]) {
          donut(k, n, 24 + n * 22, 66 + k.sink);
        }
      }, 2);
  },
);

/// Só para o chifre não riscar a rosquinha de cima a baixo.
int n0(int y, num up, num shift) => (100 - 25 + up - shift).round() % 5;

/// Raposa: com uma folha na testa ela vira qualquer um. Quase.
final leafTale = DuoTale(
  'folha-na-testa',
  'Folha na testa',
  'Vira dragão, vira cogumelo, vira bule. O rabo de raposa fica sempre.',
  (r) {
    void leaf(DuoScene k, num x, num y, {double turn = 0, double scale = 1}) =>
        k.stage.put(
          () => k.stage
            ..disc(0, 0, 5.6, 3.2, _Art.green)
            ..disc(-1, -1, 3.6, 1.4, _Art.greenLight)
            ..line(-5, 0, 7, 0, _Art.greenDark),
          x: x,
          y: y,
          turn: turn,
          scale: scale,
        );

    // Só os rabos: é por eles que se descobre.
    void tails(DuoScene k, int i) {
      final sway = sin(i * .3) * 1.6;
      k.part(
        (x, y, c) => (x < 23 || x > 67) && y > 24 && y < 68,
        x: 0,
        y: -6 + sway,
      );
    }

    void smoke(DuoScene k, double age) {
      for (var n = 0; n < 18; n++) {
        final a = n / 18 * pi * 2;
        k.stage.puff(
          46 + cos(a) * (12 + age * 26),
          42 + sin(a) * (9 + age * 22),
          age * .9,
          color: n.isEven ? _Art.smoke : _Art.white,
          size: 13,
        );
      }
      if (age < .45) k.stage.disc(46, 42, 26, 26, _Art.white, alpha: .95 - age);
    }

    void turnTo(
      void Function(DuoScene k, int i) before,
      void Function(DuoScene k, int i) after,
    ) => r.act(10, (k, t, i) {
      i < 3 ? before(k, i) : after(k, i);
      smoke(k, t);
    });

    void fox(DuoScene k, int i) {
      k.sit(eyes: DuoEyes.tight, mouth: DuoMouth.line);
      leaf(k, 44, 21);
      k
        ..arm(Side.left, 43, 60)
        ..arm(Side.right, 48, 60);
    }

    void dragon(
      DuoScene k,
      int i, {
      DuoEyes eyes = DuoEyes.happy,
      DuoMouth mouth = DuoMouth.grin,
    }) {
      tails(k, i);
      k.guest('dragao').me(y: -6, eyes: eyes, mouth: mouth);
      k.counter();
      leaf(k, 46, 22);
    }

    void shroom(
      DuoScene k,
      int i, {
      DuoEyes eyes = DuoEyes.open,
      (num, num) look = (0, 0),
      double tilt = 0,
    }) {
      tails(k, i);
      k.guest('cogumelo').me(y: -3, eyes: eyes, look: look, tilt: tilt);
      k.counter();
      leaf(k, 44, 19);
    }

    void pot(DuoScene k, int i, {num up = 0, num look = 0, bool shut = false}) {
      k
        ..counter()
        ..shade(46, 24);
      k.stage.put(
        () => k.part((x, y, c) => x > 67 && y > 24 && y < 68, x: -78, y: -52),
        x: 74,
        y: 66 - up,
        turn: sin(i * .4) * .22,
      );
      k.on(k.stage.teapot, 46, up: up, scale: 2);
      for (final side in [-7, 5]) {
        if (shut) {
          k.stage.rect(43 + side, 60 - up, 5, 1, _Art.ink);
        } else {
          k.stage
            ..rect(43 + side + look, 57 - up, 4, 6, _Art.ink)
            ..rect(43 + side + look, 57 - up, 2, 2, _Art.white);
        }
      }
      leaf(k, 46, 40 - up);
    }

    r
      ..open(null, -6)
      ..act(20, (k, t, i) {
        final (x, y) = route(i, [
          (0, 74, 94),
          (8, 68, 48),
          (15, 46, 22),
          (19, 46, 22),
        ]);
        k.sit(
          eyes: i < 15 ? DuoEyes.open : DuoEyes.happy,
          mouth: DuoMouth.grin,
          look: i < 8 ? (2, 2) : (1, -1),
        );
        k.arm(Side.left, 24, 71, paw: DuoPaw.flat);
        leaf(k, x - 2, y - 1, turn: (1 - ease(i / 15)) * 1.6);
        if (i < 18) k.arm(Side.right, x + 5, y + 2, bend: 10);
      })
      ..act(12, (k, t, i) {
        fox(k, i);
        for (var n = 0; n < 6; n++) {
          final a = n * 1.05 + i * .2;
          k.stage.dot(
            46 + cos(a) * (34 - t * 14),
            46 + sin(a) * (30 - t * 14),
            _Art.goldLight,
          );
        }
      });
    turnTo(fox, dragon);
    r.act(26, (k, t, i) {
      final roar = i > 7 && i < 18;
      dragon(
        k,
        i,
        eyes: roar ? DuoEyes.tight : DuoEyes.happy,
        mouth: roar ? DuoMouth.big : DuoMouth.grin,
      );
      final g = k.guest('dragao');
      final up = roar ? ease((i - 7) / 3) : 1 - ease((i - 17) / 4);
      g
        ..arm(Side.left, 24 - 4 * up, 71 - 30 * up, paw: DuoPaw.open)
        ..arm(Side.right, 70 + 4 * up, 71 - 30 * up, paw: DuoPaw.open);
      // Do dragão, só a pose: sai uma folhinha.
      final age = span(i, 9, 22);
      if (age > 0 && age < 1) {
        leaf(
          k,
          48 + age * 26,
          48 + sin(age * 9) * 3 + age * 8,
          turn: age * 6,
          scale: .7,
        );
      }
    });
    turnTo(dragon, shroom);
    r.act(26, (k, t, i) {
      shroom(
        k,
        i,
        eyes: i < 6 ? DuoEyes.wide : DuoEyes.open,
        look: i < 14 ? (-2, 1) : (2, 1),
        tilt: sin(i * .4) * .05,
      );
      k.guest('cogumelo')
        ..arm(Side.left, 28, 71, paw: DuoPaw.flat)
        ..arm(Side.right, 58, 71, paw: DuoPaw.flat);
      if (i > 8) k.stage.float(DuoSign.ask, _Art.goldLight, 80, 20, cell: 2);
    });
    turnTo(shroom, pot);
    r
      ..act(30, (k, t, i) {
        pot(
          k,
          i,
          up: i > 14 && i < 22 ? sin((i - 14) / 8 * pi) * 9 : 0,
          look: i < 8
              ? -1
              : i < 13
              ? 2
              : 0,
          shut: i % 11 < 2,
        );
        k.stage.steam(77, 45, i, rise: 20);
      })
      ..act(10, (k, t, i) {
        i < 3
            ? pot(k, i, shut: true)
            : k.sit(eyes: DuoEyes.happy, mouth: DuoMouth.open);
        smoke(k, t);
        if (i > 2) {
          leaf(k, 46 + sin(i * .7) * 9, 22 + (i - 3) * 6, turn: sin(i * .7));
        }
      })
      ..act(24, (k, t, i) {
        // Acha graça sozinha e pisca para você.
        final wink = i > 13;
        k.sit(
          eyes: wink ? DuoEyes.open : DuoEyes.happy,
          other: wink ? DuoEyes.shut : null,
          mouth: i < 13 ? DuoMouth.open : DuoMouth.grin,
          y: i < 13 ? -6 - (i % 4 < 2 ? 1 : 0) : -6,
          blush: 1 - span(i, 18, 23),
        );
        k
          ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 72, 60);
        leaf(k, 74, 52, turn: -.9);
        if (wink) k.stage.twinkle(62, 26, span(i, 13, 22));
      })
      ..close((k) => leaf(k, 72, 72 + k.sink), -6);
  },
);

/// Nuvem-maga: o feitiço sai, só não é o que ela pediu.
final wrongSpellTale = DuoTale(
  'magia-errada',
  'Magia errada',
  'Queria uma caneca maior. Veio peixe, veio bota, veio gato.',
  (r) {
    void mug(DuoScene k, {double scale = 1.2}) =>
        k.on(k.stage.mug, 46, scale: scale);

    void staff(DuoScene k, num x, num y, {double turn = 0}) {
      k.stage.put(
        () {
          k.stage
            ..line(0, 7, 0, -9, _Art.woodDeep, width: 1.8)
            ..disc(0, -12, 3, 3, _Art.gold)
            ..disc(-1, -13, 1.4, 1.4, _Art.white);
        },
        x: x,
        y: y,
        turn: turn,
      );
      k.arm(Side.right, x, y, bend: 7);
    }

    void rest(DuoScene k) => k.arm(Side.left, 20, 71, paw: DuoPaw.flat);

    // Um passe: sacode a varinha, estoura, e o que estava ali vira outra coisa.
    void spell(
      void Function(DuoScene k, int i) from,
      void Function(DuoScene k, int i) to, {
      num x = 46,
    }) => r.act(20, (k, t, i) {
      final cast = i < 9;
      k.sit(
        y: -2,
        eyes: cast ? DuoEyes.tight : DuoEyes.wide,
        mouth: cast ? DuoMouth.open : DuoMouth.small,
        look: cast ? (0, 0) : (0, 2),
      );
      i < 10 ? from(k, i) : to(k, i);
      rest(k);
      final a = i * .8;
      staff(
        k,
        cast ? 72 + cos(a) * 5 : 72,
        cast ? 50 + sin(a) * 5 : 54,
        turn: cast ? sin(a) * .5 : -.7,
      );
      if (cast) {
        for (var n = 0; n < 5; n++) {
          final far = 26 * (1 - i / 9), b = a + n * 1.26;
          k.stage.twinkle(
            x + cos(b) * far,
            62 + sin(b) * far * .6,
            ((i + n * 3) % 9) / 9,
            color: n.isEven ? _Art.purpleLight : _Art.goldLight,
          );
        }
      }
      for (var n = 0; n < 8; n++) {
        final b = n / 8 * pi * 2, age = span(i, 8, 18);
        k.stage.puff(
          x + cos(b) * age * 20,
          64 + sin(b) * age * 12,
          age,
          color: _Art.purpleLight,
          size: 9,
        );
      }
    });

    void fish(DuoScene k, int i) {
      final flap = (sin(i * .9) * 4).abs();
      k.on(
        () => k.stage.fish(i),
        46,
        up: 6 + flap,
        turn: sin(i * .9) * .5,
        scale: 1.4,
      );
    }

    void boot(DuoScene k, int i) => k.on(k.stage.boot, 46, up: 8, scale: 1.5);
    void cat(DuoScene k, int i) => k.on(
      () => k.stage.cat(0, i, look: i % 20 < 10 ? 0 : 1, shut: i % 13 < 2),
      46,
      scale: 1.1,
    );

    void stare(
      int frames,
      void Function(DuoScene k, int i) thing,
      DuoEyes eyes,
      DuoMouth mouth, {
      DuoSign? sign,
    }) => r.act(frames, (k, t, i) {
      k.sit(y: -2, eyes: eyes, mouth: mouth, look: (0, 2));
      thing(k, i + 20);
      rest(k);
      staff(k, 72, 54, turn: -.7);
      if (sign != null && i > 3) {
        k.stage.float(sign, _Art.goldLight, 78, 26, cell: 2);
      }
    });

    r
      ..open((k) => mug(k), -2)
      ..act(20, (k, t, i) {
        // Olha a caneca, olha o tamanho da sede.
        k.sit(
          y: -2,
          look: (0, 2),
          eyes: i > 12 ? DuoEyes.happy : DuoEyes.half,
          mouth: i > 12 ? DuoMouth.grin : DuoMouth.line,
        );
        mug(k);
        rest(k);
        final (x, y) = route(i, [(0, 76, 96), (12, 72, 54), (19, 72, 52)]);
        staff(k, x, y, turn: -.4);
        if (i > 12) k.stage.twinkle(74, 36, span(i, 12, 19));
      });
    spell((k, i) => mug(k), fish);
    stare(14, fish, DuoEyes.wide, DuoMouth.small, sign: DuoSign.ask);
    spell(fish, boot);
    stare(12, boot, DuoEyes.half, DuoMouth.line);
    spell(boot, cat);
    stare(18, cat, DuoEyes.wide, DuoMouth.rest);
    r.act(26, (k, t, i) {
      // O gato ela aprova. O gato aprova a varinha.
      final bat = i > 7 && i % 6 < 3;
      k.sit(y: -2, eyes: DuoEyes.happy, mouth: DuoMouth.open, blush: 1);
      k.on(() => k.stage.cat(0, i, paw: bat ? 8 : 0, look: 1), 46, scale: 1.1);
      rest(k);
      staff(k, 70 + (bat ? 1 : 0), 58, turn: -.9 + sin(i * .8) * .2);
      for (var n = 0; n < 2; n++) {
        final age = span(i, 6 + n * 7, 19 + n * 7);
        if (age > 0 && age < 1) {
          k.stage.float(
            DuoSign.heart,
            _Art.redLight,
            32 + n * 26,
            46 - age * 15,
            alpha: 1 - span(age, .7, 1),
          );
        }
      }
    });
    spell(cat, (k, i) => mug(k, scale: 2.1));
    r
      ..act(22, (k, t, i) {
        // E não é que saiu?
        k.sit(
          y: -2 - (i % 8 < 4 ? 2 : 0),
          eyes: DuoEyes.star,
          mouth: DuoMouth.big,
        );
        mug(k, scale: 2.1);
        k
          ..arm(Side.left, 28, 62)
          ..arm(Side.right, 66, 62);
        k.stage
          ..steam(46, 48, i)
          ..twinkle(18, 34, span(i, 2, 12))
          ..twinkle(78, 30, span(i, 8, 18));
      })
      ..close((k) => mug(k, scale: 2.1), -2);
  },
);

/// Coruja-lunar: a noite toda no caderno, uma lua de cada vez.
final moonsTale = DuoTale(
  'fases-da-lua',
  'Fases da lua',
  'Apaga o dia, segue a lua e anota cada fase. Uma estrela cai na folha.',
  (r) {
    void sky(DuoScene k, double dark, int i) {
      k.stage.rect(0, 0, 92, 92, _Art.night, .72 * dark);
      for (var n = 0; n < 22; n++) {
        final glow = .45 + sin(i * .16 + n * 2) * .35;
        k.stage.dot(
          duoNoise(n, 41) * 92,
          duoNoise(n, 42) * 60,
          _Art.goldLight,
          dark * glow,
        );
      }
    }

    // A sombra corre pela lua: 0 é nova, .5 é cheia, 1 é nova outra vez.
    void moon(DuoScene k, num x, num y, double phase, num radius) =>
        k.stage.put(
          () {
            final edge = cos(phase * 2 * pi);
            k.stage
              ..disc(0, 0, radius, radius, _Art.moonDark)
              ..disc(
                0,
                0,
                radius,
                radius,
                _Art.goldLight,
                keep: (px, py) {
                  final w = sqrt(max(0, radius * radius - py * py));
                  return phase < .5 ? px > w * edge : px < -w * edge;
                },
              );
          },
          x: x,
          y: y,
        );

    void page(DuoScene k, int drawn, {bool star = false}) => k.on(() {
      k.stage
        ..rect(-25, -11, 50, 12, _Art.paper)
        ..rect(-25, -11, 50, 1, _Art.white)
        ..rect(-1, -11, 2, 12, _Art.paperDark)
        ..rect(-26, 0, 52, 2, _Art.blueDark);
      for (var n = 0; n < drawn; n++) {
        final x = -19 + n * 9.5;
        final phase = (n + 1) / 6, edge = cos(phase * 2 * pi);
        k.stage
          ..disc(x, -5, 3.2, 3.2, _Art.steelDark)
          ..disc(
            x,
            -5,
            3.2,
            3.2,
            _Art.gold,
            keep: (px, py) {
              final w = sqrt(max(0, 10.3 - (py + 5) * (py + 5)));
              return phase < .5 ? px - x > w * edge : px - x < -w * edge;
            },
          );
      }
      if (star) k.stage.twinkle(0, -5, .4);
    }, 46);

    (num, num) arc(double q) => (6 + q * 80, 30 - sin(q * pi) * 23);

    void write(DuoScene k, int n, int i) {
      final x = 27 + n * 9.5 + sin(i * 1.1) * 2;
      k.stage.put(k.stage.quill, x: x + 1, y: 68, scale: .8);
      k
        ..arm(Side.left, 16, 72, paw: DuoPaw.flat)
        ..arm(Side.right, x + 5, 68);
    }

    r
      ..open((k) => page(k, 0), 1)
      ..act(16, (k, t, i) {
        sky(k, .4 * ease(t), i);
        k.me(
          y: 1,
          eyes: i < 9 ? DuoEyes.shut : DuoEyes.open,
          mouth: i < 9 ? DuoMouth.open : DuoMouth.rest,
        );
        k.counter();
        page(k, 0);
        k
          ..arm(Side.left, 16, 72, paw: DuoPaw.flat)
          ..arm(Side.right, 76, 72, paw: DuoPaw.flat);
      });
    // Uma volta inteira: ela gira a cabeça atrás da lua e anota.
    r.act(110, (k, t, i) {
      final dark = min(1.0, .4 + i / 18);
      sky(k, dark, i);
      final q = i / 110;
      final (mx, my) = arc(q);
      final n = min(4, i ~/ 22), into = i % 22;
      final writing = into > 11;
      k.stage.disc(mx, my, 13, 13, _Art.goldLight, alpha: .12);
      moon(k, mx, my, .08 + q * .84, 7.5);
      k.me(
        y: 1,
        look: writing ? (0, 2) : (((mx - 44) / 14).round(), -2),
        turn: writing ? 0 : (mx - 44) / 26,
        eyes: writing ? DuoEyes.half : DuoEyes.open,
        mouth: DuoMouth.rest,
      );
      k.counter();
      k.stage.rect(0, 72, 92, 20, _Art.night, .3 * dark);
      page(k, writing ? n + 1 : n);
      if (writing) {
        write(k, n, i);
      } else {
        k
          ..arm(Side.left, 16, 72, paw: DuoPaw.flat)
          ..arm(Side.right, 76, 72, paw: DuoPaw.flat);
      }
    });
    r
      ..act(16, (k, t, i) {
        // Cadente. E veio parar justo aqui.
        sky(k, 1, i + 110);
        k.me(
          y: 1,
          eyes: DuoEyes.wide,
          mouth: i > 9 ? DuoMouth.open : DuoMouth.small,
          look: i < 9 ? (-2, -2) : (0, 2),
        );
        k.counter();
        k.stage.rect(0, 72, 92, 20, _Art.night, .3);
        page(k, 5, star: i > 11);
        k
          ..arm(Side.left, 16, 72, paw: DuoPaw.flat)
          ..arm(Side.right, 76, 72, paw: DuoPaw.flat);
        final (x, y) = route(i, [(0, 6, 4), (11, 46, 66)]);
        if (i < 12) {
          k.stage
            ..line(x - 14, y - 20, x, y, _Art.goldLight, alpha: .5)
            ..twinkle(x, y, .4);
        } else {
          k.stage.knock(46, 64, i - 12, color: _Art.goldLight, r: 10);
        }
      })
      ..act(28, (k, t, i) {
        final day = ease(span(i, 12, 27));
        sky(k, 1 - day, i + 126);
        k.me(
          y: 1,
          eyes: i < 16 ? DuoEyes.star : DuoEyes.happy,
          mouth: i < 16 ? DuoMouth.open : DuoMouth.rest,
          blush: 1 - day,
        );
        k.counter();
        k.stage
          ..rect(0, 72, 92, 20, _Art.night, .3 * (1 - day))
          ..disc(46, 64, 18, 10, _Art.goldLight, alpha: .22 * (1 - day));
        page(k, 5, star: true);
        k
          ..arm(Side.left, 18, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 74, 70, paw: DuoPaw.flat);
      })
      ..close((k) => page(k, 5, star: true), 1);
  },
);

/// Esfinge: a adivinha de sempre, com você do outro lado.
final riddleTale = DuoTale(
  'adivinha',
  'Adivinha',
  'Levanta três placas, vira a ampulheta e espera você. Era o gato.',
  (r) {
    void plaque(
      DuoScene k,
      int n,
      num x, {
      num up = 0,
      double wide = 1,
      bool chosen = false,
    }) => k.on(
      () {
        k.stage
          ..rect(-9, -20, 18, 20, chosen ? _Art.goldLight : _Art.card)
          ..rect(-9, -20, 18, 2, _Art.white, .5)
          ..rect(-9, -2, 18, 2, _Art.goldDark);
        switch (n) {
          case 0:
            // O sol
            k.stage.disc(0, -11, 3.4, 3.4, _Art.ember);
            for (var q = 0; q < 8; q++) {
              k.stage.disc(
                cos(q * pi / 4) * 6,
                -11 + sin(q * pi / 4) * 6,
                .8,
                .8,
                _Art.ember,
              );
            }
          case 1:
            // A água
            for (var q = 0; q < 3; q++) {
              for (var x = -6; x < 7; x++) {
                k.stage.dot(x, -15 + q * 4 + (x + 6) ~/ 2 % 2, _Art.blue);
              }
            }
          case _:
            // A orelha do gato entregava
            k.stage
              ..poly(const [(-6, -9), (-6, -16), (-1, -12)], _Art.ink)
              ..poly(const [(6, -9), (6, -16), (1, -12)], _Art.ink)
              ..disc(0, -8, 6, 4.6, _Art.ink)
              ..rect(-3, -9, 2, 2, _Art.goldLight)
              ..rect(2, -9, 2, 2, _Art.goldLight);
        }
      },
      x,
      up: up,
      scaleX: wide,
    );

    void sand(DuoScene k, double gone, {double turn = 0}) => k.on(
      () {
        k.stage
          ..poly(const [(-5, -15), (5, -15), (0, -8)], _Art.glass, alpha: .7)
          ..poly(const [(0, -8), (5, -1), (-5, -1)], _Art.glass, alpha: .7)
          ..poly([
            (-4 * (1 - gone), -8 - 6 * (1 - gone)),
            (4 * (1 - gone), -8 - 6 * (1 - gone)),
            (0, -8),
          ], _Art.gold)
          ..poly([
            (-4 * gone, -1),
            (4 * gone, -1),
            (0, -1 - 5 * gone),
          ], _Art.gold)
          ..rect(-6, -17, 12, 2, _Art.woodDark)
          ..rect(-6, -1, 12, 2, _Art.woodDark);
        if (gone < 1 && gone > 0) k.stage.rect(0, -8, 1, 7, _Art.gold);
      },
      80,
      turn: turn,
    );

    void three(DuoScene k, double up, {int chosen = -1, int skip = -1}) {
      for (var n = 0; n < 3; n++) {
        if (n != skip) {
          plaque(
            k,
            n,
            16 + n * 22,
            up: (1 - up) * -26 + (n == chosen ? 5 : 0),
            chosen: n == chosen,
          );
        }
      }
    }

    r
      ..open(null, -10)
      ..act(18, (k, t, i) {
        k.sit(y: -10, eyes: DuoEyes.half, mouth: DuoMouth.grin, look: (0, 1));
        for (var n = 0; n < 3; n++) {
          plaque(
            k,
            n,
            16 + n * 22,
            up: -26 * (1 - ease(span(i, n * 4, n * 4 + 8))),
          );
        }
        if (i > 12) sand(k, 0);
      })
      ..act(14, (k, t, i) {
        k.sit(y: -10, eyes: DuoEyes.half, mouth: DuoMouth.open, look: (2, 1));
        three(k, 1);
        sand(k, 0, turn: pi * ease(span(i, 3, 11)) - (i > 10 ? pi : 0));
        k.arm(Side.right, 84, 60, paw: DuoPaw.flat);
        k.stage.float(
          DuoSign.ask,
          _Art.goldLight,
          78,
          21,
          cell: 2,
          alpha: ease(t),
        );
      })
      ..act(56, (k, t, i) {
        // Espera a resposta, tamborilando.
        final tap = i ~/ 4 % 4;
        final close = i > 38;
        k.sit(
          y: -10 + (close ? 1 : 0),
          eyes: i % 23 < 2
              ? DuoEyes.shut
              : close
              ? DuoEyes.wide
              : DuoEyes.half,
          mouth: DuoMouth.rest,
          look: i < 20
              ? (0, 0)
              : i < 38
              ? (const [-3, 0, 2][(i - 20) ~/ 6], 2)
              : (0, 0),
        );
        three(k, 1);
        sand(k, t);
        k.paw(72, 73 - (tap == 0 ? 3 : 0), DuoPaw.flat, side: Side.right);
        k.stage.float(
          DuoSign.ask,
          _Art.goldLight,
          78,
          21 + sin(i * .25),
          cell: 2,
        );
      })
      ..act(22, (k, t, i) {
        // Acabou o tempo.
        k.sit(
          y: -10,
          eyes: i < 8 ? DuoEyes.shut : DuoEyes.happy,
          mouth: i < 8 ? DuoMouth.line : DuoMouth.grin,
          turn: i < 8 ? (i % 4 < 2 ? 1 : -1) : 0,
        );
        three(k, 1, chosen: i > 9 ? 2 : -1);
        sand(k, 1);
        if (i > 9) {
          final down = i % 6 < 3 ? 1 : 0;
          k.arm(
            Side.right,
            62,
            41 + down,
            paw: DuoPaw.point,
            turn: pi,
            bend: 12,
            drop: 8,
          );
        }
        if (i > 10) k.stage.twinkle(72, 48, span(i, 11, 21));
      })
      ..act(12, (k, t, i) {
        k.sit(y: -10, eyes: DuoEyes.happy, mouth: DuoMouth.open);
        three(k, 1, chosen: 2, skip: 2);
        sand(k, 1);
        i < 6
            ? plaque(k, 2, 60, up: 5, wide: 1 - i / 6, chosen: true)
            : k.on(() => k.stage.cat(0, i), 60, scaleX: (i - 5) / 6);
        k.stage.knock(60, 58, i - 5, r: 14);
      })
      ..act(34, (k, t, i) {
        // O gato não se impressiona com enigma nenhum.
        final x = keys(i, [(8, 60), (24, 30), (33, 30)]);
        final push = span(i, 24, 28);
        k.sit(
          y: -10,
          eyes: i < 24 ? DuoEyes.happy : DuoEyes.wide,
          mouth: i < 24 ? DuoMouth.open : DuoMouth.small,
          look: (((x - 46) / 10).round(), 2),
        );
        plaque(k, 0, 16 - push * 4, up: push > 0 ? -30 * span(i, 26, 32) : 0);
        plaque(k, 1, 38, up: -26 * span(i, 6, 12));
        sand(k, 1);
        k.on(
          () => k.stage.cat(i < 8 || i > 24 ? 0 : 1 + i ~/ 2 % 2, i, look: 0),
          x,
          scaleX: i > 24 ? 1 : 1,
        );
        k.arm(Side.right, 74, 71, paw: DuoPaw.flat);
        if (i > 28) k.stage.knock(14, 74, i - 28, r: 8);
      })
      ..close((k) => k.on(() => k.stage.cat(0, 33), 30), -10);
  },
);
