import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Montando a lista: o pedido vira passos, na ordem certa.
final planningTales = [_board, _map, _tower];

final _board = DuoTale(
  'mural',
  'Mural de missões',
  'Prega os passos no mural, liga com barbante e troca dois que estavam fora de ordem.',
  (r) {
    const spots = [(54, 30), (74, 28), (56, 47), (75, 46)];
    const colors = [_Art.goldLight, _Art.blueLight, _Art.pink, _Art.greenLight];

    void wall(DuoScene k, {double drop = 0}) {
      for (final x in const [50, 79]) {
        k.stage.line(x, -2, x, 22 - drop, _Art.paperDeep);
      }
      k.stage.put(k.stage.board, x: 65, y: 38 - drop);
    }

    /// Os papéis já pregados; [swap] leva o segundo e o terceiro um para o
    /// lugar do outro.
    void notes(
      DuoScene k,
      int count, {
      double drop = 0,
      double swap = 0,
      int done = 0,
      bool pins = true,
    }) {
      for (var n = 0; n < count; n++) {
        var (x, y) = (spots[n].$1.toDouble(), spots[n].$2.toDouble());
        if (n == 1 || n == 2) {
          final (tx, ty) = spots[3 - n];
          x = mix(x, tx, swap);
          y = mix(y, ty, swap) + (n == 1 ? 1 : -1) * sin(swap * pi) * 6;
        }
        y -= drop;
        k.stage.put(
          () => k.stage.stickyNote(colors[n], done: n < done),
          x: x,
          y: y,
        );
        if (pins) k.stage.pin(x, y - 4, _Art.red);
      }
    }

    /// O barbante de um papel ao outro; [far] de 0 a 3.
    (double, double) string(DuoScene k, double far, [double drop = 0]) {
      var end = (spots[0].$1.toDouble(), spots[0].$2 - 4.0);
      for (var n = 0; n < 3 && far > n; n++) {
        final (x0, y0) = spots[n];
        final (x1, y1) = spots[n + 1];
        final part = min(1.0, far - n);
        var last = (x0.toDouble(), y0 - 4.0);
        for (var j = 1; j <= 10 * part; j++) {
          final u = j / 10;
          final at = (mix(x0, x1, u), mix(y0, y1, u) - 4 + sin(u * pi) * 2);
          k.stage.line(last.$1, last.$2 - drop, at.$1, at.$2 - drop, _Art.red);
          last = at;
        }
        end = last;
      }
      return end;
    }

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (2, 0),
      double tilt = 0,
      num nod = 0,
      num y = 0,
      double lean = .03,
    }) => k
      ..me(
        x: -17,
        y: y,
        lean: lean,
        tilt: tilt,
        nod: nod,
        eyes: eyes,
        mouth: mouth,
        look: look,
      )
      ..counter();

    void pad(DuoScene k, int left) {
      for (var n = 0; n < left; n++) {
        k.on(() => k.stage.rect(-5, -2, 10, 2, colors[3 - n]), 48, up: n * 2);
      }
    }

    r
      ..act(10, (k, t, i) {
        k
          ..me(x: -17 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        pad(k, 4);
      })
      ..act(14, (k, t, i) {
        final drop = keys(i, [(0, 62), (8, -3), (11, 1), (13, 0)]);
        k.me(
          x: -17,
          lean: .03,
          look: (2, i < 8 ? -2 : 0),
          eyes: i > 5 && i < 10 ? DuoEyes.wide : DuoEyes.open,
        );
        wall(k, drop: drop);
        k.counter();
        pad(k, 4);
        k.arm(Side.left, 22, 71, paw: DuoPaw.flat);
        k.arm(Side.right, 40, 71, paw: DuoPaw.flat);
      });
    for (var n = 0; n < 4; n++) {
      final wait = n == 2 ? 14 : 0;
      r.act(19 + wait, (k, t, i) {
        final (x, y) = spots[n];
        final go = i - wait;
        final hold = go < 12;
        final (hx, hy) = route(i, [
          (0, 40, 70),
          (4, 47, 67),
          if (wait > 0) (8, 42, 58),
          if (wait > 0) (wait + 3, 42, 58), //
          (wait + 11, x - 1, y + 5),
          (wait + 13, x - 1, y + 7),
          (wait + 14, x, y - 2),
          (wait + 15, x - 1, y + 3),
          (wait + 18, 40, 70),
        ]);
        final writing = wait > 0 && i > 8 && i < wait + 2;
        me(
          k,
          look: writing ? (1, 2) : ((hx - 40) / 14, (hy - 45) / 14),
          eyes: writing ? DuoEyes.half : DuoEyes.open,
          mouth: writing ? DuoMouth.small : DuoMouth.rest,
        );
        wall(k);
        notes(k, n);
        pad(k, i < 4 ? 4 - n : 3 - n);
        if (hold && i >= 4) {
          k.stage.put(
            () => k.stage.stickyNote(colors[n]),
            x: hx + 1,
            y: hy - 5,
          );
        } else if (!hold) {
          k.stage.put(() => k.stage.stickyNote(colors[n]), x: x, y: y);
          if (go > 13) k.stage.pin(x, y - 4, _Art.red);
          if (go > 13 && go < 17) k.stage.knock(x, y - 4, go - 14, r: 2);
        }
        if (writing) {
          k.stage.put(k.stage.quill, x: 41 + i % 4, y: 53 + i % 2);
        }
        k
          ..arm(
            Side.left,
            writing ? 40 + i % 4 : 22,
            writing ? 56 : 71,
            paw: writing ? DuoPaw.fist : DuoPaw.flat,
          )
          ..arm(Side.right, hx, hy, bend: 6);
      });
    }
    r
      ..act(40, (k, t, i) {
        // O barbante vai de papel em papel.
        final far = keys(i, [
          (5, 0),
          (14, 1),
          (17, 1),
          (25, 2),
          (28, 2),
          (37, 3),
        ]);
        me(
          k,
          look: (
            2,
            far < 1
                ? -1
                : far < 2
                ? 0
                : 1,
          ),
          mouth: DuoMouth.line,
        );
        wall(k);
        notes(k, 4);
        final (x, y) = string(k, far);
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            mix(40, x, ease(i / 5)),
            mix(70, y + 3, ease(i / 5)),
            bend: 6,
          );
        k.stage.put(
          () => k.stage
            ..disc(0, 0, 3, 3, _Art.red)
            ..line(-2, -1, 2, 1, _Art.redLight),
          x: 28,
          y: 68,
        );
      })
      ..act(26, (k, t, i) {
        // Põe a pata no queixo. Tem algo errado.
        final see = i > 17;
        final (mx, my) = (k..me(x: -17, lean: .03)).mouth;
        k.stage.clear();
        me(
          k,
          tilt: see ? 0 : keys(i, [(3, 0), (8, .1)]),
          eyes: see
              ? DuoEyes.wide
              : i > 7
              ? DuoEyes.half
              : DuoEyes.open,
          mouth: see ? DuoMouth.open : DuoMouth.line,
          y: i == 18 || i == 19 ? -3 : 0,
          look: (2, sin(i * .5) * 1.4),
        );
        wall(k);
        notes(k, 4);
        string(k, 3);
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            see ? 44 : mx + 6,
            see ? 52 : my + 8,
            paw: see ? DuoPaw.point : DuoPaw.fist,
            turn: see ? .9 : 0,
            bend: 6,
          );
        if (see) k.stage.float(DuoSign.alert, _Art.gold, 12, 26, cell: 2);
      })
      ..act(24, (k, t, i) {
        // Troca o segundo pelo terceiro.
        final swap = keys(i, [(5, 0), (18, 1)]);
        me(k, eyes: DuoEyes.open, mouth: DuoMouth.line, look: (2, 0));
        wall(k);
        notes(k, 4, swap: swap, pins: i < 5 || i > 18);
        if (i > 19) string(k, (i - 19) / 4 * 3);
        final up = sin(swap * pi) * 6;
        final (ax, ay) = (mix(74, 56, swap), mix(28, 47, swap) + up);
        final (bx, by) = (mix(56, 74, swap), mix(47, 28, swap) - up);
        k
          ..arm(Side.right, ax - 2, ay + 5, bend: 6)
          ..arm(Side.left, bx - 4, by + 5, bend: 2);
      })
      ..act(28, (k, t, i) {
        // Agora sim.
        final hop = i > 8 && i % 8 < 4 ? 1 : 0;
        me(
          k,
          y: -hop,
          eyes: i > 6 ? DuoEyes.happy : DuoEyes.open,
          mouth: i > 6 ? DuoMouth.big : DuoMouth.grin,
        );
        wall(k);
        notes(k, 4, swap: 1);
        string(k, 3);
        for (var n = 0; n < 4; n++) {
          final (x, y) = spots[n];
          k.stage.twinkle(x + 5, y - 5, (i - 4 - n * 5) / 9);
        }
        k
          ..arm(Side.left, 16, 56 - hop, paw: DuoPaw.open)
          ..arm(Side.right, 42, 56 - hop, paw: DuoPaw.open);
      })
      ..act(12, (k, t, i) {
        final drop = keys(i, [(0, 0), (2, -2), (11, 64)]);
        k.me(x: -17, lean: .03, look: (1, -1), mouth: DuoMouth.grin);
        wall(k, drop: drop);
        notes(k, 4, swap: 1, drop: drop);
        string(k, 3, drop);
        k
          ..counter()
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(Side.right, 40, 71, paw: DuoPaw.flat);
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(x: -17 * (1 - up), held: up, still: true)
          ..counter(1 - up);
      });
  },
);

