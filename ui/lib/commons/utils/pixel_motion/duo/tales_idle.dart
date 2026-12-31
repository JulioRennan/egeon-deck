import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Sem tarefa: ninguém pediu nada, e ele arruma o que fazer.
final idleTales = [_nap, _bubbles, _cat];

final _nap = DuoTale(
  'cochilo',
  'Cochilo',
  'Luta contra o sono, desiste, põe a touca e dorme no travesseiro.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 0),
      num y = 0,
      num nod = 0,
      double tilt = 0,
      double lean = 0,
      double tall = 1,
      double blush = 0,
      double cap = 0,
    }) {
      k.me(
        y: y,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        tilt: tilt,
        lean: lean,
        tall: tall,
        blush: blush,
      );
      if (cap > 0) {
        final (_, ey, _, _) = k.face.rig.eyes.first;
        final (cx, cy) = k.spot(
          k.face.rig.middle,
          max(k.face.crown + 4, ey - 11),
        );
        k.stage.put(
          () => k.stage.nightcap(k.frame),
          x: cx,
          y: mix(cy - 26, cy, cap),
          turn: tilt * .9,
        );
      }
    }

    void sleepSign(DuoScene k, int i, num x, num y) {
      for (var n = 0; n < 3; n++) {
        final up = (i * .55 + n * 9) % 27;
        k.stage.float(
          DuoSign.sleep,
          _Art.white,
          x + up * .5 + sin(up * .4) * 1.5,
          y - up,
          cell: up > 14 ? 2 : 1,
          alpha: up < 3 ? up / 3 : 1 - up / 27,
        );
      }
    }

    /// A bolha que cresce e murcha no focinho.
    void snore(DuoScene k, int i, num x, num y) {
      final breath = (sin(i * .2 - pi / 2) + 1) / 2;
      k.stage.put(
        () => k.stage.bubble(1.5 + breath * 6.5),
        x: x + 6 + breath * 6,
        y: y + 1 - breath * 2,
        outline: false,
      );
    }

    r
      ..open()
      ..act(26, (k, t, i) {
        // O bocejo.
        final wide = keys(i, [(3, 0), (9, 1), (18, 1), (24, 0)]);
        me(
          k,
          eyes: wide > .3 ? DuoEyes.tight : DuoEyes.half,
          mouth: wide > .5
              ? DuoMouth.big
              : wide > .1
              ? DuoMouth.open
              : DuoMouth.line,
          nod: -wide * 3,
        );
        k.counter();
        final (mx, my) = k.mouth;
        k
          ..arm(Side.left, 28, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            mix(62, mx + 10, wide),
            mix(71, my + 5, wide),
            paw: wide > .5 ? DuoPaw.open : DuoPaw.flat,
            bend: 7,
          );
      })
      ..act(46, (k, t, i) {
        // Cai de sono, acorda com o susto. Três vezes.
        final part = i % 16;
        final deep = 4 + (i ~/ 16) * 3;
        final droop = part < 12 ? ease(part / 11) * deep : 0.0;
        final up = part >= 12;
        me(
          k,
          nod: droop,
          y: part == 12 || part == 13 ? -3 : 0,
          eyes: up
              ? DuoEyes.wide
              : part < 4
              ? DuoEyes.half
              : DuoEyes.low,
          mouth: up ? DuoMouth.small : DuoMouth.line,
          look: up ? (part < 14 ? -2 : 2, 0) : (0, 1),
          tilt: droop * .01,
        );
        k
          ..counter()
          ..arm(Side.left, 28, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 62, 71, paw: DuoPaw.flat);
        if (up) {
          final (cx, cy) = k.crown;
          k.stage.float(
            DuoSign.alert,
            _Art.goldLight,
            cx + 24,
            max(12, cy + 6),
            cell: 1,
          );
        }
      })
      ..act(24, (k, t, i) {
        // Desiste: touca e travesseiro.
        final cap = keys(i, [(2, 0), (10, 1)]);
        final bed = keys(i, [(11, 0), (18, 1)]);
        me(k, eyes: DuoEyes.half, mouth: DuoMouth.line, cap: max(cap, .01));
        k
          ..counter()
          ..on(k.stage.pillow, 46, up: -24 * (1 - bed) - 1);
        k.stage.rect(0, 77, 92, 15, _Art.wood);
        k.counter();
        if (bed > 0) {
          k.on(k.stage.pillow, 46, up: mix(-6, 0, bed), scale: mix(.4, 1, bed));
        }
        final (cx, cy) = k.crown;
        final high = 1 - ease((i - 9) / 5);
        k
          ..arm(
            Side.left,
            mix(24, cx - 14, high),
            mix(69, cy + 6, high),
            bend: 8,
          )
          ..arm(
            Side.right,
            mix(68, cx + 14, high),
            mix(69, cy + 6, high),
            bend: 8,
          );
      })
      ..act(12, (k, t, i) {
        final down = ease(t);
        me(
          k,
          y: down * 15,
          nod: down * 4,
          tilt: down * .06,
          eyes: i < 6 ? DuoEyes.half : DuoEyes.low,
          mouth: DuoMouth.rest,
          cap: 1,
        );
        k
          ..counter()
          ..on(k.stage.pillow, 46)
          ..arm(Side.left, 20, 68, paw: DuoPaw.flat)
          ..arm(Side.right, 72, 68, paw: DuoPaw.flat);
      })
      ..act(74, (k, t, i) {
        // Dorme de verdade.
        final breath = sin(i * .2 - pi / 2) * .8;
        me(
          k,
          y: 15 - breath,
          nod: 4,
          tilt: .06,
          eyes: DuoEyes.low,
          mouth: DuoMouth.rest,
          blush: .5,
          cap: 1,
        );
        final (mx, my) = k.mouth;
        k
          ..counter()
          ..on(k.stage.pillow, 46)
          ..arm(Side.left, 20, 68, paw: DuoPaw.flat)
          ..arm(Side.right, 72, 68, paw: DuoPaw.flat);
        snore(k, i, mx, my - 3);
        sleepSign(k, i, 66, 34);
      })
      ..act(16, (k, t, i) {
        // A bolha estoura.
        final jump = keys(i, [(0, 0), (3, 1), (15, .8)]);
        me(
          k,
          y: 15 - jump * 15,
          nod: 4 - jump * 4,
          eyes: DuoEyes.wide,
          mouth: i < 5 ? DuoMouth.open : DuoMouth.small,
          look: i < 7 ? (0, 0) : (i < 11 ? -2 : 2, 0),
          cap: 1,
        );
        k
          ..counter()
          ..on(k.stage.pillow, 46);
        if (i < 5) k.stage.knock(56, 56, i, r: 4, color: _Art.glass);
        k
          ..arm(Side.left, 24, 62, paw: DuoPaw.open)
          ..arm(Side.right, 68, 62, paw: DuoPaw.open);
      })
      ..act(40, (k, t, i) {
        // Não era nada.
        final down = ease((i - 3) / 9);
        me(
          k,
          y: 3 + down * 12,
          nod: down * 4,
          tilt: -down * .07,
          eyes: i < 6 ? DuoEyes.half : DuoEyes.low,
          mouth: DuoMouth.rest,
          blush: .5,
          cap: 1,
        );
        k
          ..counter()
          ..on(k.stage.pillow, 46)
          ..arm(Side.left, 20, 68, paw: DuoPaw.flat)
          ..arm(Side.right, 72, 68, paw: DuoPaw.flat);
        if (i > 12) sleepSign(k, i - 12, 24, 36);
      })
      ..act(24, (k, t, i) {
        // Espreguiça e tira a touca.
        final up = ease(i / 6);
        final cap = 1 - keys(i, [(13, 0), (20, 1)]);
        final reach = keys(i, [(4, 0), (9, 1), (14, 1), (22, 0)]);
        me(
          k,
          y: 15 * (1 - up) - reach * 3,
          nod: 4 * (1 - up) - reach * 2,
          eyes: i < 15 ? DuoEyes.tight : DuoEyes.happy,
          mouth: i > 4 && i < 14 ? DuoMouth.big : DuoMouth.grin,
          cap: cap > .02 ? cap : 0,
        );
        k
          ..counter()
          ..on(k.stage.pillow, 46, up: -20 * ease((i - 14) / 8));
        k.counter();
        if (i < 15) k.on(k.stage.pillow, 46);
        k
          ..arm(
            Side.left,
            26 - reach * 10,
            68 - reach * 42,
            paw: DuoPaw.open,
            bend: 8,
          )
          ..arm(
            Side.right,
            66 + reach * 10,
            68 - reach * 42,
            paw: DuoPaw.open,
            bend: 8,
          );
      })
      ..close();
  },
);

