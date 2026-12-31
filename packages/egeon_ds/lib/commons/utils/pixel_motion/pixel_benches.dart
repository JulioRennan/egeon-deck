import 'dart:math';

import '../../../theme/egeon_pixel_art.dart';
import 'pixel_canvas.dart';

typedef _Art = EgeonPixelArt;

/// O cavalete; [turn], de 0 (de frente) a 2 (quase de quina), é o quanto a tela
/// já girou. De costas, [back], só se vê o chassi: a pintura é dela.
void drawEasel(
  PixelCanvas canvas,
  int x,
  int y,
  int done,
  int turn, {
  bool back = false,
}) {
  final w = const [52, 28, 8][turn];
  canvas
    ..line(x - 12, y + 30, x - 18, 128, 4, _Art.wood)
    ..line(x + 12, y + 30, x + 18, 128, 4, _Art.wood);
  canvas.box(x - w ~/ 2, y, w, 40, _Art.wood);
  if (turn == 2) return;
  final left = x - w ~/ 2 + 4, top = y + 4, wide = w - 8;
  if (back) {
    canvas
      ..rect(left, top, wide, 32, _Art.paperDark)
      ..rect(left, top, wide, 2, _Art.wood);
    // O mastro passa por fora: sem ele, o verso parecia uma janela.
    canvas.box(x - 2, y - 8, 4, 128 - y + 8, _Art.wood);
    return;
  }
  canvas.rect(left, top, wide, 32, _Art.paper);
  bool inside(int px, int py) =>
      px >= left && px < left + wide && py >= top && py < top + 32;
  num at(num v) => v * wide / 44;
  if (done > 0) canvas.rect(left, top, wide, 22, _Art.sky);
  if (done > 1) {
    canvas.disc(x + at(12), top + 8, at(6), 6, _Art.gold, keep: inside);
  }
  if (done > 2) {
    canvas.disc(x - at(12), top + 34, at(26), 18, _Art.leaf, keep: inside);
  }
  if (done > 3) {
    canvas.disc(x + at(14), top + 38, at(26), 16, _Art.leafLight, keep: inside);
  }
  if (done > 4) {
    canvas
      ..rect(pixelSnap(x - at(14)), top + 12, 4, 12, _Art.wood)
      ..disc(x - at(12), top + 9, at(9), 7, _Art.leafLight, keep: inside);
  }
  if (done > 5) {
    for (final (dx, dy) in const [(2, 27), (10, 25), (17, 28), (-15, 8)]) {
      canvas.rect(pixelSnap(x + at(dx)), top + dy, 4, 4, _Art.red);
    }
  }
}

/// A folha na mesa; [done], de 0 a 12; [sketch], uma flor em vez de linhas.
void drawSheet(PixelCanvas canvas, int x, int y, int done, bool sketch) {
  canvas.box(x - 40, y + 20, 80, 30, _Art.wood);
  canvas.box(x - 32, y, 64, 26, _Art.paper);
  if (!sketch) {
    for (var i = 0; i < done; i++) {
      canvas.rect(x - 26 + (i % 4) * 13, y + 5 + i ~/ 4 * 7, 10, 2, _Art.ink);
    }
    return;
  }
  if (done > 0) {
    canvas.line(x, y + 24, x, y + 24 - min(done, 6) * 2, 2, _Art.leaf);
  }
  for (var i = 0; i < min(done - 4, 6); i++) {
    final a = i * pi / 3;
    canvas.disc(x + cos(a) * 7, y + 9 + sin(a) * 5, 4, 4, _Art.red);
  }
  if (done > 10) canvas.disc(x, y + 9, 4, 4, _Art.gold);
  if (done > 11) canvas.disc(x + 7, y + 20, 5, 3, _Art.leafLight);
}

