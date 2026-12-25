import 'dart:math';
import 'dart:ui' show Color;

import '../../../theme/egeon_pixel_art.dart';
import 'pixel_canvas.dart';

typedef _Art = EgeonPixelArt;

void _ball(PixelCanvas canvas, num x, num y, num r, Color color) => canvas
  ..disc(x, y, r + 2, r + 2, _Art.outline)
  ..disc(x, y, r, r, color);

/// A árvore da druida; [stage], de 0 (montinho de terra) a 6 (com frutas).
void drawTree(PixelCanvas canvas, int x, int stage) {
  canvas
    ..disc(x, 126, 22, 8, _Art.outline)
    ..disc(x, 127, 20, 7, _Art.wood);
  if (stage == 0) return;
  final top = 120 - stage * 7;
  final w = stage < 3 ? 2 : 6;
  canvas
    ..rect(x - w ~/ 2 - 2, top, w + 4, 122 - top, _Art.outline)
    ..rect(x - w ~/ 2, top, w, 122 - top, stage < 3 ? _Art.leaf : _Art.wood);
  if (stage < 3) {
    for (final side in const [-1, 1]) {
      canvas
        ..disc(x + side * 6, top + 2, 7, 5, _Art.outline)
        ..disc(x + side * 6, top + 2, 5, 3, _Art.leafLight);
    }
    return;
  }
  final r = stage * 2.0;
  final lumps = [(-r, 2.0, r), (r, 2.0, r), (0.0, -r * 0.8, r * 1.2)];
  for (final (dx, dy, own) in lumps) {
    canvas.disc(x + dx, top + dy, own + 2, own + 2, _Art.outline);
  }
  for (final (dx, dy, own) in lumps) {
    canvas
      ..disc(x + dx, top + dy, own, own, _Art.leaf)
      ..disc(x + dx - 2, top + dy - 3, own * 0.5, own * 0.4, _Art.leafLight);
  }
  if (stage < 6) return;
  for (final (dx, dy) in const [(-14, 2), (-2, -14), (10, -2), (0, 4)]) {
    canvas.rect(x + dx, top + dy, 4, 4, _Art.red);
  }
}

/// Flocos sobre a flor.
void drawSnow(PixelCanvas canvas, int x, int y, int beat) {
  for (var i = 0; i < 9; i++) {
    final fall = (beat * 4 + i * 17) % 52;
    final sway = (beat + i) % 4 < 2 ? 0 : 2;
    final side = i % 3 == 0 ? 4 : 2;
    canvas.rect(x - 22 + i * 5 + sway, y + fall, side, side, _Art.white);
  }
}

/// O buraco no ar, com o giro de dentro.
void drawPortal(PixelCanvas canvas, int x, int y, int r, int beat) {
  canvas
    ..disc(x, y, r + 4, r + 4, _Art.outline)
    ..disc(x, y, r + 2, r + 2, _Art.magic)
    ..disc(x, y, r - 2, r - 2, _Art.night);
  for (var i = 0; i < 18; i++) {
    final a = i * 0.7 + beat * pi / 4;
    final far = (r - 4) * i / 18;
    canvas.rect(
      pixelSnap(x + cos(a) * far),
      pixelSnap(y + sin(a) * far),
      2,
      2,
      i.isEven ? _Art.magicLight : _Art.nightLight,
    );
  }
}

/// O bloco que só diminui; [side], a largura.
void drawBlock(PixelCanvas canvas, int x, int side) {
  final top = 128 - side * 5 ~/ 6;
  canvas.box(x - side ~/ 2, top, side, 40, _Art.stone);
  canvas
    ..rect(x - side ~/ 2, top, side, 4, _Art.stoneLight)
    ..rect(x + side ~/ 2 - 4, top + 4, 4, 40, _Art.stoneDark);
}

/// O fio dos passarinhos, atrás dele.
void drawWire(PixelCanvas canvas, int y) {
  for (var x = 0; x < 128; x += 2) {
    canvas.rect(x, pixelSnap(y + 3 * sin(x / 128 * pi)), 2, 2, _Art.steelLight);
  }
}

