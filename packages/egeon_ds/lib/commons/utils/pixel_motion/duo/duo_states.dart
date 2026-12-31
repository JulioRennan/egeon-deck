import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_props.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';

typedef _Art = EgeonDuoArt;

/// O que o Duo está fazendo, como o rosto o mostra: uma cena por estado, sempre
/// a mesma. Entra uma vez e repete enquanto o estado durar.
class DuoState {
  DuoState(
    this.id,
    this.name,
    this.when, {
    required void Function(DuoReel r) stay,
    void Function(DuoReel r)? enter,
    this.habit,
    this.hobby = false,
    this.pose = 0,
  }) {
    enter?.call(_enter);
    stay(_stay);
  }

  final String id, name, when;

  /// O quadro da volta em que a mania do bicho aparece. Sem ele, ela não entra:
  /// quem espera você não pode parecer que está fazendo outra coisa.
  final int? habit;

  /// Só aqui ele tem tempo para a história que é só dele.
  final bool hobby;

  /// O quadro da volta que resume a cena, para quem reduz o movimento.
  final int pose;

  final _enter = DuoReel();
  final _stay = DuoReel();

  late final int entry = _enter.frames;
  late final int turn = _stay.frames;

  /// [frame] conta desde que o estado começou. [beat] deixa a respiração andar
  /// com a cena parada no mesmo quadro.
  void paint(DuoScene k, int frame, {int? beat}) {
    k
      ..frame = beat ?? frame
      ..sink = 0
      ..stage.clear();
    frame < entry
        ? _enter.paint(k, frame)
        : _stay.paint(k, (frame - entry) % turn);
  }
}

/// Os sete estados do Duo, do que chama menos ao que chama mais.
final duoStates = [
  _still,
  _listening,
  _thinking,
  _speaking,
  _working,
  _waiting,
  _trouble,
];

double _wave(int i, num period, [num shift = 0]) =>
    sin((i + shift) * 2 * pi / period);

final _still = DuoState(
  'parado',
  'Parado',
  'ninguém pediu nada',
  habit: 126,
  hobby: true,
  stay: (r) => r.act(128, (k, t, i) {
    final gaze = keys(i, [
      (46, 0), (50, -2), (64, -2), (69, 2), (84, 2), (88, 0), //
    ]);
    k.me(held: 1, look: (gaze, 0));
  }),
);

final _listening = DuoState(
  'ouvindo',
  'Ouvindo',
  'você está falando ou escrevendo',
  pose: 12,
  enter: (r) => r.act(8, (k, t, i) => _listen(k, ease(t), 0)),
  stay: (r) => r.act(72, (k, t, i) => _listen(k, 1, i)),
);

/// Chega perto com a mão em concha na orelha, e o som entra nela.
void _listen(DuoScene k, double go, int i) {
  final yes = keys(i, [
    (44, 0), (47, 3), (50, 0), (53, 3), (57, 0), //
  ]);
  k.me(
    x: -6 * go,
    y: 4 * go,
    held: 1 - go,
    tilt: .05 * go,
    nod: yes,
    eyes: i > 43 && i < 60 ? DuoEyes.happy : DuoEyes.open,
    stool: false,
  );
  final (x, y) = k.ear(Side.right);
  if (go >= 1) {
    for (var n = 0; n < 3; n++) {
      final age = ((i + n * 8) % 24) / 24;
      k.stage.arc(x + 4, y, mix(26, 9, age), _Art.blueLight, sin(age * pi));
    }
  }
  k.arm(
    Side.right,
    mix(64, x + 4, go),
    mix(82, y + 1, go),
    paw: DuoPaw.open,
    bend: 7,
  );
}

final _thinking = DuoState(
  'pensando',
  'Pensando',
  'leu o que você disse e está decidindo',
  pose: 24,
  enter: (r) => r.act(8, (k, t, i) => _think(k, ease(t), 0)),
  stay: (r) => r.act(72, (k, t, i) => _think(k, 1, i)),
);

/// A mão no queixo, o olhar para cima e a nuvem com o pensamento andando.
void _think(DuoScene k, double go, int i) {
  final sway = _wave(i, 72);
  k.me(
    x: -9 * go,
    y: 4 * go,
    held: 1 - go,
    tilt: (-.04 + sway * .03) * go,
    look: (2 * go, -2 * go),
    mouth: i > 40 && i < 52 ? DuoMouth.small : DuoMouth.line,
    stool: false,
  );
  final s = k.stage;
  final (hx, hy) = k.spot(k.face.rig.middle + 16, k.face.crown + 8);
  final up = _wave(i, 36) > 0 ? 1 : 0;
  for (final (part, r) in const [(.18, 1.6), (.5, 2.3)]) {
    s.put(
      () => s.disc(0, 0, r, r, _Art.white),
      x: mix(hx, 68, part),
      y: mix(hy, 24, part) - up,
      alpha: go,
    );
  }
  s.put(
    () {
      s
        ..disc(-7, 1, 6, 5, _Art.white)
        ..disc(0, -3, 7.4, 6, _Art.white)
        ..disc(7, 0, 6, 5.4, _Art.white)
        ..disc(0, 3, 10, 4, _Art.white);
      final lit = i ~/ 9 % 4;
      for (var n = 0; n < 3; n++) {
        s.disc(n * 6 - 6, 0, 1.6, 1.6, n < lit ? _Art.blue : _Art.smokeDark);
      }
    },
    x: 68,
    y: 21 - up,
    scale: go < 1 ? .3 + go * .7 : 1,
  );
  final (mx, my) = k.mouth;
  final tap = i % 18 < 3 ? 1 : 0;
  k.arm(Side.left, mix(28, mx - 5, go), mix(82, my + 9 - tap, go), bend: 5);
}

