import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../theme/egeon_colors.dart';
import '../cubit/files_cubit.dart';
import '../widgets/files_workbench.dart';
import '../widgets/preview_window.dart';

/// O painel Arquivos da bancada (decisão 102): o editor inteiro, ou a janela
/// de prévia que um agente abriu, que toma o lugar dele até fechar
/// (decisão 101).
class FilesPanelPage extends StatelessWidget {
  const FilesPanelPage({this.panel, super.key});

  /// O painel embaixo dos editores (o terminal, decisão 94), que é de outra
  /// feature: quem o monta é a home.
  final Widget Function(Widget editors)? panel;

  @override
  Widget build(BuildContext context) {
    final preview = context.select((FilesCubit f) => f.layout.showsPreview);
    return ColoredBox(
      color: context.eg.obsidian,
      child: preview
          ? const PreviewWindow()
          : FilesWorkbench(full: true, panel: panel),
    );
  }
}
