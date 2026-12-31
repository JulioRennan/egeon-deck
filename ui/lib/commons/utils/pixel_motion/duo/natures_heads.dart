import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_powers.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// Hidra: três bocas e um biscoito só.
final threeMouthsTale = DuoTale(
  'tres-bocas',
  'Um biscoito, três bocas',
  'Duas puxam, racha no meio, e a do meio fica sem. Aí elas dividem o próximo.',
  (r) {
    void crumbs(DuoScene k) {
      for (var n = 0; n < 9; n++) {
        k.stage.dot(38 + duoNoise(n, 3) * 16, 71 + n % 2 + k.sink, _Art.crumb);
      }
    }

    void piece(
      DuoScene k,
      num x,
      num y, {
      double turn = 0,
      bool half = false,
      double scale = 1,
    }) => k.stage.put(
      () => k.stage.cookie(half: half),
      x: x,
      y: y,
      turn: turn,
      scale: scale,
    );

    void hands(DuoScene k) => k
      ..arm(Side.left, 24, 71, paw: DuoPaw.flat)
      ..arm(Side.right, 68, 71, paw: DuoPaw.flat);

    r
      ..open((k) {
        k.on(k.stage.plate, 46);
        k.on(k.stage.cookie, 46, up: 7, scale: 1.3);
      }, -6)
      ..act(22, (k, t, i) {
        // As três acham o biscoito ao mesmo tempo.
        final seen = i > 6;
        k.sit(
          heads: [
            DuoHead(
              eyes: seen ? DuoEyes.star : DuoEyes.open,
              mouth: seen ? DuoMouth.open : DuoMouth.rest,
              look: (0, 2),
            ),
            DuoHead(
              eyes: seen ? DuoEyes.star : DuoEyes.open,
              mouth: i > 9 ? DuoMouth.open : DuoMouth.rest,
              look: (2, 2),
            ),
            DuoHead(
              eyes: seen ? DuoEyes.star : DuoEyes.open,
              mouth: i > 11 ? DuoMouth.open : DuoMouth.rest,
              look: (-2, 2),
            ),
          ],
          necks: DuoNecks((seen ? 2 : 0, seen ? 2 : 0), (0, seen ? 3 : 0), (
            seen ? -2 : 0,
            seen ? 2 : 0,
          )),
        );
        k
          ..on(k.stage.plate, 46)
          ..on(k.stage.cookie, 46, up: 7, scale: 1.3);
        hands(k);
      })
      ..act(34, (k, t, i) {
        // Cabo de guerra: vai para lá, vem para cá.
        final grab = ease(i / 6), pull = i < 6 ? 0.0 : sin((i - 6) * .55) * 3;
        k.sit(
          heads: [
            DuoHead(
              eyes: i < 8 ? DuoEyes.wide : DuoEyes.half,
              mouth: i < 8 ? DuoMouth.small : DuoMouth.line,
              look: (pull.round(), 2),
            ),
            const DuoHead(eyes: DuoEyes.tight, mouth: DuoMouth.big),
            const DuoHead(eyes: DuoEyes.tight, mouth: DuoMouth.big),
          ],
          necks: DuoNecks((12 * grab + pull, 9 * grab), (0, -3 * grab), (
            -12 * grab + pull,
            9 * grab,
          )),
        );
        k.on(k.stage.plate, 46);
        piece(k, 46 + pull, 65 - 16 * grab, scale: 1.3, turn: pull * .06);
        hands(k);
        if (i > 12) {
          k.stage
            ..dot(40 + i % 7, 58 + i % 5, _Art.crumb)
            ..dot(52 - i % 5, 56 + i % 7, _Art.crumb);
        }
      })
      ..act(30, (k, t, i) {
        // Racha: metade para cada lado, farelo para a do meio.
        final back = ease(i / 5);
        final chewing = i > 6;
        k.sit(
          heads: [
            DuoHead(
              eyes: i < 8 ? DuoEyes.wide : DuoEyes.low,
              mouth: i < 8 ? DuoMouth.small : DuoMouth.sad,
              look: (0, 2),
            ),
            DuoHead(
              eyes: chewing ? DuoEyes.happy : DuoEyes.wide,
              mouth: chewing ? DuoMouth.chew : DuoMouth.big,
            ),
            DuoHead(
              eyes: chewing ? DuoEyes.happy : DuoEyes.wide,
              mouth: chewing ? DuoMouth.chew : DuoMouth.big,
            ),
          ],
          necks: DuoNecks(
            (12 - 14 * back, 9 - 11 * back),
            (0, i > 8 ? 4 : -3),
            (-12 + 14 * back, 9 - 11 * back),
          ),
        );
        k.on(k.stage.plate, 46);
        crumbs(k);
        if (i < 14) {
          piece(
            k,
            41 - 17 * back,
            49 - 9 * back,
            half: true,
            turn: -1.2,
            scale: 1.2,
          );
          piece(
            k,
            51 + 17 * back,
            49 - 9 * back,
            half: true,
            turn: 1.2,
            scale: 1.2,
          );
        }
        hands(k);
        k.stage.shards(46, 50, span(i, 0, 12), _Art.cookie, count: 14, far: 18);
        if (i < 6) k.stage.knock(46, 49, i, r: 11);
      })
      ..act(24, (k, t, i) {
        // Olham para ela. Olham uma para a outra.
        k.sit(
          heads: [
            DuoHead(eyes: DuoEyes.low, mouth: DuoMouth.sad, look: (0, 2)),
            DuoHead(
              eyes: DuoEyes.open,
              mouth: i < 12 ? DuoMouth.chew : DuoMouth.small,
              look: i < 14 ? (2, -1) : (3, 0),
            ),
            DuoHead(
              eyes: DuoEyes.open,
              mouth: i < 12 ? DuoMouth.chew : DuoMouth.small,
              look: i < 14 ? (-2, -1) : (-3, 0),
            ),
          ],
          necks: DuoNecks((1, 0), (0, 4), (-1, 0)),
        );
        k.on(k.stage.plate, 46);
        crumbs(k);
        hands(k);
        final fall = span(i, 6, 20);
        if (fall > 0 && fall < 1) {
          k.stage.disc(56, 34 + fall * 32, 1.3, 1.8, _Art.blueLight);
        }
      })
      ..act(28, (k, t, i) {
        // O próximo é maior, e já sabem para quem vai.
        final (x, y) = route(i, [
          (0, 74, 96),
          (10, 66, 60),
          (20, 50, 42),
          (27, 48, 38),
        ]);
        final near = i > 15;
        k.sit(
          heads: [
            DuoHead(
              eyes: i < 8
                  ? DuoEyes.low
                  : i < 14
                  ? DuoEyes.wide
                  : DuoEyes.star,
              mouth: i < 8
                  ? DuoMouth.sad
                  : near
                  ? DuoMouth.big
                  : DuoMouth.open,
              look: i < 14 ? (2, 2) : (0, 1),
            ),
            const DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.grin),
            const DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.grin),
          ],
          necks: DuoNecks((3, 0), (0, 0), (-3, 0)),
        );
        k.on(k.stage.plate, 46);
        crumbs(k);
        piece(k, x, y, scale: 1.7);
        k
          ..arm(
            Side.left,
            24 + ease(span(i, 12, 20)) * 14,
            71 - ease(span(i, 12, 20)) * 25,
          )
          ..arm(Side.right, x + 7, y + 6);
      })
      ..act(28, (k, t, i) {
        final hold = 1 - ease(span(i, 14, 22));
        k.sit(
          heads: [
            DuoHead(
              eyes: DuoEyes.happy,
              mouth: i < 20 ? DuoMouth.chew : DuoMouth.grin,
            ),
            const DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.open),
            const DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.open),
          ],
          blush: span(i, 2, 6),
          necks: DuoNecks((5, i % 8 < 4 ? -1 : 0), (0, 0), (
            -5,
            i % 8 < 4 ? 0 : -1,
          )),
        );
        k.on(k.stage.plate, 46);
        crumbs(k);
        if (i < 15) piece(k, 48, 38, scale: 1.7 - i * .09);
        k
          ..arm(
            Side.left,
            24 + hold * 14,
            71 - hold * 25,
            paw: hold > .4 ? DuoPaw.fist : DuoPaw.flat,
          )
          ..arm(
            Side.right,
            68 - hold * 13,
            71 - hold * 27,
            paw: hold > .4 ? DuoPaw.fist : DuoPaw.flat,
          );
        for (var n = 0; n < 3; n++) {
          final age = span(i, 6 + n * 4, 20 + n * 4);
          if (age > 0 && age < 1) {
            k.stage.float(
              DuoSign.heart,
              _Art.redLight,
              18 + n * 28,
              24 - age * 13,
              alpha: 1 - span(age, .7, 1),
            );
          }
        }
      })
      ..close((k) => k.on(k.stage.plate, 46), -6);
  },
);