final _speaking = DuoState(
  'falando',
  'Falando',
  'a resposta dele está chegando',
  pose: 6,
  enter: (r) => r.act(8, (k, t, i) => _speak(k, ease(t), 0)),
  stay: (r) => r.act(64, (k, t, i) => _speak(k, 1, i)),
);

const _talk = [
  DuoMouth.open, DuoMouth.small, DuoMouth.big, DuoMouth.open, //
  DuoMouth.rest, DuoMouth.open, DuoMouth.small, DuoMouth.rest,
];

/// A boca anda, a mão acompanha e o balão vai enchendo de linhas.
void _speak(DuoScene k, double go, int i) {
  final mouth = go < 1 ? DuoMouth.rest : _talk[i ~/ 2 % _talk.length];
  // Quem tem três cabeças fala com uma de cada vez.
  final heads = k.face.rig.mouths.length;
  final turn = const [2, 0, 2, 1][i ~/ 16 % 4];
  final own = heads < 3 ? 0 : (turn == 2 ? 0 : turn + 1);
  k.me(
    x: -10 * go,
    y: 4 * go,
    held: 1 - go,
    nod: i % 16 < 4 ? 1 : 0,
    tilt: _wave(i, 64) * .03 * go,
    eyes: i > 34 && i < 46 ? DuoEyes.happy : DuoEyes.open,
    mouth: mouth,
    heads: heads < 3
        ? null
        : [
            for (var h = 0; h < heads; h++)
              DuoHead(
                mouth: h == own ? mouth : DuoMouth.rest,
                look: h == own ? (0, 0) : (h == 1 ? 2 : -2, 0),
              ),
          ],
    stool: false,
  );
  final s = k.stage;
  s.put(
    () {
      s
        ..rect(-11, -9, 23, 18, _Art.white)
        ..rect(-12, -8, 25, 16, _Art.white)
        ..poly(const [(-9, 8), (-3, 8), (-13, 15)], _Art.white);
      const wide = [17, 11, 18, 13];
      final row = i ~/ 16, done = (i % 16 + 1) / 13;
      for (var n = 0; n < 3; n++) {
        final line = wide[(row - 2 + n + 8) % 4];
        s.rect(
          -8,
          -6 + n * 5,
          n == 2 ? line * min(1, done) : line,
          2,
          n == 2 ? _Art.blue : _Art.steel,
        );
      }
    },
    x: 66,
    y: 23,
    scale: go < 1 ? .3 + go * .7 : 1,
  );
  k.arm(
    Side.right,
    mix(62, 63 + _wave(i, 32) * 3, go),
    mix(82, 62 - _wave(i, 16) * 3, go),
    paw: DuoPaw.open,
    turn: .2 + _wave(i, 32) * .15,
    bend: 6,
  );
}

final _working = DuoState(
  'trabalhando',
  'Trabalhando',
  'tem bancada dele andando',
  habit: 0,
  pose: 8,
  enter: (r) => r
    ..open(null, -5)
    ..act(8, (k, t, i) => _conduct(k, 0, up: ease(t))),
  stay: (r) => r.act(128, (k, t, i) => _conduct(k, i)),
);

