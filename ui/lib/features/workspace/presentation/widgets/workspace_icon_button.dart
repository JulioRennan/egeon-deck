import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/dashed_border.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/workspace_mark.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';

const _side = 56.0;

/// Quanto o selo da câmera passa do quadrado.
const _overhang = 5.0;

/// A imagem do workspace, que é o botão de trocá-la. Sem imagem, o clique abre
/// o seletor; com uma, um menu, porque também dá para tirá-la.
class WorkspaceIconButton extends StatelessWidget {
  const WorkspaceIconButton({
    required this.name,
    required this.iconPath,
    required this.onPick,
    required this.onClear,
    super.key,
  });

  final String name;
  final String? iconPath;
  final VoidCallback onPick;
  final VoidCallback onClear;

  void _press(BuildContext context) {
    if (iconPath == null) return onPick();
    showMenu(
      context,
      anchor: globalRectOf(context),
      items: [
        MenuItem('Trocar imagem…', icon: EgIcons.camera, onSelected: onPick),
        MenuItem('Tirar imagem', icon: EgIcons.x, onSelected: onClear),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final blank = iconPath == null && name.trim().isEmpty;
    return Tooltip(
      message: iconPath == null ? 'Escolher imagem' : 'Trocar imagem',
      child: Builder(
        builder: (context) => Pressable(
          key: const ValueKey('workspace-icon'),
          onPressed: () => _press(context),
          semanticLabel: 'Trocar imagem',
          builder: (context, state) => SizedBox(
            width: _side,
            height: _side,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (blank)
                  DashedBorder(
                    radius: 12,
                    color: state.hovered ? c.textMuted : c.lineStrong,
                    child: const SizedBox.square(dimension: _side),
                  )
                else
                  WorkspaceMark(
                    name: name,
                    iconPath: iconPath,
                    side: _side,
                    radius: 12,
                  ),
                Positioned(
                  right: -_overhang,
                  bottom: -_overhang,
                  child: Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: state.hovered || state.focused
                          ? c.primary
                          : c.steelActive,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: state.focused ? c.accent : c.graphite,
                        width: EgeonBorder.focus,
                      ),
                    ),
                    child: EgIcon(
                      EgIcons.camera,
                      size: EgIconSize.xs,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
