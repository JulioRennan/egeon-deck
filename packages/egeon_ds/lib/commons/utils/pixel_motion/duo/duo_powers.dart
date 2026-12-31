import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_scene.dart';
import 'duo_stage.dart';

typedef _Art = EgeonDuoArt;

/// Quanto já passou do trecho que vai do quadro [a] ao [b], de 0 a 1.
double span(num i, num a, num b) => ((i - a) / (b - a)).clamp(0, 1).toDouble();

/// O que sai de cada bicho: fogo, gelo, tinta, raio, pena.
extension DuoPowers on DuoStage {
  /// Um jato de fogo que sai de ([x], [y]); [power] engrossa e alonga.
  void flame(num x, num y, num dx, num dy, int beat, {double power = 1}) {
    if (power <= 0) return;
    put(
      () {
        const count = 30;
        final parts = [
          for (var n = 0; n < count; n++) (n, (beat * .13 + n / count) % 1),
        ]..sort((a, b) => b.$2.compareTo(a.$2));
        for (final (n, age) in parts) {
          final reach = age * min(1, power);
          final sway = age * 7 * power;
          final r = (1.4 + age * 5.4) * power * (age > .82 ? .7 : 1);
          disc(
            x - 46 + dx * reach + (duoNoise(n, 1) - .5) * sway * 2,
            y -
                46 +
                dy * reach +
                (duoNoise(n, 2) - .5) * sway * 2 -
                age * age * 5,
            r,
            r * .85,
            age < .28
                ? _Art.white
                : age < .5
                ? _Art.emberLight
                : age < .78
                ? _Art.ember
                : _Art.red,
            alpha: age > .85 ? .75 : 1,
          );
        }
      },
      x: 46,
      y: 46,
      outline: false,
    );
  }

  /// Uma chama de pé, com a base na origem.
  void fire(int beat, {num size = 7}) {
    for (final (part, color) in const [
      (1.0, _Art.red),
      (.72, _Art.ember),
      (.42, _Art.emberLight),
    ]) {
      final h = size * 1.7 * part, w = size * .62 * part;
      for (var j = 0; j < h; j++) {
        final up = j / h;
        final half = w * (up < .35 ? .75 + up * .7 : (1 - up) * 1.53);
        final lean = sin(beat * .9 + up * 4) * up * size * .28;
        for (var i = -half.round(); i <= half.round(); i++) {
          dot(i + lean, -j - 1, color);
        }
      }
    }
  }

  /// Um raio quebrado entre dois pontos; [seed] muda o desenho dele.
  void bolt(
    num x0,
    num y0,
    num x1,
    num y1,
    int seed, {
    int color = _Art.goldLight,
  }) {
    final points = <(num, num)>[(x0 - 46, y0 - 46)];
    for (var n = 1; n < 5; n++) {
      points.add((
        mix(x0, x1, n / 5) - 46 + (duoNoise(seed, n) - .5) * 11,
        mix(y0, y1, n / 5) - 46 + (duoNoise(seed, n, 1) - .5) * 7,
      ));
    }
    points.add((x1 - 46, y1 - 46));
    put(() => path(points, color, width: 2), x: 46, y: 46);
    put(() => path(points, _Art.white), x: 46, y: 46, outline: false);
  }

  void rain(
    num left,
    num right,
    num top,
    num floor,
    int beat, {
    int count = 16,
  }) {
    for (var n = 0; n < count; n++) {
      final x = mix(left, right, (n + duoNoise(n, 5) * .8) / count);
      final age = (beat * .085 + duoNoise(n, 6)) % 1;
      final y = mix(top, floor, age);
      rect(x, y, 1, n.isEven ? 4 : 3, n.isEven ? _Art.white : _Art.blueLight);
      if (age > .88) {
        dot(x - 2, floor - 1, _Art.blueLight, .8);
        dot(x + 2, floor - 1, _Art.blueLight, .8);
      }
    }
  }

  void snow(int beat, {double alpha = 1, int count = 26, num floor = 72}) {
    for (var n = 0; n < count; n++) {
      final age = (beat * (.011 + duoNoise(n, 3) * .008) + duoNoise(n, 1)) % 1;
      final x = duoNoise(n, 2) * 92 + sin(beat * .08 + n) * 3, y = age * floor;
      dot(x, y, _Art.white, alpha);
      if (n % 3 == 0) {
        dot(x + 1, y, _Art.white, alpha);
        dot(x, y + 1, _Art.white, alpha);
        dot(x + 1, y + 1, _Art.white, alpha);
      }
    }
  }

  /// O bloco de gelo, com a base na origem; [crack] de 0 a 1.
  void ice(num w, num h, {double crack = 0}) {
    rect(-w / 2, -h, w, h, _Art.ice, .5);
    rect(-w / 2, -h, w, 2, _Art.white, .85);
    rect(-w / 2, -h, 2, h, _Art.white, .6);
    rect(w / 2 - 2, -h, 2, h, _Art.iceDark, .8);
    rect(-w / 2, -2, w, 2, _Art.iceDark, .8);
    line(-w / 2 + 5, -h + 9, -w / 2 + 10, -h + 4, _Art.white);
    line(-w / 2 + 5, -h + 13, -w / 2 + 14, -h + 4, _Art.white, alpha: .7);
    const cracks = [
      (0, -1, 3, 4),
      (3, 4, 0, 8),
      (0, 8, 6, 13),
      (3, 4, 9, 6),
      (0, 8, -7, 11),
      (0, -1, -6, 3),
    ];
    for (final (a, b, c, d) in cracks.take((crack * cracks.length).ceil())) {
      line(a, b - h + 2, c, d - h + 2, _Art.blueDark);
    }
  }

