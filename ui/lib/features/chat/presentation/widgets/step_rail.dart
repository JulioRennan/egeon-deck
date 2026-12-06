import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';

/// O trilho fino à esquerda do que está aberto embaixo de uma capa.
class StepRail extends StatelessWidget {
  const StepRail({required this.child, this.bottom = 6, super.key});

  final Widget child;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: context.eg.line)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, EgeonSpace.s05, 0, bottom),
        child: child,
      ),
    ),
  );
}