/// O metrônomo; [degrees], a inclinação da haste.
void drawMetronome(PixelCanvas canvas, int x, int degrees) {
  for (final (grow, color) in [(2, _Art.outline), (0, _Art.wood)]) {
    for (var row = 0; row < 44; row += 2) {
      final half = 6 + row * 14 ~/ 44 + grow;
      canvas.rect(x - half, 82 + row - grow, half * 2, 2 + grow * 2, color);
    }
  }
  canvas.rect(x - 8, 98, 16, 18, _Art.paper);
  final a = degrees * pi / 180;
  final tx = x + sin(a) * 42, ty = 116 - cos(a) * 42;
  canvas
    ..line(x, 116, tx, ty, 6, _Art.outline)
    ..line(x, 116, tx, ty, 2, _Art.steelLight);
  _ball(canvas, x + sin(a) * 30, 116 - cos(a) * 30, 4, _Art.gold);
}

/// O muro que ela pinta atrás de si; [stage], de 0 (cru) a 6.
void drawMural(PixelCanvas canvas, int stage) {
  canvas.box(4, 6, 120, 126, _Art.paper);
  bool inside(int px, int py) => px >= 4 && px < 124 && py >= 6;
  for (var row = 0; row < 8; row++) {
    canvas.rect(4, 20 + row * 14, 120, 2, _Art.paperDark);
  }
  if (stage > 0) canvas.rect(4, 6, 120, 70, _Art.sky);
  if (stage > 1) {
    canvas
      ..disc(104, 26, 18, 18, _Art.ember, keep: inside)
      ..disc(104, 26, 13, 13, _Art.emberLight, keep: inside);
  }
  if (stage > 2) canvas.disc(16, 100, 46, 40, _Art.leaf, keep: inside);
  if (stage > 3) canvas.disc(116, 108, 44, 40, _Art.elixir, keep: inside);
  if (stage > 4) {
    canvas
      ..disc(20, 28, 13, 6, _Art.white, keep: inside)
      ..disc(28, 23, 9, 6, _Art.white, keep: inside);
  }
  if (stage > 5) {
    for (final (x, y) in const [(12, 74), (30, 66), (116, 78), (102, 88)]) {
      for (final (dx, dy) in const [(-4, 0), (4, 0), (0, -4), (0, 4)]) {
        canvas.rect(x + dx, y + dy, 4, 4, _Art.red);
      }
      canvas.rect(x, y, 4, 4, _Art.gold);
    }
  }
}

const _brews = [_Art.potion, _Art.elixir, _Art.sea, _Art.gold];

/// O béquer; [level], de 0 a 4; [brew], a cor da mistura.
void drawBeaker(PixelCanvas canvas, int x, int level, int brew) {
  canvas
    ..rect(x - 18, 82, 36, 6, _Art.outline)
    ..rect(x - 16, 84, 32, 48, _Art.outline)
    ..rect(x - 16, 84, 32, 2, _Art.white)
    ..rect(x - 14, 88, 28, 38, _Art.steelLight);
  final h = level * 8;
  canvas
    ..rect(x - 14, 126 - h, 28, h, _brews[brew])
    ..rect(x - 10, 92, 2, 26, _Art.white);
  for (var i = 0; i < 3; i++) {
    canvas.rect(x + 6, 98 + i * 8, 6, 2, _Art.outline);
  }
}

/// A fogueira.
void drawCampfire(PixelCanvas canvas, int x, int beat) {
  final tall = const [0, 4, 6, 2][beat % 4];
  final wag = beat % 4 < 2 ? -2 : 2;
  for (final (grow, a, b) in [
    (2, _Art.outline, _Art.outline),
    (0, _Art.ember, _Art.emberLight),
  ]) {
    canvas
      ..disc(x, 108, 13 + grow, 13 + grow, a)
      ..disc(x + wag, 96 - tall / 2, 7 + grow, 12 + tall / 2 + grow, a)
      ..disc(x - 9, 102, 4 + grow, 9 + grow, a)
      ..disc(x + 9, 103, 4 + grow, 8 + grow, a)
      ..disc(x, 110, 7, 9, b);
  }
  for (final side in const [-1, 1]) {
    canvas
      ..line(x - side * 16, 124, x + side * 16, 116, 8, _Art.outline)
      ..line(x - side * 16, 124, x + side * 16, 116, 4, _Art.wood);
  }
}

/// O barril de têmpera, com a água na boca.
void drawBarrel(PixelCanvas canvas, int x) {
  canvas.box(x - 18, 98, 36, 34, _Art.wood);
  canvas
    ..rect(x - 18, 104, 36, 4, _Art.steel)
    ..rect(x - 18, 120, 36, 4, _Art.steel)
    ..disc(x, 98, 20, 6, _Art.outline)
    ..disc(x, 98, 17, 4, _Art.sea)
    ..rect(x - 10, 97, 8, 2, _Art.white);
}

