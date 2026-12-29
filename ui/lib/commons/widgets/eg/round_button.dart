import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_tokens.dart';
import 'eg_icon.dart';
import 'motion.dart';
import 'pressable.dart';
import 'tooltip.dart';

/// O botão redondo só de ícone do pé da conversa: cheio de `primary` na ação
/// da vez ([filled]), discreto nas outras.
class RoundButton extends StatelessWidget {
  const RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
    this.size = EgeonSize.controlMd,
    super.key,
  });

  final EgIconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: tooltip,
        builder: (context, s) => Opacity(
          opacity: onPressed == null ? EgeonOpacity.disabled : 1,
          child: AnimatedContainer(
            duration: egDuration(context, EgeonMotion.instant),
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled
                  ? (s.pressed
                        ? c.primaryPressed
                        : s.hovered
                        ? c.primaryHover
                        : c.primary)
                  : (s.hovered || s.pressed ? c.steelActive : c.steel),
              border: Border.all(
                color: s.focused ? c.focusRing : EgeonColors.clear,
                width: EgeonBorder.focus,
              ),
            ),
            child: EgIcon(
              icon,
              size: EgeonSize.icon,
              color: filled ? c.onPrimary : c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
