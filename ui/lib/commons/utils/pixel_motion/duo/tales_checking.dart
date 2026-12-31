import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Conferindo: o que o time entregou passa pela mão dele antes de valer.
final checkingTales = [_loupe, _belt, _flasks];

final _loupe = DuoTale(
  'lupa',
  'Lupa e besouro',
  'Passa a lupa linha por linha, acha um besouro, prende no pote e carimba.',
  (r) {
    const x = 66, y = 43;

    void sheet(
      DuoScene k, {
      double long = 1,
      int done = 0,
      bool wrong = true,
      bool sealed = false,
    }) {
      final s = k.stage;
      final dy = k.sink * 1.6;
      for (final leg in const [-11, 11]) {
        s.put(
          () => s.line(0, -40, leg.sign * 3, 10, _Art.woodDark, width: 3),
          x: x + leg,
          y: 64 + dy,
        );
      }
      s.put(
        () => s.sheet(long, done, wrong: wrong),
        x: x,
        y: y + dy,
      );
      if (sealed) {
        s.put(() => s.seal(), x: x + 6, y: y + 11, outline: false);
      }
    }

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (2, 0),
      double lean = .04,
      double tilt = 0,
      num nod = 0,
      num at = -16,
      num y = 0,
      double blush = 0,
    }) => k
      ..me(
        x: at,
        y: y,
        lean: lean,
        tilt: tilt,
        nod: nod,
        eyes: eyes,
        mouth: mouth,
        look: look,
        blush: blush,
      )
      ..counter();

    void lens(
      DuoScene k,
      num lx,
      num ly, {
      bool bug = false,
      bool bad = false,
    }) => k.stage.put(
      () => k.stage.loupe(() {
        final s = k.stage;
        bool within(int px, int py) => px * px + py * py < 49;
        if (bug) return s.bug(k.frame, big: true);
        final ink = bad ? _Art.red : _Art.steelDark;
        for (var row = -1; row <= 1; row++) {
          final shift = ((lx + row * 5) % 6).round();
          for (var c = -8; c < 8; c++) {
            if ((c + shift) % 5 == 0) continue;
            for (var h = 0; h < 2; h++) {
              if (within(c, row * 5 + h)) s.dot(c, row * 5 + h, ink);
            }
          }
        }
      }),
      x: lx,
      y: ly,
    );

    r
      ..act(10, (k, t, i) {
        k
          ..me(x: -16 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        sheet(k, long: .12);
      })
      ..act(12, (k, t, i) {
        me(k, look: (2, mix(-1, 2, t)));
        sheet(k, long: keys(i, [(0, .12), (9, 1)]));
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 48, mix(26, 62, ease(i / 9)), bend: 6);
      });
    for (var n = 0; n < 2; n++) {
      r.act(24, (k, t, i) {
        // Uma linha de cada vez.
        final lx = keys(i, [
          (0, n == 0 ? 44 : 74),
          (5, 56),
          (17, 74),
          (23, 74),
        ]);
        final ly = keys(i, [(0, n == 0 ? 62 : 30), (5, y - 12 + n * 7)]);
        me(
          k,
          look: ((lx - 60) / 7 + 1, n),
          eyes: i > 18 ? DuoEyes.happy : DuoEyes.open,
          nod: i > 18 && i < 22 ? 2 : 0,
          mouth: DuoMouth.line,
        );
        sheet(k, done: i > 18 ? n + 1 : n);
        lens(k, lx, ly);
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(Side.right, lx + 6, ly + 13, bend: 7);
        if (i > 18) k.stage.twinkle(x - 11, y - 12 + n * 7, (i - 18) / 6);
      });
    }
    r
      ..act(26, (k, t, i) {
        // Na terceira linha tem alguém.
        final lx = keys(i, [(0, 74), (6, 58), (10, 64)]);
        final found = i > 10;
        final ly = keys(i, [(0, 38), (6, y + 2)]);
        me(
          k,
          eyes: found ? (i < 18 ? DuoEyes.wide : DuoEyes.half) : DuoEyes.open,
          mouth: found
              ? (i < 18 ? DuoMouth.open : DuoMouth.line)
              : DuoMouth.line,
          y: i == 11 || i == 12 ? -3 : 0,
          lean: i > 17 ? .1 : .04,
          look: (2, 0),
        );
        sheet(k, done: 2);
        lens(k, lx, ly, bug: found, bad: true);
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(Side.right, lx + 6, ly + 13, bend: 7);
        if (found && i < 20) {
          k.stage.float(DuoSign.alert, _Art.red, 44, 18, cell: 2);
        }
      })
      ..act(16, (k, t, i) {
        // O besouro corre pela folha e desce no balcão.
        final (bx, by) = route(i, [
          (0, 64, 45),
          (6, 76, 56),
          (10, 70, 71),
          (15, 44, 71),
        ]);
        me(
          k,
          eyes: DuoEyes.wide,
          look: ((bx - 40) / 14, (by - 50) / 12),
          mouth: DuoMouth.small,
        );
        sheet(k, done: 2);
        lens(k, mix(64, 80, t), mix(45, 60, t));
        k
          ..stage.put(
            () => k.stage.bug(i),
            x: bx,
            y: by,
            turn: i < 6 ? 2.2 : -1.57,
          )
          ..arm(Side.left, 22, 66, paw: DuoPaw.open)
          ..arm(Side.right, 52, 58, paw: DuoPaw.open);
      })
      ..act(38, (k, t, i) {
        // Pote para cá, pote para lá. Na terceira ele pega.
        final bx = keys(i, [
          (0, 44), (6, 20), (12, 20), (17, 52), (23, 52), (28, 32), (37, 32), //
        ]);
        final hop = i < 26 ? (sin(i * 1.4)).abs() * 2 : 0;
        final jx = keys(i, [
          (0, 60),
          (6, 32),
          (12, 32),
          (17, 38),
          (23, 40),
          (29, 32),
        ]);
        final jy = keys(i, [
          (0, 26),
          (6, 24),
          (9, 0),
          (12, 0),
          (15, 24),
          (19, 24),
          (22, 0),
          (24, 0),
          (27, 26),
          (31, 26),
          (33, 0), //
        ]);
        final slam =
            i == 9 || i == 10 || i == 22 || i == 23 || i == 33 || i == 34;
        me(
          k,
          at: -8,
          lean: (jx - 46) * .003,
          eyes: i > 34
              ? DuoEyes.happy
              : slam
              ? DuoEyes.tight
              : DuoEyes.open,
          mouth: i > 34
              ? DuoMouth.grin
              : slam
              ? DuoMouth.big
              : DuoMouth.line,
          look: ((bx - 40) / 9, 2),
          y: slam ? 1 : 0,
        );
        sheet(k, done: 2);
        k.stage.put(
          () => k.stage.bug(i),
          x: bx,
          y: 71 - (i > 32 ? 1 : hop),
          turn: i > 32
              ? 0
              : bx > 40
              ? 1.57
              : -1.57,
        );
        k.on(k.stage.jar, jx, up: jy);
        k
          ..arm(Side.left, jx - 8, 60 - jy, bend: 4)
          ..arm(Side.right, jx + 8, 60 - jy, bend: 4);
        if (slam) k.stage.knock(jx, 70, i % 2, r: 9);
      })
      ..act(26, (k, t, i) {
        // Confere quem é, cara a cara.
        final tap = i % 8 < 3;
        me(
          k,
          at: -8,
          nod: keys(i, [(0, 0), (6, 5), (20, 5), (25, 0)]),
          eyes: i < 6 || i > 20 ? DuoEyes.happy : DuoEyes.half,
          look: (-1, 2),
          mouth: DuoMouth.grin,
        );
        sheet(k, done: 2);
        k.stage.put(
          () => k.stage.bug(i),
          x: 25 + sin(i * .9) * 2,
          y: 69 - (tap ? 2 : 0),
          turn: sin(i * .7) * .6,
        );
        k.on(k.stage.jar, 25);
        k
          ..arm(Side.left, 15, 66, bend: 3)
          ..arm(Side.right, 42, 71, paw: DuoPaw.flat);
        if (tap) k.stage.knock(25, 58, i % 8, r: 6);
      })
      ..act(28, (k, t, i) {
        // Conserta a linha com a pena.
        final writing = i > 5 && i < 22;
        final px = keys(i, [(0, 46), (5, 58), (21, 72), (27, 48)]);
        final py =
            keys(i, [(0, 66), (5, y + 3), (21, y + 3), (27, 66)]) +
            (writing ? i % 3 - 1 : 0);
        final fixed = i > 20;
        me(
          k,
          look: (2, 0),
          eyes: writing ? DuoEyes.half : DuoEyes.open,
          mouth: DuoMouth.line,
        );
        sheet(k, done: fixed ? 4 : 2, wrong: !fixed);
        if (writing) {
          k.stage
            ..rect(x - 7, y + 1, px - 59, 1, _Art.steelDark)
            ..rect(x - 7, y + 3, max(0, px - 63), 1, _Art.steel);
        }
        k.stage.put(() => k.stage.bug(i), x: 14, y: 70);
        k
          ..on(k.stage.jar, 19)
          ..arm(Side.left, 28, 71, paw: DuoPaw.flat)
          ..arm(Side.right, px + 3, py + 4, bend: 7)
          ..stage.put(k.stage.quill, x: px, y: py);
        if (fixed) {
          for (var n = 2; n < 4; n++) {
            k.stage.twinkle(x - 11, y - 12 + n * 7, (i - 20 - (n - 2) * 2) / 6);
          }
        }
      })
      ..act(22, (k, t, i) {
        // Carimba.
        final high = keys(i, [(0, 0), (7, 16), (10, 0), (13, 0), (18, 14)]);
        final hit = i > 9 && i < 13;
        me(
          k,
          y: hit ? 1 : 0,
          eyes: hit
              ? DuoEyes.tight
              : i > 13
              ? DuoEyes.happy
              : DuoEyes.open,
          mouth: hit
              ? DuoMouth.big
              : i > 13
              ? DuoMouth.grin
              : DuoMouth.line,
          look: (2, 1),
        );
        sheet(k, done: 4, wrong: false, sealed: i > 10);
        k.stage.put(() => k.stage.bug(i), x: 14, y: 70);
        k.on(k.stage.jar, 19);
        final sx = mix(50, x + 6, ease(i / 6)) + (i > 13 ? (i - 13) * 1.2 : 0),
            sy = y + 17 - high + (i > 13 ? (i - 13) * 1.4 : 0);
        k.stage.put(k.stage.stamp, x: sx, y: sy);
        if (hit) k.stage.knock(x + 6, y + 11, i - 10, r: 6);
        k
          ..arm(Side.left, 28, 71, paw: DuoPaw.flat)
          ..arm(Side.right, sx, sy - 9, bend: 7);
      })
      ..act(24, (k, t, i) {
        me(
          k,
          y: i % 8 < 4 ? -2 : 0,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          blush: .6,
        );
        sheet(k, done: 4, wrong: false, sealed: true);
        k.stage.put(() => k.stage.bug(i), x: 14, y: 70);
        k
          ..on(k.stage.jar, 19)
          ..arm(Side.left, 24, 58, paw: DuoPaw.open)
          ..arm(Side.right, 46, 56, paw: DuoPaw.open);
        for (var n = 0; n < 3; n++) {
          k.stage.twinkle(56 + n * 11, 24 + n % 2 * 30, (t * 3 + n * .3) % 1);
        }
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(
            x: -16 * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up)
          ..sink = up * 80;
        sheet(k, done: 4, wrong: false);
        k.on(k.stage.jar, 19);
      });
  },
);

