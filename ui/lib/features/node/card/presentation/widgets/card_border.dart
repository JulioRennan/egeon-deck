import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A borda do card, por cima do corpo: o fundo do terminal é opaco e a
/// cobriria.
///
/// Os lados e os cantos saem separados, e não numa forma só: o motor do macOS
/// tira da página do nó web o clique e a rolagem em todo o retângulo do que se
/// pinta por cima, e o de uma moldura inteira é o card todo.
class CardBorder extends CustomPainter {
  const CardBorder(this.color, {required this.radius, this.width = 1});

  final Color color;
  final double radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final paint = Paint()..color = color;
    final corner = math.min(
      math.max(radius, width),
      math.min(size.width, size.height) / 2,
    );
    final right = size.width - corner;
    final bottom = size.height - corner;
    for (final side in [
      Rect.fromLTRB(corner, 0, right, width),
      Rect.fromLTRB(corner, size.height - width, right, size.height),
      Rect.fromLTRB(0, corner, width, bottom),
      Rect.fromLTRB(size.width - width, corner, size.width, bottom),
    ]) {
      canvas.drawRect(side, paint);
    }
    for (final at in [
      Offset.zero,
      Offset(right, 0),
      Offset(0, bottom),
      Offset(right, bottom),
    ]) {
      canvas
        ..save()
        ..clipRect(at & Size.square(corner))
        ..drawDRRect(outer, outer.deflate(width), paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(CardBorder old) =>
      old.color != color || old.radius != radius || old.width != width;
}
