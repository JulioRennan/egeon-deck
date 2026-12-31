import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Travou: depende de algo que não está na mão dele. Mostra o aperto sem
/// parecer erro do aplicativo.
final stuckTales = [_knot, _door];

final _knot = DuoTale(
  'no',
  'Nó na corda',
  'Puxa de um lado, puxa do outro, e o nó só cresce.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num at = 0,
      num y = -5,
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

    /// A corda entre as mãos, com o nó no meio.
    void rope(
      DuoScene k,
      num ax,
      num ay,
      num bx,
      num by,
      double tight,
      int mess, [
      num nx = 46,
    ]) {
      final s = k.stage;
      final ny = 62 - (1 - tight) * -4;
      for (final (x, y) in [(ax, ay), (bx, by)]) {
        s.put(
          () {
            for (final (w, c) in const [
              (3.0, _Art.woodLight),
              (1.0, _Art.wood),
            ]) {
              s.path(
                [
                  (x - 46, y - 46),
                  ((x + nx) / 2 - 46, (y + ny) / 2 + (1 - tight) * 5 - 46),
                  (nx - 46, ny - 46),
                ],
                c,
                width: w,
              );
            }
          },
          x: 46,
          y: 46,
        );
      }
      s.put(() => s.knot(tight, mess), x: nx, y: ny);
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(y: -5 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        k.stage.put(() => k.stage.knot(0, 2), x: 46, y: 66 + k.sink);
      })
      ..act(30, (k, t, i) {
        // Parece fácil.
        final up = ease(i / 7);
        me(k, look: (0, 2), mouth: DuoMouth.grin);
        final ax = mix(32, 24, up), bx = mix(60, 68, up);
        rope(k, ax, 66, bx, 66, up * .4, 2);
        k
          ..arm(Side.left, ax, 66, bend: 4)
          ..arm(Side.right, bx, 66, bend: 4);
      })
      ..act(34, (k, t, i) {
        // Puxa de um lado, puxa do outro.
        final tug = sin(i * .45);
        me(
          k,
          at: tug * 3,
          lean: tug * .04,
          eyes: i > 8 ? DuoEyes.tight : DuoEyes.open,
          mouth: i > 8 ? DuoMouth.wavy : DuoMouth.line,
          blush: t * .6,
        );
        final ax = 20 + tug * 5, bx = 72 + tug * 5;
        rope(k, ax, 62, bx, 62, 1, 2 + i ~/ 12, 46 + tug * 4);
        k
          ..arm(Side.left, ax, 62, bend: 5)
          ..arm(Side.right, bx, 62, bend: 5);
        if (i > 14) k.stage.disc(24, 26 + i % 10, 1.2, 1.8, _Art.blueLight);
      })
      ..act(22, (k, t, i) {
        // Piorou.
        me(
          k,
          eyes: i < 10 ? DuoEyes.wide : DuoEyes.half,
          mouth: i < 10 ? DuoMouth.open : DuoMouth.line,
          look: (0, 2),
          tilt: i > 10 ? .07 : 0,
        );
        rope(k, 26, 66, 66, 66, .3, 5);
        k
          ..arm(Side.left, 26, 66, bend: 4)
          ..arm(Side.right, 66, 66, bend: 4);
        if (i > 10) {
          k.stage.float(
            DuoSign.ask,
            _Art.white,
            74,
            28 - (i - 10) * .3,
            cell: 1,
          );
        }
      })
      ..act(34, (k, t, i) {
        // Tenta com os dentes.
        final bite = ease(i / 6) * (1 - ease((i - 28) / 5));
        final jerk = i > 7 && i < 28 ? (i % 4 < 2 ? 2 : -2) : 0;
        me(
          k,
          y: -5 + bite * 4,
          nod: bite * 4 - (jerk > 0 ? 2 : 0),
          eyes: bite > .7 ? DuoEyes.tight : DuoEyes.open,
          mouth: DuoMouth.wavy,
          blush: bite,
        );
        final (mx, my) = k.mouth;
        final s = k.stage;
        final ny = mix(62, my + 4, bite);
        for (final (x, y) in [(22, 68), (70, 68)]) {
          s.put(
            () {
              for (final (w, c) in const [
                (3.0, _Art.woodLight),
                (1.0, _Art.wood),
              ]) {
                s.path([(x - 46, y - 46), (mx - 46, ny - 46)], c, width: w);
              }
            },
            x: 46,
            y: 46,
          );
        }
        s.put(() => s.knot(.8, 5), x: mix(46, mx, bite), y: ny + 2);
        k
          ..arm(Side.left, 22, 68, bend: 4)
          ..arm(Side.right, 70, 68, bend: 4);
        if (jerk > 0) s.knock(mx, ny, i % 4, r: 9);
      })
      ..act(18, (k, t, i) {
        // Escapa da mão e enrola nele.
        final fly = ease(i / 7);
        me(
          k,
          eyes: i < 9 ? DuoEyes.wide : DuoEyes.dizzy,
          mouth: i < 9 ? DuoMouth.big : DuoMouth.wavy,
          y: i < 3 ? -8 : -5,
          tilt: sin(i * .7) * .05,
        );
        final (cx, cy) = k.crown;
        k.stage.put(
          () => k.stage.knot(0, 5),
          x: 46 + (cx - 46) * fly,
          y: mix(56, cy + 1, fly) - sin(fly * pi) * 10,
          turn: fly * 6.28,
        );
        k
          ..arm(Side.left, 24, 56, paw: DuoPaw.open)
          ..arm(Side.right, 68, 56, paw: DuoPaw.open);
      })
      ..act(46, (k, t, i) {
        // Senta com o nó na cabeça e tamborila: precisa de ajuda.
        me(
          k,
          eyes: i % 23 < 3 ? DuoEyes.shut : DuoEyes.half,
          mouth: i > 8 && i < 18 ? DuoMouth.blow : DuoMouth.sad,
          look: (i > 26 ? 0 : -1, i > 26 ? 0 : 1),
          nod: 2,
        );
        final (cx, cy) = k.crown;
        final (mx, my) = k.mouth;
        k.stage.put(() => k.stage.knot(0, 5), x: cx, y: cy + 1);
        if (i > 8) k.stage.puff(mx + 7, my, (i - 8) / 11, size: 5);
        k
          ..arm(Side.left, 30, i % 6 < 2 ? 67 : 70, paw: DuoPaw.flat)
          ..arm(Side.right, mx + 9, my + 9, bend: 6);
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(y: -5 * (1 - up), nod: 2 * (1 - up), held: up, still: true)
          ..counter(1 - up);
        k.stage.put(() => k.stage.knot(0, 5), x: 46, y: 66 + k.sink);
      });
  },
);

