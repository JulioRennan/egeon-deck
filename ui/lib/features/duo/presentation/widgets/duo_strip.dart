import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duos_cubit.dart';
import 'duo_face.dart';
import 'duo_parts.dart';

/// A faixa no alto da bancada em que um Duo trabalha: quem está tocando, a
/// tarefa e o jeito de assumir ou devolver. Some nas suas bancadas.
class DuoStrip extends StatelessWidget {
  const DuoStrip({required this.workbench, required this.onJob, super.key});

  final String workbench;

  /// Ver a tarefa na tela do Duo.
  final void Function(String duo, String job) onJob;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final duos = context.watch<DuosCubit>();
    final found = duos.state.board.ofBench(workbench);
    if (found == null) return const SizedBox.shrink();
    final (duo, job) = found;
    final yours = job.state == DuoJobState.withYou;
    final color = duoColor(duo.profile.face);
    void move(DuoMove move) => unawaited(duos.move(duo.id, job.id, move));
    final open = Button(
      key: const ValueKey('duo-strip-job'),
      label: 'Ver tarefa',
      kind: ButtonKind.ghost,
      size: ButtonSize.sm,
      onPressed: () => onJob(duo.id, job.id),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
      decoration: BoxDecoration(
        color: yours ? EgeonColors.overlay4 : color.withValues(alpha: 0.08),
        border: Border(
          bottom: BorderSide(
            color: yours ? c.lineSubtle : color.withValues(alpha: 0.2),
          ),
        ),
      ),
      child: Row(
        spacing: EgeonSpace.s3,
        children: [
          DuoFace(duo, size: 24),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: yours
                        ? 'Você está tocando  '
                        : '${duo.name} está tocando  ',
                    style: duoText(context, strong: true),
                  ),
                  TextSpan(
                    text: yours
                        ? '${duo.name} não manda nada aqui até você devolver'
                        : job.title,
                    style: duoText(context, color: c.textSecondary),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (yours) ...[
            Button(
              key: const ValueKey('duo-strip-done'),
              label: 'Terminei, pode conferir',
              kind: ButtonKind.ghost,
              size: ButtonSize.sm,
              onPressed: () => move(DuoMove.handBackDone),
            ),
            Button(
              key: const ValueKey('duo-strip-back'),
              label: 'Devolver para ${duo.name}',
              kind: ButtonKind.primary,
              size: ButtonSize.sm,
              onPressed: () => move(DuoMove.handBack),
            ),
          ] else ...[
            open,
            if (job.state.canTakeOver)
              Button(
                key: const ValueKey('duo-strip-take'),
                label: 'Assumir',
                size: ButtonSize.sm,
                onPressed: () => move(DuoMove.takeOver),
              ),
          ],
        ],
      ),
    );
  }
}
