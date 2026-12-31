import 'dart:async';

import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/duo_avatar.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/cubits/duos_cubit.dart';
import '../duo_actions.dart';
import '../page/duo_page.dart';
import 'duo_face.dart';

/// A faixa no alto da bancada de um Duo: quem toca, a tarefa e o jeito de
/// assumir ou devolver. Some nas suas.
class DuoStrip extends StatelessWidget {
  const DuoStrip(this.benchId, {super.key});

  final String benchId;

  @override
  Widget build(BuildContext context) => BlocBuilder<DuosCubit, DuoBoard?>(
    builder: (context, board) {
      final found = board?.ofBench(benchId);
      if (found == null) return const SizedBox.shrink();
      final (duo, job) = found;
      final c = context.eg;
      final yours = job.state == DuoJobState.withYou;
      final color = duoColor(duo.profile.face);
      void move(DuoMove move) => unawaited(moveJob(context, duo, job, move));
      return Container(
        key: const ValueKey('duo-strip'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: yours ? EgeonColors.overlay4 : color.withValues(alpha: 0.08),
          border: Border(
            bottom: BorderSide(
              color: yours ? c.lineSubtle : color.withValues(alpha: 0.24),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              children: [
                Expanded(
                  child: Pressable(
                    semanticLabel: 'Ver a tarefa ${job.title}',
                    onPressed: () => unawaited(
                      push(
                        context,
                        DuoPage(duo.id, side: DuoSide.jobs, job: job.id),
                      ),
                    ),
                    builder: (context, s) => Row(
                      children: [
                        DuoFace(duo, size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text.rich(
                                yours
                                    ? const TextSpan(text: 'Você está tocando')
                                    : TextSpan(
                                        children: [
                                          duoSpan(duo),
                                          const TextSpan(text: ' está tocando'),
                                        ],
                                      ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TouchType.strong,
                              ),
                              Text(
                                yours
                                    ? 'Ele não manda nada aqui até você devolver'
                                    : job.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TouchType.small.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!yours && job.state.canTakeOver) ...[
                  const SizedBox(width: 10),
                  TouchButton(
                    key: const ValueKey('duo-take'),
                    label: 'Assumir',
                    padding: 12,
                    onPressed: () => move(DuoMove.takeOver),
                  ),
                ],
              ],
            ),
            if (yours)
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    flex: 4,
                    child: TouchButton(
                      key: const ValueKey('duo-back'),
                      label: 'Devolver',
                      kind: TouchKind.primary,
                      padding: 8,
                      onPressed: () => move(DuoMove.handBack),
                    ),
                  ),
                  Expanded(
                    flex: 6,
                    child: TouchButton(
                      key: const ValueKey('duo-done'),
                      label: 'Terminei, pode conferir',
                      padding: 8,
                      onPressed: () => move(DuoMove.handBackDone),
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    },
  );
}
