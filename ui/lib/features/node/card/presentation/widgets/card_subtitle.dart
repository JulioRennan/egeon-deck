import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/eg/tooltip.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_type.dart';

/// A segunda linha do card que não é terminal: a página do web, quantas tarefas
/// esperam na fila. É cabeçalho, por onde se arrasta o card.
class CardSubtitle extends StatelessWidget {
  const CardSubtitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: text,
    child: IgnorePointer(
      child: Text(
        text,
        key: const ValueKey('card-subtitle'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: EgeonType.monoMeta.copyWith(
          fontSize: 11,
          height: 14 / 11,
          color: context.eg.textDisabled,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}