/// A máquina; [lamp], 0 apagada, 1 vermelha, 2 verde; o eixo fica em
/// (x + 14, y + 12).
void drawMachine(PixelCanvas canvas, int x, int y, int lamp) {
  canvas.box(x - 20, y - 18, 10, 18, _Art.steelDark);
  canvas.box(x - 30, y, 62, 40, _Art.steel);
  canvas
    ..rect(x - 30, y, 62, 4, _Art.steelLight)
    ..disc(x + 14, y + 12, 6, 6, _Art.outline)
    ..rect(x - 24, y + 24, 20, 2, _Art.steelDark)
    ..rect(x - 24, y + 28, 20, 2, _Art.steelDark);
  canvas.box(x - 22, y + 8, 10, 8, switch (lamp) {
    0 => _Art.steelDark,
    1 => _Art.red,
    _ => _Art.potionLight,
  });
}

/// O cachecol nas agulhas; [rows], quanto já desceu; [cross], o lado do ponto.
void drawKnit(PixelCanvas canvas, int x, int y, int rows, int cross) {
  final h = 6 + rows * 5;
  canvas.box(x - 14, y, 28, h, _Art.sky);
  for (var i = 0; i < h; i += 10) {
    canvas.rect(x - 14, y + i, 28, min(4, h - i), _Art.sea);
  }
  final tilt = cross.isEven ? 6 : -4;
  for (final (side, dy) in [(-1, tilt), (1, -tilt)]) {
    canvas
      ..line(x - side * 12, y + 2, x + side * 24, y - 14 + dy, 6, _Art.outline)
      ..line(x - side * 12, y + 2, x + side * 24, y - 14 + dy, 2, _Art.gold);
  }
}

/// O mapa aberto até [half] para cada lado; [route], de 0 a 9.
void drawMap(PixelCanvas canvas, int x, int y, int half, int route) {
  canvas.box(x - half, y, half * 2, 40, _Art.paper);
  bool inside(int px, int py) =>
      (px - x).abs() < half - 2 && py > y + 2 && py < y + 38;
  canvas
    ..disc(x - 26, y + 12, 14, 9, _Art.sky, keep: inside)
    ..disc(x + 22, y + 30, 16, 8, _Art.leafLight, keep: inside)
    ..disc(x + 2, y + 10, 7, 5, _Art.leaf, keep: inside);
  for (final side in [-1, 1]) {
    canvas.box(x + side * half - 3, y - 4, 6, 48, _Art.paperDark);
  }
  for (var i = 0; i < min(route, 8); i++) {
    final (dx, dy) = _route[i];
    canvas.rect(x + dx, y + dy, 4, 4, _Art.ink);
  }
  if (route > 8) {
    for (var i = -6; i <= 6; i += 2) {
      canvas
        ..rect(x + 30 + i, y + 12 + i, 4, 4, _Art.red)
        ..rect(x + 30 + i, y + 12 - i, 4, 4, _Art.red);
    }
  }
}

const _route = [
  (-34, 30), (-26, 26), (-18, 28), (-10, 22), (-2, 26), (6, 20), //
  (14, 20), (20, 14),
];

/// O pergaminho em revisão; [done], linhas conferidas (0 a 5); [mark], 1 com o
/// erro na terceira, 2 com o selo.
void drawProof(PixelCanvas canvas, int x, int y, int done, int mark) {
  canvas.box(x - 34, y, 68, 60, _Art.paper);
  for (var i = 0; i < 5; i++) {
    final ly = y + 6 + i * 8;
    final wrong = mark == 1 && i == 2;
    canvas.rect(x - 28, ly, i.isEven ? 40 : 32, 2, wrong ? _Art.red : _Art.ink);
    if (wrong) canvas.rect(x - 28, ly + 4, 40, 2, _Art.red);
    if (i < done) {
      canvas
        ..rect(x + 18, ly, 2, 4, _Art.leaf)
        ..rect(x + 20, ly + 2, 2, 4, _Art.leaf)
        ..rect(x + 22, ly, 2, 4, _Art.leaf)
        ..rect(x + 24, ly - 2, 2, 4, _Art.leaf);
    }
  }
  if (mark == 2) {
    canvas
      ..disc(x + 22, y + 34, 10, 9, _Art.outline)
      ..disc(x + 22, y + 34, 8, 7, _Art.red)
      ..disc(x + 22, y + 34, 4, 3, _Art.elixirLight);
  }
}