/// O maestro rege, e cada um dos pequenos faz a sua parte no balcão.
void _conduct(DuoScene k, int i, {double up = 1}) {
  final s = k.stage, beat = i % 16;
  final (bx, by) = route(beat, const [
    (0, 66, 61), (4, 57, 52), (8, 77, 50), (12, 69, 40), (16, 66, 61), //
  ]);
  final x = mix(66, bx, up), y = mix(80, by, up);
  final calm = i > 92 && i < 120;
  k.sit(
    y: -5,
    nod: beat < 3 ? 1 : 0,
    look: calm ? (0, 0) : ((bx - 66) / 6, (by - 54) / 7),
    eyes: calm ? DuoEyes.happy : DuoEyes.open,
    mouth: calm ? DuoMouth.grin : DuoMouth.rest,
    tilt: _wave(i, 32) * .04 * up,
  );
  s.put(
    () => s
      ..line(0, 0, 0, -15, _Art.white, width: 1.6)
      ..disc(0, 1, 2, 2.6, _Art.redDark),
    x: x,
    y: y - 2,
    turn: mix(.1, (bx - 62) / 26, up),
  );
  k
    ..arm(Side.right, x, y, bend: 6)
    ..arm(
      Side.left,
      mix(26, 22 - _wave(i, 16, 4) * 2, up),
      mix(80, 55 + _wave(i, 16) * 5, up),
      paw: DuoPaw.open,
      bend: 6,
    );
  for (var n = 0; n < 3; n++) {
    final x = 17 + n * 25.0, hit = (i + n * 5) % 16 < 6;
    k
      ..shade(x, 5)
      ..on(() => s.helper(n, arm: hit), x, up: -16 * (1 - up))
      ..on(
        () => switch (n) {
          0 =>
            s
              ..rect(4, -4, 8, 2, _Art.steelLight)
              ..rect(6, -2, 4, 2, _Art.steelDark),
          1 => s.rect(5, -2, 8, 2, _Art.paper),
          _ =>
            s
              ..rect(5, -5, 7, 5, _Art.steelDark)
              ..rect(4, -6, 9, 2, _Art.steel),
        },
        x,
        up: -16 * (1 - up),
      );
    if (up < 1) continue;
    if (n == 0 && (i + n * 5) % 16 == 6) s.knock(x + 8, 68, 0, r: 2);
    if (n == 2) s.steam(x + 8, 67, i, rise: 7, alpha: .5);
    // Cada um solta a nota dele na sua vez.
    final age = ((i - n * 42) % 128) / 40;
    if (age < 1) {
      s.float(
        DuoSign.note,
        const [_Art.redLight, _Art.blueLight, _Art.greenLight][n],
        x + sin(age * 7) * 3 + const [-8, 0, 8][n],
        58 - age * 30,
        alpha: 1 - age * age,
      );
    }
  }
}

final _waiting = DuoState(
  'esperando',
  'Esperando você',
  'ele precisa de uma resposta sua',
  pose: 55,
  enter: (r) => r
    ..open(null, 0, -14)
    ..act(8, (k, t, i) => _ask(k, 0, up: ease(t))),
  stay: (r) => r.act(80, (k, t, i) => _ask(k, i)),
);

/// Levanta a placa com a pergunta e olha para você.
void _ask(DuoScene k, int i, {double up = 1}) {
  final wag = _wave(i, 20) * (i < 40 ? .13 : 0);
  final near = keys(i, [(42, 0), (50, 1), (66, 1), (76, 0)]);
  k.sit(
    x: -14,
    y: near * 2,
    tilt: wag * .3,
    lean: near * .03,
    eyes: i > 48 && i < 70 ? DuoEyes.wide : DuoEyes.open,
    mouth: i < 40 ? DuoMouth.grin : DuoMouth.small,
  );
  final y = 48 + near * 3 + (1 - up) * 46;
  k.stage.put(
    () => k.stage.paddle(0),
    x: 65,
    y: y,
    turn: wag,
    scale: 1 + near * .16,
  );
  if (up < 1) k.counter();
  k
    ..arm(Side.right, 65 - sin(wag) * 8, y + 15 + near * 2, bend: 5)
    ..arm(Side.left, 24, 71, paw: DuoPaw.flat);
}

final _trouble = DuoState(
  'problema',
  'Deu problema',
  'uma bancada parou e ele não resolve sozinho',
  pose: 20,
  enter: (r) => r
    ..open(null, 0, -13)
    ..act(10, (k, t, i) => _broken(k, 0, up: ease(t))),
  stay: (r) => r.act(96, (k, t, i) => _broken(k, i)),
);

/// A encomenda rachou e solta fumaça. Ele coça a cabeça e olha para você.
void _broken(DuoScene k, int i, {double up = 1}) {
  final you = i > 47 && i < 90, s = k.stage;
  final shake = i % 48 < 6 ? (i % 2 == 0 ? 1 : -1) : 0;
  k.sit(
    x: -13,
    y: 0,
    tilt: -.05 * up,
    look: you ? (0, 0) : (2, 1),
    eyes: you ? DuoEyes.wide : DuoEyes.open,
    mouth: DuoMouth.wavy,
  );
  k
    ..shade(66, 11)
    ..on(() => s.parcel(2), 66 + shake, up: -20 * (1 - up));
  if (up < 1) k.counter();
  if (up >= 1) {
    for (var n = 0; n < 4; n++) {
      final age = ((i + n * 12) % 48) / 48;
      s.puff(
        66 + sin(n * 2.1 + age * 3) * 4,
        56 - age * 26,
        .08 + age * .9,
        color: duoMix(_Art.smokeDark, _Art.soot, .25),
        size: 7,
      );
    }
    s.float(
      DuoSign.alert,
      _Art.red,
      80,
      50 - (_wave(i, 32) > 0 ? 1 : 0),
      cell: 2,
    );
  }
  final (hx, hy) = k.spot(k.face.rig.middle - 15, k.face.crown + 12);
  final rub = i % 8 < 4 ? 1 : 0;
  k
    ..arm(
      Side.left,
      mix(24, hx, up),
      mix(71, hy + rub, up),
      paw: DuoPaw.flat,
      turn: -.6 * up,
      bend: 9,
    )
    ..arm(Side.right, 48, 71, paw: DuoPaw.flat);
}

/// A cena de nome [id].
DuoState duoStateOf(String id) => duoStates.firstWhere((s) => s.id == id);