/// O robozinho; [stage], de 0 (só as pernas) a 3 (com cabeça); [mood], 0
/// desligado, 1 em pane, 2 aceso, 3 acenando.
void drawRobot(PixelCanvas canvas, int x, int y, int stage, int mood) {
  for (final side in const [-10, 4]) {
    canvas.box(x + side, y - 10, 6, 10, _Art.steelDark);
  }
  if (stage < 1) return;
  if (stage > 1) {
    canvas.box(x - 22, y - 30, 6, 14, _Art.steelDark);
    canvas.box(x + 16, y - (mood == 3 ? 46 : 30), 6, 14, _Art.steelDark);
  }
  canvas.box(x - 14, y - 34, 28, 24, _Art.steel);
  canvas
    ..rect(x - 14, y - 34, 28, 4, _Art.steelLight)
    ..disc(x, y - 20, 7, 7, _Art.outline);
  if (mood > 0) canvas.disc(x, y - 20, 5, 5, _Art.gold);
  if (stage < 3) return;
  canvas
    ..rect(x - 1, y - 66, 2, 10, _Art.outline)
    ..rect(x - 3, y - 68, 6, 6, mood == 1 ? _Art.red : _Art.gold);
  canvas.box(x - 12, y - 56, 24, 18, _Art.steelLight);
  final lit = switch (mood) {
    0 => _Art.steelDark,
    1 => _Art.red,
    _ => _Art.potion,
  };
  canvas.rect(x - 9, y - 52, 18, 10, _Art.outline);
  for (final side in const [-7, 3]) {
    canvas.rect(x + side, y - 50, 4, mood > 1 ? 6 : 4, lit);
  }
}

/// A roda; [bolts], quantos parafusos estão firmes (0 a 4).
void drawWheel(PixelCanvas canvas, int x, int y, int bolts, int degrees) {
  canvas
    ..disc(x, y, 28, 28, _Art.outline)
    ..disc(x, y, 26, 26, _Art.steelDark)
    ..disc(x, y, 18, 18, _Art.outline)
    ..disc(x, y, 16, 16, _Art.steelLight);
  for (var i = 0; i < 4; i++) {
    final a = degrees * pi / 180 + i * pi / 2;
    canvas
      ..line(x, y, x + cos(a) * 16, y + sin(a) * 16, 4, _Art.steel)
      ..disc(
        x + cos(a) * 10,
        y + sin(a) * 10,
        4,
        4,
        i < bolts ? _Art.gold : _Art.outline,
      )
      ..disc(x + cos(a) * 22, y + sin(a) * 22, 2, 2, _Art.steel);
  }
  canvas.disc(x, y, 4, 4, _Art.outline);
}

/// A lente vista de perto: o fundo onde o bichinho aparece grande.
void drawLoupe(PixelCanvas canvas, int x, int y) => canvas
  ..disc(x, y, 24, 24, _Art.outline)
  ..disc(x, y, 22, 22, _Art.steelLight)
  ..disc(x, y, 19, 19, _Art.white);

const _heart = [
  (0, -8), (6, -16), (14, -18), (21, -12), (22, -2), (16, 7), (8, 15), //
  (0, 22), (-8, 15), (-16, 7), (-22, -2), (-21, -12), (-14, -18), (-6, -16),
];

/// Os vaga-lumes: [count], quantos; [gather], de 0 (soltos) a 4 (em coração),
/// nas centenas de [state], e o passo no resto.
void drawFireflies(PixelCanvas canvas, int x, int y, int count, int state) {
  final gather = state ~/ 100 / 4, beat = state % 100;
  for (var i = 0; i < count; i++) {
    final a = beat * pi / 12 + i * 2.4;
    // Pela beirada: no meio está o rosto.
    final looseX = 64 + cos(a) * (50 + i % 3 * 4);
    final looseY = 62 + sin(a) * (50 + i % 3 * 4);
    final (hx, hy) = _heart[i];
    final px = looseX + (x + hx - looseX) * gather;
    final py = looseY + (y + hy - looseY) * gather;
    canvas
      ..disc(px, py, 5, 5, _Art.outline)
      ..disc(px, py, 4, 4, _Art.gold)
      ..disc(px, py, 2, 2, _Art.white);
  }
}

/// A pilha de papel, uma folha a cada 5 pixels.
void drawPile(PixelCanvas canvas, int x, int count) {
  for (var i = 0; i < count; i++) {
    final dx = (i * 5) % 3 * 2 - 2;
    canvas.box(x - 18 + dx, 121 - i * 5, 36, 3, _Art.paper);
  }
}