/// O carimbo, com a base em [y].
void drawStamp(PixelCanvas canvas, int x, int y) {
  canvas.box(x - 4, y - 20, 8, 14, _Art.wood);
  canvas.box(x - 10, y - 6, 20, 6, _Art.red);
}

/// A moita; [eyes], quem espia de dentro.
void drawBush(PixelCanvas canvas, int x, int y, bool eyes) {
  const lumps = [
    (-18, 4, 13),
    (0, -6, 16),
    (18, 4, 13),
    (-8, 8, 14),
    (10, 8, 14),
  ];
  for (final (dx, dy, r) in lumps) {
    canvas.disc(x + dx, y + dy, r + 2, r + 2, _Art.outline);
  }
  for (final (dx, dy, r) in lumps) {
    canvas
      ..disc(x + dx, y + dy, r, r, _Art.leaf)
      ..disc(x + dx - 3, y + dy - 5, r * 0.45, r * 0.35, _Art.leafLight);
  }
  if (!eyes) return;
  for (final side in const [-8, 4]) {
    canvas
      ..rect(x + side - 2, y - 4, 8, 8, _Art.outline)
      ..rect(x + side, y - 2, 4, 4, _Art.emberLight);
  }
}

/// O mostrador; os ponteiros em graus.
void drawDial(PixelCanvas canvas, int x, int y, int hour, int minute) {
  canvas
    ..disc(x, y, 26, 26, _Art.outline)
    ..disc(x, y, 24, 24, _Art.gold)
    ..disc(x, y, 19, 19, _Art.white);
  for (var i = 0; i < 12; i++) {
    final a = i * pi / 6;
    canvas.rect(
      pixelSnap(x + sin(a) * 16 - 1),
      pixelSnap(y - cos(a) * 16 - 1),
      2,
      2,
      _Art.ink,
    );
  }
  for (final (deg, long, wide) in [(hour, 9, 4), (minute, 14, 2)]) {
    final a = deg * pi / 180;
    canvas.line(x, y, x + sin(a) * long, y - cos(a) * long, wide, _Art.outline);
  }
}

/// A mola que pulou, esticada em [long].
void drawSpring(PixelCanvas canvas, int x, int y, int long) {
  for (final (width, color) in [(6, _Art.outline), (2, _Art.steelLight)]) {
    for (var i = 0; i < 5; i++) {
      final a = i.isEven ? -6 : 6;
      canvas.line(
        x + a,
        y - long * i / 5,
        x - a,
        y - long * (i + 1) / 5,
        width,
        color,
      );
    }
  }
}

/// A estante do regente.
void drawStand(PixelCanvas canvas, int x, int y) {
  canvas
    ..rect(x - 3, y + 20, 6, 40, _Art.outline)
    ..rect(x - 1, y + 20, 2, 40, _Art.steel);
  canvas.box(x - 20, y, 40, 22, _Art.steelDark);
  canvas.rect(x - 16, y - 2, 32, 20, _Art.paper);
  for (var i = 0; i < 4; i++) {
    canvas
      ..rect(x - 14, y + 2 + i * 4, 28, 1, _Art.paperDark)
      ..rect(x - 12 + i * 7, y + 2 + (i * 5) % 11, 4, 4, _Art.ink);
  }
}

/// A pauta que ondula atrás dele, com as notas correndo; [swell], a altura da
/// onda.
void drawStaff(PixelCanvas canvas, int swell, int beat) {
  double wave(num x) => 34 + swell * sin(x / 128 * 2 * pi + beat * pi / 4);
  for (var line = 0; line < 5; line++) {
    for (var x = 0; x < 128; x += 2) {
      canvas.rect(x, pixelSnap(wave(x) + line * 8 - 16), 2, 2, _Art.magic);
    }
  }
  for (var i = 0; i < 4; i++) {
    final x = (i * 34 + beat * 4) % 136 - 4;
    final y = pixelSnap(wave(x) + (i * 13) % 24 - 10);
    canvas
      ..rect(x, y, 8, 6, _Art.magicLight)
      ..rect(x + 6, y - 14, 2, 16, _Art.magicLight)
      ..rect(x + 6, y - 14, 8, 4, _Art.magicLight);
  }
}

