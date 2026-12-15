import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../widgets/files_workbench.dart';

/// O modo Arquivos da bancada (⌥⌘3): o editor ocupa a bancada, com a coluna
/// do trilho das bancadas à esquerda ([leftInset]).
class FilesModePage extends StatelessWidget {
  const FilesModePage({required this.leftInset, this.panel, super.key});

  final double leftInset;

  /// O painel embaixo dos editores (o terminal, decisão 94), que é de outra
  /// feature: quem o monta é a home.
  final Widget Function(Widget editors)? panel;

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
          Expanded(child: FilesWorkbench(full: true, panel: panel)),
        ],
      ),
    );
  }
}
