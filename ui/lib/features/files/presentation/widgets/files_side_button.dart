import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/square_button.dart';
import '../../../../commons/widgets/eg/tool_button.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/files_cubit.dart';

/// "Arquivos ao lado ⌘⇧E": na barra flutuante do canvas ([toolbar]) e no
/// cabeçalho da conversa; aceso com o editor ao lado. Com a janela de prévia
/// à vista, leva ao editor (decisão 101).
class FilesSideButton extends StatelessWidget {
  const FilesSideButton({this.toolbar = false, super.key});

  final bool toolbar;

  @override
  Widget build(BuildContext context) {
    final open = context.select(
      (FilesCubit f) => f.layout.side && !f.layout.showsPreview,
    );
    final toggle = context.read<FilesCubit>().toggleSide;
    const tip = 'Arquivos ao lado';
    final keys = appShortcutLabel('E', shift: true);
    if (toolbar) {
      return ToolButton(
        key: const ValueKey('files-side'),
        icon: EgIcons.split,
        tooltip: tip,
        shortcut: keys,
        selected: open,
        onPressed: toggle,
      );
    }
    return SquareButton(
      key: const ValueKey('files-side'),
      icon: EgIcons.split,
      tooltip: tip,
      shortcut: keys,
      size: EgeonSize.controlSm,
      selected: open,
      onPressed: toggle,
    );
  }
}
