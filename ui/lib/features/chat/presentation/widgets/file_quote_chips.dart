import '../../../../commons/widgets/file_type_icon.dart';

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Os trechos citados, acima do campo: `cart.ts:14–16 ×`, ou o elemento da
/// prévia web (`button.pagar · html`). Vão no `chat_send` como `quotes`
/// (decisões 94 e 98).
class FileQuoteChips extends StatelessWidget {
  const FileQuoteChips({
    required this.quotes,
    required this.onRemove,
    super.key,
  });

  final List<MessageQuote> quotes;
  final ValueChanged<MessageQuote> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
      child: Wrap(
        spacing: EgeonSpace.s1,
        runSpacing: EgeonSpace.s1,
        children: [
          for (final q in quotes)
            Container(
              key: ValueKey('file-quote-${q.chip}'),
              height: 24,
              padding: const EdgeInsets.only(left: EgeonSpace.s2),
              decoration: BoxDecoration(
                color: c.accentSoft,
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
                      color: c.accent,
                    ),
                  Tooltip(
                    message: q.path ?? q.snippet ?? q.chip,
                    child: Text(
                      q.chip,
                      style: EgeonType.monoMeta.copyWith(
                        color: c.accent,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  eg.IconButton(
                    key: ValueKey('file-quote-remove-${q.chip}'),
                    icon: EgIcons.x,
                    tooltip: 'Tirar a citação',
                    compact: true,
                    onPressed: () => onRemove(q),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
