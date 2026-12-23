import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_tokens.dart';
import 'checkbox.dart';
import 'motion.dart';
import 'pressable.dart';

/// Interruptor: trilho 30×18 sem borda, `track` desligado (hover `lineHover`) e
/// `primary` ligado (hover `primaryHover`), com a bolinha de 12 sempre clara.
/// Ela desliza 12px em 140 ms e alarga para 14 ao pressionar. Foco desligado: borda `accent` de 2px; ligado: anel `textPrimary`
/// por fora. Desabilitado: trilho sem fundo, borda `line`, bolinha `textDisabled`.
class Toggle extends StatelessWidget {
  const Toggle({
    required this.on,
    required this.onChanged,
    this.label,
    this.autofocus = false,
    super.key,
  });

  final bool on;

  /// Nulo desabilita.
  final ValueChanged<bool>? onChanged;
  final Widget? label;
  final bool autofocus;

  static const trackWidth = 30.0;
  static const trackHeight = 18.0;
  static const thumb = 12.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final enabled = onChanged != null;
    return Semantics(
      toggled: on,
      child: Pressable(
        onPressed: enabled ? () => onChanged!(!on) : null,
        autofocus: autofocus,
        builder: (context, s) {
          final Color fill;
          final Color border;
          var width = EgeonBorder.hairline;
          if (!enabled) {
            fill = EgeonColors.clear;
            border = c.line;
          } else if (on) {
            fill = s.hovered ? c.primaryHover : c.primary;
            border = fill;
          } else {
            fill = s.hovered ? c.lineHover : EgeonColors.track;
            border = s.focused ? c.accent : fill;
            if (s.focused) width = EgeonBorder.focus;
          }
          final thumbColor = enabled ? c.textPrimary : c.textDisabled;
          final duration = egDuration(context, EgeonMotion.fast);
          final track = SizedBox(
            width: trackWidth,
            height: trackHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: duration,
                    curve: EgeonMotion.easeStandard,
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(EgeonRadius.full),
                      border: Border.all(color: border, width: width),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: duration,
                  curve: EgeonMotion.easeStandard,
                  left: 3.0 + (on ? 12 : 0),
                  top: 3,
                  width: s.pressed ? 14 : thumb,
                  height: thumb,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: thumbColor,
                      borderRadius: BorderRadius.circular(EgeonRadius.full),
                    ),
                  ),
                ),
              ],
            ),
          );
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutsideRing(
                active: s.focused && on && enabled,
                radius: trackHeight / 2,
                child: track,
              ),
              if (label != null) ...[
                const SizedBox(width: EgeonSpace.s2),
                ControlLabel(label!, enabled: enabled),
              ],
            ],
          );
        },
      ),
    );
  }
}
