import 'dart:math' show min;
import 'dart:ui';

final _number = RegExp(r'-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?');
final _token = RegExp(r'[MmLlHhVvCcSsQqAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?');

/// Lê o atributo `d` de um `<path>` SVG (os ícones do design system estão
/// escritos assim, numa grade quadrada). Cobre M L H V C S Q A Z, absolutos e
/// relativos, que é o que os ícones usam. Com [corner], todo canto entre duas
/// retas vira uma curva desse raio (menor, quando a reta não comporta).
Path parseSvgPath(String d, {double corner = 0}) {
  if (d.replaceAll(_token, '').replaceAll(RegExp(r'[\s,]'), '').isNotEmpty) {
    throw FormatException('caractere SVG sem suporte', d);
  }
  final tokens = _token.allMatches(d).map((m) => m.group(0)!).toList();
  final path = _RoundedPath(corner);
  var i = 0;
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  var lastCtrlX = 0.0, lastCtrlY = 0.0;
  String? previous;
  String command = 'M';

  double num() => double.parse(tokens[i++]);
  bool hasNumber() => i < tokens.length && _number.hasMatch(tokens[i]);

  while (i < tokens.length) {
    if (!hasNumber()) command = tokens[i++];
    final relative = command == command.toLowerCase();
    var upper = command.toUpperCase();
    if (upper == 'Z') {
      path.close();
      x = startX;
      y = startY;
      previous = upper;
      continue;
    }
    do {
      final ox = relative ? x : 0.0, oy = relative ? y : 0.0;
      switch (upper) {
        case 'M':
          x = ox + num();
          y = oy + num();
          path.moveTo(x, y);
          startX = x;
          startY = y;
        case 'L':
          x = ox + num();
          y = oy + num();
          path.lineTo(x, y);
        case 'H':
          x = ox + num();
          path.lineTo(x, y);
        case 'V':
          y = oy + num();
          path.lineTo(x, y);
        case 'C':
          final x1 = ox + num(), y1 = oy + num();
          final x2 = ox + num(), y2 = oy + num();
          x = ox + num();
          y = oy + num();
          path.cubicTo(x1, y1, x2, y2, x, y);
          lastCtrlX = x2;
          lastCtrlY = y2;
        case 'S':
          final reflect = previous == 'C' || previous == 'S';
          final x1 = reflect ? 2 * x - lastCtrlX : x;
          final y1 = reflect ? 2 * y - lastCtrlY : y;
          final x2 = ox + num(), y2 = oy + num();
          x = ox + num();
          y = oy + num();
          path.cubicTo(x1, y1, x2, y2, x, y);
          lastCtrlX = x2;
          lastCtrlY = y2;
        case 'Q':
          final x1 = ox + num(), y1 = oy + num();
          x = ox + num();
          y = oy + num();
          path.quadraticBezierTo(x1, y1, x, y);
        case 'A':
          final rx = num(), ry = num(), rotation = num();
          final large = num() != 0, sweep = num() != 0;
          x = ox + num();
          y = oy + num();
          path.arcToPoint(
            Offset(x, y),
            radius: Radius.elliptical(rx, ry),
            rotation: rotation,
            largeArc: large,
            clockwise: sweep,
          );
        default:
          throw FormatException('comando SVG sem suporte: $command');
      }
      previous = upper;
      if (upper == 'M') upper = 'L';
    } while (hasNumber());
  }
  return path.finish();
}

/// Monta o caminho segurando cada reta até saber o que vem depois dela: só
/// então dá para arredondar o canto. Num contorno fechado, o canto do começo
/// também entra.
class _RoundedPath {
  _RoundedPath(this.corner);

  final double corner;
  final _path = Path();

  /// O contorno em curso: o ponto de chegada de cada trecho e, no que não é
  /// reta, como desenhá-lo.
  final _points = <Offset>[];
  final _curves = <void Function()?>[];

  void moveTo(double x, double y) {
    _flush(closed: false);
    _add(Offset(x, y), null);
  }

  void lineTo(double x, double y) => _add(Offset(x, y), null);

  void cubicTo(double a, double b, double c, double d, double x, double y) =>
      _add(Offset(x, y), () => _path.cubicTo(a, b, c, d, x, y));

  void quadraticBezierTo(double a, double b, double x, double y) =>
      _add(Offset(x, y), () => _path.quadraticBezierTo(a, b, x, y));

  void arcToPoint(
    Offset end, {
    required Radius radius,
    required double rotation,
    required bool largeArc,
    required bool clockwise,
  }) => _add(
    end,
    () => _path.arcToPoint(
      end,
      radius: radius,
      rotation: rotation,
      largeArc: largeArc,
      clockwise: clockwise,
    ),
  );

  void close() {
    if (_points.isEmpty) return;
    final start = _points.first;
    if (_points.last != start) _add(start, null);
    _flush(closed: true);
    // Depois do `z`, o próximo trecho sem `M` parte do começo deste.
    _add(start, null);
  }

  Path finish() {
    _flush(closed: false);
    return _path;
  }

  void _add(Offset point, void Function()? curve) {
    _points.add(point);
    _curves.add(curve);
  }

  void _flush({required bool closed}) {
    final last = _points.length - 1;
    if (last > 0) {
      final seam = closed && last > 1 ? _cut(last, 1) : null;
      final start = seam?.$2 ?? _points.first;
      _path.moveTo(start.dx, start.dy);
      for (var i = 1; i <= last; i++) {
        final cut = i < last ? _cut(i, i + 1) : seam;
        if (_curves[i] case final curve?) {
          curve();
        } else if (cut == null) {
          _path.lineTo(_points[i].dx, _points[i].dy);
        } else {
          final (a, b) = cut;
          final p = _points[i];
          _path
            ..lineTo(a.dx, a.dy)
            ..quadraticBezierTo(p.dx, p.dy, b.dx, b.dy);
        }
      }
      if (closed) _path.close();
    }
    _points.clear();
    _curves.clear();
  }

  /// Onde a curva do canto em [i] começa e termina, ou nulo quando não há o
  /// que arredondar: um lado é curvo, curto demais ou segue reto.
  (Offset, Offset)? _cut(int i, int next) {
    if (corner <= 0 || _curves[i] != null || _curves[next] != null) return null;
    final p = _points[i];
    final back = _points[i - 1] - p, ahead = _points[next] - p;
    if (back.distance < 0.05 || ahead.distance < 0.05) return null;
    final u = back / back.distance, v = ahead / ahead.distance;
    if (u.dx * v.dx + u.dy * v.dy < -0.97) return null;
    final r = min(corner, min(back.distance, ahead.distance) / 2);
    return (p + u * r, p + v * r);
  }
}