/// As pegadas no chão, da direita para a esquerda; [found], a coisa no fim.
void drawTracks(PixelCanvas canvas, int y, int count, bool flip) {
  canvas.box(-4, y, 136, 40, _Art.paperDark);
  canvas.rect(-4, y, 136, 3, _Art.paper);
  for (var i = 0; i < count; i++) {
    final x = 112 - i * 16;
    final px = flip ? 124 - x : x, py = y + (i.isEven ? 6 : 14);
    canvas
      ..rect(px, py + 2, 6, 4, _Art.ink)
      ..rect(px - 2, py - 1, 2, 2, _Art.ink)
      ..rect(px + 2, py - 2, 2, 2, _Art.ink)
      ..rect(px + 6, py - 1, 2, 2, _Art.ink);
  }
}

/// O olho enorme do outro lado da lente.
void drawLensEye(PixelCanvas canvas, int x, int y, bool open) {
  canvas
    ..disc(x, y, 18, 18, _Art.outline)
    ..disc(x, y, 15, 15, _Art.sky);
  if (!open) return canvas.rect(x - 10, y, 20, 4, _Art.outline);
  canvas
    ..disc(x, y, 12, 12, _Art.white)
    ..disc(x, y + 1, 6, 8, _Art.outline)
    ..rect(x - 4, y - 5, 4, 4, _Art.white);
}

/// O céu de dentro do livro, com a lua e o campo.
void drawTale(PixelCanvas canvas, int r) {
  canvas
    ..disc(64, 60, r, r, _Art.gold)
    ..disc(64, 60, r - 3, r - 3, _Art.sea);
  bool inside(int px, int py) =>
      pow(px - 64, 2) + pow(py - 60, 2) < pow(r - 4, 2);
  canvas
    ..disc(100, 24, 9, 9, _Art.emberLight, keep: inside)
    ..disc(64, 118, 70, 34, _Art.leaf, keep: inside);
}

/// O cano com mostrador; [needle], de 0 (vazando) a 6; o parafuso fica em
/// (x + 24, y + 8).
void drawPipe(PixelCanvas canvas, int x, int y, int needle, bool leak) {
  canvas.box(x - 40, y + 4, 90, 14, _Art.steel);
  canvas.rect(x - 40, y + 4, 90, 4, _Art.steelLight);
  canvas.box(x + 16, y, 16, 22, _Art.steelDark);
  canvas.disc(x + 24, y + 10, 5, 5, _Art.steelLight);
  canvas.box(x - 4, y + 18, 10, 30, _Art.steelDark);
  canvas
    ..disc(x - 14, y - 4, 16, 16, _Art.outline)
    ..disc(x - 14, y - 4, 13, 13, _Art.white);
  for (var i = 0; i <= 6; i++) {
    final a = pi + i * pi / 6;
    canvas.disc(
      x - 14 + cos(a) * 10,
      y - 4 + sin(a) * 10,
      2,
      2,
      i < 3 ? _Art.red : _Art.leaf,
    );
  }
  final a = pi + needle * pi / 6;
  canvas.line(
    x - 14,
    y - 2,
    x - 14 + cos(a) * 9,
    y - 2 + sin(a) * 9,
    2,
    _Art.outline,
  );
  if (!leak) return;
  // Esguicha para os dois lados e cai em arco.
  for (final side in const [-1, 1]) {
    for (var i = 0; i < 6; i++) {
      final cy = y + 2 - i * 9 + i * i * 1.7;
      canvas.disc(x + 24 + side * (10 + i * 5), cy, 3, 3, _Art.sky);
      if (i.isEven) {
        canvas.rect(
          pixelSnap(x + 24 + side * (7 + i * 4)),
          pixelSnap(cy - 7),
          2,
          2,
          _Art.white,
        );
      }
    }
  }
}

