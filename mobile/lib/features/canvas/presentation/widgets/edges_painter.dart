import 'package:egeon_client/features/canvas/domain/entities/edge_curve.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_flow.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_layout.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_traffic.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';

/// As ligações: um trilho parado e, só onde alguém falou e espera a resposta,
/// o tracejado que corre para quem deve responder. [frames] já vêm em pixels da
/// tela.
class EdgesPainter extends CustomPainter {
  EdgesPainter({
    required this.links,
    required this.traffic,
    required this.frames,
    required this.rail,
    required this.flow,
    required this.progress,
  }) : super(repaint: traffic.isEmpty ? null : progress);

  final List<EdgeLink> links;
  final Map<EdgeLink, EdgeTraffic> traffic;
  final Map<String, Rect> frames;
  final Color rail;
  final Color flow;

  /// De 0 a 1, um passo do tracejado.
  final Animation<double> progress;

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
      canvas.drawPath(EdgeCurve.path(laid.route), line);
      // Parada, a linha só diz o sentido pela ponta.
      final ends = EdgeCurve.endpoints(laid.route);
      if (laid.headAtStart) _head(canvas, ends.start, ends.startTangent);
      if (laid.headAtEnd) _head(canvas, ends.end, ends.endTangent);
      if (traffic[link] case final to?) {
        canvas.drawPath(EdgeFlow.dashes(laid, to, progress.value), dash);
      }
    }
  }

  void _head(Canvas canvas, Offset tip, Offset direction) {
    const size = 8.0;
    final side = Offset(-direction.dy, direction.dx) * (size * 0.5);
    final base = tip - direction * size;
    canvas.drawPath(
      Path()..addPolygon([tip, base + side, base - side], true),
      Paint()..color = rail,
    );
  }

  @override
  bool shouldRepaint(EdgesPainter old) =>
      old.links != links ||
      old.frames != frames ||
      !mapEquals(old.traffic, traffic);
}
