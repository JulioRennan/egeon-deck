import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';

/// Um título pequeno e o que vem embaixo dele.
class Section extends StatelessWidget {
  const Section({
    required this.children,
    this.title,
    this.name,
    this.count,
    this.trailing,
    this.gap = 0,
    super.key,
  });

  final String? title;

  /// No lugar do título simples, com um nome na cor dele.
  final InlineSpan? name;
  final int? count;
  final Widget? trailing;

  /// Entre o título e o conteúdo.
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 24),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text.rich(
                    name ?? TextSpan(text: title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TouchType.section.copyWith(color: c.textSecondary),
                  ),
                ),
              ),
              if (count case final count?)
                Text(
                  '$count',
                  style: TouchType.mono(13).copyWith(color: c.textSecondary),
                ),
              ?trailing,
            ],
          ),
        ),
        SizedBox(height: gap),
        ...children,
      ],
    );
  }
}

/// Linhas com um fio entre elas.
List<Widget> ruled(BuildContext context, Iterable<Widget> rows) => [
  for (final (i, row) in rows.indexed)
    if (i == 0)
      row
    else
      // O fio soma à altura da linha, em vez de comer dela.
      Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.eg.lineSubtle)),
        ),
        child: row,
      ),
];

/// Uma linha de lista: o que vem antes, o texto, uma segunda linha e o fim.
class ListRow extends StatelessWidget {
  const ListRow({
    this.title,
    this.name,
    this.detail,
    this.detailSpan,
    this.leading,
    this.trailing,
    this.onPressed,
    this.semanticLabel,
    this.opens = false,
    this.minHeight = 60,
    this.titleStyle,
    super.key,
  });

  final String? title;
  final InlineSpan? name;
  final String? detail;
  final InlineSpan? detailSpan;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  /// Mostra a seta de quem leva a outra tela.
  final bool opens;
  final double minHeight;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final hasDetail = detailSpan != null || (detail?.isNotEmpty ?? false);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        children: [
          if (leading case final leading?) ...[
            leading,
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  name ?? TextSpan(text: title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (titleStyle ?? TouchType.body).copyWith(
                    color: c.textPrimary,
                  ),
                ),
                if (hasDetail)
                  Text.rich(
                    detailSpan ?? TextSpan(text: detail),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TouchType.small.copyWith(color: c.textSecondary),
                  ),
              ],
            ),
          ),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 12),
            trailing,
          ],
          if (opens) ...[
            const SizedBox(width: 12),
            EgIcon(
              EgIcons.chevronRight,
              size: EgIconSize.sm,
              color: c.textSecondary,
            ),
          ],
        ],
      ),
    );
    if (onPressed == null) return row;
    return Pressable(
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      builder: (context, s) => ColoredBox(
        color: s.pressed ? c.carbon : EgeonColors.clear,
        child: row,
      ),
    );
  }
}

/// Uma caixa de fato: o rótulo pequeno e o valor.
class FactBox extends StatelessWidget {
  const FactBox({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            style: TouchType.small.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 2),
          DefaultTextStyle.merge(
            style: TouchType.button,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Uma linha de máquina numa caixa escura, inteira: não se aprova o que não se
/// lê.
class CommandBox extends StatelessWidget {
  const CommandBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: context.eg.obsidian,
      borderRadius: BorderRadius.circular(EgeonRadius.md),
    ),
    child: Text(
      text,
      style: TouchType.code.copyWith(color: context.eg.textPrimary),
    ),
  );
}

/// Um aviso no meio de uma tela sem nada.
class EmptyNote extends StatelessWidget {
  const EmptyNote({required this.title, this.text, this.child, super.key});

  final String title;
  final String? text;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (child case final child?) ...[child, const SizedBox(height: 16)],
          Text(title, textAlign: TextAlign.center, style: TouchType.name),
          if (text case final text?) ...[
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TouchType.body.copyWith(color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
