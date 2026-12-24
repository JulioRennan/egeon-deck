import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/code_editor.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/files_cubit.dart';
import 'file_time.dart';

/// A barra de 28, mono: "⎇ deck-frete · L 16, C 3 · 3 linhas · TypeScript".
class FileStatusBar extends StatelessWidget {
  const FileStatusBar({this.cursor, this.selected, this.language, super.key});

  final ({int line, int column})? cursor;
  final LineRange? selected;
  final String? language;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final branch = context.select((FilesCubit f) => f.state.board?.branch);
    final style = EgeonType.monoMeta.copyWith(
      color: c.textMuted,
      fontWeight: FontWeight.w400,
    );
    final cursor = this.cursor;
    final selected = this.selected;
    final lines = selected == null ? 0 : selected.to - selected.from + 1;
    return Container(
      height: EgeonEditorSize.statusBar,
      padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s4),
      decoration: BoxDecoration(
        color: c.obsidian,
        border: Border(top: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s4,
        children: [
          if (branch != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                EgIcon(
                  EgIcons.changes,
                  size: EgeonEditorSize.iconXs,
                  color: c.textMuted,
                ),
                Text(branch, style: style),
              ],
            ),
          if (cursor != null)
            Text(
              'L ${cursor.line}, C ${cursor.column}'
              '${lines > 1 ? ' · $lines linhas' : ''}',
              style: style,
            ),
          if (language != null) Text(languageLabel(language!), style: style),
        ],
      ),
    );
  }
}
