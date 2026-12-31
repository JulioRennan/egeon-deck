import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_errand.dart';
import '../../domain/entities/duo_job.dart';
import '../../domain/entities/duo_line.dart';
import '../../domain/entities/duo_routine.dart';
import '../cubit/duo_screen_cubit.dart';
import '../cubit/duos_cubit.dart';
import 'duo_bench_thumb.dart';
import 'duo_benches.dart';
import 'duo_jobs.dart';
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
    this.onRemoveBench,
    this.answered = false,
    this.past = false,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoCard card;
  final ValueChanged<String> onBench;

  /// Abre a pergunta de remover, a mesma do menu: ela mostra o que se perde.
  final void Function(String id, String name)? onRemoveBench;

  /// Você já falou depois deste cartão: a sugestão não pergunta mais.
  final bool answered;

  /// Há um cartão mais novo da mesma tarefa: o estado de agora aparece uma vez
  /// só, e este vira uma linha com o que valia ali.
  final bool past;

  static const width = 520.0;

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

  /// Nulo, aquilo de que ele falava já não existe, ou há um quadro mais novo.
  Widget? _body(BuildContext context) {
    switch (card.kind) {
      case DuoCardKind.status:
        return past ? null : _Status(duo, board);
      case DuoCardKind.routine:
        final routine = duo.routine(card.routine);
        return routine == null
            ? null
            : _Routine(
                duo: duo,
                routine: routine,
                suggests: card.suggests && !answered,
              );
      case DuoCardKind.errand:
        final errand = duo.errand(card.errand);
        return errand == null
            ? null
            : _Errand(errand, board: board, onBench: onBench);
      case DuoCardKind.benches:
        final benches = [
          for (final id in card.benches) ?board.organization.bench(id),
        ];
        return benches.isEmpty
            ? null
            : DuoBox(
                padding: const EdgeInsets.all(6),
                child: Column(
                  children: [
                    for (final bench in benches)
                      DuoBenchRow(
                        key: ValueKey('duo-card-bench-${bench.id}'),
                        bench: bench,
                        board: board,
                        detail: board.projectOf(bench.id),
                        onPressed: () => onBench(bench.id),
                      ),
                  ],
                ),
              );
      case DuoCardKind.remove:
        return _Remove(card, board: board, onRemove: onRemoveBench);
      case DuoCardKind.memory:
        return _Memory(duo, card);
      case DuoCardKind.task ||
          DuoCardKind.bench ||
          DuoCardKind.delivery ||
          DuoCardKind.question ||
          DuoCardKind.stuck ||
          DuoCardKind.kept:
        final job = duo.job(card.job);
        if (job == null) return null;
        return past
            ? _Past(duo: duo, job: job, kind: card.kind)
            : DuoJobCard(duo: duo, board: board, job: job, onBench: onBench);
    }
  }
}

void _openJob(BuildContext context, Duo duo, DuoJob job) =>
    context.read<DuoScreenCubit>().show(duo.id, job: job.id);

/// Guardou ou esqueceu algo que você disse: uma linha discreta, e a volta.
class _Memory extends StatelessWidget {
  const _Memory(this.duo, this.card);

  final Duo duo;
  final DuoCard card;

  @override
  Widget build(BuildContext context) {
    final number = card.fact;
    final kept = duo.memory.any((fact) => fact.number == number);
    return Row(
      spacing: EgeonSpace.s1,
      children: [
        Flexible(
          child: Text(
            '${kept ? 'Guardei na memória' : 'Esqueci'}: ${card.text}',
            style: duoSmall(context),
          ),
        ),
        if (number != null)
          Button(
            key: ValueKey('duo-memory-undo-$number'),
            label: kept ? 'Desfazer' : 'Guardar de novo',
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: () => unawaited(
              context.read<DuosCubit>().forget(duo.id, number, back: !kept),
            ),
          ),
      ],
    );
  }
}

