import 'dart:math';
import 'dart:typed_data';

import '../../../../theme/egeon_duo_art.dart';

/// Um número de 0 a 1 que é sempre o mesmo para a mesma semente: o quadro 40
/// tem de ser igual toda vez que passa.
double duoNoise(int a, [int b = 0, int c = 0]) {
  var h = (a * 7919 + b * 104729 + c * 1299709 + 12345) & 0x3fffffff;
  h = ((h ^ (h >> 11)) * 40503) & 0x3fffffff;
  h = ((h ^ (h >> 7)) * 30011) & 0x3fffffff;
  return ((h ^ (h >> 13)) & 0xffff) / 0x10000;
}

int duoGray(int r, int g, int b) =>
    (40 + (r * .3 + g * .55 + b * .15) * .72).round();

int duoMix(int a, int b, double t) {
  int of(int shift) {
    final from = (a >> shift) & 0xff, to = (b >> shift) & 0xff;
    return (from + (to - from) * t).round().clamp(0, 255) << shift;
  }

  return of(16) | of(8) | of(0);
}

class _Layer {
  final rgba = Uint8List(DuoStage.size * DuoStage.size * 4);
  int left = DuoStage.size, top = DuoStage.size, right = 0, bottom = 0;
  int originX = 0, originY = 0;

  bool get isEmpty => right <= left;

  void wipe() {
    for (var y = top; y < bottom; y++) {
      final row = y * DuoStage.size;
      rgba.fillRange((row + left) * 4, (row + right) * 4, 0);
    }
    left = top = DuoStage.size;
    right = bottom = 0;
  }

  void touch(int x, int y) {
    if (x < left) left = x;
    if (y < top) top = y;
    if (x >= right) right = x + 1;
    if (y >= bottom) bottom = y + 1;
  }

  void blend(int x, int y, int r, int g, int b, double a) {
    if (x < 0 || y < 0 || x >= DuoStage.size || y >= DuoStage.size) return;
    if (a <= 0) return;
    final at = (y * DuoStage.size + x) * 4;
    touch(x, y);
    final under = rgba[at + 3] / 255;
    if (a >= 1 || under == 0) {
      rgba[at] = r;
      rgba[at + 1] = g;
      rgba[at + 2] = b;
      rgba[at + 3] = a >= 1 ? 255 : (a * 255).round();
      return;
    }
    final out = a + under * (1 - a);
    int over(int c, int d) => ((c * a + d * under * (1 - a)) / out).round();
    rgba[at] = over(r, rgba[at]);
    rgba[at + 1] = over(g, rgba[at + 1]);
    rgba[at + 2] = over(b, rgba[at + 2]);
    rgba[at + 3] = (out * 255).round();
  }
}

/// Onde a cena é pintada: 92 por 92, a grade do rosto do Duo. Cada objeto se
/// desenha em volta da sua própria origem e entra no palco com [put].
class DuoStage {
  static const size = 92;
  static const _middle = size ~/ 2;

  final _layers = [_Layer()];
  final _spare = <_Layer>[];

  _Layer get _on => _layers.last;

  Uint8List get rgba => _layers.first.rgba;

  /// Onde começa a camada em uso, para quem a preenche ponto a ponto.
  int get left => -_on.originX;
  int get top => -_on.originY;

  void clear() => _layers.first.wipe();

  void dot(num x, num y, int color, [double alpha = 1]) => _on.blend(
    x.round() + _on.originX,
    y.round() + _on.originY,
    (color >> 16) & 0xff,
    (color >> 8) & 0xff,
    color & 0xff,
    alpha,
  );

  void rect(num x, num y, num w, num h, int color, [double alpha = 1]) {
    final left = x.round(), top = y.round();
    for (var j = top; j < top + h.round(); j++) {
      for (var i = left; i < left + w.round(); i++) {
        dot(i, j, color, alpha);
      }
    }
  }

