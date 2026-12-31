import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Chamando a bancada: a tarefa sai da mão dele e vai para o time.
final callingTales = [_post, _horn];

final _post = DuoTale(
  'carta',
  'Carta e passarinho',
  'Escreve o recado, sela com cera e manda pelo passarinho. Volta com resposta.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num at = 0,
      num y = -3,
      num nod = 0,
      double tilt = 0,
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
        tilt: tilt,
        lean: lean,
        blush: blush,
      )
      ..counter();

    /// A folha aberta no balcão, com [done] do texto.
    void page(DuoScene k, double done) => k.on(() {
      final s = k.stage;
      s
        ..poly(const [(-13, 0), (13, 0), (10, -13), (-10, -13)], _Art.paper)
        ..rect(-13, -1, 26, 1, _Art.paperDark);
      for (var row = 0; row < 3; row++) {
        final part = (done * 3 - row).clamp(0, 1);
        s.rect(-8 - row * .5, -11 + row * 3, 16 * part, 1, _Art.steelDark);
      }
    }, 46);

    void seat(
      DuoScene k,
      num x,
      num y,
      int beat, {
      bool flying = false,
      bool mail = false,
      bool right = false,
    }) {
      k.stage.put(
        () => k.stage.bird(beat, flying: flying),
        x: x,
        y: y,
        scaleX: right ? -1 : 1,
      );
      if (mail) {
        k.stage.put(
          () => k.stage.letter(sealed: true),
          x: x + (right ? 9 : -9),
          y: y + 3,
          scale: .7,
        );
      }
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(y: -3 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        page(k, 0);
        seat(k, 74, 74 + k.sink, i);
      })
      ..act(44, (k, t, i) {
        // Escreve; o passarinho dá palpite.
        final done = keys(i, [(4, 0), (38, 1)]);
        final row = min(2, (done * 3).floor());
        final px = 38 + (done * 3 - row) * 16, py = 63 + row * 3 + i % 3 * .6;
        me(
          k,
          look: ((px - 46) / 6, 2),
          mouth: i % 20 < 10 ? DuoMouth.line : DuoMouth.small,
          nod: 1,
          tilt: .03,
        );
        page(k, done);
        seat(k, 74, 74 - (i % 18 < 2 ? 3 : 0), i);
        if (i > 14 && i < 24) {
          k.stage.float(DuoSign.note, _Art.goldLight, 70, 50 - (i - 14) * .5);
        }
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, px + 4, py + 3, bend: 6)
          ..stage.put(k.stage.quill, x: px, y: py);
      })
      ..act(24, (k, t, i) {
        // Dobra e pinga a cera.
        final fold = ease(i / 7);
        me(
          k,
          look: (0, 2),
          mouth: DuoMouth.line,
          eyes: i > 14 && i < 19 ? DuoEyes.tight : DuoEyes.open,
        );
        if (fold < .6) {
          k.on(
            () => k.stage.poly([
              (-13, 0),
              (13, 0),
              (10, -13 + fold * 14),
              (-10, -13 + fold * 14),
            ], _Art.paper),
            46,
          );
        } else {
          k.on(() => k.stage.letter(sealed: i > 15), 46);
        }
        seat(k, 74, 74, i);
        final press = keys(i, [(8, 14), (15, 0), (17, 0), (22, 14)]);
        if (i > 8 && i < 15) {
          k.stage.disc(46, 58 + (i - 8) * 1.4, 1.2, 1.8, _Art.red);
        }
        k
          ..arm(Side.left, mix(33, 36, fold), 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 8 ? mix(60, 56, fold) : 47,
            i < 8 ? 69 : 65 - press,
            bend: 6,
          );
        if (i == 16 || i == 17) k.stage.knock(46, 68, i - 16, r: 5);
      })
      ..act(22, (k, t, i) {
        // Entrega.
        final go = ease(i / 9);
        me(k, look: (2, 2), lean: go * .04, mouth: DuoMouth.grin);
        if (i < 11) {
          k.stage.put(
            () => k.stage.letter(sealed: true),
            x: mix(46, 64, go),
            y: 74 - sin(go * pi) * 12,
          );
        }
        seat(k, 74, 74 - (i > 12 && i % 6 < 3 ? 2 : 0), i, mail: i >= 11);
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 11 ? mix(46, 62, go) : mix(62, 58, (i - 11) / 8),
            i < 11 ? 66 - sin(go * pi) * 12 : 66,
            bend: 5,
          );
      })
      ..act(20, (k, t, i) {
        // Voa, dando a volta por cima dele.
        final (x, y) = route(i, [
          (0, 76, 74),
          (7, 70, 26),
          (13, 40, 14),
          (19, -14, 26),
        ]);
        me(
          k,
          look: ((x - 46) / 12, (y - 44) / 12),
          eyes: DuoEyes.wide,
          mouth: DuoMouth.rest,
        );
        seat(k, x, y, i, flying: true, mail: true);
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            66,
            48 + (i % 4 < 2 ? 3 : 0),
            paw: DuoPaw.open,
            bend: 7,
          );
      })
      ..act(38, (k, t, i) {
        // Espera: olha para um lado, para o outro, para o relógio.
        final gaze = keys(i, [(3, -2), (10, -2), (14, 2), (22, 2), (26, 0)]);
        me(
          k,
          look: (gaze, i > 26 ? 2 : 0),
          eyes: i > 26 ? DuoEyes.half : DuoEyes.open,
          mouth: DuoMouth.line,
          tilt: gaze * .015,
        );
        final drum = i % 6 < 2;
        k
          ..arm(Side.left, 30, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 60, drum ? 67 : 70, paw: DuoPaw.flat);
      })
      ..act(16, (k, t, i) {
        // Volta correndo, com um "sim" no bico.
        final (x, y) = route(i, [(0, 104, 20), (9, 76, 66), (12, 72, 74)]);
        me(
          k,
          look: (2, i < 9 ? -1 : 2),
          eyes: DuoEyes.wide,
          mouth: DuoMouth.open,
          y: i < 4 ? -5 : -3,
        );
        seat(k, x, y, i, flying: i < 12, mail: true);
        k
          ..arm(Side.left, 28, 66, paw: DuoPaw.open)
          ..arm(Side.right, 58, 62, paw: DuoPaw.open);
      })
      ..act(34, (k, t, i) {
        final up = ease(i / 7);
        me(
          k,
          look: (0, 0),
          eyes: i > 6 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.big,
          blush: .7,
          y: -3 - (i > 8 && i % 8 < 4 ? 2 : 0),
        );
        seat(k, 74, 74 - (i % 8 < 4 ? 2 : 0), i);
        k.stage.put(
          () {
            k.stage
              ..rect(-9, -13, 18, 14, _Art.paper)
              ..rect(-9, -13, 18, 1, _Art.white)
              ..sign(DuoSign.yes, _Art.green, y: -6);
          },
          x: 40,
          y: mix(72, 66, up),
          scale: 1.15,
        );
        k
          ..arm(Side.left, 29, mix(70, 60, up), bend: 5)
          ..arm(Side.right, 51, mix(70, 60, up), bend: 5);
        for (var n = 0; n < 3; n++) {
          k.stage.twinkle(24 + n * 18, 40 - n % 2 * 10, (t * 3 + n * .3) % 1);
        }
      })
      ..close((k) => seat(k, 74, 74 + k.sink, 0));
  },
);

