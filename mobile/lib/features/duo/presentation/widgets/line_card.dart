import 'dart:async';

import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_errand.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../bench/presentation/page/bench_page.dart';
import '../duo_actions.dart';
import 'job_parts.dart';

const _inner = EdgeInsets.all(14);

/// O cartão de uma fala. O conteúdo é o de agora, não o de quando ele falou.
class LineCard extends StatelessWidget {
  const LineCard({
    required this.duo,
    required this.board,
    required this.card,
    required this.answered,
    required this.past,
    required this.onJob,
    required this.onResult,
    this.top = 0,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoCard card;

  /// Você já falou depois deste cartão: a sugestão não pergunta mais.
  final bool answered;

  /// Há um cartão mais novo da mesma tarefa: este vira uma linha.
  final bool past;
  final ValueChanged<DuoJob> onJob;
  final ValueChanged<DuoJob> onResult;

  /// O vão até a fala, que só existe se houver cartão.
  final double top;

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    if (body == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: body,
    );
  }

  /// Nulo, aquilo de que ele falava já não existe, ou há um quadro mais novo.
  Widget? _body(BuildContext context) {
    switch (card.kind) {
      case DuoCardKind.status:
        return past ? null : _status(context);
      case DuoCardKind.routine:
        final routine = duo.routine(card.routine);
        return routine == null ? null : _routine(context, routine);
      case DuoCardKind.errand:
        final errand = duo.errand(card.errand);
        return errand == null ? null : _errand(context, errand);
      case DuoCardKind.benches:
        final benches = [
          for (final id in card.benches) ?board.organization.bench(id),
        ];
        return benches.isEmpty ? null : _benches(context, benches);
      case DuoCardKind.remove:
        return _remove(context);
      case DuoCardKind.memory:
        return _memory(context);
      case DuoCardKind.task ||
          DuoCardKind.bench ||
          DuoCardKind.delivery ||
          DuoCardKind.question ||
          DuoCardKind.stuck ||
          DuoCardKind.kept:
        final job = duo.job(card.job);
        if (job == null) return null;
        return past ? _then(context, job) : _job(context, job);
    }
  }

  Widget _job(BuildContext context, DuoJob job) => Panel(
    key: ValueKey('duo-card-${job.id}'),
    edge: job.state.waitsYou
        ? context.eg.attention.withValues(alpha: 0.4)
        : null,
    semanticLabel: 'Ver a tarefa ${job.title}. ${jobNow(job)}',
    onPressed: () => onJob(job),
    child: Padding(
      padding: _inner,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          JobHead(duo: duo, board: board, job: job),
          if (job.underway.isNotEmpty) ...[
            const SizedBox(height: 12),
            JobUnderway(job),
          ],
          if (job.state == DuoJobState.done && job.result != null) ...[
            const SizedBox(height: 12),
            KeptButton(job, onPressed: () => onResult(job)),
          ],
        ],
      ),
    ),
  );

  Widget _then(BuildContext context, DuoJob job) => Pressable(
    semanticLabel: 'Ver a tarefa ${job.title}',
    onPressed: () => onJob(job),
    builder: (context, s) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: touchTarget),
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: Text(
          '${cardThen(card.kind)}: ${job.title}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TouchType.small.copyWith(
            color: s.pressed
                ? context.eg.textPrimary
                : context.eg.textSecondary,
          ),
        ),
      ),
    ),
  );

  Widget _status(BuildContext context) {
    final open = [
      for (final job in duo.jobs)
        if (!job.state.isOver) job,
    ];
    return Panel(
      child: Padding(
        padding: open.isEmpty
            ? _inner
            : const EdgeInsets.symmetric(horizontal: 14),
        child: open.isEmpty
            ? Text(
                'Nenhuma tarefa aberta agora.',
                style: TouchType.hint.copyWith(color: context.eg.textSecondary),
              )
            : Column(
                children: ruled(context, [
                  for (final job in open)
                    ListRow(
                      title: job.title,
                      detail: jobNow(job),
                      opens: true,
                      onPressed: () => onJob(job),
                    ),
                ]),
              ),
      ),
    );
  }

  Widget _routine(BuildContext context, DuoRoutine routine) => Panel(
    child: Padding(
      padding: _inner,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(routineName(routine.form), style: TouchType.name),
          Text(
            '${whenText(routine.form.when)}. '
            '${routineNext(routine, TickingClock.clock())}',
            style: TouchType.small.copyWith(color: context.eg.textSecondary),
          ),
          if (card.suggests && !answered) ...[
            const SizedBox(height: 12),
            TouchButton(
              key: ValueKey('duo-suggested-${routine.id}'),
              label: 'Pode abrir a tarefa',
              kind: TouchKind.primary,
              onPressed: () => unawaited(
                askDuo(
                  context,
                  (duos) => duos.say(duo.id, 'Pode abrir a tarefa'),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _errand(BuildContext context, DuoErrand errand) {
    final c = context.eg;
    final bench = board.organization.bench(errand.workbench);
    return Panel(
      semanticLabel:
          'Recado para ${errand.node}, em ${errand.bench}. '
          '${errandNow(errand)}',
      onPressed: bench == null ? null : () => _open(context, bench.id),
      child: Padding(
        padding: _inner,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              bench == null
                  ? TextSpan(text: errand.bench)
                  : benchSpan(c, bench),
              style: TouchType.name,
            ),
            Text(
              errand.text.isEmpty
                  ? 'Acompanhando ${errand.node}'
                  : 'Para ${errand.node}: ${errand.text}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TouchType.small.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 6),
            Text(
              errandNow(errand),
              style: TouchType.button.copyWith(
                color: switch (errand.state) {
                  DuoErrandState.working => c.running,
                  DuoErrandState.back => c.success,
                  DuoErrandState.lost => c.attention,
                  DuoErrandState.waiting => c.textSecondary,
                },
              ),
            ),
            if (errand.back case final back?)
              Text(
                back,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                style: TouchType.hint,
              ),
          ],
        ),
      ),
    );
  }

  Widget _benches(BuildContext context, List<OrgBench> benches) => Panel(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: ruled(context, [
          for (final bench in benches)
            ListRow(
              key: ValueKey('duo-card-bench-${bench.id}'),
              name: benchSpan(context.eg, bench),
              detail: benchNow(board, bench.id),
              opens: true,
              onPressed: () => _open(context, bench.id),
            ),
        ]),
      ),
    ),
  );

  /// Remover mostra antes o que se perde, e isso só o computador sabe mostrar.
  Widget _remove(BuildContext context) {
    final id = card.benches.firstOrNull;
    final bench = id == null ? null : board.organization.bench(id);
    return Text(
      bench == null
          ? 'A bancada ${card.name ?? ''} foi removida'
          : 'Para remover a bancada ${bench.name}, use o computador: lá você '
                'vê antes o que se perde.',
      style: TouchType.small.copyWith(color: context.eg.textSecondary),
    );
  }

  Widget _memory(BuildContext context) {
    final number = card.fact;
    final kept = duo.memory.any((fact) => fact.number == number);
    return Row(
      children: [
        Expanded(
          child: Text(
            '${kept ? 'Guardei na memória' : 'Esqueci'}: ${card.text}',
            style: TouchType.small.copyWith(color: context.eg.textSecondary),
          ),
        ),
        if (number != null)
          TouchButton(
            key: ValueKey('duo-memory-$number'),
            label: kept ? 'Desfazer' : 'Guardar de novo',
            kind: TouchKind.ghost,
            padding: 8,
            onPressed: () => unawaited(
              askDuo(
                context,
                (duos) => duos.forget(duo.id, number, back: !kept),
              ),
            ),
          ),
      ],
    );
  }

  static void _open(BuildContext context, String bench) =>
      unawaited(push(context, BenchPage(benchId: bench)));
}
