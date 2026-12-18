import '../../../../commons/widgets/file_type_icon.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/files_board.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_tree_cubit.dart';
import 'files_rail.dart';
import 'editor_drop.dart';
import 'files_rows.dart';
import 'files_search_pane.dart';

/// A lateral dos arquivos: "Ir para arquivo ⌘P" no alto e, embaixo, o que o
/// trilho escolheu — as mudanças e a árvore, só as mudanças, ou a busca.
class FilesSidebar extends StatelessWidget {
  const FilesSidebar({
    required this.pane,
    required this.width,
    required this.onGoTo,
    super.key,
  });

  final FilesPane pane;
  final double width;
  final VoidCallback onGoTo;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: c.obsidian,
        border: Border(right: BorderSide(color: c.lineSubtle)),
      ),
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s2,
        EgeonSpace.s3,
        EgeonSpace.s2,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pane != FilesPane.search) _GoToField(onPressed: onGoTo),
          Expanded(
            child: switch (pane) {
              FilesPane.search => const FilesSearchPane(),
              FilesPane.changes => ListView(
                children: const [
                  BenchChanges(),
                  SizedBox(height: EgeonSpace.s3),
                ],
              ),
              FilesPane.explorer => const _Explorer(),
            },
          ),
        ],
      ),
    );
  }
}

