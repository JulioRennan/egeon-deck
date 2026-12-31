import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/file_type_icon.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'md_text.dart';

/// Os trechos citados numa mensagem (decisão 98): o chip `spec-checkout.md ›
/// Regras de frete` (ou `cart.ts:14–16`) no lugar do bloco de código que o
/// agente lê, com o comentário daquele trecho embaixo.
class MessageQuoteChips extends StatelessWidget {
  const MessageQuoteChips({
    required this.quotes,
    required this.color,
    required this.veil,
    this.below = false,
    super.key,
  });

  final List<MessageQuote> quotes;

  /// A cor do texto da bolha (o branco da sua, o claro da do agente).
  final Color color;
  final Color veil;

  /// Há texto depois: um respiro embaixo.
  final bool below;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final base = mdBase(c).copyWith(color: color);
    return Padding(
      padding: EdgeInsets.only(bottom: below ? EgeonSpace.s2 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s2,
        children: [
          for (final (i, q) in quotes.indexed)
            Column(
              key: ValueKey('message-quote-$i'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: EgeonSpace.s1,
              children: [
                Tooltip(
                  message: q.path ?? q.snippet ?? q.chip,
                  child: Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(
                      horizontal: EgeonSpace.s2,
                    ),
                    decoration: BoxDecoration(
                      color: veil,
                      borderRadius: BorderRadius.circular(EgeonRadius.sm),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        if (q.path case final path?)
                          FileTypeIcon(path, size: 12)
                        else
                          EgIcon(
                            EgIcons.crosshair,
                            size: EgIconSize.xs,
                            color: color,
                          ),
                        Flexible(
                          child: Text(
                            q.chip,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EgeonType.monoMeta.copyWith(
                              color: color,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (q.comment case final comment? when comment.isNotEmpty)
                  Text(comment, style: base),
              ],
            ),
        ],
      ),
    );
  }
}
