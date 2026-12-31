import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';

/// A bolinha de uma escolha só, de 20.
class RadioDot extends StatelessWidget {
  const RadioDot({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: 20,
      height: 20,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: on ? c.accent : c.controlBorderHover,
          width: 2,
        ),
      ),
      child: on
          ? DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.accent,
              ),
            )
          : null,
    );
  }
}

/// A caixa de marcar, de 22.
class CheckSquare extends StatelessWidget {
  const CheckSquare({required this.on, super.key});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? c.accent : EgeonColors.clear,
        borderRadius: BorderRadius.circular(EgeonRadius.xs),
        border: Border.all(
          color: on ? c.accent : c.controlBorderHover,
          width: 1.5,
        ),
      ),
      child: on
          ? EgIcon(
              EgIcons.check,
              size: EgIconSize.sm,
              bold: true,
              color: c.onAccent,
            )
          : null,
    );
  }
}

/// Uma linha que liga e desliga.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    required this.title,
    required this.on,
    required this.onChanged,
    this.detail,
    super.key,
  });

  final String title;
  final String? detail;
  final bool on;

  /// Nulo desabilita.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final change = onChanged;
    return MergeSemantics(
      child: Semantics(
        toggled: on,
        child: Pressable(
          onPressed: change == null ? null : () => change(!on),
          builder: (context, s) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TouchType.body.copyWith(
                          color: change == null
                              ? c.textSecondary
                              : c.textPrimary,
                        ),
                      ),
                      if (detail case final detail?)
                        Text(
                          detail,
                          style: TouchType.small.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                AnimatedContainer(
                  duration: EgeonMotion.fast,
                  width: 44,
                  height: 26,
                  padding: const EdgeInsets.all(3.5),
                  alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: on ? c.accent : c.steelActive,
                    borderRadius: BorderRadius.circular(EgeonRadius.full),
                  ),
                  child: Container(
                    width: 19,
                    height: 19,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? c.obsidian : c.textSecondary,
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

/// Quanto do contexto está em uso, em dez barras.
class ContextBars extends StatelessWidget {
  const ContextBars({required this.percent, super.key});

  /// Nulo, ainda não se sabe.
  final int? percent;

  static const _bars = 10;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final percent = this.percent;
    final lit = percent == null ? 0 : (percent * _bars / 100).ceil();
    final tone = switch (percent ?? 0) {
      >= 90 => c.danger,
      >= 75 => c.attention,
      _ => c.accent,
    };
    return Row(
      children: [
        Text(
          'Contexto',
          style: TouchType.hint.copyWith(color: c.textSecondary),
        ),
        const SizedBox(width: 12),
        for (var i = 0; i < _bars; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: i < lit ? tone : c.steelActive,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
        const SizedBox(width: 12),
        Text(percent == null ? '—' : '$percent%', style: TouchType.mono(13)),
      ],
    );
  }
}
