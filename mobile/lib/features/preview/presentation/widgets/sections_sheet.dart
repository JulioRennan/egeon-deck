import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/sheet.dart';

/// "Neste documento": os títulos, com o da leitura em destaque. Tocar leva até
/// ele.
Future<void> showSections(
  BuildContext context, {
  required MarkdownDocument document,
  required MarkdownReaderController reader,
}) => showSheet<void>(
  context,
  (context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Neste documento', style: TouchType.sheet),
      const SizedBox(height: 8),
      for (final (index, depth, title) in _entries(document))
        _Entry(
          title,
          key: ValueKey('section-$index'),
          depth: depth,
          current: index == reader.section.value,
          onPressed: () {
            Navigator.of(context).pop();
            reader.jumpToSection(index);
          },
        ),
    ],
  ),
);

/// Até o terceiro nível, como no computador, com o recuo contado do título mais
/// alto do documento.
Iterable<(int, int, String)> _entries(MarkdownDocument document) {
  final shown = [
    for (final (i, section) in document.sections.indexed)
      if (section.level <= 3) (i, section),
  ];
  final top = shown.fold(3, (top, s) => s.$2.level < top ? s.$2.level : top);
  return [for (final (i, s) in shown) (i, s.level - top, s.title)];
}

class _Entry extends StatelessWidget {
  const _Entry(
    this.title, {
    required this.depth,
    required this.current,
    required this.onPressed,
    super.key,
  });

  final String title;
  final int depth;
  final bool current;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      selected: current,
      child: Pressable(
        onPressed: onPressed,
        builder: (context, s) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              if (current || depth > 0) ...[
                Container(
                  width: 2,
                  height: 20,
                  decoration: BoxDecoration(
                    color: current ? c.accent : EgeonColors.clear,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(width: 12 + 12.0 * depth),
              ],
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.input.copyWith(
                    fontWeight: current ? FontWeight.w500 : FontWeight.w400,
                    color: current || s.pressed
                        ? c.textPrimary
                        : c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
