import 'package:egeon_ds/commons/utils/skill_items.dart';
import 'package:egeon_ds/commons/widgets/eg/dashed_border.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

import '../touch_type.dart';

/// Uma skill na prateleira: o item e o nome embaixo.
class SkillTile extends StatelessWidget {
  const SkillTile({
    required this.name,
    required this.figure,
    required this.onPressed,
    this.global = false,
    this.selected = false,
    this.size = 72,
    super.key,
  });

  final String name;
  final SkillFigure figure;
  final bool global;
  final bool selected;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      selected: selected,
      child: Pressable(
        semanticLabel: name,
        onPressed: onPressed,
        builder: (context, s) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  SkillItem.radiusOf(size) + 3,
                ),
                border: selected
                    ? Border.all(
                        color: c.accent,
                        width: 2,
                        strokeAlign: BorderSide.strokeAlignOutside,
                      )
                    : null,
              ),
              child: SkillItem(figure, size: size, global: global, badge: 20),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TouchType.small.copyWith(color: c.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

/// O lugar vazio que recebe mais uma.
class AddSlot extends StatelessWidget {
  const AddSlot({
    required this.size,
    required this.label,
    required this.onPressed,
    super.key,
  });

  final double size;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final radius = SkillItem.radiusOf(size);
    return Pressable(
      semanticLabel: label,
      onPressed: onPressed,
      builder: (context, s) => DashedBorder(
        color: c.lineStrong,
        radius: radius,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: s.pressed ? c.steelActive : null,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: EgIcon(
            EgIcons.plus,
            size: size > 50 ? 20 : 16,
            color: c.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Quatro skills por linha. As colunas encostam e passam 4 da margem: o nome
/// comprido precisa do vão.
class SkillTiles extends StatelessWidget {
  const SkillTiles(this.tiles, {super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Transform.translate(
      offset: const Offset(-4, 0),
      child: SizedBox(
        width: box.maxWidth,
        child: OverflowBox(
          alignment: Alignment.topLeft,
          fit: OverflowBoxFit.deferToChild,
          minWidth: box.maxWidth + 8,
          maxWidth: box.maxWidth + 8,
          child: Tiles(columns: 4, gap: 0, rowGap: 16, children: tiles),
        ),
      ),
    ),
  );
}

/// Quadros de mesma largura em [columns] colunas.
class Tiles extends StatelessWidget {
  const Tiles({
    required this.columns,
    required this.children,
    this.gap = 12,
    this.rowGap,
    super.key,
  });

  final int columns;
  final double gap;
  final double? rowGap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < children.length; i += columns)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : rowGap ?? gap),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + columns; j++) ...[
                  if (j > i) SizedBox(width: gap),
                  Expanded(
                    child: j < children.length
                        ? children[j]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ),
    ],
  );
}
