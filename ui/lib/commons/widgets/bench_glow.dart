import 'package:flutter/widgets.dart';

import '../utils/bench_identity.dart';
import '../../theme/egeon_colors.dart';
import 'eg/motion.dart';
import '../../theme/egeon_tokens.dart';

/// A cor da bancada por dentro de uma área: o fio da borda e o brilho que entra
/// dela. Trocar de bancada troca a cor, em 200 ms. É a moldura do conteúdo no
/// canvas; no chat, só a conversa (a lista de conversas fica de fora).
class BenchGlow extends StatelessWidget {
  const BenchGlow({
    required this.colorName,
    this.radius = 15,
    this.corners,
    super.key,
  });

  /// O nome gravado pelo core (`blue`, `sand`…); ver [BenchIdentity].
  final String? colorName;
  final double radius;

  /// Cantos diferentes entre si (a conversa do chat só arredonda o de cima à
  /// esquerda); presentes, vencem [radius].
  final BorderRadius? corners;

  @override
  Widget build(BuildContext context) {
    final color = BenchIdentity.of(colorName).color(context.eg);
    return IgnorePointer(
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: egDuration(context, EgeonMotion.base),
        builder: (context, value, _) => CustomPaint(
          painter: GlowPainter(
            value ?? color,
            radius: radius,
            corners: corners,
          ),
        ),
      ),
    );
  }
}

/// O fio e o brilho de dentro da moldura, mais fortes que o v3 (que pede
/// fio a 18% e brilho a 14%): a pedido, a cor da bancada marca bem a borda.
class GlowPainter extends CustomPainter {
  GlowPainter(this.color, {this.radius = 15, this.corners});

  final Color color;

  /// O raio da forma que o brilho contorna.
  final double radius;

  /// Os cantos um a um, quando não são iguais; vencem [radius].
  final BorderRadius? corners;

  static const edgeAlpha = 0.32;
  static const glowAlpha = 0.22;
  static const glowBlur = 32.0;

  @override
  void paint(Canvas canvas, Size size) {
    final shape =
        corners?.toRRect(Offset.zero & size) ??
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(shape);
    // O brilho: tudo o que está fora da forma, borrado para dentro dela.
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(glowBlur * 2)),
      Path()..addRRect(shape),
    );
    canvas.drawPath(
      outside,
      Paint()
        ..color = color.withValues(alpha: glowAlpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, glowBlur / 2),
    );
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color.withValues(alpha: edgeAlpha),
    );
  }

  @override
  bool shouldRepaint(GlowPainter old) =>
      old.color != color || old.radius != radius || old.corners != corners;
}
