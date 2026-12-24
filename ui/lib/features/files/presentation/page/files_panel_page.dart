import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../widgets/files_workbench.dart';

/// O painel Arquivos da bancada (decisão 102): o editor inteiro. A janela de
/// prévia do agente fica à parte, à direita da bancada (`PreviewSplit`).
class FilesPanelPage extends StatelessWidget {
  const FilesPanelPage({
    this.panel,
    this.agents,
    this.actions = const [],
    super.key,
  });

  /// Os agentes da bancada, na lateral embaixo do "Ir para arquivo"; também de
  /// outra feature.
  final Widget? agents;

  /// O painel embaixo dos editores (o terminal, decisão 94), que é de outra
  /// feature: quem o monta é a home.
  final Widget Function(Widget editors)? panel;

  /// Os botões da casca no canto das abas.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.eg.obsidian,
    child: FilesWorkbench(
      full: true,
      panel: panel,
      agents: agents,
      actions: actions,
    ),
  );
}
