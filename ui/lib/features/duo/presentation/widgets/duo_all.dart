import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import 'duo_bench_thumb.dart';
import 'duo_face.dart';
import 'duo_menu_section.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// Todos os Duos lado a lado: o que cada um toca e, em cima, tudo que espera
/// você, de qualquer um deles.
class DuoAll extends StatelessWidget {
  const DuoAll({
    required this.board,
    required this.onOpen,
    required this.onConfigure,
    required this.onCreate,
    super.key,
  });

  final DuoBoard board;
  final void Function(String duo, {String? job}) onOpen;
  final ValueChanged<String> onConfigure;
  final VoidCallback onCreate;

  static const _gap = 28.0;

  /// Um cartão mais estreito que isto corta o nome das bancadas.
  static const _card = 300.0;

  @override
  Widget build(BuildContext context) {
    final waiting = [
      for (final duo in board.duos)
        for (final job in duo.jobs)
          if (job.state.waitsYou) (duo, job),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Seus Duos',
                  style: EgeonType.title.copyWith(
                    color: context.eg.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              Button(
                key: const ValueKey('duo-all-create'),
                label: 'Novo Duo',
                onPressed: onCreate,
              ),
            ],
          ),
          const SizedBox(height: EgeonSpace.s6),
          if (waiting.isNotEmpty) ...[
            _Waiting(board: board, waiting: waiting, onOpen: onOpen),
            const SizedBox(height: EgeonSpace.s8),
          ],
          LayoutBuilder(
            builder: (context, box) {
              final columns = ((box.maxWidth + _gap) / (_card + _gap))
                  .floor()
                  .clamp(1, 3);
              final width = ((box.maxWidth - _gap * (columns - 1)) / columns)
                  .floorToDouble();
              return Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (final duo in board.duos)
                    SizedBox(
                      key: ValueKey('duo-all-${duo.id}'),
                      width: width,
                      child: _DuoCard(
                        duo: duo,
                        board: board,
                        onOpen: onOpen,
                        onConfigure: () => onConfigure(duo.id),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({
    required this.board,
    required this.waiting,
    required this.onOpen,
  });

  final DuoBoard board;
  final List<(Duo, DuoJob)> waiting;
  final void Function(String duo, {String? job}) onOpen;

  @override
  Widget build(BuildContext context) => DuoBox(
    border: context.eg.attention.withValues(alpha: 0.5),
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Esperando você',
          style: duoText(context, strong: true, color: context.eg.attention),
        ),
        const SizedBox(height: EgeonSpace.s1),
        for (final (duo, job) in waiting)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              spacing: 14,
              children: [
                DuoFace(duo, size: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: duoText(
                          context,
                          strong: true,
                          color: benchColor(context, board, job.workbench),
                        ),
                      ),
                      Text(
                        switch (job.state) {
                          DuoJobState.asking => job.question ?? jobNow(job),
                          DuoJobState.blocked => job.notice ?? jobNow(job),
                          _ => jobNow(job),
                        },
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: duoSmall(context),
                      ),
                    ],
                  ),
                ),
                Button(
                  key: ValueKey('duo-all-job-${job.id}'),
                  label: switch (job.state) {
                    DuoJobState.asking => 'Responder',
                    DuoJobState.ready => 'Ver e aprovar',
                    _ => 'Ver',
                  },
                  size: ButtonSize.sm,
                  onPressed: () => onOpen(duo.id, job: job.id),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _DuoCard extends StatelessWidget {
  const _DuoCard({
    required this.duo,
    required this.board,
    required this.onOpen,
    required this.onConfigure,
  });

  final Duo duo;
  final DuoBoard board;
  final void Function(String duo, {String? job}) onOpen;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final jobs = duoMenuJobs(duo);
    final queued = duo.jobs
        .where((j) => j.state == DuoJobState.queued)
        .toList();
    final after = queued.where((j) => j.waits is DuoWaitAfter).length;
    final next = nextRoutine(duo, DateTime.now());
    return DuoBox(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: EgeonSpace.s1,
            children: [
              Expanded(
                child: _Line(
                  label: 'Abrir ${duo.name}',
                  onPressed: () => onOpen(duo.id),
                  child: Row(
                    spacing: 14,
                    children: [
                      DuoFace(duo, size: 52),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              duo.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EgeonType.heading.copyWith(
                                color: context.eg.textPrimary,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            Text(duoSummary(duo), style: duoSmall(context)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('duo-all-settings-${duo.id}'),
                icon: EgIcons.sliders,
                tooltip: 'Configurar ${duo.name}',
                onPressed: onConfigure,
              ),
            ],
          ),
          const SizedBox(height: EgeonSpace.s5),
          Row(
            children: [
              Expanded(child: Text('Bancadas', style: duoSmall(context))),
              Text(
                duo.profile.limit == 0
                    ? 'sem limite'
                    : 'até ${duo.profile.limit} trabalhando',
                style: duoSmall(context),
              ),
            ],
          ),
          const SizedBox(height: EgeonSpace.s1),
          if (jobs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
              child: Text('Nenhuma aberta agora', style: duoText(context)),
            ),
          for (final job in jobs)
            _Line(
              label: '${job.title}, ${jobNow(job)}',
              onPressed: () => onOpen(duo.id, job: job.id),
              child: Row(
                spacing: EgeonSpace.s3,
                children: [
                  DuoBenchThumb(
                    board: board,
                    workbench: job.workbench,
                    size: DuoBenchThumb.small,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          board.benchOf(job)?.name ?? job.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: duoText(
                            context,
                            strong: true,
                            color: benchColor(context, board, job.workbench),
                          ),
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
                ],
              ),
            ),
          if (queued.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: EgeonSpace.s2),
              child: Text(
                after == queued.length
                    ? after == 1
                          ? '1 espera outra tarefa entrar'
                          : '$after esperam outra tarefa entrar'
                    : '${queued.length} na fila',
                style: duoSmall(context),
              ),
            ),
          const SizedBox(height: EgeonSpace.s4),
          Text('Próxima rotina', style: duoSmall(context)),
          Text(next ?? 'Nenhuma', style: duoText(context)),
        ],
      ),
    );
  }
}

/// Uma linha que se clica, com o realce passando um pouco dos lados.
class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: label,
    builder: (context, s) => Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: s.hovered ? EgeonColors.overlay4 : null,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
      ),
      child: child,
    ),
  );
}
