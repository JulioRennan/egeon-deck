import 'dart:ui';

import 'edge_curve.dart';
import 'edge_layout.dart';
import 'edge_traffic.dart';

/// O tracejado que corre por uma ligação com conversa em curso.
abstract final class EdgeFlow {
  /// Quanto leva para um traço chegar ao lugar do seguinte.
  static const period = Duration(milliseconds: 1200);

  static const _dash = 6.0;
  static const _step = 20.0;

  /// Os traços em [phase] (de 0 a 1), correndo para quem ainda não respondeu.
  /// [unit] é quanto vale um ponto de tela na escala do traçado.
  static Path dashes(
    LaidEdge laid,
    EdgeTraffic traffic,
    double phase, {
    double unit = 1,
  }) {
    final forward = (traffic == EdgeTraffic.aToB) == laid.startsAtA;
    final (dash, step) = (_dash * unit, _step * unit);
    final shift = phase * step;
    final out = Path();
    for (final metric in EdgeCurve.path(laid.route).computeMetrics()) {
      for (
        var at = forward ? shift - step : -shift;
        at < metric.length;
        at += step
      ) {
        final from = clampDouble(at, 0, metric.length);
        final to = clampDouble(at + dash, 0, metric.length);
        if (to > from) out.addPath(metric.extractPath(from, to), Offset.zero);
      }
    }
    return out;
  }
}