class _GoToField extends StatelessWidget {
  const _GoToField({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s1,
        0,
        EgeonSpace.s1,
        EgeonSpace.s2 + 2,
      ),
      child: Pressable(
        key: const ValueKey('files-goto'),
        onPressed: onPressed,
        semanticLabel: 'Ir para arquivo',
        builder: (context, s) => Container(
          height: EgeonEditorSize.field,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
            border: Border.all(
              color: s.hovered ? c.controlBorderHover : c.controlBorder,
            ),
          ),
          child: Row(
            spacing: EgeonSpace.s2,
            children: [
              EgIcon(
                EgIcons.search,
                size: EgeonSize.iconSm,
                color: c.textMuted,
              ),
              Expanded(
                child: Text(
                  'Ir para arquivo',
                  maxLines: 1,
                  style: EgeonType.small.copyWith(color: c.textMuted),
                ),
              ),
              Text(
                editorShortcutLabel('P'),
                style: EgeonEditorType.tag.copyWith(color: c.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Explorer extends StatelessWidget {
  const _Explorer();

  @override
  Widget build(BuildContext context) => const CustomScrollView(
    slivers: [
      SliverToBoxAdapter(child: BenchChanges()),
      SliverToBoxAdapter(child: _SectionTitle('Projeto', top: 16)),
      ProjectTree(),
      SliverToBoxAdapter(child: SizedBox(height: EgeonSpace.s3)),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.top = 4});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(EgeonSpace.s2, top, EgeonSpace.s2, 6),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(color: context.eg.textSecondary),
    ),
  );
}

/// "Mudanças da bancada": as mudanças pendentes agrupadas por agente, com o
/// nome na cor dele, e a linha de quem só leu.
class BenchChanges extends StatefulWidget {
  const BenchChanges({super.key});

  @override
  State<BenchChanges> createState() => _BenchChangesState();
}

class _BenchChangesState extends State<BenchChanges> {
  final _closed = <String>{};

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<FilesCubit>();
    final board = context.select((FilesCubit f) => f.state.board);
    if (board == null) return const SizedBox();
    final active = board.layout.activeDocument;
    if (board.changes.isEmpty && board.readOnly.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('Mudanças da bancada'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
            child: Text(
              'Nenhum agente mexeu em arquivo nesta conversa.',
              style: EgeonType.small.copyWith(color: c.textMuted),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('Mudanças da bancada'),
        for (final agent in board.changes) ...[
          FilesRow(
            key: ValueKey('changes-${agent.node}'),
            onPressed: () => setState(() {
              if (!_closed.remove(agent.node)) _closed.add(agent.node);
            }),
            children: [
              RowIcon(
                _closed.contains(agent.node)
                    ? EgIcons.chevronRight
                    : EgIcons.chevronDown,
              ),
              RowName(
                agent.node,
                color: agentColor(c, agent.node),
                weight: FontWeight.w500,
              ),
              Text(
                '${agent.files.length}',
                style: EgeonEditorType.tag.copyWith(color: c.textMuted),
              ),
            ],
          ),
          if (!_closed.contains(agent.node))
            for (final f in agent.files)
              FilesRow(
                key: ValueKey('change-${agent.node}-${f.path}'),
                indent: 26,
                selected: f.path == active,
                semanticLabel: f.path,
                onPressed: () => cubit.openFile(
                  f.path,
                  beside: besidePressed,
                  text: textPressed,
                ),
                children: [
                  FileTypeIcon(f.path),
                  RowName(f.path.split('/').last),
                  AddedRemoved(added: f.added, removed: f.removed),
                ],
              ),
        ],
        for (final r in board.readOnly)
          Container(
            height: filesRowHeight,
            padding: const EdgeInsets.only(left: 26, right: EgeonSpace.s2),
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: r.node,
                    style: TextStyle(color: agentColor(c, r.node)),
                  ),
                  const TextSpan(text: ' só leu'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.small.copyWith(color: c.textMuted),
            ),
          ),
      ],
    );
  }
}

/// A árvore "Projeto": chevron, ícone, nome, os quadradinhos dos agentes que
/// mexeram e a letra do git. Relê as pastas abertas quando o `git status`
/// muda (arquivo novo ou apagado).
class ProjectTree extends StatelessWidget {
  const ProjectTree({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final board = context.select((FilesCubit f) => f.state.board);
    final files = context.read<FilesCubit>();
    final tree = context.read<FilesTreeCubit>();
    return BlocListener<FilesCubit, FilesState>(
      listenWhen: (a, b) =>
          a.board != null &&
          b.board != null &&
          !_sameKeys(a.board!.status, b.board!.status),
      listener: (_, _) => unawaited(tree.refresh()),
      child: BlocBuilder<FilesTreeCubit, FilesTreeState>(
        builder: (context, state) {
          final rows = switch (state) {
            FilesTreeShown() => state.rows(),
            FilesTreeLoading() => const <Never>[],
          };
          final active = board?.layout.activeDocument;
          return SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final row = rows[i];
              final open =
                  row.entry.dir &&
                  (state as FilesTreeShown).expanded.contains(row.path);
              final mark = board?.markOf(row.path);
              final line = FilesRow(
                key: ValueKey('tree-${row.path}'),
                indent: EgeonSpace.s2 + row.depth * 14,
                selected: row.path == active,
                semanticLabel: row.path,
                onPressed: row.entry.dir
                    ? () => unawaited(tree.toggle(row.path))
                    : () => files.openFile(
                        row.path,
                        beside: besidePressed,
                        text: textPressed,
                      ),
                children: [
                  if (row.entry.dir)
                    RowIcon(open ? EgIcons.chevronDown : EgIcons.chevronRight)
                  else
                    const SizedBox(width: EgeonSpace.s3),
                  FileTypeIcon(row.path, folder: row.entry.dir, open: open),
                  RowName(
                    row.entry.name,
                    color: !row.entry.dir && mark == null
                        ? c.textSecondary
                        : null,
                  ),
                  if (!row.entry.dir)
                    AgentSquares(board?.touched[row.path] ?? const []),
                  GitLetter(mark),
                ],
              );
              // O arquivo se arrasta para o editor: abre onde cair.
              return row.entry.dir
                  ? line
                  : EditorTabDraggable(
                      drag: EditorTabDrag(FilesCubit.tabFor(row.path)),
                      child: line,
                    );
            },
          );
        },
      ),
    );
  }

  static bool _sameKeys(Map<String, GitMark> a, Map<String, GitMark> b) =>
      a.length == b.length && a.keys.every(b.containsKey);
}
