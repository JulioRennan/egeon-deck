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
import '../../domain/entities/file_queries.dart';
import '../cubit/changes_cubit.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_tree_cubit.dart';
import 'changes_pane.dart';
import 'files_rail.dart';
import 'files_rows.dart';
import 'files_search_pane.dart';

/// A lateral dos arquivos: "Ir para arquivo ⌘P" no alto e, embaixo, o que o
/// trilho escolheu — a árvore, os commits, os turnos, ou a busca (⌘⇧F).
class FilesSidebar extends StatelessWidget {
  const FilesSidebar({
    required this.pane,
    required this.width,
    required this.onGoTo,
    this.agents,
    super.key,
  });

  final FilesPane pane;
  final double width;
  final VoidCallback onGoTo;
  final Widget? agents;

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
          ?agents,
          Expanded(
            child: switch (pane) {
              FilesPane.search => const FilesSearchPane(),
              FilesPane.changes => const CommitsPane(),
              FilesPane.turns => const TurnsPane(),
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
      SliverToBoxAdapter(child: _SectionTitle('Projeto')),
      ProjectTree(),
      SliverToBoxAdapter(child: SizedBox(height: EgeonSpace.s3)),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      EgeonSpace.s2,
      EgeonSpace.s1,
      EgeonSpace.s2,
      6,
    ),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(color: context.eg.textSecondary),
    ),
  );
}

/// Os arquivos por commitar, de quem quer que tenha mexido — agente, comando
/// de shell ou você. O clique mostra o diff no arquivo; com ⌘ ou ⌥, abre o
/// arquivo. A pasta nova vem numa chave só do `git status` e abre no lugar.
class PendingFiles extends StatelessWidget {
  const PendingFiles({super.key});

  @override
  Widget build(BuildContext context) {
    final board = context.select((FilesCubit f) => f.state.board);
    if (board == null) return const SizedBox();
    final tree = context.watch<FilesTreeCubit>().state;
    final paths = board.status.keys.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final path in paths)
          ..._rows(context, board, tree, path, board.status[path], 0),
      ],
    );
  }

  Iterable<Widget> _rows(
    BuildContext context,
    FilesBoard board,
    FilesTreeState tree,
    String path,
    GitMark? mark,
    int depth,
  ) sync* {
    final c = context.eg;
    final folder = path.endsWith('/');
    final bare = folder ? path.substring(0, path.length - 1) : path;
    final cut = bare.lastIndexOf('/');
    final open =
        folder && tree is FilesTreeShown && tree.expanded.contains(bare);
    yield FilesRow(
      key: ValueKey('pending-$path'),
      indent: EgeonSpace.s2 + depth * 14,
      semanticLabel: path,
      onPressed: () {
        if (folder) {
          unawaited(context.read<FilesTreeCubit>().toggle(bare));
        } else if (mark != GitMark.deleted && (besidePressed || textPressed)) {
          context.read<FilesCubit>().openFile(
            path,
            beside: besidePressed,
            text: textPressed,
          );
        } else {
          unawaited(
            context.read<ChangesCubit>().open(const PendingView(), focus: path),
          );
        }
      },
      children: [
        if (folder)
          RowIcon(open ? EgIcons.chevronDown : EgIcons.chevronRight)
        else if (depth > 0)
          const SizedBox(width: EgeonSpace.s3),
        FileTypeIcon(bare, folder: folder, open: open),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: bare.substring(cut + 1)),
                if (cut > 0 && depth == 0)
                  TextSpan(
                    text: '  ${bare.substring(0, cut)}',
                    style: TextStyle(color: c.textMuted),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(color: c.textPrimary),
          ),
        ),
        AgentSquares(board.touched[path] ?? const []),
        GitLetter(mark),
      ],
    );
    if (!open) return;
    for (final e in tree.entries[bare] ?? const <FileEntry>[]) {
      yield* _rows(
        context,
        board,
        tree,
        '$bare/${e.name}${e.dir ? '/' : ''}',
        mark,
        depth + 1,
      );
    }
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
              return FilesRow(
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
            },
          );
        },
      ),
    );
  }

  static bool _sameKeys(Map<String, GitMark> a, Map<String, GitMark> b) =>
      a.length == b.length && a.keys.every(b.containsKey);
}
