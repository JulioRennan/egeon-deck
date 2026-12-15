import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../widgets/files_workbench.dart';

/// O modo Arquivos da bancada (⌥⌘3): o editor ocupa a bancada, com a coluna
/// do trilho das bancadas à esquerda ([leftInset]).
class FilesModePage extends StatelessWidget {
  const FilesModePage({required this.leftInset, super.key});

  final double leftInset;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return ColoredBox(
      color: c.obsidian,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: leftInset,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: c.lineSubtle)),
            ),
          ),
          const Expanded(child: FilesWorkbench(full: true)),
        ],
      ),
    );
  }
}