/// A mira da câmera, com os cantos a [r] do meio.
void drawFinder(PixelCanvas canvas, int r) {
  for (final (sx, sy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
    final x = 64 + sx * r, y = 62 + sy * r;
    canvas
      ..rect(sx < 0 ? x : x - 14, y - 2, 14, 4, _Art.white)
      ..rect(x - 2, sy < 0 ? y : y - 14, 4, 14, _Art.white);
  }
}

/// O painel do cubo; [bars], de 0 a 6; [state], 1 erro, 2 certo.
void drawPanel(PixelCanvas canvas, int x, int y, int bars, int state) {
  final edge = state == 1 ? _Art.red : (state == 2 ? _Art.potion : _Art.gem);
  canvas
    ..rect(x - 26, y, 52, 40, edge)
    ..rect(x - 24, y + 2, 48, 36, _Art.night)
    ..rect(x - 22, y + 4, 20, 2, edge)
    ..rect(x + 4, y + 4, 6, 2, edge);
  for (var i = 0; i < bars; i++) {
    final h = 6 + (i * 7) % 11 + i * 2;
    final bad = state == 1 && i == 3;
    canvas.rect(x - 21 + i * 7, y + 36 - h, 5, h, bad ? _Art.red : edge);
  }
}

/// A onda que leva o castelo, com a crista em [y].
void drawWave(PixelCanvas canvas, int y, int beat) {
  for (var x = 0; x < 128; x += 2) {
    final top = pixelSnap(y + 4 * sin((x + beat * 16) / 128 * 4 * pi));
    canvas
      ..rect(x, top, 2, 128 - top, _Art.sea)
      ..rect(x, top, 2, 4, _Art.white);
  }
}

/// A bola do besouro; [gold], quando vira tesouro.
void drawBall(PixelCanvas canvas, int x, int y, int r, int beat, bool gold) {
  canvas
    ..disc(x, y, r + 2, r + 2, _Art.outline)
    ..disc(x, y, r, r, gold ? _Art.gold : _Art.wood);
  for (var i = 0; i < 3; i++) {
    final a = beat * pi / 4 + i * 2 * pi / 3;
    canvas.disc(
      x + cos(a) * r * 0.55,
      y + sin(a) * r * 0.55,
      r * 0.22,
      r * 0.22,
      gold ? _Art.emberLight : _Art.paperDark,
    );
  }
}

/// A muda; [stage], de 0 (terra) a 5 (flor aberta).
void drawPlant(PixelCanvas canvas, int x, int stage) {
  canvas.box(x - 12, 114, 24, 16, _Art.emberDark);
  canvas.rect(x - 14, 112, 28, 6, _Art.ember);
  if (stage == 0) return;
  final top = 112 - stage * 6;
  canvas
    ..rect(x - 2, top - 2, 6, 114 - top, _Art.outline)
    ..rect(x, top, 2, 112 - top, _Art.leafLight);
  if (stage > 1) canvas.disc(x + 6, top + 8, 6, 3, _Art.leafLight);
  if (stage > 2) canvas.disc(x - 6, top + 14, 6, 3, _Art.leafLight);
  if (stage > 3) {
    final r = stage > 4 ? 6 : 3;
    canvas.disc(x + 1, top, r * 2.0, r * 2.0, _Art.outline);
    for (var i = 0; i < 6; i++) {
      final a = i * pi / 3;
      canvas.disc(
        x + 1 + cos(a) * r,
        top + sin(a) * r,
        r * 0.8,
        r * 0.8,
        _Art.elixirLight,
      );
    }
    canvas.disc(x + 1, top, r * 0.6, r * 0.6, _Art.gold);
  }
}

/// O arco-íris, atrás; [grown], de 0 a 1 do arco.
void drawRainbow(PixelCanvas canvas, double grown) {
  for (final (i, color) in const [
    _Art.red, _Art.ember, _Art.emberLight, _Art.potion, _Art.sky, _Art.magic, //
  ].indexed) {
    final r = 62.0 - i * 4;
    for (var k = 0; k < 90 * grown; k++) {
      final a = pi + k * pi / 90;
      canvas.rect(
        pixelSnap(64 + cos(a) * r),
        pixelSnap(72 + sin(a) * r),
        4,
        4,
        color,
      );
    }
  }
}

/// A chuva sobre a muda.
void drawRain(PixelCanvas canvas, int x, int y, int beat) {
  for (var i = 0; i < 7; i++) {
    final fall = (beat * 6 + i * 11) % 26;
    canvas.rect(x - 15 + i * 5, y + fall, 2, 5, _Art.sky);
  }
}

/// O fogo que o dragão sopra para a esquerda, com o alcance [long].
void drawBreath(PixelCanvas canvas, int x, int y, int long, int beat) {
  for (final (shrink, color) in [
    (0, _Art.emberDark),
    (3, _Art.ember),
    (6, _Art.emberLight),
  ]) {
    for (var i = 0; i < long; i += 4) {
      final r = 3 + i * 0.28 - shrink * i / max(1, long);
      final wag = beat.isEven == (i % 8 == 0) ? 1 : -1;
      if (i > long - shrink * 2) continue;
      canvas.disc(x - i, y + i * 0.35 + wag, r, r, color);
    }
  }
}

/// As bolhas que sobem.
void drawBubbles(PixelCanvas canvas, int beat) {
  for (var i = 0; i < 6; i++) {
    final age = (beat + i * 3) % 12;
    final x = 10 + (i * 43) % 110, y = 122 - age * 10;
    final r = 3 + i % 3;
    canvas
      ..disc(x, y, r + 1, r + 1, _Art.sky)
      ..disc(x, y, r - 1, r - 1, _Art.sea)
      ..rect(x - 2, y - 2, 2, 2, _Art.white);
  }
}

/// Os esporos que saem do chapéu e pousam.
void drawSpores(PixelCanvas canvas, int beat) {
  for (var i = 0; i < 12; i++) {
    final side = i.isEven ? -1 : 1;
    final age = beat - i % 3;
    if (age < 0) continue;
    final x = 64 + side * (26 + age * 4 + (i * 7) % 13);
    final y = 44 + age * 9 + (i * 11) % 17;
    if (y > 124) continue;
    canvas.rect(
      pixelSnap(x),
      pixelSnap(y),
      4,
      4,
      i % 3 == 0 ? _Art.white : _Art.leafLight,
    );
  }
}

/// A constelação em volta dele: [lit] estrelas ligadas, de 0 a 9.
void drawConstellation(PixelCanvas canvas, int lit) {
  const stars = [
    (14, 86), (10, 62), (22, 44), (18, 26), (40, 12), //
    (88, 10), (106, 28), (114, 50), (116, 78),
  ];
  for (var i = 0; i < stars.length; i++) {
    final (x, y) = stars[i];
    if (i > 0 && i < lit) {
      canvas.line(stars[i - 1].$1, stars[i - 1].$2, x, y, 2, _Art.gold);
    }
  }
  for (final (i, (x, y)) in stars.indexed) {
    final on = i < lit;
    canvas.disc(
      x,
      y,
      on ? 5 : 3,
      on ? 5 : 3,
      on ? _Art.emberLight : _Art.magicLight,
    );
    if (on) canvas.rect(x - 1, y - 1, 2, 2, _Art.white);
  }
}

/// O fio do carretel às agulhas, ou o nó que ele deu.
void drawThread(PixelCanvas canvas, int x, int y, int toX, int toY) {
  final sag = (x - toX).abs() / 5;
  var (px, py) = (x.toDouble(), y.toDouble());
  for (var i = 1; i <= 8; i++) {
    final t = i / 8;
    final nx = x + (toX - x) * t, ny = y + (toY - y) * t + sag * sin(t * pi);
    canvas.line(px, py, nx, ny, 2, _Art.sky);
    (px, py) = (nx, ny);
  }
}

void drawTangle(PixelCanvas canvas, int x, int y, int beat) {
  for (var i = 0; i < 22; i++) {
    final a = i * 1.9 + beat, b = (i + 1) * 1.9 + beat;
    final r = 8 + i % 4 * 4, q = 8 + (i + 1) % 4 * 4;
    canvas.line(
      x + cos(a) * r,
      y + sin(a) * r * 0.8,
      x + cos(b) * q,
      y + sin(b) * q * 0.8,
      2,
      i.isEven ? _Art.sky : _Art.sea,
    );
  }
}
