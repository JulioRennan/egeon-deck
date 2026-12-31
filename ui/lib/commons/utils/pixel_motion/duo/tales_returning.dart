import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Devolvendo: a entrega não passou e volta com o recado do que falta.
final returningTales = [_plane, _mend];

final _plane = DuoTale(
  'aviao',
  'Aviãozinho',
  'Anota o que falta, dobra em avião e joga. Ele volta na nuca.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num at = -6,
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

    void sheet(
      DuoScene k,
      num x,
      num y, {
      bool marked = false,
      double turn = 0,
    }) => k.stage.put(
      () {
        final s = k.stage;
        s
          ..rect(-9, -20, 18, 20, _Art.paper)
          ..rect(-9, -20, 18, 1, _Art.white)
          ..rect(-6, -17, 12, 1, _Art.steelDark)
          ..rect(-6, -14, 10, 1, _Art.steelDark)
          ..rect(-6, -11, 12, 1, _Art.steelDark)
          ..rect(-6, -8, 8, 1, _Art.steelDark);
        if (marked) s.ring(0, -11, 6, 1.2, _Art.red);
      },
      x: x,
      y: y,
      turn: turn,
    );

    void plane(DuoScene k, num x, num y, double turn, {bool left = false}) =>
        k.stage.put(
          k.stage.plane,
          x: x,
          y: y,
          turn: turn,
          scaleX: left ? -1.1 : 1.1,
          scale: 1.1,
        );

    r
      ..open()
      ..act(20, (k, t, i) {
        // Lê a entrega e coça o queixo.
        final up = ease(i / 6);
        me(
          k,
          look: (1, 1),
          eyes: i > 8 ? DuoEyes.half : DuoEyes.open,
          mouth: i > 8 ? DuoMouth.wavy : DuoMouth.line,
          tilt: i > 8 ? .06 : 0,
        );
        sheet(k, 60, mix(96, 68, up), turn: .04);
        k.counter();
        if (up > .8) sheet(k, 60, 68, turn: .04);
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 68, mix(80, 62, up), bend: 5);
      })
      ..act(24, (k, t, i) {
        // Um círculo vermelho no que falta.
        final a = -pi / 2 + ease((i - 5) / 13) * 2 * pi;
        final px = i < 5 ? mix(40, 60, i / 5) : 60 + cos(a) * 6,
            py = i < 5 ? mix(66, 51, i / 5) : 57 + sin(a) * 6;
        me(k, look: (2, 1), mouth: DuoMouth.line);
        sheet(k, 60, 68, marked: i > 17);
        if (i > 5 && i <= 17) {
          for (var n = 0; n < (i - 5) * 3; n++) {
            final b = -pi / 2 + ease(n / 3 / 13) * 2 * pi;
            k.stage.disc(
              60 + cos(b) * 5.4,
              57 + sin(b) * 5.4,
              .9,
              .9,
              _Art.red,
            );
          }
        }
        k
          ..arm(Side.right, 70, 64, bend: 4)
          ..arm(
            Side.left,
            i < 19 ? px - 3 : mix(px - 3, 30, (i - 19) / 5),
            i < 19 ? py + 4 : mix(py + 4, 70, (i - 19) / 5),
            bend: 3,
          );
        if (i < 19) {
          k.stage.put(
            () => k.stage.line(0, 0, -6, -8, _Art.red, width: 2),
            x: px,
            y: py,
          );
        }
      })
      ..act(26, (k, t, i) {
        // Dobra, dobra e dobra.
        final step = i ~/ 7;
        final press = i % 7 > 3;
        me(
          k,
          look: (0, 2),
          eyes: press ? DuoEyes.tight : DuoEyes.open,
          mouth: DuoMouth.line,
          nod: press ? 1 : 0,
        );
        k.on(
          () {
            final s = k.stage;
            switch (step) {
              case 0:
                s.rect(-9, -14 + i, 18, 14 - i, _Art.paper);
              case 1:
                s
                  ..poly(const [(-10, 0), (10, 0), (0, -10)], _Art.paper)
                  ..line(0, -10, 0, 0, _Art.paperDark);
              case 2:
                s
                  ..poly(const [
                    (-12, 0),
                    (10, 0),
                    (10, -4),
                    (-2, -6),
                  ], _Art.white)
                  ..line(-12, 0, 10, -3, _Art.smokeDark);
              default:
                s.plane();
            }
          },
          40,
          up: step > 2 ? 3 : 0,
        );
        k
          ..arm(Side.left, press ? 30 : 26, press ? 69 : 65, paw: DuoPaw.flat)
          ..arm(Side.right, press ? 50 : 56, press ? 69 : 65, paw: DuoPaw.flat);
      })
      ..act(20, (k, t, i) {
        // Mira com um olho só.
        final back = keys(i, [(0, 0), (9, 1), (13, 1), (16, 0)]);
        final gone = i > 14;
        me(
          k,
          look: (2, 0),
          eyes: DuoEyes.open,
          mouth: gone ? DuoMouth.big : DuoMouth.line,
          lean: back * -.08 + (gone ? .06 : 0),
          tilt: -.03,
        );
        final hx = 58 - back * 18, hy = 48 - back * 8;
        if (!gone) {
          plane(k, hx + 6, hy - 4, -.1);
        } else {
          plane(k, 64 + (i - 14) * 6, 42 - (i - 14) * 2.4, -.3);
        }
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            gone ? 66 : hx,
            gone ? 44 : hy,
            paw: gone ? DuoPaw.open : DuoPaw.fist,
            bend: 7,
          );
      })
      ..act(26, (k, t, i) {
        // Vai… e dá a volta por trás.
        final (x, y) = route(i, [
          (0, 96, 26),
          (6, 78, 10),
          (14, 34, 6),
          (20, -4, 18),
          (23, 2, 30),
          (25, 18, 34),
        ]);
        final (cx, cy) = (k..me(x: -6, y: -3)).crown;
        k.stage.clear();
        me(
          k,
          look: (
            i < 8
                ? 2
                : i < 16
                ? 0
                : 2,
            i < 8 ? 0 : 0,
          ),
          eyes: i < 12 ? DuoEyes.happy : DuoEyes.open,
          mouth: DuoMouth.grin,
        );
        plane(
          k,
          i > 22 ? mix(x, cx - 14, (i - 22) / 3) : x,
          i > 22 ? mix(y, cy + 12, (i - 22) / 3) : y,
          i < 16 ? .1 : .5,
          left: i < 21,
        );
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 60, 70, paw: DuoPaw.flat);
      })
      ..act(36, (k, t, i) {
        // Toc.
        me(
          k,
          nod: keys(i, [(0, 5), (6, 0)]),
          eyes: i < 5
              ? DuoEyes.tight
              : i < 12
              ? DuoEyes.wide
              : DuoEyes.half,
          mouth: i < 5 ? DuoMouth.big : DuoMouth.line,
          look: (-1, -1),
        );
        final (cx, cy) = k.crown;
        final fall = ease((i - 8) / 12);
        plane(k, cx - 13 - fall * 6, mix(cy + 12, 68, fall), .6 - fall * .6);
        if (i < 5) k.stage.knock(cx - 9, cy + 12, i, r: 4);
        k
          ..arm(Side.left, 26, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 60, 70, paw: DuoPaw.flat);
      })
      ..act(34, (k, t, i) {
        // De novo, com vontade. Lá longe alguém pega.
        final back = keys(i, [(0, 0), (8, 1), (11, 0)]);
        final gone = i > 9;
        me(
          k,
          look: (2, 0),
          eyes: gone ? (i > 17 ? DuoEyes.happy : DuoEyes.wide) : DuoEyes.tight,
          mouth: gone ? DuoMouth.grin : DuoMouth.wavy,
          lean: back * -.1 + (gone ? .08 * (1 - ease((i - 12) / 8)) : 0),
        );
        final hx = 58 - back * 20, hy = 48 - back * 10;
        if (!gone) plane(k, hx + 6, hy - 4, -.1);
        if (gone && i < 17) plane(k, 64 + (i - 9) * 7, 40 - (i - 9), -.12);
        if (gone) {
          for (var n = 0; n < 6; n++) {
            k.stage.dot(
              60 + (i - 9) * 5 - n * 5,
              41,
              _Art.white,
              max(0, .8 - n * .14 - (i - 10) * .07),
            );
          }
        }
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            gone ? 68 : hx,
            gone ? 44 : hy,
            paw: gone ? DuoPaw.open : DuoPaw.fist,
            bend: 7,
          );
        if (i > 16) {
          k.stage.float(
            DuoSign.yes,
            _Art.greenLight,
            80,
            34 - (i - 16) * .4,
            alpha: min(1, (i - 16) / 3),
          );
        }
      })
      ..close();
  },
);

