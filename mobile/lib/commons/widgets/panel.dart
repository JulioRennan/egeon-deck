import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

/// Um cartão: o chão carbono, o fio em volta e o conteúdo recortado por dentro
/// dele. Com [onPressed], o cartão inteiro responde.
class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.radius = EgeonRadius.window,
    this.edge,
    this.edgeWidth = 1,
    this.color,
    this.onPressed,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final double radius;

  /// A cor do fio; nula, a de sempre.
  final Color? edge;
  final double edgeWidth;
  final Color? color;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget box(Color ground) => Container(
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: edge ?? c.line, width: edgeWidth),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - edgeWidth),
        child: child,
      ),
    );
    final ground = color ?? c.carbon;
    if (onPressed == null) return box(ground);
    return Pressable(
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      builder: (context, s) => box(s.pressed ? c.steel : ground),
    );
  }
}
