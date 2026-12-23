import 'package:flutter/widgets.dart';

import '../../theme/egeon_tokens.dart';

/// O contorno tracejado de onde algo no ar pode ir (e do lugar de onde saiu).
class DashedRing extends StatelessWidget {
  const DashedRing({required this.color, required this.radius, super.key});

  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _DashedRingPainter(color, radius)),
  );
}

class _DashedRingPainter extends CustomPainter {
  _DashedRingPainter(this.color, this.radius);

  final Color color;
  final double radius;

  static const _dash = 4.0;
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    const half = EgeonBorder.hairline / 2;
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
      ..strokeWidth = EgeonBorder.hairline;
    for (final metric in ring.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) =>
      old.color != color || old.radius != radius;
}
