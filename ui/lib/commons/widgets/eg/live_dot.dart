import 'package:flutter/widgets.dart';

import 'attention_ring.dart';

/// A bolinha "ao vivo" da bancada que parou: um ponto só, parado, com o pulso
/// do DS em volta, na cor do aviso (laranja pede você, verde terminou). Sem
/// [color], não ocupa nada.
class LiveDot extends StatelessWidget {
  const LiveDot({required this.color, this.size = 8, super.key});

  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = this.color;
    if (color == null) return const SizedBox.shrink();
    // Camada própria: o pulso pode durar horas sem repintar a lista em volta.
    return RepaintBoundary(
      child: AttentionRing(
        round: true,
        ring: false,
        color: color,
        child: SizedBox(
          width: size,
          height: size,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}
