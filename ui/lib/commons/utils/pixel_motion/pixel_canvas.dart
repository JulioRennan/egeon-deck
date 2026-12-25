import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Color;

import '../../../theme/egeon_pixel_art.dart';
import 'pixel_pose.dart';
import 'pixel_sprite.dart';

/// O pixel da arte, e o quadrado maior dos efeitos que têm de se ver a 40 px.
const pixelDot = 2;
const pixelCell = 4;

int pixelSnap(num v) => (v / pixelDot).round() * pixelDot;

/// Um número de 0 a 1 que é sempre o mesmo para o mesmo lugar: o pó e as
/// fatias não podem mudar de uma execução para outra.
double pixelNoise(int x, int y, [int seed = 0]) {
  var h = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  return ((h ^ (h >> 16)) & 0xffff) / 0x10000;
}

/// Onde um quadro é pintado: quadrados inteiros, sem suavizar.
class PixelCanvas {
  PixelCanvas(int tint)
    : r = (tint >> 16) & 0xff,
      g = (tint >> 8) & 0xff,
      b = tint & 0xff;

  final rgba = Uint8List(PixelSprite.size * PixelSprite.size * 4);

  /// A cor do estado.
  final int r, g, b;

  Color get tint => Color.fromARGB(255, r, g, b);

  void _tinted(int x, int y, int side, double light) {
    int mix(int v) =>
        (light >= 0 ? v + (255 - v) * light : v * (1 + light)).round();
    _fill(x, y, side, side, mix(r), mix(g), mix(b));
  }

  void _fill(int x, int y, int w, int h, int r, int g, int b) {
    final right = min(PixelSprite.size, x + w);
    for (var i = max(0, y); i < min(PixelSprite.size, y + h); i++) {
      for (var j = max(0, x); j < right; j++) {
        final at = (i * PixelSprite.size + j) * 4;
        rgba[at] = r;
        rgba[at + 1] = g;
        rgba[at + 2] = b;
        rgba[at + 3] = 255;
      }
    }
  }

  void rect(int x, int y, int w, int h, Color color) {
    final c = color.toARGB32();
    _fill(x, y, w, h, (c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff);
  }

  /// Um retângulo com o contorno escuro por fora.
  void box(int x, int y, int w, int h, Color color) => this
    ..rect(x - 2, y - 2, w + 4, h + 4, EgeonPixelArt.outline)
    ..rect(x, y, w, h, color);

  /// Uma elipse em pixels da arte. [keep] escolhe quais entram.
  void disc(
    num cx,
    num cy,
    num rx,
    num ry,
    Color color, {
    bool Function(int x, int y)? keep,
  }) {
    if (rx <= 0 || ry <= 0) return;
    int even(num v) => (v / pixelDot).floor() * pixelDot;
    for (var y = even(cy - ry); y < cy + ry; y += pixelDot) {
      for (var x = even(cx - rx); x < cx + rx; x += pixelDot) {
        final dx = (x + 1 - cx) / rx, dy = (y + 1 - cy) / ry;
        if (dx * dx + dy * dy > 1 || (keep != null && !keep(x, y))) continue;
        rect(x, y, pixelDot, pixelDot, color);
      }
    }
  }

  void line(num x0, num y0, num x1, num y1, int width, Color color) {
    final steps = max(1, max((x1 - x0).abs(), (y1 - y0).abs()) ~/ pixelDot);
    for (var i = 0; i <= steps; i++) {
      final x = x0 + (x1 - x0) * i / steps, y = y0 + (y1 - y0) * i / steps;
      rect(
        pixelSnap(x - width / 2),
        pixelSnap(y - width / 2),
        width,
        width,
        color,
      );
    }
  }

  /// Um desenho pequeno em letras, uma por quadrado, com contorno: centrado em
  /// [x] e de pé em [y].
  void art(List<String> rows, int x, int y, {int cell = 2}) {
    final left = pixelSnap(x - rows.first.length * cell / 2);
    final top = pixelSnap(y - rows.length * cell);
    for (final outline in const [true, false]) {
      for (final (i, row) in rows.indexed) {
        for (var j = 0; j < row.length; j++) {
          if (row[j] == '.') continue;
          final px = left + j * cell, py = top + i * cell;
          outline
              ? rect(px - 2, py - 2, cell + 4, cell + 4, EgeonPixelArt.outline)
              : rect(px, py, cell, cell, _letters[row[j]]!);
        }
      }
    }
  }

  static const _letters = {
    'k': EgeonPixelArt.outline,
    'w': EgeonPixelArt.white,
    'd': EgeonPixelArt.steelDark,
    'g': EgeonPixelArt.steel,
    's': EgeonPixelArt.steelLight,
    'r': EgeonPixelArt.red,
    'o': EgeonPixelArt.ember,
    'y': EgeonPixelArt.emberLight,
    'G': EgeonPixelArt.gold,
    'b': EgeonPixelArt.wood,
    't': EgeonPixelArt.stone,
    'T': EgeonPixelArt.stoneLight,
    'c': EgeonPixelArt.gem,
    'l': EgeonPixelArt.leaf,
    'L': EgeonPixelArt.leafLight,
    'm': EgeonPixelArt.elixir,
    'M': EgeonPixelArt.elixirLight,
    'v': EgeonPixelArt.magic,
    'V': EgeonPixelArt.magicLight,
    'a': EgeonPixelArt.smokeDark,
    'A': EgeonPixelArt.smoke,
    'p': EgeonPixelArt.paper,
    'P': EgeonPixelArt.paperDark,
    'S': EgeonPixelArt.sea,
    'B': EgeonPixelArt.sky,
  };

  void cross(int x, int y, {required bool light, required bool small}) {
    final tone = light ? 0.65 : 0.0;
    _tinted(x, y, pixelCell, tone);
    if (small) return;
    for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
      _tinted(x + dx * pixelCell, y + dy * pixelCell, pixelCell, tone);
    }
  }

  /// O sinal sobre um contorno escuro: tem de se ler em cima de qualquer
  /// chapéu.
  void glyph(PoseGlyph glyph, int x, int y) {
    for (final outline in [true, false]) {
      for (var row = 0; row < glyph.rows.length; row++) {
        for (var col = 0; col < glyph.rows[row].length; col++) {
          if (glyph.rows[row][col] != '#') continue;
          final grow = outline ? pixelDot : 0;
          final px = x + col * glyph.cell - grow;
          final py = y + row * glyph.cell - grow;
          final side = glyph.cell + grow * 2;
          // O cinza do parado some no fundo escuro do app: o "z" é branco.
          if (glyph == PoseGlyph.zed) {
            rect(
              px,
              py,
              side,
              side,
              outline ? EgeonPixelArt.outline : EgeonPixelArt.white,
            );
          } else {
            _tinted(px, py, side, outline ? -0.85 : 0.15);
          }
        }
      }
    }
  }
}