final _belt = DuoTale(
  'esteira',
  'Esteira',
  'Carimba peça por peça. A rachada volta e só passa consertada.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num y = -5,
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

    void belt(DuoScene k, num shift, [double up = 1]) => k.stage.put(
      () => k.stage.belt(shift.round()),
      x: 46,
      y: 80 + k.sink,
      outline: false,
    );

    void parcel(
      DuoScene k,
      num x,
      int kind, {
      bool stamped = false,
      num up = 0,
      double turn = 0,
    }) => k.stage.put(
      () => k.stage.parcel(kind, stamped: stamped),
      x: x,
      y: 73 - up + k.sink,
      turn: turn,
    );

    void stamping(DuoScene k, num high, [num x = 62]) {
      k.stage.put(k.stage.stamp, x: x, y: 68 - high);
      k.arm(Side.right, x, 59 - high, bend: 7);
    }

    /// Uma peça inteira: entra, ele olha, carimba e ela sai.
    void good(DuoReel r, int kind, int inn, int look, {int next = -1}) {
      final all = inn + look + 10 + 12;
      r.act(all, (k, t, i) {
        final x = keys(i, [
          (0, -14),
          (inn, 46),
          (all - 12, 46),
          (all - 1, 108),
        ]);
        final hit = i - inn - look;
        final high = keys(hit, [(-6, 14), (0, 26), (3, -4), (5, -4), (9, 14)]);
        final sx = keys(hit, [(-6, 66), (0, 46), (5, 46), (9, 66)]);
        final done = hit >= 3;
        final seen = i > inn && hit < 0;
        me(
          k,
          look: ((x - 46) / 16, 2),
          eyes: hit >= 3 && hit < 7
              ? DuoEyes.tight
              : hit >= 7
              ? DuoEyes.happy
              : DuoEyes.open,
          mouth: hit >= 3 && hit < 7 ? DuoMouth.big : DuoMouth.rest,
          nod: seen && i % 6 < 3 ? 2 : 0,
          tilt: seen ? .05 : 0,
        );
        final moving = i < inn || i > all - 12;
        belt(k, moving ? x : 0);
        k.arm(Side.left, 20, 64, paw: DuoPaw.flat);
        parcel(k, x, kind, stamped: done);
        stamping(k, high, sx);
        if (hit >= 3 && hit < 6) k.stage.knock(46, 64, hit - 3, r: 10);
      });
    }

    r.act(10, (k, t, i) {
      k
        ..me(y: -5 * ease(t), held: 1 - ease(t), still: true)
        ..counter(ease(t));
      belt(k, i);
    });
    good(r, 0, 14, 12);
    good(r, 1, 11, 6);
    r
      ..act(30, (k, t, i) {
        // A terceira chega torta.
        final x = keys(i, [(0, -14), (13, 46)]);
        final see = i > 15;
        me(
          k,
          look: ((x - 46) / 16, 2),
          eyes: see ? (i < 21 ? DuoEyes.wide : DuoEyes.half) : DuoEyes.open,
          mouth: see ? (i < 21 ? DuoMouth.open : DuoMouth.line) : DuoMouth.rest,
          tilt: i > 21 ? .1 : 0,
          nod: i > 21 ? 3 : 0,
        );
        belt(k, i < 13 ? x : 0);
        k.arm(Side.left, 20, 64, paw: DuoPaw.flat);
        parcel(k, x, 2, turn: i < 13 ? sin(i * 1.2) * .07 : .05);
        stamping(k, 14, 66);
        if (see && i < 24) {
          k.stage.float(DuoSign.alert, _Art.red, 76, 24, cell: 2);
        }
      })
      ..act(28, (k, t, i) {
        // Levanta e chacoalha: tem coisa solta lá dentro.
        final up = keys(i, [(3, 0), (8, 12), (23, 12), (27, 0)]);
        final shake = i > 8 && i < 22 ? (i % 4 < 2 ? 3 : -3) : 0;
        me(
          k,
          eyes: i > 8 && i < 22 ? DuoEyes.shut : DuoEyes.half,
          tilt: .08,
          mouth: DuoMouth.line,
          look: (0, 2),
        );
        belt(k, 0);
        parcel(k, 46 + shake, 2, up: up, turn: shake * .04);
        k
          ..arm(Side.left, 34 + shake, 64 - up, bend: 6)
          ..arm(Side.right, 58 + shake, 64 - up, bend: 6);
        if (i > 8 && i < 22) {
          for (var n = 0; n < 3; n++) {
            final fall = (i * 1.7 + n * 5) % 14;
            k.stage.rect(
              42 + n * 4,
              62 + fall,
              2,
              2,
              n.isEven ? _Art.steel : _Art.gold,
            );
          }
        }
      })
      ..act(26, (k, t, i) {
        // Não passa: a esteira volta.
        final x = keys(i, [(10, 46), (25, -16)]);
        final no = i < 14;
        me(
          k,
          eyes: no ? DuoEyes.shut : DuoEyes.open,
          mouth: DuoMouth.line,
          lean: 0,
          look: (-2, 2),
        );
        if (no) {
          k.stage.clear();
          k
            ..me(
              y: -5,
              eyes: DuoEyes.shut,
              mouth: DuoMouth.sad,
              turn: i % 6 < 3 ? 2 : -2,
            )
            ..counter();
        }
        belt(k, x);
        parcel(k, x, 2, turn: .05);
        k
          ..arm(Side.right, 66, 64, paw: DuoPaw.flat)
          ..arm(
            Side.left,
            no ? 24 : 30,
            no ? 56 : 50,
            paw: DuoPaw.point,
            turn: no ? 0 : -1.1,
          );
        k.stage.float(
          DuoSign.no,
          _Art.red,
          74,
          30,
          cell: 2,
          alpha: no ? 1 : max(0, 1 - (i - 14) / 6),
        );
      })
      ..act(34, (k, t, i) {
        // Espera batendo os dedos, com o barulho do conserto lá fora.
        final drum = i % 6;
        me(
          k,
          eyes: i < 22 ? DuoEyes.half : DuoEyes.open,
          look: (i < 22 ? -2 : -1, i % 20 < 10 ? 0 : 1),
          mouth: DuoMouth.line,
        );
        belt(k, 0);
        k
          ..arm(Side.right, 60, 65, paw: DuoPaw.flat)
          ..arm(Side.left, 32, drum < 2 ? 62 : 65, paw: DuoPaw.flat);
        if (i % 9 < 5) k.stage.knock(6, 56, i % 9, r: 4, color: _Art.goldLight);
        k.stage.puff(8, 60, (i % 12) / 12, size: 6);
      });
    r
      ..act(16, (k, t, i) {
        final x = keys(i, [(0, -14), (13, 46)]);
        me(
          k,
          look: ((x - 46) / 16, 2),
          eyes: i > 8 ? DuoEyes.star : DuoEyes.wide,
          mouth: DuoMouth.small,
        );
        belt(k, x);
        k.arm(Side.left, 20, 64, paw: DuoPaw.flat);
        parcel(k, x, 3);
        stamping(k, 14, 66);
        k.stage
          ..twinkle(x - 8, 54, (t * 2) % 1)
          ..twinkle(x + 8, 60, (t * 2 + .5) % 1);
      })
      ..act(14, (k, t, i) {
        // Esse merece dois carimbos.
        final high = keys(i, [
          (0, 14),
          (3, 26),
          (5, -4),
          (6, -4),
          (8, 14),
          (10, -4),
          (13, 10),
        ]);
        final hit = i == 5 || i == 6 || i == 10 || i == 11;
        me(
          k,
          eyes: hit ? DuoEyes.tight : DuoEyes.happy,
          mouth: DuoMouth.big,
          y: hit ? -4 : -6,
        );
        belt(k, 0);
        k.arm(Side.left, 24, 62, paw: DuoPaw.flat);
        parcel(k, 46, 3, stamped: i > 4);
        stamping(k, high, mix(66, 46, ease(i / 4)));
        if (hit) k.stage.knock(46, 64, i % 2, r: 10);
      })
      ..act(30, (k, t, i) {
        final x = keys(i, [(2, 46), (16, 108)]);
        me(
          k,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          blush: .6,
          y: -5 - (i % 8 < 4 ? 2 : 0),
        );
        belt(k, x);
        parcel(k, x, 3, stamped: true);
        k
          ..arm(Side.left, 26, 54, paw: DuoPaw.open)
          ..arm(Side.right, 66, 54, paw: DuoPaw.open);
        // Só dos lados, para não passar na frente do rosto.
        for (var n = 0; n < 2; n++) {
          k.stage.float(
            DuoSign.yes,
            _Art.greenLight,
            13 + n * 66,
            32 - i * .3 + n * 5,
            cell: 1,
            alpha: min(1, max(0, (i - n * 4) / 5)) * (1 - t * .3),
          );
        }
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(
            y: -5 * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up);
        belt(k, i);
      });
  },
);