final _mend = DuoTale(
  'remendo',
  'Remendo',
  'Acha o furo na entrega, costura um remendo de exemplo e devolve para terminar.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num y = -5,
      num nod = 0,
      double tilt = 0,
      double blush = 0,
      double lean = 0,
    }) => k
      ..me(
        y: y,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        tilt: tilt,
        blush: blush,
        lean: lean,
      )
      ..counter();

    /// A bandeira do time com o furo; [state] 0 furada, 1 remendada.
    void banner(
      DuoScene k,
      num x,
      num y, {
      bool patched = false,
      double sewn = 0,
      double tall = 1,
    }) {
      k.stage.put(
        () {
          final s = k.stage;
          for (var c = -19; c < 19; c++) {
            final wave = sin((c + k.frame * .6) / 4) * .9;
            final color = (c + 19) % 12 < 6 ? _Art.blue : _Art.blueDark;
            for (var j = 0; j < 23 * tall; j++) {
              final hole =
                  !patched &&
                  (c - 5) * (c - 5) / 26 + (j - 12) * (j - 12) / 18 < 1;
              if (!hole) s.dot(c, j + wave, color);
            }
          }
          s
            ..rect(-21, -2, 42, 3, _Art.woodLight)
            ..disc(-21, -1, 2, 2, _Art.gold)
            ..disc(21, -1, 2, 2, _Art.gold);
          if (patched) s.put(() => s.patch(_Art.red), x: 5, y: 12);
          if (sewn > 0 && sewn < 1) {
            s.put(() => s.rect(-5, -4, 10, 8, _Art.red), x: 5, y: 12);
            for (var n = 0; n < sewn * 12; n++) {
              final side = n ~/ 3, u = n % 3 * 3 - 3;
              s.dot(
                5 + const [0, 5, 0, -5][side] + (side.isEven ? u : 0),
                12 + const [-4, 0, 4, 0][side] + (side.isOdd ? u * .7 : 0),
                _Art.white,
              );
            }
          }
        },
        x: x,
        y: y,
      );
    }

    r
      ..open()
      ..act(22, (k, t, i) {
        // Abre para olhar inteira.
        final up = ease(i / 9);
        final y = mix(76, 46, up);
        me(k, look: (0, i < 12 ? 2 : 1), mouth: DuoMouth.rest, y: -7);
        banner(k, 46, y, tall: up);
        k
          ..arm(Side.left, 25, y, bend: 6)
          ..arm(Side.right, 67, y, bend: 6);
      })
      ..act(28, (k, t, i) {
        // Tem um furo: ele olha você por dentro dele.
        final (_, ey, _, _) = k.face.rig.eyes[1];
        final (ex, sy) = (k..me(y: -7)).spot(k.face.rig.eyes[1].$1 + 1, ey + 2);
        k.stage.clear();
        final look = ease((i - 4) / 7) * (1 - ease((i - 20) / 7));
        me(
          k,
          y: -7,
          eyes: i > 7 && i < 20 ? DuoEyes.wide : DuoEyes.open,
          look: (0, i < 6 ? 2 : 0),
        );
        banner(k, mix(46, ex - 5, look), mix(46, sy - 12, look));
        k
          ..arm(
            Side.left,
            mix(25, ex - 26, look),
            mix(46, sy - 12, look),
            bend: 6,
          )
          ..arm(
            Side.right,
            mix(67, ex + 16, look),
            mix(46, sy - 12, look),
            bend: 6,
          );
      })
      ..act(16, (k, t, i) {
        me(
          k,
          y: -7,
          eyes: DuoEyes.half,
          mouth: DuoMouth.wavy,
          look: (1, 2),
          tilt: .06,
        );
        banner(k, 46, mix(46, 50, ease(t)));
        k
          ..arm(Side.left, 25, mix(46, 50, ease(t)), bend: 6)
          ..arm(
            Side.right,
            i < 6 ? 67 : 54,
            i < 6 ? 46 : 60 + (i % 4 < 2 ? 1 : 0),
            paw: i < 6 ? DuoPaw.fist : DuoPaw.point,
            bend: 6,
          );
      })
      ..act(54, (k, t, i) {
        // Costura, com a língua de fora.
        final sewn = keys(i, [(4, .01), (48, .99)]);
        final side = min(3, (sewn * 4).floor());
        final u = sewn * 4 - side;
        final (nx, ny) = [
          (mix(46, 56, u), 58.0),
          (56.0, mix(58, 66, u)),
          (mix(56, 46, u), 66.0),
          (46.0, mix(66, 58, u)), //
        ][side];
        final pull = i % 8 < 4 ? ease((i % 8) / 3) * 10 : 0.0;
        me(
          k,
          y: -7,
          look: ((nx - 46) / 8, 2),
          eyes: i % 24 > 18 ? DuoEyes.half : DuoEyes.open,
          mouth: i % 16 < 12 ? DuoMouth.small : DuoMouth.line,
          tilt: .04,
        );
        banner(k, 46, 50, sewn: sewn);
        k.stage
          ..line(nx, ny, nx + pull, ny - pull * 1.1, _Art.white)
          ..line(
            nx + pull,
            ny - pull * 1.1,
            nx + pull + 4,
            ny - pull * 1.1 - 4,
            _Art.steelLight,
            width: 1.6,
          );
        k
          ..arm(Side.left, 25, 50, bend: 6)
          ..arm(Side.right, nx + pull + 6, ny - pull * 1.1 - 2, bend: 7);
      })
      ..act(26, (k, t, i) {
        // Mostra como tem de ficar.
        final up = ease(i / 6);
        me(
          k,
          y: -7 - (i > 8 && i % 8 < 4 ? 2 : 0),
          eyes: i > 6 ? DuoEyes.happy : DuoEyes.open,
          mouth: i > 6 ? DuoMouth.grin : DuoMouth.rest,
          blush: i > 6 ? .6 : 0,
          look: (0, 0),
        );
        banner(k, 46, mix(50, 47, up), patched: true);
        k
          ..arm(Side.left, 25, mix(50, 47, up), bend: 6)
          ..arm(Side.right, 67, mix(50, 47, up), bend: 6);
        k.stage
          ..twinkle(44, 54, (i - 6) / 9)
          ..twinkle(58, 64, (i - 10) / 9);
      })
      ..act(34, (k, t, i) {
        // Um do time vem buscar, faz que sim e corre.
        final come = ease(i / 9), go = ease((i - 19) / 12);
        final x = go > 0 ? mix(74, 108, go) : mix(104, 74, come);
        final fold = ease((i - 6) / 6);
        me(
          k,
          y: mix(-7, -4, ease(i / 8)),
          look: (2, 2),
          mouth: i > 18 ? DuoMouth.grin : DuoMouth.open,
          eyes: i > 22 ? DuoEyes.happy : DuoEyes.open,
        );
        if (fold < .5) {
          banner(k, 46, mix(47, 52, fold), patched: true, tall: 1 - fold);
        } else {
          final give = ease((i - 10) / 7);
          k.stage.put(
            () {
              k.stage
                ..rect(-7, -6, 14, 7, _Art.blue)
                ..rect(-7, -6, 14, 2, _Art.blueLight)
                ..rect(-2, -4, 5, 4, _Art.red);
            },
            x: i < 18 ? mix(46, 68, give) : x - 3,
            y: i < 18 ? 66 : 60 - (i % 4 < 2 ? 2 : 0),
          );
        }
        final hop = (i < 9 || i > 19) && i % 4 < 2 ? 3 : 0;
        k.on(() => k.stage.helper(1, arm: i > 13), x, up: hop, scale: 1.3);
        final reach = ease((i - 8) / 8) * (1 - ease((i - 18) / 6));
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, mix(56, 62, reach), mix(70, 64, reach), bend: 5);
        if (i > 20) k.stage.puff(80, 70, (i - 20) / 11, size: 6);
      })
      ..close();
  },
);
