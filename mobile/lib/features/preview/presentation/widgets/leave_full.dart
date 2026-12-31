import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/screen.dart';

/// Sai da tela cheia: em pé, no canto do polegar; deitado, na borda segura, ao
/// lado do texto.
class LeaveFull extends StatelessWidget {
  const LeaveFull({required this.low, required this.onPressed, super.key});

  final bool low;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final safe = MediaQuery.viewPaddingOf(context);
    return Positioned(
      right: safe.right < touchTarget ? 16 : (safe.right - touchTarget) / 2,
      top: low ? 12 : null,
      bottom: low ? null : safe.bottom + 8,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: EgeonShadow.glass,
        ),
        child: Pressable(
          key: const ValueKey('leave-full'),
          semanticLabel: 'Sair da tela cheia',
          onPressed: onPressed,
          builder: (context, s) => Container(
            width: touchTarget,
            height: touchTarget,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: s.pressed
                  ? c.steelActive
                  : c.obsidian.withValues(alpha: 0.86),
              border: Border.all(color: EgeonColors.overlay14),
            ),
            child: EgIcon.scaled(
              EgIcons.x,
              dimension: 20,
              color: c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
