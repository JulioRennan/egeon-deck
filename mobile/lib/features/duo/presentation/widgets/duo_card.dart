import 'package:egeon_client/features/duo/domain/duo_order.dart';
import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/duo_avatar.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/ticking.dart';
import 'duo_face.dart';

/// Um Duo na lista: ele, em que pé está, as bancadas que toca e a próxima
/// rotina.
class DuoCard extends StatelessWidget {
  const DuoCard({
    required this.duo,
    required this.board,
    required this.onOpen,
    required this.onJob,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final VoidCallback onOpen;
  final ValueChanged<DuoJob> onJob;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = duoColor(duo.profile.face);
    final waits = duo.waiting > 0;
    final next = nextRoutine(duo, TickingClock.clock());
    return Panel(
      edge: waits ? c.attention.withValues(alpha: 0.4) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            key: ValueKey('duo-open-${duo.id}'),
            semanticLabel: 'Conversar com ${duo.name}. ${duoSummary(duo)}',
            onPressed: onOpen,
            builder: (context, s) => Stage(
              glow: color,
              at: const Offset(0.14, 0.9),
              strength: 0.3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 14, 0),
                child: Row(
                  children: [
                    DuoStanding(duo, size: 72),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            duo.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.bar.copyWith(color: color),
                          ),
                          Text(
                            duoBrief(duo),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TouchType.hint.copyWith(
                              color: waits ? c.attention : c.textSecondary,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: Column(
              children: [
                for (final job in duoMenuJobs(duo)) _bench(context, c, job),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.lineSubtle)),
            ),
            child: Row(
              children: [
                EgIcon(EgIcons.clock, color: c.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    next == null ? 'Nenhuma rotina' : 'Próxima rotina $next',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TouchType.hint.copyWith(color: c.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bench(BuildContext context, EgeonColors c, DuoJob job) {
    final bench = board.benchOf(job);
    return Pressable(
      key: ValueKey('duo-bench-${job.id}'),
      semanticLabel: '${bench?.name ?? job.title}, ${jobNow(job)}',
      onPressed: () => onJob(job),
      builder: (context, s) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: touchTarget),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                bench?.name ?? job.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TouchType.button.copyWith(
                  color: bench == null ? null : benchColor(c, bench),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Text(
                jobNow(job),
                maxLines: 1,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: TouchType.hint.copyWith(color: jobTone(c, job.state)),
              ),
            ),
            const SizedBox(width: 12),
            EgIcon(
              EgIcons.chevronRight,
              size: EgIconSize.sm,
              color: c.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