final _map = DuoTale(
  'mapa',
  'Mapa com bonequinhos',
  'Abre o mapa e leva cada bonequinho ao seu lugar. Um cai no mar.',
  (r) {
    const colors = [_Art.red, _Art.purple, _Art.gold];
    // Os caminhos de cada um, no desenho do mapa.
    const ways = [
      [(-26, 7), (-17, 3), (-8, 6), (2, 4)],
      [(-26, 7), (-20, 2), (-14, 0), (-9, -3)],
      [(-26, 7), (-8, 9), (10, 8), (24, 7)],
    ];
    const x = 46, y = 71;

    (double, double) along(int way, double t) {
      final path = ways[way];
      final at = (t.clamp(0, 1) * (path.length - 1)).toDouble();
      final n = min(at.floor(), path.length - 2);
      return (
        mix(path[n].$1, path[n + 1].$1, at - n),
        mix(path[n].$2, path[n + 1].$2, at - n),
      );
    }

    void map(DuoScene k, {double open = 1, double lift = 0}) {
      k.stage.put(() => k.stage.parchment(open), x: x, y: y + lift + k.sink);
      if (open < .5) return;
      k.stage.put(
        k.stage.mapInk,
        x: x,
        y: y + lift + k.sink,
        outline: false,
        alpha: (open - .5) * 2,
        keep: (px, _) => (px - x).abs() < 32 * open,
      );
    }

    void trail(DuoScene k, int way, double far, {bool glow = false}) {
      for (var n = 1; n < 20 * far; n++) {
        if (n.isEven) continue;
        final (dx, dy) = along(way, n / 20);
        k.stage.rect(
          x + dx,
          y + dy,
          2,
          1,
          glow && (k.frame + n) % 8 < 4
              ? _Art.white
              : duoMix(colors[way], _Art.ink, .2),
        );
      }
    }

    void pawn(
      DuoScene k,
      int who,
      num dx,
      num dy, {
      num up = 0,
      double turn = 0,
    }) => k.stage.put(
      () => k.stage.pawn(colors[who]),
      x: x + dx,
      y: y + dy - up,
      turn: turn,
    );

    void placed(DuoScene k, int count) {
      for (var n = 0; n < count; n++) {
        trail(k, n, 1);
      }
      // O de trás primeiro.
      for (final n in const [1, 0, 2]) {
        if (n < count) {
          pawn(k, n, ways[n].last.$1, ways[n].last.$2);
        }
      }
    }

    void waiting(DuoScene k, int from) {
      for (var n = 2; n >= from; n--) {
        pawn(k, n, -28 + (n - from) * 5, 8 + (n - from) % 2 * 2);
      }
    }

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (0, 2),
      num nod = 1,
      double lean = 0,
      num dy = 0,
      double tilt = 0,
    }) => k
      ..me(
        y: -5 + dy,
        eyes: eyes,
        mouth: mouth,
        look: look,
        nod: nod,
        lean: lean,
        tilt: tilt,
      )
      ..counter();

    r
      ..act(10, (k, t, i) {
        k
          ..me(y: -5 * ease(t), held: 1 - ease(t), still: true)
          ..counter(ease(t));
        map(k, open: .04);
      })
      ..act(20, (k, t, i) {
        // Desenrola com as duas mãos e alisa.
        final open = keys(i, [(2, .04), (13, 1)]);
        me(k, eyes: i < 13 ? DuoEyes.wide : DuoEyes.open, look: (0, 2));
        map(k, open: open);
        k
          ..arm(Side.left, x - 34 * open, y - 13, bend: 4)
          ..arm(Side.right, x + 34 * open, y - 13, bend: 4);
      });
    for (var n = 0; n < 2; n++) {
      r.act(30, (k, t, i) {
        final walk = keys(i, [(6, 0), (24, 1)]);
        final (dx, dy) = along(n, walk);
        final up = i < 6 || i > 25 ? 0 : 3 + (i % 6 < 3 ? 2 : 0);
        me(
          k,
          look: (dx / 14, 2),
          lean: dx * .0012,
          mouth: i > 24 ? DuoMouth.grin : DuoMouth.rest,
        );
        map(k);
        for (var m = 0; m < n; m++) {
          trail(k, m, 1);
          pawn(k, m, ways[m].last.$1, ways[m].last.$2);
        }
        trail(k, n, walk);
        waiting(k, n + 1);
        pawn(k, n, dx, dy, up: up);
        final (hx, hy) = route(i, [
          (0, 30, 58),
          (5, x - 26, y - 8),
          (6, x - 26, y - 8),
        ]);
        final on = i >= 6 && i < 26;
        final off = ease((i - 26) / 4);
        k
          ..arm(Side.right, 79, 57, paw: DuoPaw.flat)
          ..arm(
            Side.left,
            on
                ? x + dx - 1
                : i < 6
                ? hx
                : mix(x + dx, 22, off),
            on
                ? y + dy - up - 11
                : i < 6
                ? hy
                : mix(y + dy - 11, 60, off),
            bend: 5,
          );
      });
    }
    r
      ..act(26, (k, t, i) {
        // O terceiro vai distraído, direto para a água.
        final walk = keys(i, [(5, 0), (20, 1)]);
        final dx = mix(-26, 17, walk),
            dy = mix(7, -5, walk) + sin(walk * pi) * 3;
        final up = i > 21 ? 0 : 3 + (i % 6 < 3 ? 2 : 0);
        me(
          k,
          eyes: i < 21 ? DuoEyes.happy : DuoEyes.wide,
          mouth: i < 21 ? DuoMouth.blow : DuoMouth.open,
          look: (1, 2),
        );
        map(k);
        placed(k, 2);
        if (i < 23) pawn(k, 2, dx, dy, up: up);
        if (i >= 21) {
          for (var n = 0; n < 3; n++) {
            k.stage.ring(
              x + 17,
              y - 6,
              (i - 20) * 1.5 + n * 2,
              1,
              _Art.white,
              alpha: .7 - n * .2,
            );
          }
        }
        if (i < 18) {
          k.stage.float(
            DuoSign.note,
            _Art.goldLight,
            70 + sin(i * .5) * 3,
            40 - i,
            alpha: 1 - i / 20,
          );
        }
        k
          ..arm(Side.right, 79, 57, paw: DuoPaw.flat)
          ..arm(
            Side.left,
            i < 5 ? 24 : x + dx,
            i < 5 ? 60 : y + dy - up - 11,
            bend: 5,
          );
      })
      ..act(18, (k, t, i) {
        // Glub.
        me(
          k,
          eyes: DuoEyes.wide,
          mouth: DuoMouth.small,
          look: (1, 2),
          dy: i < 3 ? -3 + i : 0,
        );
        map(k);
        placed(k, 2);
        for (var n = 0; n < 4; n++) {
          final up = (i * .8 + n * 3) % 11;
          k.stage.ring(
            x + 14 + n * 2,
            y - 5 - up,
            2,
            1,
            _Art.white,
            alpha: 1 - up / 11,
          );
        }
        k
          ..arm(Side.left, 24, 56, paw: DuoPaw.open)
          ..arm(Side.right, 68, 56, paw: DuoPaw.open);
      })
      ..act(28, (k, t, i) {
        // Pesca com dois dedos e sacode a água.
        final up = keys(i, [(4, 0), (11, 16)]);
        final shake = i > 11 && i < 23 ? (i % 4 < 2 ? 2.5 : -2.5) : 0.0;
        final hx = mix(72, x + 17, ease(i / 4)),
            hy = mix(58, y - 12, ease(i / 4));
        me(
          k,
          eyes: i > 11 ? DuoEyes.half : DuoEyes.open,
          mouth: DuoMouth.line,
          look: (1, i < 11 ? 2 : 0),
        );
        map(k);
        placed(k, 2);
        if (i > 3) {
          pawn(k, 2, 17 + shake, 3, up: up, turn: shake * .1);
          for (var n = 0; n < 5; n++) {
            final fall = (i * 1.5 + n * 4) % 16;
            k.stage.disc(
              x + 13 + n * 2 + shake * n * .5,
              y - up + fall,
              .8,
              1.3,
              _Art.blueLight,
            );
          }
        }
        k
          ..arm(Side.left, 22, 60, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            hx + (i > 3 ? shake : 0),
            hy - (i > 3 ? up - 3 : 0),
            bend: 6,
          );
      })
      ..act(24, (k, t, i) {
        final walk = keys(i, [(0, 0), (10, .15), (20, 1)]);
        final (dx, dy) = along(2, walk);
        final back = 1 - ease(i / 8);
        me(
          k,
          look: (dx / 14, 2),
          eyes: DuoEyes.open,
          mouth: DuoMouth.line,
          lean: dx * .0012,
        );
        map(k);
        placed(k, 2);
        trail(k, 2, walk);
        final px = mix(dx, 17, back), py = mix(dy, -13, back);
        final up = i < 21 ? 3 : 0;
        pawn(k, 2, px, py, up: up);
        k
          ..arm(Side.left, 22, 60, paw: DuoPaw.flat)
          ..arm(Side.right, x + px + 1, y + py - up - 11, bend: 6);
      })
      ..act(26, (k, t, i) {
        // Finca a bandeira: o plano está pronto.
        final fall = keys(i, [(0, 26), (7, 0)]);
        me(
          k,
          eyes: i > 9 ? DuoEyes.happy : DuoEyes.open,
          mouth: i > 9 ? DuoMouth.big : DuoMouth.rest,
          nod: i > 9 && i % 6 < 3 ? 2 : 1,
        );
        map(k);
        for (var n = 0; n < 3; n++) {
          trail(k, n, 1, glow: i > 9);
        }
        placed(k, 3);
        k.stage.put(
          () => k.stage.flag(_Art.green, i),
          x: x + 12,
          y: y + 1 - fall,
        );
        if (i > 6 && i < 11) k.stage.knock(x + 12, y + 1, i - 7, r: 2);
        for (var n = 0; n < 3; n++) {
          final (dx, dy) = ways[n].last;
          k.stage.twinkle(x + dx, y + dy - 14, (i - 10 - n * 4) / 9);
        }
        final off = ease((i - 8) / 5);
        k
          ..arm(Side.left, 22, 60, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            mix(x + 13, 70, off),
            mix(y - 10 - fall, 58, off),
            bend: 6,
          );
      })
      ..act(14, (k, t, i) {
        final open = 1 - keys(i, [(1, 0), (12, .96)]);
        me(k, eyes: DuoEyes.open, mouth: DuoMouth.grin);
        map(k, open: open);
        k
          ..arm(Side.left, x - 34 * open, y - 13, bend: 4)
          ..arm(Side.right, x + 34 * open, y - 13, bend: 4);
      })
      ..close((k) => map(k, open: .04));
  },
);