final _bubbles = DuoTale(
  'bolhas',
  'Bolhas de sabão',
  'Sopra umas pequenas, capricha numa enorme e ela estoura no nariz.',
  (r) {
    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (1, 0),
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

    void pot(DuoScene k) => k
      ..shade(76, 6)
      ..on(k.stage.soapPot, 76);

    void wand(DuoScene k, num x, num y) =>
        k.stage.put(k.stage.wand, x: x, y: y);

    void bubble(DuoScene k, num x, num y, num r, [int seed = 0]) => k.stage.put(
      () => k.stage.bubble(r, beat: k.frame + seed * 20),
      x: x,
      y: y,
      outline: false,
    );

    /// As pequenas, que sobem cada uma no seu ritmo.
    void flock(DuoScene k, int i, num x, num y, {int count = 6, int gap = 4}) {
      for (var n = 0; n < count; n++) {
        final age = i - n * gap;
        if (age < 0) continue;
        final r = 2.4 + duoNoise(n, 3) * 3;
        final px =
            x +
            6 +
            age * (.5 + duoNoise(n, 4) * .5) * (n.isEven ? 1 : .2) +
            sin(age * .22 + n) * 3;
        final py = y - age * (.8 + duoNoise(n, 5) * .5);
        if (py < 3 + n % 3 * 5) {
          if (py > -4 + n % 3 * 5) {
            k.stage.twinkle(px, 4 + n % 3 * 5, .5, color: _Art.glass);
          }
          continue;
        }
        bubble(k, px, py, min(r, 1 + age * .5), n);
      }
    }

    void dipping(DuoReel r, {DuoEyes eyes = DuoEyes.open}) =>
        r.act(12, (k, t, i) {
          final (hx, hy) = route(i, [
            (0, 60, 62),
            (4, 76, 42),
            (7, 76, 52),
            (11, 56, 52),
          ]);
          me(k, look: (2, i < 8 ? 2 : 0), eyes: eyes);
          wand(k, hx, hy - 8);
          pot(k);
          k
            ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
            ..arm(Side.right, hx, hy + 4, bend: 7);
        });

    r.open(pot);
    dipping(r);
    r.act(46, (k, t, i) {
      // Umas pequenas.
      late double mx, my;
      me(
        k,
        eyes: i < 24 ? DuoEyes.shut : DuoEyes.open,
        mouth: i < 24 ? DuoMouth.blow : DuoMouth.grin,
        look: (2, -1),
        blush: i < 24 ? .6 : 0,
        lean: i < 24 ? .03 : 0,
      );
      (mx, my) = k.mouth;
      wand(k, mx + 12, my);
      flock(k, i, mx + 12, my);
      pot(k);
      k
        ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
        ..arm(Side.right, mx + 13, my + 13, bend: 6);
    });
    dipping(r, eyes: DuoEyes.happy);
    const big = 17.0;
    r
      ..act(48, (k, t, i) {
        // Agora uma enorme, com muito cuidado.
        final grow = keys(i, [
          (3, 2),
          (14, 7),
          (18, 7),
          (30, 12),
          (34, 12),
          (47, big),
        ]);
        final strain = i > 30;
        me(
          k,
          eyes: strain ? DuoEyes.tight : DuoEyes.open,
          mouth: DuoMouth.blow,
          look: (2, 0),
          blush: .4 + t * .6,
          lean: .02,
          nod: strain ? i % 3 - 1 : 0,
        );
        final (mx, my) = k.mouth;
        wand(k, mx + 11, my);
        pot(k);
        bubble(
          k,
          mx + 14 + grow,
          my - 2 + (strain ? sin(i * 1.4) * .7 : 0),
          grow,
        );
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(Side.right, mx + 12, my + 13, bend: 6);
      })
      ..act(44, (k, t, i) {
        // Solta: ela passeia e vem devagar para o nariz dele.
        me(
          k,
          eyes: i < 30 ? DuoEyes.star : DuoEyes.wide,
          mouth: i < 30 ? DuoMouth.big : DuoMouth.small,
          look: (i < 26 ? 2 : 1, i < 10 ? 0 : -1),
        );
        final (mx, my) = k.mouth;
        pot(k);
        final (bx, by) = route(i, [
          (0, mx + 14 + big, my - 2),
          (18, 66, 22),
          (43, mx + 6, my - 16),
        ]);
        bubble(k, bx + sin(i * .25) * 2, by + cos(i * .3) * 1.5, big);
        k
          ..arm(Side.left, 22, 66, paw: DuoPaw.open)
          ..arm(Side.right, 60, 66, paw: DuoPaw.open);
      })
      ..act(18, (k, t, i) {
        // Pof.
        me(
          k,
          eyes: i < 10 ? DuoEyes.tight : DuoEyes.half,
          mouth: i < 10 ? DuoMouth.wavy : DuoMouth.line,
          y: i < 3 ? 2 : 0,
        );
        final (mx, my) = k.mouth;
        pot(k);
        for (var n = 0; n < 14; n++) {
          final a = n * pi / 7;
          final d = big + i * 1.4;
          k.stage.disc(
            mx + 6 + cos(a) * d,
            my - 14 + sin(a) * d + i * i * .12,
            1.2,
            1.2,
            _Art.glass,
            alpha: max(0, 1 - i / 12),
          );
        }
        // Sobra espuma no focinho.
        for (final (dx, dy, s) in const [
          (-3, -5, 2.2),
          (0, -6, 2.8),
          (3, -5, 2.0),
        ]) {
          k.stage.disc(mx + dx, my + dy, s, s, _Art.white);
        }
        k
          ..arm(Side.left, 22, 68, paw: DuoPaw.flat)
          ..arm(Side.right, 60, 68, paw: DuoPaw.flat);
      })
      ..act(54, (k, t, i) {
        // Ri e enche o ar de bolinhas.
        me(
          k,
          eyes: DuoEyes.happy,
          mouth: i % 14 < 8 ? DuoMouth.big : DuoMouth.blow,
          blush: .8,
          y: i % 8 < 4 ? -2 : 0,
        );
        final (mx, my) = k.mouth;
        final wave = sin(i * .3) * 8;
        for (var n = 0; n < 12; n++) {
          final age = i - n * 3.4;
          if (age < 0) continue;
          final x =
              mx + 18 + sin((n * 3.4) * .3) * 8 + (n % 4 - 1.5) * age * .5;
          final y = my - 4 - age * 1.1;
          if (y > 2) bubble(k, x, y, 2 + duoNoise(n, 9) * 3.6, n);
        }
        wand(k, mx + 16 + wave, my - 2);
        pot(k);
        k
          ..arm(Side.left, 22, 60, paw: DuoPaw.open)
          ..arm(Side.right, mx + 17 + wave, my + 11, bend: 6);
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(
            x: -10 * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up);
        pot(k);
      });
  },
);

