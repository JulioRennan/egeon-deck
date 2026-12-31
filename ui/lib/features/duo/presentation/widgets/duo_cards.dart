import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../../domain/entities/duo_line.dart';
import '../../domain/entities/duo_routine.dart';
import '../cubit/duo_screen_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_ask.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// O cartão de uma fala. O conteúdo é o de agora, não o de quando ele falou:
/// a conversa e a tarefa dizem sempre o mesmo.
class DuoCardView extends StatelessWidget {
  const DuoCardView({
    required this.duo,
    required this.board,
    required this.card,
    required this.onBench,
    this.answered = false,
    this.past = false,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoCard card;
  final ValueChanged<String> onBench;

  /// Você já falou depois deste cartão: a sugestão não pergunta mais.
  final bool answered;

  /// Há um cartão mais novo da mesma tarefa: o estado de agora aparece uma vez
  /// só, e este vira uma linha com o que valia ali.
  final bool past;

  static const width = 560.0;

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    if (body == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: width),
        child: SizedBox(width: double.infinity, child: body),
      ),
    );
  }

  /// Nulo, a tarefa ou a rotina de que ele falava já não existe, ou há um
  /// quadro mais novo.
  Widget? _body(BuildContext context) {
    if (card.kind == DuoCardKind.status) {
      return past ? null : _Status(duo, board);
    }
    if (card.kind == DuoCardKind.routine) {
      final routine = duo.routine(card.routine);
      if (routine == null) return null;
      return _Routine(
        duo: duo,
        routine: routine,
        suggests: card.suggests && !answered,
      );
    }
    final job = duo.job(card.job);
    if (job == null) return null;
    if (past) return _Past(duo: duo, job: job, kind: card.kind);
    return switch (card.kind) {
      DuoCardKind.bench => _Bench(
        job: job,
        board: board,
        onBench: onBench,
        duo: duo,
      ),
      DuoCardKind.delivery => _Delivery(duo: duo, job: job),
      DuoCardKind.question ||
      DuoCardKind.stuck when job.state.waitsYou => DuoBox(
        border: context.eg.attention.withValues(alpha: 0.5),
        padding: const EdgeInsets.all(EgeonSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                EgeonSpace.s2,
                EgeonSpace.s1,
                EgeonSpace.s2,
                EgeonSpace.s2,
              ),
              child: Text(
                'Precisa de você, em ${job.title}',
                style: duoSmall(context, color: context.eg.attention),
              ),
            ),
            DuoAsk(duo: duo, job: job),
          ],
        ),
      ),
      _ => _Job(duo: duo, job: job),
    };
  }
}

void _openJob(BuildContext context, Duo duo, DuoJob job) =>
    context.read<DuoScreenCubit>().show(duo.id, job: job.id);

class _Past extends StatelessWidget {
  const _Past({required this.duo, required this.job, required this.kind});

  final Duo duo;
  final DuoJob job;
  final DuoCardKind kind;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: () => _openJob(context, duo, job),
    semanticLabel: 'Abrir a tarefa ${job.title}',
    builder: (context, s) => Text(
      '${cardThen(kind)}: ${job.title}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: duoSmall(
        context,
        color: s.hovered ? context.eg.textPrimary : null,
      ),
    ),
  );
}

/// Como estão todas as tarefas abertas.
class _Status extends StatelessWidget {
  const _Status(this.duo, this.board);

  final Duo duo;
  final DuoBoard board;

