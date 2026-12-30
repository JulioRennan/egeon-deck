import 'package:egeon_client/features/canvas/domain/entities/edge_curve.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_layout.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:flutter/widgets.dart';

/// As ligações: um trilho e, por cima, o tracejado que corre no sentido de quem
/// chama. [frames] já vêm em pixels da tela.
class EdgesPainter extends CustomPainter {
  EdgesPainter({
    required this.links,
    required this.frames,
    required this.rail,
    required this.flow,
    required this.progress,
  }) : super(repaint: progress);

  final List<EdgeLink> links;
  final Map<String, Rect> frames;
  final Color rail;
  final Color flow;

  /// De 0 a 1, um passo do tracejado.
  final Animation<double> progress;

  static const _dash = 6.0;
  static const _step = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = rail
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final dash = Paint()
      ..color = flow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final link in links) {
      final (a, b) = (frames[link.a], frames[link.b]);
      if (a == null || b == null) continue;
      final laid = EdgeLayout.lay(link, a, b);
      final path = EdgeCurve.path(laid.route);
      canvas.drawPath(path, line);
      // Nos dois sentidos, corre no do traçado.
      final forward = laid.headAtEnd;
      final shift = progress.value * _step;
      for (final metric in path.computeMetrics()) {
        for (
          var at = forward ? shift - _step : -shift;
          at < metric.length;
          at += _step
        ) {
          final from = at.clamp(0.0, metric.length);
          final to = (at + _dash).clamp(0.0, metric.length);
          if (to > from) canvas.drawPath(metric.extractPath(from, to), dash);
        }
      }
    }
  }

  @override
  bool shouldRepaint(EdgesPainter old) =>
      old.links != links || old.frames != frames;
}
