import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';

/// O fundo da conversa, como o papel de parede de um mensageiro: rabiscos finos
/// do nosso mundo — o prompt, chaves, a menção, a janelinha do terminal —
/// repetidos em mosaico, quase sumindo. Numa camada própria e sem animação: é
/// pintado uma vez e a rolagem da thread não o repinta (a GPU do Linux agradece).
class ChatWallpaper extends StatelessWidget {
  const ChatWallpaper({super.key});

  /// A opacidade dos traços: textura, não desenho — o balão tem de saltar dela.
  static const alpha = 0.045;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      key: const ValueKey('chat-wallpaper'),
      painter: _DoodlePainter(context.eg.textPrimary.withValues(alpha: alpha)),
      size: Size.infinite,
    ),
  );
}

class _DoodlePainter extends CustomPainter {
  _DoodlePainter(this.color);

  final Color color;

  /// O lado do mosaico: os mesmos rabiscos se repetem a cada 168.
  static const tile = 168.0;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.clipRect(Offset.zero & size);
    for (var y = -tile / 2; y < size.height; y += tile) {
      // Cada fileira desloca meia peça: o mosaico não vira grade.
      final shift = ((y / tile).round().isEven) ? 0.0 : tile / 2;
      for (var x = -tile + shift; x < size.width; x += tile) {
        canvas
          ..save()
          ..translate(x, y);
        _tile(canvas, pen);
        canvas.restore();
      }
    }
  }

  /// Uma peça do mosaico, cada rabisco no seu lugar e no seu ângulo.
  void _tile(Canvas canvas, Paint pen) {
    void at(double x, double y, double turn, void Function() draw) {
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(turn * math.pi * 2);
      draw();
      canvas.restore();
    }

    // O prompt: "›_".
    at(18, 22, -0.03, () {
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(6, 5)
          ..lineTo(0, 10),
        pen,
      );
      canvas.drawLine(const Offset(10, 10), const Offset(18, 10), pen);
    });
    // As chaves: "{ }".
    at(96, 16, 0.04, () {
      for (final side in [1.0, -1.0]) {
        final x = side > 0 ? 0.0 : 20.0;
        canvas.drawPath(
          Path()
            ..moveTo(x + 4 * side, 0)
            ..quadraticBezierTo(x, 0, x, 4)
            ..lineTo(x, 6)
            ..quadraticBezierTo(x, 8, x - 2 * side, 8)
            ..quadraticBezierTo(x, 8, x, 10)
            ..lineTo(x, 12)
            ..quadraticBezierTo(x, 16, x + 4 * side, 16),
          pen,
        );
      }
    });
    // A menção: um "@" de traço.
    at(140, 70, 0.02, () {
      canvas.drawCircle(Offset.zero, 3, pen);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 8),
        0.2,
        math.pi * 1.75,
        false,
        pen,
      );
      canvas.drawLine(const Offset(3, -2), const Offset(3, 2), pen);
    });
    // A janelinha do terminal, com os três pontos da barra.
    at(44, 84, -0.05, () {
      final frame = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 30, 22),
        const Radius.circular(4),
      );
      canvas.drawRRect(frame, pen);
      canvas.drawLine(const Offset(0, 7), const Offset(30, 7), pen);
      for (final dx in [4.0, 8.0, 12.0]) {
        canvas.drawCircle(Offset(dx, 3.5), 0.6, pen);
      }
      canvas.drawLine(const Offset(5, 14), const Offset(9, 16), pen);
      canvas.drawLine(const Offset(9, 16), const Offset(5, 18), pen);
    });
    // A barra do comando: "/".
    at(120, 128, 0.0, () {
      canvas.drawLine(const Offset(0, 12), const Offset(7, 0), pen);
    });
    // Respiros: uma cruz, um ponto, um losango.
    at(76, 140, 0.0, () {
      canvas.drawLine(const Offset(-4, 0), const Offset(4, 0), pen);
      canvas.drawLine(const Offset(0, -4), const Offset(0, 4), pen);
    });
    at(150, 150, 0.0, () => canvas.drawCircle(Offset.zero, 1.6, pen));
    at(12, 136, 0.125, () {
      canvas.drawRect(const Rect.fromLTWH(-3, -3, 6, 6), pen);
    });
    at(84, 56, 0.0, () => canvas.drawCircle(Offset.zero, 1.2, pen));
  }

  @override
  bool shouldRepaint(_DoodlePainter old) => old.color != color;
}
