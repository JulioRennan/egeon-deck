import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/preview_slot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../cubit/duos_cubit.dart';
import 'duo_ask.dart';
import 'duo_parts.dart';
import 'duo_words.dart';

/// A tarefa cujo resultado está aberto, se há mesmo o que abrir.
DuoJob? shownJob(Duo duo) {
  final showing = duo.showing;
  if (showing == null || showing.state != DuoShowState.open) return null;
  final job = duo.job(showing.job);
  return job?.result == null || job?.workbench == null ? null : job;
}

/// O que a tarefa fez, funcionando, ao lado da conversa; embaixo, o que
/// conferir e o seu sim.
class DuoResultPane extends StatefulWidget {
  const DuoResultPane({
    required this.duo,
    required this.board,
    required this.job,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final DuoJob job;

  @override
  State<DuoResultPane> createState() => _DuoResultPaneState();
}

class _DuoResultPaneState extends State<DuoResultPane> {
  /// O endereço digitado na barra da prévia, no lugar do que ele abriu.
  String? _went;

  void _close() =>
      unawaited(context.read<DuosCubit>().showResult(widget.duo.id, null));

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (:duo, :job) = (duo: widget.duo, job: widget.job);
    final seen = job.checks.where((check) => check.seen).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.only(left: 20, right: EgeonSpace.s3),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.lineSubtle)),
          ),
          child: Row(
            spacing: EgeonSpace.s3,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: job.title,
                    style: duoText(context, strong: true),
                    children: [
                      TextSpan(
                        text: job.state.isOver || job.inPlace
                            ? '   ${jobNow(job)}'
                            : '   Ainda não está na ${mainName(job)}',
                        style: duoSmall(context),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                key: const ValueKey('duo-result-close'),
                icon: EgIcons.x,
                tooltip: 'Fechar o resultado',
                compact: true,
                onPressed: _close,
              ),
            ],
          ),
        ),
        Expanded(
          child: PreviewSlot.build(context, (
            workbenchId: job.workbench!,
            tab: _went ?? job.result!.tab,
            opener: null,
            onNavigate: (url) => setState(() => _went = url),
            onMissing: _close,
            onOpenFile: null,
          )),
        ),
        if (job.state == DuoJobState.ready)
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.lineSubtle)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: EgeonSpace.s2,
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: job.checks.isEmpty
                                ? 'Conferida e pronta'
                                : 'Para você conferir',
                            style: duoText(context, strong: true),
                            children: [
                              if (job.checks.isNotEmpty)
                                TextSpan(
                                  text: '   $seen de ${job.checks.length}',
                                  style: duoSmall(context),
                                ),
                            ],
                          ),
                        ),
                      ),
                      DuoAdjustButton(duo: duo, job: job),
                      DuoApproveButton(duo: duo, job: job),
                    ],
                  ),
                  if (job.checks.isNotEmpty) ...[
                    const SizedBox(height: EgeonSpace.s2),
                    DuoChecks(duo: duo, job: job),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