  /// Uma elipse com o centro no meio de um pixel.
  void disc(
    num cx,
    num cy,
    num rx,
    num ry,
    int color, {
    double alpha = 1,
    bool Function(int x, int y)? keep,
  }) {
    if (rx <= 0 || ry <= 0) return;
    // Um raio inteiro deixa um pixel solto em cada ponta.
    final full = min(rx, ry) >= 5 ? .97 : 1;
    for (var y = (cy - ry).ceil(); y <= cy + ry; y++) {
      for (var x = (cx - rx).ceil(); x <= cx + rx; x++) {
        final dx = (x - cx) / rx, dy = (y - cy) / ry;
        if (dx * dx + dy * dy > full) continue;
        if (keep != null && !keep(x, y)) continue;
        dot(x, y, color, alpha);
      }
    }
  }

  void ring(num cx, num cy, num r, num width, int color, {double alpha = 1}) {
    final inner = r - width, outer = r >= 5 ? r - .2 : r;
    for (var y = (cy - r).ceil(); y <= cy + r; y++) {
      for (var x = (cx - r).ceil(); x <= cx + r; x++) {
        final d = sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
        if (d <= outer && d > inner) dot(x, y, color, alpha);
      }
    }
  }

  void line(
    num x0,
    num y0,
    num x1,
    num y1,
    int color, {
    num width = 1,
    double alpha = 1,
  }) {
    final steps = max(1, max((x1 - x0).abs(), (y1 - y0).abs()).ceil());
    for (var i = 0; i <= steps; i++) {
      final x = x0 + (x1 - x0) * i / steps, y = y0 + (y1 - y0) * i / steps;
      width <= 1
          ? dot(x, y, color, alpha)
          : disc(x, y, width / 2, width / 2, color, alpha: alpha);
    }
  }

  void path(List<(num, num)> points, int color, {num width = 1}) {
    for (var i = 1; i < points.length; i++) {
      final (x0, y0) = points[i - 1];
      final (x1, y1) = points[i];
      line(x0, y0, x1, y1, color, width: width);
    }
  }

  void poly(List<(num, num)> points, int color, {double alpha = 1}) {
    final ys = points.map((p) => p.$2);
    for (var y = ys.reduce(min).floor(); y <= ys.reduce(max); y++) {
      final cuts = <double>[];
      for (var i = 0; i < points.length; i++) {
        final (x0, y0) = points[i];
        final (x1, y1) = points[(i + 1) % points.length];
        if ((y0 <= y) == (y1 <= y)) continue;
        cuts.add(x0 + (y - y0) * (x1 - x0) / (y1 - y0));
      }
      cuts.sort();
      for (var i = 0; i + 1 < cuts.length; i += 2) {
        for (var x = cuts[i].round(); x < cuts[i + 1].round(); x++) {
          dot(x, y, color, alpha);
        }
      }
    }
  }

  /// Um desenho em letras, de pé em ([x], [y]) e centrado.
  void art(List<String> rows, {num x = 0, num y = 0, int cell = 1}) {
    final left = (x - rows.first.length * cell / 2).round();
    final top = (y - rows.length * cell).round();
    for (final (j, row) in rows.indexed) {
      for (var i = 0; i < row.length; i++) {
        final color = EgeonDuoArt.letters[row[i]];
        if (color == null) continue;
        rect(left + i * cell, top + j * cell, cell, cell, color);
      }
    }
  }