final _cat = DuoTale(
  'gato',
  'Gato no balcão',
  'Um gato sobe no balcão, ganha carinho e derruba a caneca olhando para ele.',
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

    void mug(DuoScene k, [num x = 69, double turn = 0, num up = 0]) =>
        k.on(k.stage.mug, x, turn: turn, up: up);

    void cat(
      DuoScene k,
      num x,
      int pose, {
      num up = 0,
      num paw = 0,
      bool shut = false,
      int look = 0,
      bool right = false,
    }) => k.on(
      () => k.stage.cat(pose, k.frame, paw: paw, shut: shut, look: look),
      x,
      up: up,
      scaleX: right ? -1 : 1,
    );

    r
      ..open(mug)
      ..act(20, (k, t, i) {
        // Orelhas primeiro, depois o pulo.
        final peek = i < 11;
        final up = peek
            ? keys(i, [(2, -30), (7, -14)])
            : keys(i, [(11, -14), (15, 9), (19, 0)]);
        me(
          k,
          look: (-2, 2),
          eyes: i > 11 ? DuoEyes.wide : DuoEyes.open,
          mouth: i > 11 ? DuoMouth.small : DuoMouth.rest,
        );
        if (up < 0) {
          k.stage.put(
            () => k.stage.cat(0, k.frame),
            x: 20,
            y: 74 - up,
            keep: (_, y) => y < 72,
          );
        } else {
          cat(k, 20, 0, up: up, look: 1);
        }
        k
          ..arm(Side.left, 34, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 60, 70, paw: DuoPaw.flat);
        mug(k);
      })
      ..act(22, (k, t, i) {
        // Atravessa o balcão como se fosse dele.
        final x = keys(i, [(0, 20), (18, 46)]);
        me(
          k,
          look: ((x - 46) / 10, 2),
          mouth: DuoMouth.rest,
          eyes: DuoEyes.open,
        );
        cat(
          k,
          x,
          i < 19 ? (i % 4 < 2 ? 1 : 2) : 0,
          right: i < 19,
          up: i % 4 < 2 && i < 19 ? 1 : 0,
        );
        k
          ..arm(Side.left, 20, 66, paw: DuoPaw.open)
          ..arm(Side.right, 70, 56, paw: DuoPaw.open);
        mug(k);
      })
      ..act(46, (k, t, i) {
        // Carinho.
        final rub = sin(i * .5) * 4;
        me(
          k,
          eyes: i > 6 ? DuoEyes.happy : DuoEyes.open,
          mouth: i > 6 ? DuoMouth.grin : DuoMouth.rest,
          blush: i > 6 ? .7 : 0,
          tilt: sin(i * .16) * .05,
        );
        cat(k, 46, 0, shut: i > 6);
        k
          ..arm(
            Side.left,
            mix(20, 42 + rub, ease(i / 6)),
            mix(66, 55, ease(i / 6)),
            paw: DuoPaw.flat,
            bend: 6,
          )
          ..arm(Side.right, 66, 70, paw: DuoPaw.flat);
        mug(k);
        for (var n = 0; n < 3; n++) {
          final up = (i * .6 + n * 8) % 24;
          if (i > 9) {
            k.stage.float(
              DuoSign.heart,
              _Art.redLight,
              const [18, 26, 74][n] + sin(up * .4) * 2,
              50 - up,
              alpha: 1 - up / 24,
            );
          }
        }
      })
      ..act(30, (k, t, i) {
        // O gato repara na caneca. Olha para ela, olha para ele.
        final paw = keys(i, [(10, 0), (15, 8), (29, 11)]);
        me(
          k,
          eyes: i < 14 ? DuoEyes.open : DuoEyes.wide,
          mouth: i < 14 ? DuoMouth.rest : DuoMouth.small,
          look: (i < 14 ? 0 : 2, 2),
        );
        cat(k, 50, 0, paw: paw, look: i % 16 < 9 ? 1 : 0);
        k
          ..arm(Side.left, 24, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            64,
            i > 15 ? 48 : 60,
            paw: i > 15 ? DuoPaw.open : DuoPaw.flat,
            bend: 8,
          );
        mug(k, 69 + max(0, paw - 8) * .4);
      })
      ..act(28, (k, t, i) {
        // "Não." O gato empurra mais um pouco.
        final wag = i % 6 < 3 ? 2 : -2;
        final push = 70 + (i ~/ 9) * 1.4;
        me(
          k,
          eyes: DuoEyes.half,
          mouth: DuoMouth.line,
          turn: wag * .5,
          look: (0, 2),
        );
        cat(k, 50 + (i ~/ 9) * 2, 0, paw: i % 9 < 5 ? 11 : 8, look: 0);
        k
          ..arm(Side.left, 24, 70, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            62 + wag,
            42,
            paw: DuoPaw.point,
            turn: wag * .08,
            bend: 8,
          );
        mug(k, push, i > 18 ? .12 : 0);
      })
      ..act(14, (k, t, i) {
        // Foi.
        final fall = i * i * .34;
        me(k, eyes: DuoEyes.wide, mouth: DuoMouth.big, look: (2, 2), lean: .06);
        cat(k, 54, 0, paw: i < 5 ? 14 : 0);
        k.stage.put(
          k.stage.mug,
          x: 72 - i * .8,
          y: 74 + fall,
          turn: .2 + i * .24,
        );
        k
          ..arm(Side.left, 24, 62, paw: DuoPaw.open)
          ..arm(
            Side.right,
            mix(62, 76, ease(i / 5)),
            mix(42, 62, ease(i / 5)),
            paw: DuoPaw.open,
            bend: 6,
          );
        if (i > 8) {
          for (var n = 0; n < 6; n++) {
            final a = -pi / 2 + (n - 2.5) * .4;
            final d = (i - 8) * 3.2;
            k.stage.put(
              () => k.stage.shard(n),
              x: 62 + cos(a) * d,
              y: 90 + sin(a) * d + (i - 8) * (i - 8) * .5,
              turn: d * .3,
            );
          }
          k.stage.knock(62, 88, i - 9, r: 6);
        }
      })
      ..act(30, (k, t, i) {
        // Os dois se olham.
        me(
          k,
          eyes: i % 15 > 12 ? DuoEyes.shut : DuoEyes.half,
          mouth: DuoMouth.line,
          look: (i < 10 ? 2 : 0, 2),
          nod: i > 10 ? 2 : 0,
        );
        cat(k, 50, 0, shut: i > 16 && i < 25);
        k
          ..arm(Side.left, 24, 70, paw: DuoPaw.flat)
          ..arm(Side.right, 70, 70, paw: DuoPaw.flat);
        if (i > 12) {
          final (mx, my) = k.mouth;
          k.stage.puff(mx + 8, my + 1, (i - 12) / 14, size: 4);
        }
      })
      ..act(44, (k, t, i) {
        // E ganha carinho de novo.
        final rub = sin(i * .4) * 6;
        me(
          k,
          eyes: i > 9 ? DuoEyes.happy : DuoEyes.half,
          mouth: i > 9 ? DuoMouth.rest : DuoMouth.line,
          tilt: -.05,
          blush: i > 9 ? .6 : 0,
        );
        cat(k, 48, 3, shut: true);
        k
          ..arm(
            Side.right,
            mix(70, 54 + rub, ease(i / 7)),
            mix(70, 64, ease(i / 7)),
            paw: DuoPaw.flat,
            bend: 6,
          )
          ..arm(Side.left, 22, 70, paw: DuoPaw.flat);
        for (var n = 0; n < 2; n++) {
          final up = (i * .5 + n * 11) % 22;
          if (i > 10) {
            k.stage.float(
              n == 0 ? DuoSign.heart : DuoSign.sleep,
              n == 0 ? _Art.redLight : _Art.white,
              20 + n * 54,
              52 - up,
              alpha: 1 - up / 22,
            );
          }
        }
      })
      ..act(16, (k, t, i) {
        // Pula fora quando quer.
        final x = keys(i, [(0, 46), (6, 34), (15, -22)]);
        final up = i < 6 ? 0 : sin((i - 6) / 9 * pi) * 20;
        me(
          k,
          look: ((x - 46) / 12, 1),
          eyes: i > 9 ? DuoEyes.happy : DuoEyes.open,
        );
        cat(k, x, i % 4 < 2 ? 1 : 2, up: up);
        k
          ..arm(
            Side.right,
            i > 7 ? 70 : 66,
            i > 7 ? 46 + (i % 4 < 2 ? 2 : 0) : 70,
            paw: i > 7 ? DuoPaw.open : DuoPaw.flat,
            bend: 7,
          )
          ..arm(Side.left, 24, 70, paw: DuoPaw.flat);
      })
      ..close();
  },
);
