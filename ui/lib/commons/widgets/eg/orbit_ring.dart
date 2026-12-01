import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// A borda da bancada que parou, girando (a classe `AttentionRing` do Swift;
/// aqui `AttentionRing` é o halo pulsante, outra peça): um
/// traço percorre a borda sem parar, sobre um aro apagado. Movimento em vez de
/// piscar: o giro chama o olho sem o clarão que cansa quando a pergunta fica
/// esperando. Com movimento reduzido no sistema, fica só o aro, parado.
/// Sem [color], não desenha nada e não anima.
class OrbitRing extends StatefulWidget {
  const OrbitRing({
    required this.child,
    required this.color,
    this.radius = 6,
    this.width = 1.5,
    super.key,
  });

  final Widget child;
  final Color? color;
  final double radius;
  final double width;

  /// Uma volta inteira: devagar o bastante para não parecer alarme, e para
  /// várias girando juntas não disputarem o olho com a bancada em foco.
  static const period = Duration(seconds: 6);

  @override
  State<OrbitRing> createState() => _OrbitRingState();
}

class _OrbitRingState extends State<OrbitRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: OrbitRing.period,
  );
  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(OrbitRing old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final spin = widget.color != null && !_still;
    if (spin && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!spin && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    if (color == null) return widget.child;
    // A camada própria: o "terminou" pode girar por horas, e sem ela cada
    // quadro repintaria a lista inteira em volta.
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _OrbitPainter(
          progress: _controller,
          color: color,
          radius: widget.radius,
          width: widget.width,
          still: _still,
        ),
        child: widget.child,
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter({
    required this.progress,
    required this.color,
    required this.radius,
    required this.width,
    required this.still,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final double radius;
  final double width;
  final bool still;

  /// O cometa em fatias curtas e encostadas, da cauda apagada à cabeça cheia:
  /// em fatias de poucos pontos o olho lê transição, não listras.
  static const _slices = 24;

  /// A opacidade da fatia `k`: a cauda sobe devagar e o último trecho acende
  /// até a cor cheia.
  static double _alpha(int k) {
    final f = (k + 1) / _slices;
    return f < 0.6 ? 0.35 * f / 0.6 : 0.35 + 0.65 * (f - 0.6) / 0.4;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    if (rect.isEmpty) return;
    final r = math.max(
      0.0,
      math.min(radius - width / 2, rect.shortestSide / 2),
    );
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color.withValues(alpha: 0.28),
    );
    if (still) return;
    final metric = path.computeMetrics().firstOrNull;
    if (metric == null) return;
    final length = metric.length;
    final comet = math.min(length * 0.35, 180.0);
    final slice = comet / _slices;
    final head = progress.value * length;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width + 0.5
      ..strokeCap = StrokeCap.butt;
    for (var k = 0; k < _slices; k++) {
      // Meio ponto a mais em cada fatia: encostadas exatas, o antisserrilhado
      // deixa um fio escuro entre uma e outra.
      final start = head - comet + k * slice;
      stroke.color = color.withValues(alpha: _alpha(k));
      _segment(canvas, metric, length, start, slice + 0.5, stroke);
    }
  }

  /// Um trecho do contorno, dando a volta quando passa do fim.
  void _segment(
    Canvas canvas,
    ui.PathMetric metric,
    double length,
    double start,
    double extent,
    Paint paint,
  ) {
    final from = start % length;
    final to = from + extent;
    canvas.drawPath(metric.extractPath(from, math.min(to, length)), paint);
    if (to > length) {
      canvas.drawPath(metric.extractPath(0, to - length), paint);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.width != width ||
      old.still != still;
}