final _tower = DuoTale(
  'blocos',
  'Torre de blocos',
  'Empilha os passos de qualquer jeito, cai tudo, e aí descobre a ordem.',
  (r) {
    const base = 68;
    // Onde cada bloco espera, do 1 ao 4.
    const rest = [(82, 0), (12, 0), (47, 0), (29, 0)];

    void block(DuoScene k, int number, num x, num up, [double turn = 0]) =>
        k.on(() => k.stage.block(number), x, up: up, turn: turn);

    void me(
      DuoScene k, {
      DuoEyes eyes = DuoEyes.open,
      DuoMouth mouth = DuoMouth.rest,
      (num, num) look = (1, 1),
      double lean = 0,
      double tilt = 0,
      num nod = 0,
      num y = -3,
      bool still = false,
    }) => k
      ..me(
        x: -11,
        y: y,
        lean: lean,
        tilt: tilt,
        nod: nod,
        eyes: eyes,
        mouth: mouth,
        look: look,
        still: still,
      )
      ..counter();

    /// Leva um bloco do lugar dele para a pilha.
    void carry(
      DuoReel r,
      List<int> stack,
      int number,
      int long, {
      double wobble = 0,
      DuoMouth mouth = DuoMouth.rest,
    }) {
      r.act(long, (k, t, i) {
        final (from, _) = rest[number - 1];
        final grab = ease(i / (long * .25)),
            go = ease((i - long * .25) / (long * .6));
        final up = stack.length * 12;
        final x = mix(from, base, go);
        final h = mix(0, up, go) + sin(go * pi) * 12;
        final sway = sin(i * 1.3) * wobble;
        me(
          k,
          look: ((x - 38) / 12, up > 24 ? -1 : 1),
          mouth: mouth,
          eyes: wobble > 1 ? DuoEyes.wide : DuoEyes.open,
        );
        for (var n = 1; n <= 4; n++) {
          if (n != number && !stack.contains(n)) block(k, n, rest[n - 1].$1, 0);
        }
        for (final (level, n) in stack.indexed) {
          block(k, n, base + sway * level * .5, level * 12);
        }
        block(k, number, x + sway * stack.length * .5, h);
        final hy = 67 - h;
        k
          ..arm(Side.left, mix(24, x - 8, grab), mix(70, hy, grab), bend: 5)
          ..arm(Side.right, mix(52, x + 8, grab), mix(70, hy, grab), bend: 5);
        if (i == long - 1 || i == long - 2) {
          k.stage.knock(base, 72 - up, i - long + 2, r: 8);
        }
      });
    }

    r.act(10, (k, t, i) {
      k
        ..me(x: -11 * ease(t), y: -3 * ease(t), held: 1 - ease(t), still: true)
        ..counter(ease(t));
      for (var n = 1; n <= 4; n++) {
        block(k, n, rest[n - 1].$1, 0);
      }
    });
    carry(r, const [], 4, 14);
    carry(r, const [4], 2, 14);
    carry(r, const [4, 2], 1, 14, wobble: 1);
    carry(r, const [4, 2, 1], 3, 16, wobble: 2.4, mouth: DuoMouth.wavy);
    const wrong = [4, 2, 1, 3];
    r
      ..act(18, (k, t, i) {
        // Vai, volta, vai…
        final sway = sin(i * .75) * (1.5 + i * .34);
        me(
          k,
          eyes: DuoEyes.wide,
          mouth: DuoMouth.wavy,
          look: (2, -1),
          lean: sway * .008,
          still: true,
        );
        for (final (level, n) in wrong.indexed) {
          block(
            k,
            n,
            base + sway * level * .62,
            level * 12,
            sway * level * .012,
          );
        }
        k
          ..arm(Side.left, base - 13 + sway, 52, paw: DuoPaw.open, bend: 4)
          ..arm(Side.right, base + 14 + sway, 50, paw: DuoPaw.open, bend: 6);
      })
      ..act(20, (k, t, i) {
        // …e cai. Um acerta a cabeça.
        const land = [(47, 8.0), (12, 7.0), (82, 5.0), (29, 9.0)];
        final hit = i > 7;
        me(
          k,
          eyes: hit ? DuoEyes.dizzy : DuoEyes.tight,
          mouth: hit ? DuoMouth.wavy : DuoMouth.big,
          nod: hit ? keys(i, [(7, 5), (12, 0)]) : 0,
          tilt: hit ? sin(i * .5) * .08 : 0,
        );
        for (final (level, n) in wrong.indexed) {
          final start = level * 12.0;
          final (_, high) = land[level];
          if (n == 3) {
            final (cx, cy) = k.crown;
            final a = ease(i / 7), b = ease((i - 8) / 9);
            final x = i < 8 ? mix(base, cx, a) : mix(cx, 29, b);
            final up = i < 8
                ? mix(start, 74 - cy, a) + sin(a * pi) * 8
                : mix(74 - cy, 0, b) + sin(b * pi) * 8;
            block(k, n, x, up, i < 8 ? a * 3.1 : 3.1 + b * 3.18);
            continue;
          }
          final go = min(1.0, i / (8 + level * 2));
          final x = mix(base, land[level].$1, go);
          block(
            k,
            n,
            x,
            mix(start, 0, go * go) + sin(go * pi) * high,
            go * 6.28,
          );
        }
        if (hit) {
          final (cx, cy) = k.crown;
          for (var n = 0; n < 3; n++) {
            final a = i * .5 + n * 2.1;
            k.stage.twinkle(
              cx + cos(a) * 13,
              cy + 2 + sin(a) * 4,
              .5,
              color: _Art.gold,
            );
          }
        }
        k
          ..arm(Side.left, 20, 62, paw: DuoPaw.open)
          ..arm(Side.right, 58, 62, paw: DuoPaw.open);
      })
      ..act(28, (k, t, i) {
        // Coça a cabeça até entender.
        final got = i > 17;
        final (cx, cy) = (k..me(x: -11, y: -3)).crown;
        k.stage.clear();
        me(
          k,
          eyes: got
              ? DuoEyes.wide
              : i % 12 < 8
              ? DuoEyes.half
              : DuoEyes.shut,
          mouth: got ? DuoMouth.open : DuoMouth.line,
          tilt: got ? 0 : .08,
          y: got && i < 21 ? -6 : -3,
          look: got ? (0, -1) : (sin(i * .4) * 2, 2),
        );
        for (final (n, x) in const [(4, 47), (2, 12), (1, 82), (3, 29)]) {
          block(k, n, x, 0);
        }
        k
          ..arm(Side.left, 20, 71, paw: DuoPaw.flat)
          ..arm(
            Side.right,
            got ? 60 : cx + 9 + (i % 4 < 2 ? 1 : -1),
            got ? 40 : cy + 8,
            paw: got ? DuoPaw.point : DuoPaw.fist,
            bend: 8,
          );
        if (got) {
          k.stage
            ..disc(62, 24, 11, 11, _Art.goldLight, alpha: .25)
            ..put(() => k.stage.bulb(true), x: 62, y: 32);
        }
      });
    // Da segunda vez cada um sai de onde caiu.
    const fallen = [(1, 82), (2, 12), (3, 29), (4, 47)];
    for (final (level, (number, from)) in fallen.indexed) {
      r.act(11, (k, t, i) {
        final go = ease(i / 8);
        final up = level * 12;
        final x = mix(from, base, go), h = mix(0, up, go) + sin(go * pi) * 12;
        me(k, look: ((x - 38) / 12, up > 24 ? -1 : 1), mouth: DuoMouth.grin);
        for (final (n, (other, at)) in fallen.indexed) {
          if (n < level) block(k, other, base, n * 12);
          if (n > level) block(k, other, at, 0);
        }
        block(k, number, x, h);
        k
          ..arm(Side.left, x - 8, 67 - h, bend: 5)
          ..arm(Side.right, x + 8, 67 - h, bend: 5);
        if (i > 8) k.stage.knock(base, 72 - up, i - 9, r: 8);
      });
    }
    void done(DuoScene k) {
      for (var n = 1; n <= 4; n++) {
        block(k, n, base, (n - 1) * 12);
      }
    }

    r
      ..act(12, (k, t, i) {
        final fall = keys(i, [(0, 18), (7, 0)]);
        me(k, look: (2, -2), mouth: DuoMouth.small, y: -5);
        done(k);
        k.on(() => k.stage.flag(_Art.red, i), base - 3, up: 48 + fall);
        k
          ..arm(Side.left, 22, 71, paw: DuoPaw.flat)
          ..arm(Side.right, base - 6, 20 - fall * .6 + 4, bend: 6);
      })
      ..act(30, (k, t, i) {
        final clap = i % 6 < 3;
        me(
          k,
          eyes: DuoEyes.happy,
          mouth: DuoMouth.big,
          y: -3 - (i % 8 < 4 ? 2 : 0),
        );
        done(k);
        k.on(() => k.stage.flag(_Art.red, i), base - 3, up: 48);
        k
          ..arm(Side.left, clap ? 33 : 24, 58, paw: DuoPaw.open)
          ..arm(Side.right, clap ? 40 : 50, 58, paw: DuoPaw.open);
        for (var n = 0; n < 4; n++) {
          k.stage.twinkle(
            base + (n.isEven ? -11 : 11),
            30 + n * 11,
            (t * 3 + n * .25) % 1,
          );
        }
      })
      ..act(12, (k, t, i) {
        final up = ease((i - 1) / 9);
        k
          ..me(
            x: -11 * (1 - up),
            y: -3 * (1 - up),
            held: up,
            still: true,
            eyes: i < 9 ? DuoEyes.happy : DuoEyes.open,
          )
          ..counter(1 - up)
          ..sink = up * 96;
        done(k);
        k.on(() => k.stage.flag(_Art.red, i), base - 3, up: 48);
      });
  },
);
