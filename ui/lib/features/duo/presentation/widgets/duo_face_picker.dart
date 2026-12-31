import 'package:flutter/widgets.dart';

import '../../../../commons/utils/duo_faces.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'duo_face.dart';
import 'duo_parts.dart';

/// A grade dos rostos (decisão 140), parados: vinte e quatro se mexendo ao
/// mesmo tempo não deixam escolher.
class DuoFacePicker extends StatelessWidget {
  const DuoFacePicker({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String selected;
  final ValueChanged<String> onSelected;

  static const columns = 8;
  static const _gap = EgeonSpace.s2;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = ((box.maxWidth - _gap * (columns - 1)) / columns)
          .floorToDouble();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, group) in duoFaceGroups.entries.indexed) ...[
            Padding(
              padding: EdgeInsets.only(
                top: i == 0 ? 0 : EgeonSpace.s4,
                bottom: EgeonSpace.s2,
              ),
              child: Text(group.key, style: duoSmall(context)),
            ),
            Wrap(
              spacing: _gap,
              runSpacing: _gap,
              children: [
                for (final MapEntry(key: id, value: name)
                    in group.value.entries)
                  _Face(
                    key: ValueKey('duo-face-$id'),
                    id: id,
                    name: name,
                    side: side,
                    on: id == duoFace(selected),
                    onPressed: () => onSelected(id),
                  ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

class _Face extends StatelessWidget {
  const _Face({
    required this.id,
    required this.name,
    required this.side,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final String id;
  final String name;
  final double side;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = duoColor(id);
    return Tooltip(
      message: name,
      child: Semantics(
        selected: on,
        child: Pressable(
          onPressed: onPressed,
          semanticLabel: name,
          builder: (context, s) => AnimatedContainer(
            duration: egDuration(context, EgeonMotion.instant),
            width: side,
            height: side,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on
                  ? color.withValues(alpha: 0.14)
                  : s.hovered
                  ? c.steel
                  : c.carbon,
              borderRadius: BorderRadius.circular(EgeonRadius.lg),
              border: Border.all(
                color: on
                    ? color
                    : s.focused
                    ? c.focusRing
                    : EgeonColors.clear,
                width: EgeonBorder.focus,
              ),
            ),
            child: DuoAvatar(id, size: 44),
          ),
        ),
      ),
    );
  }
}
