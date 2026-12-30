import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/change_set.dart';
import '../../domain/entities/file_document.dart';
import '../cubit/changes_cubit.dart';
import '../cubit/file_cubit.dart';
import '../cubit/files_cubit.dart';
import 'file_time.dart';
import 'files_actions.dart';
import 'files_rows.dart';

/// "Histórico do arquivo": a linha do tempo do arquivo da aba ativa — os
/// turnos dos agentes (quadrado na cor dele) e os commits.
class FileHistoryPanel extends StatelessWidget {
  const FileHistoryPanel({this.onClose, this.width, super.key});

  final VoidCallback? onClose;

  /// Nulo ocupa o que tiver (a lateral do split).
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final path = context.select((FilesCubit f) => f.layout.activeDocument);
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: width == null ? c.obsidian : c.graphite,
        border: width == null
            ? Border(right: BorderSide(color: c.lineSubtle))
            : Border(left: BorderSide(color: c.lineSubtle)),
      ),
      padding: const EdgeInsets.fromLTRB(18, EgeonSpace.s4, 18, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Histórico do arquivo',
                  style: EgeonType.label.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onClose != null)
                IconButton(
                  key: const ValueKey('history-close'),
                  icon: EgIcons.x,
                  tooltip: 'Fechar',
                  compact: true,
                  onPressed: onClose,
                ),
            ],
          ),
          const SizedBox(height: EgeonSpace.s4),
          Expanded(
            child: path == null
                ? Text(
                    'Abra um arquivo para ver quem mexeu nele.',
                    style: EgeonType.small.copyWith(color: c.textMuted),
                  )
                : BlocProvider(
                    key: ValueKey('history-$path'),
                    create: (_) => inject<FileCubit>((
                      workbenchId: files.workbenchId,
                      path: path,
                    )),
                    child: BlocBuilder<FileCubit, FileState>(
                      builder: (context, state) {
                        final history =
                            state.document?.history ?? const <FileEvent>[];
                        if (history.isEmpty) {
                          return Text(
                            state is FileLoading
                                ? ''
                                : 'Nenhum agente nem commit mexeu neste arquivo.',
                            style: EgeonType.small.copyWith(color: c.textMuted),
                          );
                        }
                        return ListView(
                          children: [
                            for (final (i, e) in history.indexed)
                              _Event(
                                event: e,
                                last: i == history.length - 1,
                                path: path,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Event extends StatelessWidget {
  const _Event({required this.event, required this.last, required this.path});

  final FileEvent event;
  final bool last;
  final String path;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final actions = FilesActions.maybeOf(context);
    final files = context.read<FilesCubit>();
    final event = this.event;
    final (who, color) = switch (event) {
      FileEdit(:final node) ||
      FileRead(:final node) => (node, agentColor(c, node)),
      FileCommit(:final mine, :final author) => (
        mine ? 'você' : author,
        c.textMuted,
      ),
    };
    final meta = EgeonType.monoMeta.copyWith(
      color: c.textMuted,
      fontWeight: FontWeight.w400,
    );
    final body = EgeonType.small.copyWith(
      color: c.textSecondary,
      height: 20 / 13,
    );
    final showTurn = actions?.onShowTurn;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s3,
        children: [
          Column(
            children: [
              const SizedBox(height: 6),
              Container(
                width: EgeonSize.dot,
                height: EgeonSize.dot,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(EgeonSpace.s05),
                ),
              ),
              if (!last)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SizedBox(width: 1, child: ColoredBox(color: c.line)),
                  ),
                ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    spacing: EgeonSpace.s2,
                    children: [
                      Text(
                        who,
                        style: EgeonType.small.copyWith(
                          color: color,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(historyStamp(event.at), style: meta),
                    ],
                  ),
                  const SizedBox(height: 2),
                  switch (event) {
                    FileEdit() => Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: _editText(event)),
                          TextSpan(
                            text: '+${event.added}',
                            style: EgeonEditorType.tag.copyWith(
                              color: c.diffAddFg,
                            ),
                          ),
                          const TextSpan(text: ' '),
                          TextSpan(
                            text: '−${event.removed}',
                            style: EgeonEditorType.tag.copyWith(
                              color: c.diffDelFg,
                            ),
                          ),
                        ],
                      ),
                      style: body,
                    ),
                    FileRead() => Text('Leu o arquivo', style: body),
                    FileCommit(:final sha, :final subject) => Text(
                      'Commit ${sha.length > 6 ? sha.substring(0, 6) : sha}'
                      ' · “$subject”',
                      style: body,
                    ),
                  },
                  if (event case FileEdit(:final from?))
                    _Link(
                      key: ValueKey('history-lines-$from'),
                      label: 'Ir para as linhas',
                      onPressed: () => files.reveal(path, from),
                    ),
                  if (event is FileCommit)
                    _Link(
                      key: ValueKey('history-commit-${event.sha}'),
                      label: 'Ver o que mudou',
                      onPressed: () => context.read<ChangesCubit>().open(
                        CommitView(
                          CommitEntry(
                            sha: event.sha,
                            author: event.author,
                            subject: event.subject,
                            mine: event.mine,
                            at: event.at,
                          ),
                        ),
                        focus: path,
                      ),
                    ),
                  if (showTurn != null)
                    if (event
                        case FileEdit(:final message?) ||
                            FileRead(:final message?))
                      _Link(
                        key: ValueKey('history-turn-$message'),
                        label: 'Ver turno na conversa',
                        onPressed: () => showTurn(message),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _editText(FileEdit e) => switch ((e.from, e.to)) {
    (final from?, final to?) when from == to => 'Editou a linha $from · ',
    (final from?, final to?) => 'Editou linhas $from–$to · ',
    _ => 'Editou · ',
  };
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Pressable(
        onPressed: onPressed,
        builder: (context, s) => Text(
          label,
          style: EgeonType.caption.copyWith(
            color: s.hovered ? c.accentHover : c.accent,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }
}
