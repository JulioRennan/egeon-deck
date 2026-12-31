import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';

import 'package:egeon_client/features/canvas/domain/entities/edge_flow.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_layout.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_traffic.dart';

/// O tracejado que corre nas ligações em que alguém falou e espera a resposta.
///
/// Camada à parte do `EdgePainter`: anda a cada batida do relógio, e as curvas
/// paradas não se refazem junto.
class EdgeFlowPainter extends CustomPainter {
  EdgeFlowPainter({
    required this.traffic,
    required this.frames,
    required this.screenPoint,
    required this.color,
    required this.progress,
  }) : super(repaint: progress);

  final Map<EdgeLink, EdgeTraffic> traffic;
  final Map<String, Rect> frames;

  /// Quanto vale um ponto de tela em unidades de documento.
  final double screenPoint;
  final Color color;

  /// De 0 a 1, um passo do tracejado.
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * screenPoint
      ..strokeCap = StrokeCap.round;
    for (final MapEntry(key: link, value: to) in traffic.entries) {
      final (a, b) = (frames[link.a], frames[link.b]);
      if (a == null || b == null) continue;
      canvas.drawPath(
        EdgeFlow.dashes(
          EdgeLayout.lay(link, a, b),
          to,
          progress.value,
          unit: screenPoint,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(EdgeFlowPainter old) =>
      old.screenPoint != screenPoint ||
      old.color != color ||
      old.progress != progress ||
      !mapEquals(old.traffic, traffic) ||
      !mapEquals(old.frames, frames);
}
