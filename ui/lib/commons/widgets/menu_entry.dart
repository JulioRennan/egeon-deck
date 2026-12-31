import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import '../../theme/egeon_type.dart';
import 'eg/eg_icon.dart';
import 'eg/pressable.dart';
import 'eg/tooltip.dart';

/// Um item do menu lateral: aberto ([wide]), a linha com ícone e nome;
/// recolhido, só a tecla de 36 com o nome na dica.
class MenuEntry extends StatelessWidget {
  const MenuEntry({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.wide,
    this.shortcut,
    this.selected = false,
    super.key,
  });

  final EgIconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool wide;
  final String? shortcut;
  final bool selected;

  /// A distância do ícone até a borda da linha; os títulos das seções a
  /// repetem, para os ícones ficarem numa coluna só.
  static const inset = 10.0;
  static const height = EgeonSize.controlMd;
  static const iconSize = EgIconSize.lg;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final entry = Pressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, s) {
        final glyph = EgIcon(
          icon,
          size: iconSize,
          color: selected || s.hovered ? c.textPrimary : c.textSecondary,
        );
        return Container(
          width: wide ? null : height,
          height: height,
          padding: wide ? const EdgeInsets.symmetric(horizontal: inset) : null,
          alignment: wide ? null : Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? c.steel
                : s.hovered
                ? EgeonColors.overlay4
                : null,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: !wide
              ? glyph
              : Row(
                  children: [
                    glyph,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.label.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w400,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    if (shortcut case final shortcut?)
                      Text(
                        shortcut,
                        style: EgeonType.caption.copyWith(
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                  ],
                ),
        );
      },
    );
    return wide
        ? entry
        : Tooltip(message: label, shortcut: shortcut, child: entry);
  }
}
