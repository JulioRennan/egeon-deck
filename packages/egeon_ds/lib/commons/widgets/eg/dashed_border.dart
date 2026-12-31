import 'package:flutter/widgets.dart';

/// Um contorno tracejado em volta de [child]: o lugar vazio que espera
/// alguma coisa. O `Border` do Flutter não sabe tracejar.
class DashedBorder extends StatelessWidget {
  const DashedBorder({
    required this.color,
    required this.radius,
    required this.child,
    this.width = 1,
    this.dash = (4, 3),
    super.key,
  });

  final Color color;
  final double radius;
  final Widget child;
  final double width;

  /// O traço e o vão.
  final (double, double) dash;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _DashPainter(color, radius, width, dash),
    child: child,
  );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, this.radius, this.width, this.dash);

  final Color color;
  final double radius;
  final double width;
  final (double, double) dash;

  @override
  void paint(Canvas canvas, Size size) {
    final (on, off) = dash;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += on + off) {
        canvas.drawPath(metric.extractPath(at, at + on), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.width != width ||
      old.dash != dash;
}
