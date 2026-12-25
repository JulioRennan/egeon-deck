import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/change_set.dart';
import '../cubit/changes_cubit.dart';
import '../cubit/commits_cubit.dart';
import '../cubit/files_cubit.dart';
import '../cubit/turns_cubit.dart';
import 'file_time.dart';
import 'files_rows.dart';
import 'files_sidebar.dart';

/// A lateral dos commits: o que não foi commitado, a branch inteira e cada
/// commit. O clique abre o diff no lugar dos editores.
class CommitsPane extends StatelessWidget {
  const CommitsPane({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => inject<CommitsCubit>(context.read<FilesCubit>().workbenchId),
    child: BlocListener<FilesCubit, FilesState>(
      // Commitar esvazia o `status`; trocar de branch muda a branch.
      listenWhen: (a, b) =>
          a.board?.branch != b.board?.branch ||
          a.board?.status.length != b.board?.status.length,
      listener: (context, _) => unawaited(context.read<CommitsCubit>().load()),
      child: const _Commits(),
    ),
  );
}

class _Commits extends StatelessWidget {
  const _Commits();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CommitsCubit>().state;
    final open = switch (context.watch<ChangesCubit>().state) {
      ChangesOpen(:final view) => view,
      ChangesClosed() => null,
    };
    final changes = context.read<ChangesCubit>();
    // O que não foi commitado vem do quadro e não espera os commits.
    final log = state is CommitsShown ? state.log : const CommitLog();
    if (!log.repo) {
      return const PaneNote(
        'A pasta desta bancada não está num repositório git.',
      );
    }
    final clean = context.select(
      (FilesCubit f) => f.state.board?.status.isEmpty ?? true,
    );
    Widget commit(CommitEntry c) => _LogRow(
      key: ValueKey('commit-${c.sha}'),
      selected: open is CommitView && open.commit.sha == c.sha,
      title: c.subject,
      detail: '${c.mine ? 'você' : c.author} · ${historyStamp(c.at)}',
      onPressed: () => changes.open(CommitView(c)),
    );
    final base = log.base;
    return ListView(
      padding: const EdgeInsets.only(bottom: EgeonSpace.s3),
      children: [
        _LogRow(
          key: const ValueKey('changes-pending'),
          selected: open is PendingView,
          title: 'Não commitado',
          detail: clean ? 'nada pendente' : 'o que mudou desde o último commit',
          onPressed: () => changes.open(const PendingView()),
        ),
        const PendingFiles(),
        if (base != null && log.ahead.isNotEmpty) ...[
          _LogRow(
            key: const ValueKey('changes-branch'),
            selected: open is BranchView,
            title: 'Branch inteira',
            detail: '${log.branch ?? 'HEAD'} contra $base',
            onPressed: () =>
                changes.open(BranchView(branch: log.branch, base: base)),
          ),
          const PaneTitle('Commits da branch'),
          for (final c in log.ahead) commit(c),
        ],
        if (log.before.isNotEmpty) ...[
          PaneTitle(log.ahead.isEmpty ? 'Commits' : 'Antes da branch'),
          for (final c in log.before) commit(c),
        ],
      ],
    );
  }
}

/// A lateral dos turnos: o que cada agente mudou, do mais novo ao mais velho.
class TurnsPane extends StatelessWidget {
  const TurnsPane({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => inject<TurnsCubit>(context.read<FilesCubit>().workbenchId),
    child: const _Turns(),
  );
}

class _Turns extends StatelessWidget {
  const _Turns();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = context.watch<TurnsCubit>().state;
    final open = switch (context.watch<ChangesCubit>().state) {
      ChangesOpen(view: TurnView(:final turn)) => turn.id,
      _ => null,
    };
    if (state is! TurnsShown) return const SizedBox();
    if (!state.log.repo) {
      return const PaneNote(
        'A pasta desta bancada não está num repositório git, e é com ele que '
        'os turnos são comparados.',
      );
    }
    final turns = state.log.turns;
    if (turns.isEmpty) {
      return const PaneNote(
        'Os turnos aparecem aqui a partir do próximo prompt que você mandar a '
        'um agente.',
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: EgeonSpace.s3),
      children: [
        const PaneTitle('Turnos'),
        for (final (i, t) in turns.indexed)
          _LogRow(
            key: ValueKey('turn-${t.id}'),
            selected: t.id == open,
            lead: t.node,
            leadColor: agentColor(c, t.node),
            stamp: historyStamp(t.startedAt),
            title: t.prompt?.replaceAll('\n', ' ') ?? 'Turno sem conversa',
            detail: switch (t.files) {
              null => 'trabalhando…',
              0 => 'sem mudanças',
              1 => '1 arquivo',
              final n => '$n arquivos',
            },
            trailing: switch (t.files) {
              null => const Spinner(size: 12),
              0 => null,
              _ => AddedRemoved(added: t.added, removed: t.removed),
            },
            onPressed: t.files == 0
                ? null
                : () => context.read<ChangesCubit>().open(TurnView(turns, i)),
          ),
      ],
    );
  }
}

class PaneTitle extends StatelessWidget {
  const PaneTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      EgeonSpace.s2,
      EgeonSpace.s3,
      EgeonSpace.s2,
      6,
    ),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(color: context.eg.textSecondary),
    ),
  );
}

class PaneNote extends StatelessWidget {
  const PaneNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(EgeonSpace.s2),
    child: Text(
      text,
      style: EgeonType.small.copyWith(color: context.eg.textMuted),
    ),
  );
}

/// Um commit ou turno: [lead] e [stamp] em cima, se houver, o título e o
/// detalhe embaixo.
class _LogRow extends StatelessWidget {
  const _LogRow({
    required this.title,
    required this.detail,
    required this.selected,
    required this.onPressed,
    this.lead,
    this.leadColor,
    this.stamp,
    this.trailing,
    super.key,
  });

  final String title;
  final String detail;
  final bool selected;
  final VoidCallback? onPressed;
  final String? lead;
  final Color? leadColor;
  final String? stamp;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final caption = EgeonType.caption.copyWith(
      color: c.textMuted,
      fontWeight: FontWeight.w400,
    );
    Text line(String text, TextStyle style) =>
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: title,
      builder: (context, s) => Container(
        margin: const EdgeInsets.only(bottom: EgeonSpace.s05),
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s2,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: selected
              ? c.accentSoft
              : s.hovered
              ? EgeonColors.overlay4
              : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: EgeonSpace.s05,
          children: [
            if (lead case final lead?)
              Row(
                spacing: EgeonSpace.s2,
                children: [
                  Expanded(
                    child: line(
                      lead,
                      EgeonType.small.copyWith(
                        color: leadColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(stamp ?? '', style: caption),
                ],
              ),
            line(
              title,
              EgeonType.small.copyWith(
                color: onPressed == null ? c.textMuted : c.textPrimary,
              ),
            ),
            SizedBox(
              height: EgeonEditorSize.counter + EgeonSpace.s05,
              child: Row(
                spacing: EgeonSpace.s2,
                children: [
                  Expanded(child: line(detail, caption)),
                  ?trailing,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
