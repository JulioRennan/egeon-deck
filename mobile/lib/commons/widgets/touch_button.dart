import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';
import 'screen.dart';

/// `danger` é o que leva a algo sem volta; `destroy`, o que faz na hora.
enum TouchKind { primary, secondary, ghost, danger, destroy, selected }

/// O botão do celular: 44 de altura e texto de 15. O do DS tem altura de mouse.
class TouchButton extends StatelessWidget {
  const TouchButton({
    required this.label,
    required this.onPressed,
    this.kind = TouchKind.secondary,
    this.icon,
    this.loading = false,
    this.padding = 16,
    this.tall = false,
    this.style,
    super.key,
  });

  final String label;

  /// Nulo desabilita.
  final VoidCallback? onPressed;
  final TouchKind kind;
  final EgIconData? icon;
  final bool loading;
  final double padding;
  final TextStyle? style;

  /// O que fecha uma tela de criar ou entregar.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (background, border, ink) = switch (kind) {
      TouchKind.primary => (c.primary, c.primary, c.onPrimary),
      TouchKind.secondary => (c.carbon, c.lineStrong, c.textPrimary),
      TouchKind.ghost => (
        EgeonColors.clear,
        EgeonColors.clear,
        c.textSecondary,
      ),
      TouchKind.danger => (EgeonColors.clear, c.lineStrong, c.danger),
      TouchKind.destroy => (c.danger, c.danger, c.onDanger),
      TouchKind.selected => (c.accentSoft, c.accent, c.accent),
    };
    return Pressable(
      semanticLabel: label,
      onPressed: loading ? null : onPressed,
      builder: (context, s) {
        final off = onPressed == null && !loading;
        return Opacity(
          opacity: off ? 0.5 : 1,
          child: Container(
            constraints: BoxConstraints(minHeight: tall ? 48 : touchTarget),
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: 6),
            decoration: BoxDecoration(
              color: !s.pressed
                  ? background
                  : kind == TouchKind.primary
                  ? c.primaryPressed
                  : kind == TouchKind.destroy
                  ? c.dangerPressed
                  : c.steelActive,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
              border: Border.all(color: border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading) ...[
                  Spinner(size: 16, color: ink),
                  const SizedBox(width: 8),
                ] else if (icon case final icon?) ...[
                  EgIcon.scaled(icon, dimension: 18, color: ink),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: ExcludeSemantics(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (style ?? TouchType.button).copyWith(color: ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Botões lado a lado, da mesma largura.
class ButtonRow extends StatelessWidget {
  const ButtonRow(this.buttons, {super.key});

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, button) in buttons.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: button),
      ],
    ],
  );
}

/// Uma escolha que abre uma lista: o rótulo em cima, o valor embaixo.
class PickButton extends StatelessWidget {
  const PickButton({
    required this.label,
    required this.value,
    required this.onPressed,
    super.key,
  });

  final String label;
  final String value;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      semanticLabel: '$label: $value',
      onPressed: onPressed,
      builder: (context, s) => Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: s.pressed ? c.steelActive : c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
          border: Border.all(color: c.lineStrong),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TouchType.small.copyWith(color: c.textSecondary),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TouchType.button.copyWith(color: c.textPrimary),
                  ),
                ],
              ),
            ),
            if (onPressed != null)
              EgIcon(EgIcons.chevronDown, color: c.textSecondary),
          ],
        ),
      ),
    );
  }
}