  @override
  Widget build(BuildContext context) {
    final open = [
      for (final job in duo.jobs)
        if (!job.state.isOver) job,
    ];
    return DuoBox(
      padding: const EdgeInsets.all(6),
      child: open.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(EgeonSpace.s2),
              child: Text(
                'Nenhuma tarefa aberta agora.',
                style: duoSmall(context),
              ),
            )
          : Column(
              children: [
                for (final job in open)
                  Pressable(
                    key: ValueKey('duo-status-${job.id}'),
                    onPressed: () => _openJob(context, duo, job),
                    semanticLabel: '${job.title}, ${jobNow(job)}',
                    builder: (context, s) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: s.hovered ? EgeonColors.overlay4 : null,
                        borderRadius: BorderRadius.circular(EgeonRadius.md),
                      ),
                      child: Row(
                        spacing: EgeonSpace.s4,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: duoText(context, strong: true),
                                ),
                                Text(
                                  jobNow(job),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: duoSmall(
                                    context,
                                    color: jobTone(context.eg, job.state),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: 120, child: JobBar(job)),
                          SizedBox(
                            width: 44,
                            child: Text(
                              jobCount(job),
                              textAlign: TextAlign.end,
                              style: duoSmall(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// O pé comum aos cartões de tarefa: abrir a lista ali mesmo ou ir à tarefa.
class _Foot extends StatelessWidget {
  const _Foot({
    required this.open,
    required this.onToggle,
    required this.onOpen,
    this.hasList = true,
  });

  final bool open;
  final bool hasList;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Transform.translate(
    // O texto do botão começa na linha do título.
    offset: const Offset(-EgeonSpace.s3, 0),
    child: Padding(
      padding: const EdgeInsets.only(top: EgeonSpace.s1),
      child: Row(
        spacing: EgeonSpace.s1,
        children: [
          if (hasList)
            DuoLink(
              open ? 'Esconder a lista' : 'Ver a lista',
              onPressed: onToggle,
            ),
          DuoLink('Abrir a tarefa', onPressed: onOpen),
        ],
      ),
    ),
  );
}

class _Job extends StatefulWidget {
  const _Job({required this.duo, required this.job});

  final Duo duo;
  final DuoJob job;

  @override
  State<_Job> createState() => _JobState();
}

class _JobState extends State<_Job> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return DuoBox(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: EgeonSpace.s3,
            children: [
              Expanded(
                child: Text(job.title, style: duoText(context, strong: true)),
              ),
              Text(jobCount(job), style: duoSmall(context)),
            ],
          ),
          if (job.total > 0 && job.state != DuoJobState.listing)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: EgeonSpace.s1),
              child: JobBar(job),
            ),
          const SizedBox(height: EgeonSpace.s1),
          Text(
            jobNow(job),
            style: duoSmall(context, color: jobTone(context.eg, job.state)),
          ),
          if (_open) ...[
            const SizedBox(height: EgeonSpace.s1),
            JobItems(job, duo: widget.duo.name),
          ],
          _Foot(
            open: _open,
            hasList: job.items.isNotEmpty,
            onToggle: () => setState(() => _open = !_open),
            onOpen: () => _openJob(context, widget.duo, job),
          ),
        ],
      ),
    );
  }
}

class _Bench extends StatelessWidget {
  const _Bench({
    required this.duo,
    required this.job,
    required this.board,
    required this.onBench,
  });

  final Duo duo;
  final DuoJob job;
  final DuoBoard board;
  final ValueChanged<String> onBench;

  @override
  Widget build(BuildContext context) {
    final bench = board.benchOf(job);
    if (bench == null) return _Job(duo: duo, job: job);
    return DuoBox(
      padding: const EdgeInsets.all(6),
      child: JobBenchRow(
        bench: bench,
        job: job,
        onPressed: () => onBench(bench.id),
        trailing: Text(jobCount(job), style: duoSmall(context)),
      ),
    );
  }
}

/// O que chegou da bancada: o que mudou e quanto da lista está conferido.
class _Delivery extends StatefulWidget {
  const _Delivery({required this.duo, required this.job});

  final Duo duo;
  final DuoJob job;

  @override
  State<_Delivery> createState() => _DeliveryState();
}

class _DeliveryState extends State<_Delivery> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final job = widget.job;
    final delivery = job.delivery;
    final whole = job.total > 0 && job.done == job.total;
    return DuoBox(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: EgeonSpace.s3,
            children: [
              Expanded(
                child: Text(job.title, style: duoText(context, strong: true)),
              ),
              if (jobCount(job).isNotEmpty)
                Text(
                  '${jobCount(job)} conferidos',
                  style: duoSmall(context, color: whole ? c.success : null),
                ),
            ],
          ),
          if (delivery?.summary case final summary?) ...[
            const SizedBox(height: 6),
            Text(summary, style: duoText(context)),
          ],
          const SizedBox(height: EgeonSpace.s1),
          Text(
            [
              jobNow(job),
              if (delivery != null) deliveryText(delivery),
            ].join(' · '),
            style: duoSmall(context, color: jobTone(c, job.state)),
          ),
          if (_open) ...[
            const SizedBox(height: EgeonSpace.s1),
            JobItems(job, duo: widget.duo.name),
          ],
          _Foot(
            open: _open,
            hasList: job.items.isNotEmpty,
            onToggle: () => setState(() => _open = !_open),
            onOpen: () => _openJob(context, widget.duo, job),
          ),
        ],
      ),
    );
  }
}

/// O que uma rotina achou, ou a rotina que nasceu na conversa.
class _Routine extends StatelessWidget {
  const _Routine({
    required this.duo,
    required this.routine,
    required this.suggests,
  });

  final Duo duo;
  final DuoRoutine routine;
  final bool suggests;

  @override
  Widget build(BuildContext context) => DuoBox(
    padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
    child: Row(
      spacing: EgeonSpace.s3,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                routineName(routine.form),
                style: duoText(context, strong: true),
              ),
              Text(
                '${whenText(routine.form.when)}. ${routineNext(routine, DateTime.now())}',
                style: duoSmall(context),
              ),
            ],
          ),
        ),
        if (suggests)
          Button(
            key: ValueKey('duo-suggested-${routine.id}'),
            label: 'Pode abrir a tarefa',
            kind: ButtonKind.primary,
            size: ButtonSize.sm,
            onPressed: () => unawaited(
              context.read<DuosCubit>().say(duo.id, 'Pode abrir a tarefa'),
            ),
          )
        else
          DuoLink(
            'Abrir rotinas',
            onPressed: () => context.read<DuoScreenCubit>().show(
              duo.id,
              tab: DuoTab.routines,
            ),
          ),
      ],
    ),
  );
}