  /// Um borrão de tinta com respingos; [drip] escorre.
  void ink(num x, num y, num r, int seed, {num drip = 0}) {
    disc(x, y, r, r * .85, _Art.ink);
    for (var n = 0; n < 7; n++) {
      final a = n * .9 + seed, far = r * (.85 + duoNoise(seed, n) * .55);
      final s = 1 + duoNoise(seed, n, 2) * r * .3;
      disc(x + cos(a) * far, y + sin(a) * far * .85, s, s, _Art.ink);
    }
    for (var n = -1; n <= 1; n++) {
      final long = drip * (.5 + duoNoise(seed, n + 4));
      rect(x + n * r * .5, y, 2, r * .7 + long, _Art.ink);
    }
    disc(x - r * .35, y - r * .4, r * .22, r * .16, _Art.inkLight);
  }

  /// Uma pena com o meio na origem.
  void feather([int color = _Art.plume]) {
    final light = duoMix(color, _Art.bright, .35);
    for (var j = -4; j <= 4; j++) {
      final half = j < -2
          ? 1
          : j < 3
          ? 2
          : 0;
      rect(-half, j, half * 2 + 1, 1, color);
    }
    rect(0, -4, 1, 10, light);
    dot(1, -1, light);
    dot(-1, 1, light);
  }

  /// Meio arco-íris com o centro na origem; [from] e [to] de 0 a 1, da
  /// esquerda para a direita.
  void rainbow(
    num r, {
    double from = 0,
    double to = 1,
    double alpha = 1,
    num band = 2,
  }) {
    const colors = [
      _Art.red,
      _Art.ember,
      _Art.goldLight,
      _Art.green,
      _Art.blue,
      _Art.purple,
    ];
    for (var y = -r.ceil(); y <= 0; y++) {
      for (var x = -r.ceil(); x <= r; x++) {
        final far = sqrt(x * x + y * y);
        final n = ((r - far) / band).floor();
        if (n < 0 || n >= colors.length || far > r) continue;
        final at = 1 - atan2(-y, x) / pi;
        if (at < from || at > to) continue;
        dot(x, y, colors[n], alpha);
      }
    }
  }

  /// O fogo de raposa: uma chaminha azul que olha para os lados.
  void wisp(int beat, {num size = 5}) {
    disc(0, -size, size * 1.7, size * 1.7, _Art.blueLight, alpha: .22);
    for (final (part, color) in const [
      (1.0, _Art.blue),
      (.62, _Art.blueLight),
    ]) {
      final h = size * 2.1 * part, w = size * .75 * part;
      for (var j = 0; j < h; j++) {
        final up = j / h;
        final half = w * (up < .3 ? .7 + up : (1 - up) * 1.43);
        final lean = sin(beat * .7 + up * 3) * up * 2;
        for (var i = -half.round(); i <= half.round(); i++) {
          dot(i + lean, -j - 1, color);
        }
      }
    }
    rect(-2, -4, 1, 2, _Art.ink);
    rect(1, -4, 1, 2, _Art.ink);
  }

  /// Estilhaços que voam de um ponto; [age] de 0 a 1.
  void shards(
    num x,
    num y,
    double age,
    int color, {
    int count = 12,
    num far = 26,
    num fall = 22,
  }) {
    if (age <= 0 || age >= 1) return;
    for (var n = 0; n < count; n++) {
      final a = n / count * pi * 2 + duoNoise(n, 8),
          speed = .4 + duoNoise(n, 9) * .6;
      final px = x + cos(a) * far * speed * age;
      final py = y + sin(a) * far * .7 * speed * age + fall * age * age;
      final big = n % 3 == 0 ? 3 : 2;
      put(
        () => rect(
          -1,
          -1,
          big,
          big,
          n.isEven ? color : duoMix(color, _Art.bright, .4),
        ),
        x: px,
        y: py,
        turn: age * 5 + n,
        alpha: 1 - age * .6,
      );
    }
  }

  /// Um tentáculo que afina até a ponta; [bow] é a barriga dele para o lado.
  void tentacle(
    num x0,
    num y0,
    num x1,
    num y1,
    int color, {
    num bow = 10,
    int beat = 0,
    num width = 7,
  }) {
    final light = duoMix(color, _Art.bright, .3);
    final mx = (x0 + x1) / 2 + bow, my = (y0 + y1) / 2;
    (num, num) at(double t) => (
      (1 - t) * (1 - t) * x0 +
          2 * (1 - t) * t * mx +
          t * t * x1 +
          sin(beat * .35 + t * 5) * 2 * t -
          46,
      (1 - t) * (1 - t) * y0 + 2 * (1 - t) * t * my + t * t * y1 - 46,
    );
    put(
      () {
        for (var n = 0; n <= 30; n++) {
          final (x, y) = at(n / 30);
          final r = width / 2 * (1 - n / 30 * .5);
          disc(x, y, r, r, color);
        }
        for (var n = 4; n < 30; n += 5) {
          final (x, y) = at(n / 30);
          dot(x + 1, y, light);
        }
      },
      x: 46,
      y: 46,
    );
  }

  /// O cogumelinho, de pé na origem.
  void sprout(int color) => art(
    [
      '..###..',
      '.#w###.',
      '###w###',
      '#w####w',
      '..www..',
      '..wIw..',
      '..www..',
    ].map((row) => row.replaceAll('#', _letter[color] ?? 'r')).toList(),
  );
}

const _letter = {
  _Art.red: 'r',
  _Art.blue: 'u',
  _Art.gold: 'y',
  _Art.purple: 'm',
  _Art.green: 'g',
};