  /// Desenha um objeto à parte e o põe no palco. O contorno é a cor do próprio
  /// objeto escurecida, como no rosto; por isso sai depois do giro.
  void put(
    void Function() draw, {
    num x = 0,
    num y = 0,
    double turn = 0,
    double scale = 1,
    double? scaleX,
    double alpha = 1,
    bool outline = true,
    bool Function(int x, int y)? keep,
  }) {
    final layer = _spare.isEmpty ? _Layer() : _spare.removeLast();
    layer
      ..originX = _middle
      ..originY = _middle;
    _layers.add(layer);
    draw();
    var drawn = _layers.removeLast();
    var dx = x.round(), dy = y.round();
    final wide = scaleX ?? scale;
    if (turn != 0 || scale != 1 || wide != 1) {
      drawn = _transformed(drawn, turn, wide, scale);
    }
    if (outline) _outline(drawn);
    dx += _on.originX - _middle;
    dy += _on.originY - _middle;
    final under = _on;
    for (var j = drawn.top; j < drawn.bottom; j++) {
      for (var i = drawn.left; i < drawn.right; i++) {
        final at = (j * size + i) * 4;
        final a = drawn.rgba[at + 3];
        if (a == 0) continue;
        if (keep != null &&
            !keep(i + dx - under.originX, j + dy - under.originY)) {
          continue;
        }
        under.blend(
          i + dx,
          j + dy,
          drawn.rgba[at],
          drawn.rgba[at + 1],
          drawn.rgba[at + 2],
          a / 255 * alpha,
        );
      }
    }
    drawn.wipe();
    _spare.add(drawn);
  }

  _Layer _transformed(_Layer from, double turn, double sx, double sy) {
    final to = _spare.isEmpty ? _Layer() : _spare.removeLast();
    if (!from.isEmpty && sx.abs() > .02 && sy.abs() > .02) {
      final c = cos(turn), s = sin(turn);
      var left = size, right = 0, top = size, bottom = 0;
      for (final cx in [from.left - _middle, from.right - _middle]) {
        for (final cy in [from.top - _middle, from.bottom - _middle]) {
          final x = cx * sx * c - cy * sy * s + _middle;
          final y = cx * sx * s + cy * sy * c + _middle;
          left = min(left, x.floor() - 1);
          right = max(right, x.ceil() + 1);
          top = min(top, y.floor() - 1);
          bottom = max(bottom, y.ceil() + 1);
        }
      }
      for (var y = max(0, top); y < min(size, bottom); y++) {
        for (var x = max(0, left); x < min(size, right); x++) {
          final dx = x - _middle, dy = y - _middle;
          final i = ((dx * c + dy * s) / sx).round() + _middle;
          final j = ((-dx * s + dy * c) / sy).round() + _middle;
          if (i < from.left ||
              j < from.top ||
              i >= from.right ||
              j >= from.bottom) {
            continue;
          }
          final at = (j * size + i) * 4;
          if (from.rgba[at + 3] == 0) continue;
          to.blend(
            x,
            y,
            from.rgba[at],
            from.rgba[at + 1],
            from.rgba[at + 2],
            from.rgba[at + 3] / 255,
          );
        }
      }
    }
    from.wipe();
    _spare.add(from);
    return to;
  }

  void _outline(_Layer layer) {
    if (layer.isEmpty) return;
    final (left, top) = (max(0, layer.left - 1), max(0, layer.top - 1));
    final right = min(size, layer.right + 1);
    final bottom = min(size, layer.bottom + 1);
    final edge = <(int, int, int)>[];
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        if (layer.rgba[(y * size + x) * 4 + 3] != 0) continue;
        for (final (dx, dy) in const [(0, 1), (0, -1), (1, 0), (-1, 0)]) {
          final i = x + dx, j = y + dy;
          if (i < 0 || j < 0 || i >= size || j >= size) continue;
          final at = (j * size + i) * 4;
          if (layer.rgba[at + 3] < 200) continue;
          edge.add((x, y, at));
          break;
        }
      }
    }
    for (final (x, y, at) in edge) {
      int dark(int v) => (v * .42 + 6).round();
      layer.blend(
        x,
        y,
        dark(layer.rgba[at]),
        dark(layer.rgba[at + 1]),
        dark(layer.rgba[at + 2]) + 4,
        1,
      );
    }
  }
}
