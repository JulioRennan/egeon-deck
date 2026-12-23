import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../theme/egeon_tokens.dart';

/// O composer com uma peça no canto de baixo da conversa, ao lado dele. Sem
/// espaço de sobra, o composer cede a largura dela em vez de ficar por baixo.
class ComposerCorner extends StatelessWidget {
  const ComposerCorner({required this.child, this.corner, super.key});

  final Widget child;
  final Widget? corner;

  /// A peça e o vão até o composer.
  static const _reserve = 48.0;

  /// A largura em que o composer, centrado, deixa os lados livres.
  static const _roomy = 760 + 2 * _reserve;

  @override
  Widget build(BuildContext context) {
    final corner = this.corner;
    if (corner == null) return child;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(
              right: box.maxWidth >= _roomy ? 0 : _reserve,
            ),
            child: Center(heightFactor: 1, child: child),
          ),
          Positioned(
            right: EgeonSpace.s2,
            bottom: 0,
            child: GlassSurface(
              radius: EgeonRadius.lg,
              padding: const EdgeInsets.all(EgeonSpace.s1),
              child: corner,
            ),
          ),
        ],
      ),
    );
  }
}
