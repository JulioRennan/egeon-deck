import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';
import 'eg_icon.dart';
import 'framed_dialog.dart';

/// O diálogo em passos: o [FramedDialog] com o andamento no cabeçalho. A altura
/// é a mesma em todos os passos, para a janela não pular ao avançar.
class StepDialog extends StatelessWidget {
  const StepDialog({
    required this.title,
    required this.steps,
    required this.current,
    required this.child,
    required this.actions,
    this.subtitle,
    this.footer = '',
    this.width = 640,
    this.height = 680,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<String> steps;

  /// O passo de agora, a partir de 0.
  final int current;
  final Widget child;

  /// O resumo à esquerda dos botões.
  final String footer;
  final List<Widget> actions;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => FramedDialog(
    title: title,
    subtitle: subtitle == null ? null : TextSpan(text: subtitle),
    footer: footer,
    actions: actions,
    width: width,
    height: height,
    header: Row(
      children: [
        for (final (i, label) in steps.indexed) ...[
          if (i > 0)
            Container(
              width: EgeonSpace.s6,
              height: EgeonBorder.hairline,
              margin: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
              color: context.eg.lineStrong,
            ),
          Flexible(
            child: _Step(number: i + 1, label: label, current: current),
          ),
        ],
      ],
    ),
    child: child,
  );
}

/// Um passo: feito (✓ no azul da ação), o de agora (`accent`) ou por fazer.
class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.label,
    required this.current,
  });

  final int number;
  final String label;
  final int current;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final done = number <= current;
    final now = number == current + 1;
    final (fill, ink) = done
        ? (c.primary, c.onPrimary)
        : now
        ? (c.accent, c.onAccent)
        : (c.steel, c.textMuted);
    final style = EgeonType.caption.copyWith(
      letterSpacing: 0,
      color: now ? c.textPrimary : c.textMuted,
      decoration: TextDecoration.none,
    );
    return Semantics(
      selected: now,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            child: done
                ? EgIcon(EgIcons.check, size: EgIconSize.xs, color: ink)
                : Text(
                    '$number',
                    style: style.copyWith(
                      fontSize: 11,
                      color: ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}
