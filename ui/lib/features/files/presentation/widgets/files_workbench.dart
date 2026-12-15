import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_pane_cubit.dart';
import '../page/files_scope.dart';
import 'editor_group_view.dart';
import 'file_history_panel.dart';
import 'files_rail.dart';
import 'files_sidebar.dart';

/// O editor de arquivos inteiro: trilho, lateral e o grupo de editores. Ao
/// lado (canvas e chat) a divisão empilha o segundo grupo embaixo e o
/// histórico ocupa a lateral; na tela inteira os grupos ficam lado a lado e o
/// histórico é o painel à direita.
class FilesWorkbench extends StatelessWidget {
  const FilesWorkbench({required this.full, this.panel, super.key});

  final bool full;

  /// Na tela inteira, o painel embaixo dos grupos (o terminal), como no VS
  /// Code: a lateral e o histórico ficam de altura inteira.
  final Widget Function(Widget editors)? panel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final layout = context.select((FilesCubit f) => f.layout);
    final changes = context.select(
      (FilesCubit f) => f.state.board?.changeCount ?? 0,
    );
    final pane = context.watch<FilesPaneCubit>().state;
    final history = layout.history;
    final sideHistory = history && !full;
    void goTo() => FilesScope.openPalette(context);
    final groups = _Groups(layout: layout, full: full, line: c.line);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilesRail(
          pane: sideHistory ? null : pane,
          onPane: (p) {
            final panes = context.read<FilesPaneCubit>();
            if (!sideHistory) return panes.toggle(p);
            files.setHistory(false);
            panes.show(p);
          },
          changeCount: changes,
          historyOpen: history,
          onHistory: files.toggleHistory,
        ),
        if (sideHistory)
          SizedBox(
            width: full ? EgeonEditorSize.sidebarFull : EgeonEditorSize.sidebar,
            child: FileHistoryPanel(onClose: () => files.setHistory(false)),
          )
        else if (pane != null)
          FilesSidebar(
            pane: pane,
            width: full ? EgeonEditorSize.sidebarFull : EgeonEditorSize.sidebar,
            onGoTo: goTo,
          ),
        Expanded(
          child: panel?.call(groups) ?? groups,
        ),
        if (full && history)
          FileHistoryPanel(
            width: EgeonEditorSize.history,
            onClose: () => files.setHistory(false),
          ),
      ],
    );
  }
}

class _Groups extends StatelessWidget {
  const _Groups({required this.layout, required this.full, required this.line});

  final EditorLayout layout;
  final bool full;
  final Color line;

  @override
  Widget build(BuildContext context) {
    final views = [
      for (final (i, g) in layout.groups.indexed)
        Expanded(
          child: EditorGroupView(
            key: ValueKey('group-$i'),
            index: i,
            group: g,
            focused: i == layout.focused,
            full: full,
          ),
        ),
    ];
    if (views.length == 1) return Column(children: views);
    final divider = full
        ? SizedBox(width: 1, child: ColoredBox(color: line))
        : SizedBox(height: 1, child: ColoredBox(color: line));
    final children = [views.first, divider, ...views.skip(1)];
    return full
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
  }
}
