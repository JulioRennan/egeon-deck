import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';
import 'screen.dart';

typedef Segment = ({String label, int? count});

/// Duas ou três vistas da mesma tela. O do DS tem altura de mouse.
class Segments extends StatelessWidget {
  const Segments({
    required this.items,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<Segment> items;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(child: _item(c, item, i)),
          ],
        ],
      ),
    );
  }

  Widget _item(EgeonColors c, Segment item, int i) {
    final on = i == selected;
    final color = on ? c.textPrimary : c.textSecondary;
    return Semantics(
      selected: on,
      child: Pressable(
        key: ValueKey('tab-${item.label}'),
        semanticLabel: [item.label, ?item.count].join(', '),
        onPressed: () => onChanged(i),
        builder: (context, s) => Container(
          height: touchTarget,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? c.steelActive : EgeonColors.clear,
            borderRadius: BorderRadius.circular(EgeonRadius.sm),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.label,
                    style: TouchType.label.copyWith(color: color),
                  ),
                  if (item.count case final count?) ...[
                    const SizedBox(width: 8),
                    Text(
                      '$count',
                      style: TouchType.mono(12)
                          .copyWith(fontWeight: FontWeight.w500, color: color),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
