import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_viewport.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_layout.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';

/// Os dois controles da ligação sob o cursor: direção e remover. Em
/// pixels da janela, e não no documento — alvo de clique tem o mesmo tamanho em
/// qualquer zoom.
class EdgeControlsLayer extends StatelessWidget {
  const EdgeControlsLayer({
    required this.link,
    required this.frames,
    required this.viewport,
    required this.onCycle,
    required this.onRemove,
    super.key,
  });

  final EdgeLink link;
  final Map<String, Rect> frames;
  final CanvasViewport viewport;
  final VoidCallback onCycle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final a = frames[link.a];
    final b = frames[link.b];
    if (a == null || b == null) return const SizedBox.shrink();
    final c = context.eg;
    final laid = EdgeLayout.lay(link, a, b);
    final rects = EdgeLayout.controls(laid, viewport);
    return Stack(
      children: [
        _round(
          context,
          rects.direction,
          onCycle,
          Text(
            laid.directionGlyph,
            style: EgeonType.label.copyWith(
              color: c.accent,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        _round(
          context,
          rects.remove,
          onRemove,
          EgIcon(EgIcons.x, size: EgIconSize.sm, color: c.accent),
        ),
      ],
    );
  }

  /// Botão redondo de 32 sobre `carbon`, com o fio e o glifo em `accent`.
  Widget _round(
    BuildContext context,
    Rect rect,
    VoidCallback onTap,
    Widget child,
  ) {
    final c = context.eg;
    return Positioned.fromRect(
      rect: rect,
      child: Pressable(
        onPressed: onTap,
        builder: (context, s) => DecoratedBox(
          decoration: BoxDecoration(
            color: s.hovered ? c.steelActive : c.carbon,
            shape: BoxShape.circle,
            border: Border.all(color: c.accent),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}
