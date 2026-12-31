import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/organization.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../cubit/duos_cubit.dart';
import 'duo_bench_thumb.dart';
import 'duo_face.dart';
import 'duo_jobs.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// A cor do que se passa numa bancada: laranja quando chama você.
Color benchTone(BuildContext context, DuoBoard board, String workbench) {
  final c = context.eg;
  if (board.ofBench(workbench) case (_, final job)) {
    return jobTone(c, job.state);
  }
  final drawing = board.drawing(workbench);
  return drawing == null
      ? c.textSecondary
      : drawing.asking.isNotEmpty
      ? c.attention
      : drawing.working.isNotEmpty
      ? c.running
      : c.textSecondary;
}

/// Todas as bancadas que ele alcança, por projeto: as dele e as suas, que
/// podem passar para ele.
class DuoBenches extends StatelessWidget {
  const DuoBenches({
    required this.duo,
    required this.board,
    required this.onBench,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final ValueChanged<String> onBench;

  @override
  Widget build(BuildContext context) {
    final projects = [
      for (final id in duo.profile.projects)
        if (board.organization.project(id) case final project?
            when project.benches.isNotEmpty)
          project,
    ];
    if (projects.isEmpty) {
      return DuoEmpty('Nenhuma bancada nos projetos de ${duo.name}.');
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        for (final project in projects) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Text(project.name, style: duoSmall(context)),
          ),
          for (final bench in [
            for (final id in project.benches) ?board.organization.bench(id),
          ])
            DuoBenchRow(
              key: ValueKey('duo-bench-${bench.id}'),
              bench: bench,
              board: board,
              onPressed: () => onBench(bench.id),
              trailing: _Owner(duo: duo, board: board, bench: bench.id),
            ),
          const SizedBox(height: EgeonSpace.s3),
        ],
      ],
    );
  }
}

/// Quem cuida da bancada, ou o botão de a deixar com ele.
class _Owner extends StatelessWidget {
  const _Owner({required this.duo, required this.board, required this.bench});

  final Duo duo;
  final DuoBoard board;
  final String bench;

  @override
  Widget build(BuildContext context) {
    if (board.ofBench(bench) case (final owner, _)) {
      return Tooltip(
        message: '${owner.name} cuida desta',
        child: DuoFace(owner, size: 24),
      );
    }
    return Button(
      key: ValueKey('duo-adopt-$bench'),
      label: 'Deixar com ele',
      kind: ButtonKind.ghost,
      size: ButtonSize.sm,
      onPressed: () =>
          unawaited(context.read<DuosCubit>().adopt(duo.id, bench)),
    );
  }
}

/// Uma bancada numa linha: o desenho, o nome na cor dela e o que se passa.
class DuoBenchRow extends StatelessWidget {
  const DuoBenchRow({
    required this.bench,
    required this.board,
    required this.onPressed,
    this.detail,
    this.trailing,
    super.key,
  });

  final OrgBench bench;
  final DuoBoard board;
  final VoidCallback onPressed;

  /// Vai antes do que se passa nela (o projeto).
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final now = benchNow(board, bench.id);
    return Row(
      spacing: EgeonSpace.s2,
      children: [
        Expanded(
          child: Pressable(
            onPressed: onPressed,
            semanticLabel: 'Abrir a bancada ${bench.name}, $now',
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
                        if (detail case final detail? when detail.isNotEmpty)
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: duoSmall(context),
                          ),
                        Text(
                          now,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: duoSmall(
                            context,
                            color: benchTone(context, board, bench.id),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
