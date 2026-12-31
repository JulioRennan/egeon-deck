import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duos_cubit.dart';
import 'duo_ask.dart';
import 'duo_menu_section.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// As tarefas dele, a que espera você primeiro. O pedido fica dentro da
/// tarefa: uma aba só de pedidos separaria a pergunta do que ela trata.
class DuoJobs extends StatelessWidget {
  const DuoJobs({
    required this.duo,
    required this.board,
    required this.onBench,
    this.focus,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final ValueChanged<String> onBench;

  /// A tarefa que se veio ver: na frente e de lista aberta.
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final running = duoMenuJobs(duo);
    final shown = {for (final job in running) job.id};
    final rest = [
      for (final job in duo.jobs)
        if (!shown.contains(job.id) && !job.state.isOver) job,
    ];
    final over = [
      for (final job in duo.jobs.reversed)
        if (job.state.isOver) job,
    ];
    var jobs = [...running, ...rest, ...over];
    if (focus != null) {
      jobs = [
        ...jobs.where((j) => j.id == focus),
        ...jobs.where((j) => j.id != focus),
      ];
    }
    if (jobs.isEmpty) {
      return DuoEmpty(
        'As tarefas aparecem aqui quando você pedir a primeira.',
        key: ValueKey('duo-jobs-empty-${duo.id}'),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      itemCount: jobs.length,
      separatorBuilder: (_, _) => const SizedBox(height: EgeonSpace.s3),
      itemBuilder: (context, i) => DuoJobCard(
        // A que se veio ver reabre a lista mesmo já estando na tela.
        key: ValueKey('duo-job-${jobs[i].id}-${jobs[i].id == focus}'),
        duo: duo,
        board: board,
        job: jobs[i],
        onBench: onBench,
        open: jobs[i].id == focus,
      ),
    );
  }
}

/// O aviso de uma aba vazia.
class DuoEmpty extends StatelessWidget {
  const DuoEmpty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
    child: Text(text, style: duoSmall(context)),
  );
}

/// Uma tarefa inteira: quanto da lista já foi conferido, a bancada que a faz,
/// o pedido a você quando há um e a lista.
class DuoJobCard extends StatefulWidget {
  const DuoJobCard({
    required this.duo,
    required this.board,
    required this.job,
    required this.onBench,
    this.open = false,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;
  final ValueChanged<String> onBench;
  final bool open;

  @override
  State<DuoJobCard> createState() => _DuoJobCardState();
}

class _DuoJobCardState extends State<DuoJobCard> {
  late bool _open = widget.open;

  void _more(BuildContext context) {
    final duos = context.read<DuosCubit>();
    final (:duo, :job) = (duo: widget.duo, job: widget.job);
    void move(DuoMove move) => unawaited(duos.move(duo.id, job.id, move));
    showMenu(
      context,
      anchor: globalRectOf(context),
      placement: PopoverPlacement.bottomEnd,
      items: [
        if (job.state.canTakeOver)
          MenuItem('Assumir', onSelected: () => move(DuoMove.takeOver)),
        if (job.state == DuoJobState.withYou) ...[
          MenuItem(
            'Terminei, pode conferir',
            onSelected: () => move(DuoMove.handBackDone),
          ),
          MenuItem(
            'Devolver para ${duo.name}',
            onSelected: () => move(DuoMove.handBack),
          ),
        ],
        MenuItem(
          'Encerrar tarefa',
          danger: true,
          onSelected: () => unawaited(dropJob(this.context, duo, job)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final job = widget.job;
    final bench = widget.board.benchOf(job);
    final project = widget.board.projectName(job.project);
    final count = jobCount(job);
    final summary = job.delivery?.summary;
    // O pedido, logo abaixo, já diz o estado de quem espera você.
    final now = [
      if (!job.state.waitsYou) jobNow(job),
      if (project.isNotEmpty) project,
    ].join(' · ');
    return DuoBox(
      padding: const EdgeInsets.all(EgeonSpace.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: EgeonSpace.s2,
                  children: [
                    Expanded(
                      child: Text(
                        job.title,
                        style: duoText(context, strong: true),
                      ),
                    ),
                    if (count.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(count, style: duoSmall(context)),
                      ),
                    if (!job.state.isOver)
                      Builder(
                        builder: (context) => IconButton(
                          key: ValueKey('duo-job-more-${job.id}'),
                          icon: EgIcons.more,
                          tooltip: 'Mais ações',
                          compact: true,
                          onPressed: () => _more(context),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 4, 0),
                  child: JobBar(job),
                ),
                if (now.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(now, style: duoSmall(context)),
                  ),
                if (job.state.isOver && summary != null) ...[
                  const SizedBox(height: EgeonSpace.s1),
                  Text(summary, style: duoSmall(context)),
                ],
              ],
            ),
          ),
          if (bench != null)
            JobBenchRow(
              key: ValueKey('duo-job-bench-${job.id}'),
              bench: bench,
              job: job,
              onPressed: () => widget.onBench(bench.id),
            ),
          if (job.state.waitsYou)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: DuoAsk(duo: widget.duo, job: job),
            ),
          if (job.items.isNotEmpty) ...[
            Row(
              children: [
                Button(
                  key: ValueKey('duo-job-list-${job.id}'),
                  label: _open ? 'Esconder a lista' : 'Ver a lista',
                  kind: ButtonKind.ghost,
                  size: ButtonSize.sm,
                  onPressed: () => setState(() => _open = !_open),
                ),
                if (job.delivery case final delivery?) ...[
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(right: EgeonSpace.s2),
                    child: Text(
                      deliveryText(delivery),
                      style: duoSmall(context, color: c.textMuted),
                    ),
                  ),
                ],
              ],
            ),
            if (_open)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: JobItems(job, duo: widget.duo.name),
              ),
          ],
        ],
      ),
    );
  }
}
