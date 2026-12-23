import 'package:flutter/widgets.dart';

import '../../theme/egeon_tokens.dart';

/// O contorno tracejado de onde algo no ar pode ir (e do lugar de onde saiu).
class DashedRing extends StatelessWidget {
  const DashedRing({
    required this.color,
    required this.radius,
    this.width = EgeonBorder.hairline,
    super.key,
  });

  final Color color;
  final double radius;
  final double width;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _DashedRingPainter(color, radius, width)),
  );
}

class _DashedRingPainter extends CustomPainter {
  _DashedRingPainter(this.color, this.radius, this.width);

  final Color color;
  final double radius;
  final double width;

  /// O fio usa o traço do arrasto; o contorno mais grosso, o do CSS.
  double get _dash => width > EgeonBorder.hairline ? 3 * width : 4;
  double get _gap => width > EgeonBorder.hairline ? 2 * width : 3;

  @override
  void paint(Canvas canvas, Size size) {
    final half = width / 2;
    final ring = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            half,
            half,
            size.width - half * 2,
            size.height - half * 2,
          ),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in ring.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) =>
      old.color != color || old.radius != radius || old.width != width;
}
