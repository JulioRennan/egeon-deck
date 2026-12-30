import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';

/// O diálogo em três faixas, separadas por fios: cabeçalho, corpo e pé com um
/// resumo e os botões. O corpo ([child]) rola por conta própria; cabeçalho e pé
/// ficam parados.
class FramedDialog extends StatelessWidget {
  const FramedDialog({
    required this.title,
    required this.child,
    required this.actions,
    this.subtitle,
    this.leading,
    this.trailing,
    this.header,
    this.footer = '',
    this.width = 640,
    this.height,
    super.key,
  });

  final String title;

  /// Em `small`/`textSecondary`; um trecho pode trazer a própria cor.
  final InlineSpan? subtitle;

  /// A figura à esquerda do título.
  final Widget? leading;

  /// O que fica à direita do título.
  final Widget? trailing;

  /// O que vai no cabeçalho embaixo do subtítulo.
  final Widget? header;
  final Widget child;

  /// O resumo à esquerda dos botões.
  final String footer;
  final List<Widget> actions;
  final double width;

  /// Nula, a do conteúdo. Numa janela baixa, encolhe para caber.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final window = MediaQuery.sizeOf(context);
    final line = BorderSide(color: c.line);
    final tallest = window.height - 2 * EgeonSpace.s6;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: Container(
        width: math.min(width, window.width - 2 * EgeonSpace.s6),
        height: height == null ? null : math.min(height!, tallest),
        constraints: height == null ? BoxConstraints(maxHeight: tallest) : null,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.graphite,
          borderRadius: BorderRadius.circular(EgeonRadius.xl),
          boxShadow: EgeonShadow.modal,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(
                EgeonSpace.s6,
                EgeonSpace.s5,
                EgeonSpace.s6,
                EgeonSpace.s4,
              ),
              decoration: BoxDecoration(border: Border(bottom: line)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (leading != null) ...[
                        leading!,
                        const SizedBox(width: 14),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: EgeonType.title.copyWith(
                                color: c.textPrimary,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            if (subtitle != null) ...[
                              const SizedBox(height: EgeonSpace.s1),
                              Text.rich(
                                subtitle!,
                                style: EgeonType.small.copyWith(
                                  color: c.textSecondary,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: EgeonSpace.s4),
                        trailing!,
                      ],
                    ],
                  ),
                  if (header != null) ...[const SizedBox(height: 14), header!],
                ],
              ),
            ),
            Flexible(
              fit: height == null ? FlexFit.loose : FlexFit.tight,
              child: child,
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s6,
                vertical: 14,
              ),
              decoration: BoxDecoration(border: Border(top: line)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      footer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.caption.copyWith(
                        color: c.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  for (final action in actions) ...[
                    const SizedBox(width: EgeonSpace.s3),
                    action,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