final _door = DuoTale(
  'porta',
  'Porta trancada',
  'Bate, empurra, testa o molho de chaves inteiro. Nenhuma serve.',
  (r) {
    const x = 68;

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (2, 0),
      num at = -16,
      num y = 0,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double blush = 0,
      num turn = 0,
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
        turn: turn,
      )
      ..counter();

    void door(DuoScene k, {num shake = 0}) =>
        k.on(() => k.stage.door(3), x + shake);

    void ring(DuoScene k, num kx, num ky, int beat) {
      final s = k.stage;
      s.put(
        () {
          s.ring(0, 0, 5, 1.4, _Art.goldDark);
          for (var n = 0; n < 4; n++) {
            final a = .5 + n * .55 + sin(beat * .7 + n) * .18;
            s
              ..line(
                cos(a) * 5,
                sin(a) * 5,
                cos(a) * 14,
                sin(a) * 14,
                n.isEven ? _Art.gold : _Art.steelLight,
                width: 1.8,
              )
              ..rect(
                cos(a) * 13 - 2,
                sin(a) * 13,
                3,
                2,
                n.isEven ? _Art.gold : _Art.steelLight,
              );
          }
        },
        x: kx,
        y: ky,
      );
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(x: -16 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        door(k);
      })
      ..act(28, (k, t, i) {
        // Bate com educação.
        final hit = i > 4 && i < 20 && (i - 5) % 5 < 2;
        me(
          k,
          mouth: i > 20 ? DuoMouth.small : DuoMouth.rest,
          look: (2, 0),
          lean: .04,
          tilt: i > 20 ? .06 : 0,
        );
        door(k);
        k
          ..arm(Side.left, 22, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hit ? 53 : 48, hit ? 44 : 46, bend: 6);
        if (i > 4 && i < 20) k.stage.knock(56, 43, (i - 5) % 5, r: 4);
      })
      ..act(24, (k, t, i) {
        // Encosta a orelha. Nada.
        final lean = ease(i / 6);
        me(
          k,
          at: -16 + lean * 6,
          eyes: i > 6 ? DuoEyes.shut : DuoEyes.open,
          mouth: DuoMouth.line,
          lean: lean * .1,
          tilt: lean * .1,
        );
        door(k);
        k
          ..arm(Side.left, 28, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 54, 56, paw: DuoPaw.open);
        if (i > 9) {
          for (var n = 0; n < 3; n++) {
            k.stage.disc(
              72 + n * 4,
              18,
              1.1,
              1.1,
              _Art.white,
              alpha: (i - 9) ~/ 4 % 4 > n ? 1 : .15,
            );
          }
        }
      })
      ..act(30, (k, t, i) {
        // Empurra com o corpo todo.
        final push = i > 4 && i < 25;
        final jerk = push ? (i % 6 < 3 ? 1 : 0) : 0;
        me(
          k,
          at: -14 + jerk * 3,
          lean: push ? .13 : .03,
          eyes: push ? DuoEyes.tight : DuoEyes.open,
          mouth: push ? DuoMouth.wavy : DuoMouth.line,
          blush: push ? .9 : 0,
        );
        door(k, shake: jerk * .8);
        k
          ..arm(Side.left, 50 + jerk * 2, 60, paw: DuoPaw.open, bend: 1)
          ..arm(Side.right, 53 + jerk * 2, 48, paw: DuoPaw.open, bend: 4);
        if (push) {
          k.stage
            ..disc(20 - i % 5, 24 + i % 9, 1.2, 1.8, _Art.blueLight)
            ..knock(56, 54, i % 6, r: 5);
        }
      })
      ..act(62, (k, t, i) {
        // O molho de chaves: uma, duas, três, e nenhuma gira.
        final part = i % 20, round = i ~/ 20;
        final at = min(2, round);
        final ly = 54 - at * 9;
        final (hx, hy) = route(part, [
          (0, 46, 58),
          (6, 60, ly + 4),
          (15, 60, ly + 4),
          (19, 46, 58),
        ]);
        final trying = part > 6 && part < 15;
        me(
          k,
          look: (2, trying ? 1 - at : 1),
          eyes: trying
              ? DuoEyes.half
              : part > 14
              ? DuoEyes.shut
              : DuoEyes.open,
          mouth: trying ? DuoMouth.small : DuoMouth.line,
          turn: part > 14 ? (part % 4 < 2 ? 1.5 : -1.5) : 0,
        );
        door(k);
        ring(
          k,
          hx + 6,
          hy + 1 + (trying && part % 4 < 2 ? 1 : 0),
          trying ? i * 2 : i,
        );
        k
          ..arm(Side.left, 22, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hx, hy, bend: 6);
        if (part > 13 && part < 19) {
          k.stage.float(DuoSign.no, _Art.red, 75, ly - 1, cell: 1);
        }
      })
      ..act(48, (k, t, i) {
        // Senta de costas para a porta e espera alguém com a chave.
        final (mx, my) = (k..me(x: -16, nod: 3)).mouth;
        k.stage.clear();
        me(
          k,
          nod: 3,
          eyes: i % 24 > 20 ? DuoEyes.shut : DuoEyes.half,
          mouth: i > 6 && i < 16 ? DuoMouth.blow : DuoMouth.sad,
          look: i < 26 ? (2, 0) : (0, 0),
        );
        door(k);
        if (i > 6) k.stage.puff(mx + 8, my, (i - 6) / 11, size: 5);
        k.stage.put(
          () {
            k.stage
              ..ring(0, -4, 5, 1.4, _Art.goldDark)
              ..line(4, -2, 12, -1, _Art.gold, width: 1.8)
              ..line(3, -1, 10, 1, _Art.steelLight, width: 1.8);
          },
          x: 44,
          y: 73,
        );
        k
          ..arm(Side.right, 42, i % 8 < 3 ? 67 : 70, paw: DuoPaw.flat)
          ..arm(Side.left, mx - 8, my + 9, bend: 6);
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(x: -16 * (1 - up), nod: 3 * (1 - up), held: up, still: true)
          ..counter(1 - up);
        door(k);
      });
  },
);