/// Um recado a um agente e o que voltou dele.
class _Errand extends StatefulWidget {
  const _Errand(this.errand, {required this.board, required this.onBench});

  final DuoErrand errand;
  final DuoBoard board;
  final ValueChanged<String> onBench;

  @override
  State<_Errand> createState() => _ErrandState();
}

class _ErrandState extends State<_Errand> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (:errand, :board) = (errand: widget.errand, board: widget.board);
    final bench = board.organization.bench(errand.workbench);
    final back = errand.back;
    return DuoBox(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            key: ValueKey('duo-errand-${errand.id}'),
            onPressed: () => setState(() => _open = !_open),
            semanticLabel:
                'Recado para ${errand.node}, em ${errand.bench}. '
                '${errandNow(errand)}',
            builder: (context, s) => Container(
              padding: const EdgeInsets.all(EgeonSpace.s2),
              decoration: BoxDecoration(
                color: s.hovered ? EgeonColors.overlay4 : null,
                borderRadius: BorderRadius.circular(EgeonRadius.md),
              ),
              child: Row(
                spacing: EgeonSpace.s3,
                children: [
                  DuoBenchThumb(
                    board: board,
                    workbench: errand.workbench,
                    size: DuoBenchThumb.small,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          errand.bench,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: duoText(
                            context,
                            strong: true,
                            color: benchColor(context, board, errand.workbench),
                          ),
                        ),
                        Text(
                          errand.text.isEmpty
                              ? 'Acompanhando ${errand.node}'
                              : 'Para ${errand.node}: ${errand.text}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: duoSmall(context),
                        ),
                        Text(
                          errandNow(errand),
                          style: duoSmall(
                            context,
                            color: switch (errand.state) {
                              DuoErrandState.working => c.running,
                              DuoErrandState.back => c.success,
                              DuoErrandState.lost => c.attention,
                              DuoErrandState.waiting => null,
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (errand.text.isNotEmpty) ...[
                    Text('Ele mandou', style: duoSmall(context)),
                    Text(errand.text, style: duoText(context)),
                  ],
                  if (back != null) ...[
                    const SizedBox(height: EgeonSpace.s3),
                    Text('Voltou', style: duoSmall(context)),
                    Text(back, style: duoText(context)),
                  ],
                  if (bench != null) ...[
                    const SizedBox(height: EgeonSpace.s2),
                    Transform.translate(
                      // O texto do botão começa na linha dos outros.
                      offset: const Offset(-EgeonSpace.s3, 0),
                      child: DuoLink(
                        'Abrir a bancada',
                        onPressed: () => widget.onBench(bench.id),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Remover uma bancada: ele prepara, o clique é seu.
class _Remove extends StatelessWidget {
  const _Remove(this.card, {required this.board, required this.onRemove});

  final DuoCard card;
  final DuoBoard board;
  final void Function(String id, String name)? onRemove;

  @override
  Widget build(BuildContext context) {
    final id = card.benches.firstOrNull;
    final bench = id == null ? null : board.organization.bench(id);
    if (bench == null) {
      return Text(
        'A bancada ${card.name ?? ''} foi removida',
        style: duoSmall(context),
      );
    }
    return DuoBox(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        spacing: EgeonSpace.s3,
        children: [
          DuoBenchThumb(
            board: board,
            workbench: bench.id,
            size: DuoBenchThumb.small,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bench.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoText(
                    context,
                    strong: true,
                    color: benchColor(context, board, bench.id),
                  ),
                ),
                Text(
                  'Antes de remover, você vê o que se perde.',
                  style: duoSmall(context),
                ),
              ],
            ),
          ),
          Button(
            key: ValueKey('duo-remove-${bench.id}'),
            label: 'Remover',
            kind: ButtonKind.danger,
            size: ButtonSize.sm,
            onPressed: onRemove == null
                ? null
                : () => onRemove!(bench.id, bench.name),
          ),
        ],
      ),
    );
  }
}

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
