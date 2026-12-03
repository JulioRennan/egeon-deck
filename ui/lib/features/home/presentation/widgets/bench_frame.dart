import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/bench_glow.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_glass.dart';

/// A moldura da área de conteúdo: um painel `graphite` de raio 16 com fio de
/// 1px, e a cor da bancada por dentro (borda a 18% e um brilho de 32px a 14%).
/// Trocar de bancada troca a cor, em 200 ms.
class BenchFrame extends StatelessWidget {
  const BenchFrame({
    required this.child,
    this.colorName,
    this.lit = true,
    this.flush = false,
    super.key,
  });

  /// Sem painel: o conteúdo vai de borda a borda, separado da faixa de cima só
  /// por um fio, e a cor da bancada por dentro sem cantos (o canvas da v4).
  final bool flush;

  /// O nome gravado pelo core (`blue`, `sand`…); ver [BenchIdentity].
  final String? colorName;

  /// Sem bancada na tela não há cor a mostrar.
  final bool lit;
  final Widget child;

  static const radius = 16.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (flush) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: c.graphite,
          border: const Border(top: BorderSide(color: EgeonGlass.border)),
        ),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              if (lit) BenchGlow(colorName: colorName, radius: 0),
            ],
          ),
        ),
      );
    }
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.graphite,
        borderRadius: shape,
        border: Border.all(color: EgeonGlass.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (lit) BenchGlow(colorName: colorName, radius: radius - 1),
          ],
        ),
      ),
    );
  }
}