final _flasks = DuoTale(
  'frascos',
  'Três frascos',
  'Pinga uma gota em cada frasco e espera a cor. O terceiro explode.',
  (r) {
    const spots = [22, 46, 70];

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num y = -7,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double soot = 0,
      double blush = 0,
      num turn = 0,
    }) => k
      ..me(
        y: y,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        tilt: tilt,
        lean: lean,
        soot: soot,
        blush: blush,
        turn: turn,
      )
      ..counter();

    void flask(
      DuoScene k,
      int n,
      int brew, {
      bool boil = false,
      double turn = 0,
      bool ok = false,
      double level = .62,
    }) {
      k
        ..shade(spots[n], 7)
        ..on(
          () => k.stage.flask(brew, level, k.frame, boil: boil),
          spots[n],
          turn: turn,
        );
      if (ok) {
        k.stage.put(
          () => k.stage
            ..disc(0, 0, 5.4, 5.4, _Art.white)
            ..sign(DuoSign.yes, _Art.greenDark),
          x: 46 + (spots[n] - 46) * .84,
          y: 79 + k.sink,
        );
      }
    }

    /// Todos: o que já passou está verde; o resto, no azul de antes.
    void rack(DuoScene k, int passed, {int except = -1}) {
      for (var n = 0; n < 3; n++) {
        if (n == except) continue;
        flask(k, n, n < passed ? _Art.green : _Art.blue, ok: n < passed);
      }
    }

    r.act(10, (k, t, i) {
      k
        ..me(y: -7 * ease(t), held: 1 - ease(t), still: true)
        ..counter(ease(t));
      rack(k, 0);
    });
    for (var n = 0; n < 2; n++) {
      r.act(38, (k, t, i) {
        final x = spots[n];
        final (hx, hy) = route(i, [
          (0, 58, 60),
          (8, x + 1, 36),
          (18, x + 1, 36),
          (25, 60, 56),
        ]);
        final drop = i - 11;
        final brew = duoMix(_Art.blue, _Art.green, keys(i, [(17, 0), (26, 1)]));
        final done = i > 28;
        me(
          k,
          look: ((x - 46) / 14, i < 12 ? 1 : 2),
          eyes: done
              ? DuoEyes.happy
              : i > 11
              ? DuoEyes.wide
              : DuoEyes.open,
          mouth: done
              ? DuoMouth.grin
              : i > 11
              ? DuoMouth.small
              : DuoMouth.line,
          nod: done && i % 6 < 3 ? 2 : 0,
          lean: (x - 46) * .002,
        );
        rack(k, n, except: n);
        flask(k, n, brew, ok: done, boil: i > 16 && i < 26);
        if (drop >= 0 && drop < 5) {
          k.stage.disc(x + 1, 44 + drop * 3, 1, 1.6, _Art.emberLight);
        }
        k.stage.put(() => k.stage.dropper(_Art.ember), x: hx, y: hy + 6);
        k
          ..arm(Side.left, 34, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hx + 1, hy - 5, bend: 7);
        k.stage.twinkle(x + 6, 50, (i - 27) / 9);
      });
    }
    r
      ..act(20, (k, t, i) {
        const x = 70;
        final (hx, hy) = route(i, [
          (0, 60, 56),
          (7, x + 1, 34),
          (19, x + 1, 34),
        ]);
        me(
          k,
          look: (2, i < 12 ? 1 : 2),
          mouth: i > 13 ? DuoMouth.small : DuoMouth.line,
          lean: .05,
        );
        rack(k, 2);
        // Escorregam três gotas de uma vez.
        for (var n = 0; n < 3; n++) {
          final drop = i - 10 - n * 2;
          if (drop >= 0 && drop < 5) {
            k.stage.disc(x + 1, 42 + drop * 3.4, 1.2, 1.8, _Art.emberLight);
          }
        }
        k.stage.put(() => k.stage.dropper(_Art.ember), x: hx, y: hy + 6);
        k
          ..arm(Side.left, 34, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hx + 1, hy - 5, bend: 7);
      })
      ..act(24, (k, t, i) {
        // Ferve, treme, fica vermelho…
        final hot = ease(t);
        final shake = (i % 2 == 0 ? 1 : -1) * hot;
        me(
          k,
          eyes: DuoEyes.wide,
          mouth: i < 12 ? DuoMouth.small : DuoMouth.wavy,
          look: (2, 1),
          lean: -hot * .1,
          y: -7,
        );
        rack(k, 2, except: 2);
        k.stage.disc(70, 60, 16, 16, _Art.red, alpha: hot * .25);
        k.on(
          () => k.stage.flask(
            duoMix(_Art.blue, _Art.red, hot),
            .62 + hot * .3,
            k.frame * 2,
            boil: true,
          ),
          70 + shake,
          turn: shake * .06,
        );
        k.stage.steam(70, 50, i * 2, alpha: hot, rise: 18);
        k
          ..arm(Side.left, 24, 58, paw: DuoPaw.open)
          ..arm(Side.right, 54 - hot * 4, 58, paw: DuoPaw.open);
      })
      ..act(12, (k, t, i) {
        // Bum.
        final s = k.stage;
        me(
          k,
          eyes: DuoEyes.tight,
          mouth: DuoMouth.big,
          soot: i > 3 ? 1 : 0,
          lean: -.1,
          y: -7 + (i < 4 ? 2 : 0),
        );
        rack(k, 2, except: 2);
        if (i < 3) {
          s.disc(
            64,
            54,
            26 + i * 8,
            26 + i * 8,
            i == 0 ? _Art.goldLight : _Art.emberLight,
            alpha: .55 - i * .15,
          );
        }
        // A nuvem: bolas de tamanhos e distâncias soltas, claras em cima.
        s.put(
          () {
            for (var n = 0; n < 13; n++) {
              final a = n * 2.4;
              final d = (3 + i * 2.4) * (.35 + duoNoise(n, 11) * .9);
              final round = 6 + duoNoise(n, 12) * 6 - i * .3;
              s.disc(
                cos(a) * d,
                sin(a) * d * .8,
                round,
                round * .9,
                duoMix(_Art.soot, _Art.smokeDark, .5 - sin(a) * .5),
              );
            }
          },
          x: 66,
          y: 54 - i,
          alpha: 1 - t * .35,
          outline: false,
        );
      })
      ..act(30, (k, t, i) {
        // A fumaça baixa. Só os olhos aparecem.
        me(
          k,
          eyes: i % 14 > 10 ? DuoEyes.shut : DuoEyes.open,
          mouth: i > 18 && i < 24 ? DuoMouth.blow : DuoMouth.line,
          soot: 1,
          look: i < 14 ? (0, 0) : (2, 2),
        );
        rack(k, 2, except: 2);
        k.on(() => k.stage.flask(_Art.soot, .25, 0), 70);
        for (var n = 0; n < 6; n++) {
          k.stage.puff(
            20 + n * 11,
            52 - n % 3 * 8,
            .3 + t * .8,
            size: 11,
            color: _Art.smokeDark,
          );
        }
        if (i > 18) {
          final (mx, my) = k.mouth;
          k.stage.puff(
            mx + 5,
            my + 1,
            (i - 18) / 11,
            size: 4,
            color: _Art.smokeDark,
          );
        }
        k
          ..arm(Side.left, 30, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 56, 71, paw: DuoPaw.flat);
      })
      ..act(24, (k, t, i) {
        // Limpa o rosto com a manga.
        final clean = keys(i, [(4, 1), (19, 0)]);
        final (mx, my) = (k..me(y: -7)).mouth;
        k.stage.clear();
        me(
          k,
          eyes: i < 19 ? DuoEyes.shut : DuoEyes.open,
          mouth: DuoMouth.line,
          soot: clean,
          tilt: sin(i * .6) * .04,
        );
        rack(k, 2, except: 2);
        k.on(() => k.stage.flask(_Art.blue, .25 + t * .37, 0), 70);
        final wipe = sin(i * .6) * 9;
        k
          ..arm(Side.left, 30, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            i < 20 ? mx + 2 + wipe : mix(mx, 56, (i - 20) / 3),
            i < 20 ? my - 6 + cos(i * .6) * 4 : mix(my, 71, (i - 20) / 3),
            bend: 8,
          );
      })
      ..act(36, (k, t, i) {
        // De novo, agora uma gota só.
        const x = 70;
        final (hx, hy) = route(i, [
          (0, 56, 71),
          (8, x + 1, 34),
          (18, x + 1, 34),
          (25, 58, 62),
        ]);
        final drop = i - 11;
        final done = i > 27;
        me(
          k,
          look: (2, i < 12 ? 1 : 2),
          eyes: done
              ? DuoEyes.happy
              : i > 14
              ? DuoEyes.tight
              : DuoEyes.open,
          mouth: done
              ? DuoMouth.grin
              : i > 14
              ? DuoMouth.wavy
              : DuoMouth.line,
          lean: i > 14 && !done ? -.07 : .02,
        );
        rack(k, 2, except: 2);
        flask(
          k,
          2,
          duoMix(_Art.blue, _Art.green, keys(i, [(17, 0), (26, 1)])),
          boil: i > 16 && i < 26,
          ok: done,
        );
        if (drop >= 0 && drop < 5) {
          k.stage.disc(x + 1, 44 + drop * 3, 1, 1.6, _Art.emberLight);
        }
        k.stage.put(() => k.stage.dropper(_Art.ember), x: hx, y: hy + 6);
        k
          ..arm(Side.left, 34, 70, paw: DuoPaw.flat)
          ..arm(Side.right, hx + 1, hy - 5, bend: 7);
      })
      ..act(26, (k, t, i) {
        me(
          k,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          blush: .8,
          y: -7 - (i % 8 < 4 ? 2 : 0),
        );
        rack(k, 3);
        k
          ..arm(Side.left, 28, 50, paw: DuoPaw.open)
          ..arm(Side.right, 64, 50, paw: DuoPaw.open);
        for (var n = 0; n < 3; n++) {
          k.stage.twinkle(spots[n] + 4, 48, (t * 3 + n * .3) % 1);
        }
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(
            y: -7 * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up);
        rack(k, 3);
      });
  },
);