/// Cérbero: uma vigia, duas dormem. Era esse o combinado.
final shiftsTale = DuoTale(
  'plantao-de-sono',
  'Plantão de sono',
  'Uma vigia enquanto as outras dormem. No terceiro turno dormem as três.',
  (r) {
    const asleep = DuoHead(eyes: DuoEyes.shut, mouth: DuoMouth.line);

    // A cabeça de quem dorme cai um pouco e balança.
    (num, num) nap(int i, int phase) => (0, 5 + sin(i * .2 + phase) * 1.2);

    void hands(DuoScene k) => k
      ..arm(Side.left, 21, 71, paw: DuoPaw.flat)
      ..arm(Side.right, 71, 71, paw: DuoPaw.flat);

    // O lampião fica com quem está acordado.
    void lamp(DuoScene k, num x) {
      k.stage.disc(x, 62 + k.sink, 17, 15, _Art.goldLight, alpha: .13);
      k.on(() {
        k.stage
          ..ring(0, -13, 3, 1, _Art.steelDark)
          ..rect(-4, -11, 8, 2, _Art.steelDark)
          ..rect(-3, -9, 7, 7, _Art.emberLight)
          ..rect(-1, -7, 3, 4, _Art.white)
          ..rect(-4, -2, 8, 2, _Art.steelDark);
      }, x);
    }

    void zees(DuoScene k, int i, List<(num, num)> at) {
      for (final (n, (x, y)) in at.indexed) {
        for (final late in [0, 12]) {
          final age = ((i + n * 7 + late) % 24) / 24;
          k.stage.float(
            DuoSign.sleep,
            _Art.blueLight,
            x + age * 7,
            y - age * 13,
            alpha: min(1, (1 - age) * 2),
          );
        }
      }
    }

    r
      ..open((k) => lamp(k, 46), -6)
      ..act(18, (k, t, i) {
        // O bocejo passa de uma para a outra.
        DuoHead yawn(int late) => i > late && i < late + 9
            ? const DuoHead(eyes: DuoEyes.shut, mouth: DuoMouth.big)
            : const DuoHead(eyes: DuoEyes.half, mouth: DuoMouth.line);
        k.sit(
          heads: [yawn(4), yawn(0), yawn(8)],
          necks: DuoNecks.pack(
            (0, i < 9 ? -2 : 0),
            (0, i > 4 && i < 13 ? -2 : 0),
            (0, i > 8 ? -2 : 0),
          ),
        );
        lamp(k, 46);
        hands(k);
      })
      ..act(18, (k, t, i) {
        final show = min(span(i, 1, 5), 1 - span(i, 14, 17));
        k.sit(
          heads: const [
            DuoHead(eyes: DuoEyes.half, look: (0, -1)),
            DuoHead(eyes: DuoEyes.happy, mouth: DuoMouth.grin),
            DuoHead(eyes: DuoEyes.half, look: (-1, 0)),
          ],
        );
        lamp(k, 46);
        hands(k);
        for (final (n, (x, y, sign)) in const [
          (20, 17, DuoSign.one),
          (46, 8, DuoSign.two),
          (72, 17, DuoSign.three),
        ].indexed) {
          k.stage.float(
            sign,
            const [_Art.greenLight, _Art.goldLight, _Art.redLight][n],
            x,
            y,
            cell: 2,
            alpha: show,
          );
        }
      })
      ..act(34, (k, t, i) {
        final down = ease(i / 6);
        final (mx, my) = nap(i, 0);
        final (rx, ry) = nap(i, 2);
        k.sit(
          heads: [
            asleep,
            DuoHead(
              eyes: DuoEyes.wide,
              mouth: DuoMouth.line,
              look: (const [-3, 0, 3, 0][i ~/ 8 % 4], 0),
            ),
            asleep,
          ],
          necks: DuoNecks.pack((0, -2), (mx, my * down), (rx, ry * down)),
        );
        lamp(k, 46 - 11 * down);
        hands(k);
        if (i > 6) zees(k, i, const [(56, 16), (78, 26)]);
      })
      ..act(8, (k, t, i) {
        // Troca de turno: um empurrãozinho de cabeça.
        final push = sin(t * pi) * 7;
        k.sit(
          heads: [
            DuoHead(
              eyes: i < 4 ? DuoEyes.shut : DuoEyes.wide,
              mouth: i < 4 ? DuoMouth.line : DuoMouth.small,
            ),
            const DuoHead(eyes: DuoEyes.half, mouth: DuoMouth.line),
            asleep,
          ],
          necks: DuoNecks.pack((push, 0), (i < 4 ? 0 : 2, 5 * (1 - t)), (0, 5)),
        );
        lamp(k, 35 + 11 * ease(t));
        hands(k);
        if (i > 3) k.stage.knock(35, 30, i - 4, r: 6);
      })
      ..act(28, (k, t, i) {
        final (lx, ly) = nap(i, 1);
        final (rx, ry) = nap(i, 2);
        k.sit(
          heads: [
            DuoHead(
              eyes: DuoEyes.wide,
              mouth: DuoMouth.line,
              look: (const [3, 0, -3, 0][i ~/ 7 % 4], 0),
            ),
            asleep,
            asleep,
          ],
          necks: DuoNecks.pack((lx, ly * ease(i / 6)), (0, -2), (rx, ry)),
        );
        lamp(k, 46);
        hands(k);
        zees(k, i, const [(10, 26), (78, 26)]);
      })
      ..act(30, (k, t, i) {
        // O terceiro turno dura três piscadas.
        final heavy = i > 18;
        final (lx, ly) = nap(i, 1);
        final (mx, my) = nap(i, 0);
        k.sit(
          heads: [
            asleep,
            asleep,
            DuoHead(
              eyes: heavy
                  ? DuoEyes.shut
                  : i % 9 < 3
                  ? DuoEyes.shut
                  : DuoEyes.half,
              mouth: DuoMouth.line,
            ),
          ],
          necks: DuoNecks.pack((lx, ly), (mx, my * ease(i / 6)), (
            0,
            i % 9 < 3 || heavy ? 4 : 1,
          )),
        );
        lamp(k, 46 + 11 * ease(i / 7));
        hands(k);
        zees(k, i, const [(10, 26), (56, 16)]);
      })
      ..act(36, (k, t, i) {
        final (lx, ly) = nap(i, 1);
        final (mx, my) = nap(i, 0);
        final (rx, ry) = nap(i, 2);
        k.sit(
          heads: const [asleep, asleep, asleep],
          necks: DuoNecks.pack((lx, ly), (mx, my), (rx, ry)),
        );
        lamp(k, 57);
        hands(k);
        zees(k, i, const [(10, 26), (56, 16), (78, 26)]);
        final r = 2 + t * 6 + sin(i * .35) * 1.6;
        k.stage.put(
          () => k.stage.bubble(r),
          x: 72 + r * .7,
          y: 50 + r * .3,
          outline: false,
        );
      })
      ..act(20, (k, t, i) {
        // Estourou. Cada uma acusa um lado.
        final jump = i < 6 ? sin(i / 6 * pi) * 5 : 0;
        k.sit(
          y: -6 - jump,
          heads: [
            DuoHead(
              eyes: DuoEyes.wide,
              mouth: DuoMouth.small,
              look: (i < 10 ? 0 : 2, -1),
            ),
            DuoHead(
              eyes: DuoEyes.wide,
              mouth: DuoMouth.big,
              look: (i < 10 ? -3 : 3, 0),
            ),
            DuoHead(
              eyes: DuoEyes.wide,
              mouth: DuoMouth.small,
              look: (i < 10 ? 3 : -3, 0),
            ),
          ],
          necks: DuoNecks.pack((0, -2), (0, -3), (0, -2)),
        );
        lamp(k, 57);
        hands(k);
        k.stage.knock(76, 47, i, r: 8);
        if (i < 14) {
          for (final (x, y) in const [(20, 16), (46, 8), (72, 16)]) {
            k.stage.float(
              DuoSign.alert,
              _Art.goldLight,
              x,
              y - (i < 3 ? 0 : 1),
              cell: 2,
            );
          }
        }
      })
      ..act(20, (k, t, i) {
        // Ninguém dormiu aqui.
        k.sit(
          heads: const [
            DuoHead(eyes: DuoEyes.half, mouth: DuoMouth.blow, look: (0, -1)),
            DuoHead(eyes: DuoEyes.half, mouth: DuoMouth.blow, look: (-3, 0)),
            DuoHead(eyes: DuoEyes.half, mouth: DuoMouth.blow, look: (3, 0)),
          ],
        );
        lamp(k, 57 - 11 * ease(t));
        hands(k);
        for (var n = 0; n < 3; n++) {
          final age = span(i, n * 4, n * 4 + 12);
          if (age > 0 && age < 1) {
            k.stage.float(
              DuoSign.note,
              _Art.goldLight,
              14 + n * 30,
              26 - age * 13,
              alpha: 1 - span(age, .7, 1),
            );
          }
        }
      })
      ..close((k) => lamp(k, 46), -6);
  },
);
