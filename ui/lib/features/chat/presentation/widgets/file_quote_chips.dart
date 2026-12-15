import '../../../../commons/widgets/file_type_icon.dart';

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/file_quote.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// Os trechos de arquivo citados, acima do campo: `cart.ts:14–16 ×`. Vão no
/// `chat_send` como `quotes` (decisão 94).
class FileQuoteChips extends StatelessWidget {
  const FileQuoteChips({
    required this.quotes,
    required this.onRemove,
    super.key,
  });

  final List<FileQuote> quotes;
  final ValueChanged<FileQuote> onRemove;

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
              key: ValueKey('file-quote-${q.label}'),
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
                  FileTypeIcon(q.path, size: 12),
                  Tooltip(
                    message: q.path,
                    child: Text(
                      q.label,
                      style: EgeonType.monoMeta.copyWith(
                        color: c.accent,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                  eg.IconButton(
                    key: ValueKey('file-quote-remove-${q.label}'),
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