final _horn = DuoTale(
  'corneta',
  'Corneta',
  'Na primeira sai um pio. Na segunda o time inteiro aparece correndo.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (1, 0),
      num at = -10,
      num y = -2,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double blush = 0,
      double wide = 1,
    }) => k
      ..me(
        x: at,
        y: y,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        tilt: tilt,
        lean: lean,
        blush: blush,
        wide: wide,
      )
      ..counter();

    /// Um do time, de pé no balcão, pulando quando corre.
    void crew(
      DuoScene k,
      int who,
      num x,
      int i, {
      bool running = false,
      bool arm = false,
    }) => k.on(
      () => k.stage.helper(who, arm: arm),
      x,
      up: running && (i + who * 2) % 4 < 2 ? 3 : 0,
      scale: 1.3,
    );

    void horn(DuoScene k, num x, num y, [double turn = 0, double scale = 1]) =>
        k.stage.put(k.stage.horn, x: x, y: y, turn: turn, scale: scale);

    void sound(DuoScene k, num x, num y, int i, int count, int color) {
      for (var n = 0; n < count; n++) {
        final far = (i * 1.7 + n * 7) % 28;
        for (var j = -5; j <= 5; j++) {
          final a = j * .13 - .1;
          k.stage.dot(x + cos(a) * far, y + sin(a) * far, color, 1 - far / 30);
        }
      }
    }

    r
      ..open()
      ..act(18, (k, t, i) {
        // Tira a corneta de baixo do balcão e limpa o bocal.
        final up = ease(i / 7);
        me(k, look: (2, 1), mouth: DuoMouth.line);
        final (mx, my) = k.mouth;
        horn(k, mix(60, mx + 22, up), mix(96, my + 14, up), mix(-.6, 0, up));
        k.counter();
        if (up > .7) horn(k, mx + 22, my + 14);
        k
          ..arm(Side.left, 26, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            mx + 17 + (i > 8 ? sin(i * 1.1) * 3 : 0),
            my + 15,
            bend: 6,
          );
      })
      ..act(26, (k, t, i) {
        // Enche o peito… pi.
        final fill = i < 14;
        me(
          k,
          y: -2 - (fill ? ease(i / 13) * 3 : 0),
          wide: fill ? 1 + ease(i / 13) * .06 : 1,
          eyes: fill
              ? DuoEyes.tight
              : i < 20
              ? DuoEyes.wide
              : DuoEyes.half,
          mouth: fill ? DuoMouth.line : DuoMouth.blow,
          blush: fill ? t * 2 : .3,
          look: (2, 1),
        );
        final (mx, my) = k.mouth;
        horn(k, mx + 20, my + 2, -.12);
        if (i > 14) {
          k.stage
            ..float(
              DuoSign.note,
              _Art.smoke,
              mx + 38 + (i - 14) * .3,
              my - 6 + (i - 14) * .8,
              alpha: 1 - (i - 14) / 13,
            )
            ..puff(mx + 36, my, (i - 14) / 8, size: 4);
        }
        k
          ..arm(Side.left, 26, 70, paw: DuoPaw.flat)
          ..arm(Side.right, mx + 16, my + 5, bend: 7);
      })
      ..act(20, (k, t, i) {
        // Olha dentro. Bate para soltar.
        me(
          k,
          look: (2, 2),
          eyes: i > 8 ? DuoEyes.tight : DuoEyes.half,
          mouth: DuoMouth.line,
          tilt: .06,
        );
        final (mx, my) = k.mouth;
        final tap = i > 8 && i % 4 < 2;
        horn(k, mx + 22, my + 12 + (tap ? 2 : 0), .7);
        k
          ..arm(Side.right, mx + 18, my + 14, bend: 6)
          ..arm(
            Side.left,
            i > 8 ? mx + 12 : 26,
            i > 8 ? my + (tap ? 10 : 6) : 70,
            paw: DuoPaw.flat,
            bend: 3,
          );
        if (i > 10) {
          final fall = (i - 10) * 1.8;
          k.stage.disc(
            mx + 31,
            my + 22 + fall,
            1.6,
            1.6,
            _Art.smokeDark,
            alpha: my + 22 + fall < 72 ? 1 : 0,
          );
        }
        if (tap) k.stage.knock(mx + 16, my + 9, i % 4, r: 3);
      })
      ..act(14, (k, t, i) {
        me(
          k,
          y: -2 - ease(t) * 4,
          wide: 1 + ease(t) * .09,
          eyes: DuoEyes.tight,
          mouth: DuoMouth.line,
          blush: t,
        );
        final (mx, my) = k.mouth;
        horn(k, mx + 20, my + 2, mix(0, -.2, ease(t)));
        k
          ..arm(Side.left, 24, 62, paw: DuoPaw.fist)
          ..arm(Side.right, mx + 16, my + 5, bend: 7);
      })
      ..act(30, (k, t, i) {
        // Agora sim: treme tudo.
        final shake = i % 2 == 0 ? 1 : -1;
        me(
          k,
          at: -10 + shake * .6,
          y: -3,
          eyes: DuoEyes.tight,
          mouth: DuoMouth.blow,
          blush: 1,
        );
        final (mx, my) = k.mouth;
        sound(k, mx + 34, my - 2, i, 4, _Art.goldLight);
        horn(k, mx + 20 + shake * .6, my + 1, -.2, 1.1);
        k
          ..arm(Side.left, 24, 60, paw: DuoPaw.open)
          ..arm(Side.right, mx + 16, my + 5, bend: 7);
        for (var n = 0; n < 3; n++) {
          final age = (i - n * 7) / 14;
          if (age > 0 && age < 1) {
            k.stage.float(
              DuoSign.note,
              const [_Art.goldLight, _Art.pink, _Art.blueLight][n],
              mx + 38 + age * 9,
              my - 8 - age * 22,
              cell: n == 1 ? 2 : 1,
              alpha: 1 - age,
            );
          }
        }
        if (i > 14) {
          crew(k, 0, mix(-8, 14, ease((i - 14) / 14)), i, running: true);
        }
      })
      ..act(34, (k, t, i) {
        // Chegam os três e batem continência.
        me(
          k,
          at: mix(-10, 0, ease(i / 10)),
          look: (i < 14 ? (i < 7 ? -2 : 2) : 0, 2),
          eyes: DuoEyes.open,
          mouth: DuoMouth.grin,
        );
        k
          ..arm(Side.left, 34, 66, paw: DuoPaw.flat)
          ..arm(Side.right, 58, 66, paw: DuoPaw.flat);
        crew(k, 0, mix(14, 24, ease(i / 10)), i, running: i < 10, arm: i > 18);
        crew(
          k,
          1,
          mix(100, 68, ease((i - 1) / 13)),
          i,
          running: i < 14,
          arm: i > 18,
        );
        crew(
          k,
          2,
          mix(-16, 46, ease((i - 3) / 14)),
          i,
          running: i < 17,
          arm: i > 18,
        );
      })
      ..act(32, (k, t, i) {
        // Aponta cada um para o seu lado; eles saem em disparada.
        final side = i < 9
            ? -1
            : i < 17
            ? 1
            : 0;
        me(
          k,
          at: 0,
          look: (side * 2, side == 0 ? -1 : 1),
          eyes: i > 24 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.open,
        );
        k
          ..arm(
            Side.left,
            side == -1 ? 20 : 30,
            side == -1
                ? 50
                : side == 0
                ? 40
                : 64,
            paw: DuoPaw.point,
            turn: side == -1 ? -1.2 : 0,
            bend: 6,
          )
          ..arm(
            Side.right,
            side == 1 ? 72 : 60,
            side == 1
                ? 50
                : side == 0
                ? 40
                : 64,
            paw: DuoPaw.point,
            turn: side == 1 ? 1.2 : 0,
            bend: 6,
          );
        crew(k, 0, mix(24, -14, ease((i - 7) / 9)), i, running: i > 6);
        crew(k, 1, mix(68, 106, ease((i - 14) / 9)), i, running: i > 13);
        crew(k, 2, 46, i, running: i > 20);
        if (i > 18) {
          k.stage.put(() => k.stage.helper(2, arm: true), x: 46, y: 0);
        }
        for (final (from, x) in const [(9, 16), (16, 76)]) {
          k.stage.puff(x, 70, (i - from) / 9, size: 6);
        }
      })
      ..act(22, (k, t, i) {
        final x = mix(46, 108, ease(i / 9));
        me(
          k,
          at: 0,
          look: (i < 10 ? 2 : 0, 1),
          eyes: DuoEyes.happy,
          mouth: DuoMouth.grin,
          blush: .5,
          nod: i > 10 && i % 6 < 3 ? 2 : 0,
        );
        k
          ..arm(Side.left, 32, 68, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 12 ? 64 : 60,
            i < 12 ? 46 + (i % 4 < 2 ? 2 : 0) : 68,
            paw: i < 12 ? DuoPaw.open : DuoPaw.flat,
            bend: 6,
          );
        crew(k, 2, x, i, running: true);
        k.stage.puff(56, 70, (i - 3) / 9, size: 6);
      })
      ..close();
  },
);
