import 'dart:async';

import 'package:egeon_client/features/duo/domain/duo_order.dart';
import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../duo_actions.dart';
import 'ask_buttons.dart';
import 'duo_face.dart';
import 'job_parts.dart';

/// As tarefas do Duo: a que espera você, as que andam, a fila e as feitas, por
/// dia.
class DuoJobsView extends StatelessWidget {
  const DuoJobsView({
    required this.duo,
    required this.board,
    required this.target,
    required this.onResult,
    required this.onReply,
    required this.onAdjust,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;

  /// A tarefa de que se veio ver; nula, a lista desde o alto.
  final String? target;
  final ValueChanged<DuoJob> onResult;
  final ValueChanged<DuoJob> onReply;
  final ValueChanged<DuoJob> onAdjust;

  @override
  Widget build(BuildContext context) {
    final open = duoOpenJobs(duo);
    final past = duoPastJobs(duo);
    if (open.isEmpty && past.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyNote(
            title: 'Nenhuma tarefa',
            text: 'Peça algo na conversa e ela aparece aqui.',
            child: DuoStanding(duo, size: 108),
          ),
        ),
      );
    }
    final now = TickingClock.clock();
    final days = <String, List<DuoJob>>{};
    for (final job in past) {
      (days[dayTitle(closedAtOf(job), now)] ??= []).add(job);
    }
    return SingleChildScrollView(
      key: const ValueKey('duo-jobs'),
      padding: EdgeInsets.fromLTRB(12, 14, 12, footerInset(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final job in open)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _Reveal(
                key: ValueKey('duo-job-${job.id}'),
                on: job.id == target,
                child: _OpenJob(
                  duo: duo,
                  board: board,
                  job: job,
                  onResult: () => onResult(job),
                  onReply: () => onReply(job),
                  onAdjust: () => onAdjust(job),
                ),
              ),
            ),
          for (final MapEntry(key: day, value: jobs) in days.entries)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 10),
              child: Section(
                title: day,
                children: ruled(context, [
                  for (final job in jobs)
                    _Reveal(
                      key: ValueKey('duo-job-${job.id}'),
                      on: job.id == target,
                      child: _PastJob(job, onResult: () => onResult(job)),
                    ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rola até o filho quando ele é o que se veio ver.
class _Reveal extends StatefulWidget {
  const _Reveal({required this.on, required this.child, super.key});

  final bool on;
  final Widget child;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  @override
  void initState() {
    super.initState();
    if (widget.on) _show();
  }

  @override
  void didUpdateWidget(_Reveal old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _show();
  }

  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) unawaited(Scrollable.ensureVisible(context, alignment: 0.05));
  });

  @override
  Widget build(BuildContext context) => widget.child;
}

class _OpenJob extends StatelessWidget {
  const _OpenJob({
    required this.duo,
    required this.board,
    required this.job,
    required this.onResult,
    required this.onReply,
    required this.onAdjust,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;
  final VoidCallback onResult;
  final VoidCallback onReply;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final waits = job.state.waitsYou;
    final bench = board.benchOf(job);
    void move(DuoMove move) => unawaited(moveJob(context, duo, job, move));
    final open = TouchButton(
      key: ValueKey('duo-job-bench-${job.id}'),
      label: 'Abrir a bancada',
      padding: 8,
      onPressed: bench == null
          ? null
          : () => unawaited(push(context, BenchPage(benchId: bench.id))),
    );
    // Na pronta a lista já está toda conferida: a barra basta.
    final list = job.items.isNotEmpty && job.state != DuoJobState.ready;
    return Panel(
      edge: waits || job.kept != null
          ? c.attention.withValues(alpha: 0.4)
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            JobHead(duo: duo, board: board, job: job),
            if (list) JobItems(job),
            if (job.kept case final kept?) ...[
              Text(
                'A bancada ficou, porque só nela existe: $kept',
                style: TouchType.small.copyWith(color: c.textSecondary),
              ),
              ButtonRow([
                if (bench != null) open,
                TouchButton(
                  key: ValueKey('duo-clear-${job.id}'),
                  label: 'Apagar mesmo assim',
                  kind: TouchKind.danger,
                  padding: 8,
                  onPressed: () => unawaited(clearKept(context, duo, job)),
                ),
              ]),
            ] else if (waits) ...[
              if (askWhy(job) ?? (_asks ? askTitle(job) : null) case final why?)
                Text(why, style: TouchType.hint),
              AskButtons(
                duo: duo,
                job: job,
                onResult: onResult,
                onReply: onReply,
                onAdjust: onAdjust,
              ),
              if (_asks && bench != null) open,
            ] else if (job.state == DuoJobState.withYou)
              ButtonRow([
                TouchButton(
                  label: 'Devolver',
                  kind: TouchKind.primary,
                  padding: 8,
                  onPressed: () => move(DuoMove.handBack),
                ),
                if (bench != null) open,
              ])
            else if (job.state == DuoJobState.queued)
              TouchButton(
                key: ValueKey('duo-drop-${job.id}'),
                label: 'Tirar da fila',
                padding: 8,
                onPressed: () => unawaited(dropJob(context, duo, job)),
              )
            else if (bench != null)
              ButtonRow([
                open,
                if (job.state.canTakeOver)
                  TouchButton(
                    key: ValueKey('duo-take-${job.id}'),
                    label: 'Assumir',
                    padding: 8,
                    onPressed: () => move(DuoMove.takeOver),
                  ),
              ]),
          ],
        ),
      ),
    );
  }

  bool get _asks => job.state == DuoJobState.asking;
}

class _PastJob extends StatelessWidget {
  const _PastJob(this.job, {required this.onResult});

  final DuoJob job;
  final VoidCallback onResult;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final fine = job.state.isDone;
    final said = job.delivery?.summary;
    final row = Semantics(
      label: jobNow(job),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: touchTarget),
        child: Row(
          children: [
            EgIcon(
              fine ? EgIcons.check : EgIcons.x,
              color: fine ? c.success : c.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                job.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TouchType.body,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              clockText(closedAtOf(job)),
              style: TouchType.mono(13).copyWith(color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
    if (job.state != DuoJobState.done) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        if (said != null)
          Padding(
            padding: const EdgeInsets.only(left: 26, bottom: 10),
            child: Text(
              said,
              style: TouchType.small.copyWith(color: c.textSecondary),
            ),
          ),
        if (job.result != null)
          Padding(
            padding: const EdgeInsets.only(left: 26, bottom: 12),
            child: KeptButton(job, onPressed: onResult),
          ),
      ],
    );
  }
}
