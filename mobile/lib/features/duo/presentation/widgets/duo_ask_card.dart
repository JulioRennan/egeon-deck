import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_ds/commons/widgets/duo_avatar.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/stage.dart';
import 'ask_buttons.dart';
import 'duo_face.dart';

/// No Início, um Duo esperando você: responde-se daqui mesmo; tocar nele abre a
/// conversa.
class DuoAskCard extends StatelessWidget {
  const DuoAskCard({
    required this.duo,
    required this.job,
    required this.large,
    required this.onOpen,
    required this.onResult,
    super.key,
  });

  final Duo duo;
  final DuoJob job;

  /// O primeiro da fila ganha o palco grande.
  final bool large;
  final VoidCallback onOpen;
  final VoidCallback onResult;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = duoColor(duo.profile.face);
    final asks = job.state == DuoJobState.asking;
    final line = asks ? askTitle(job) : askWhy(job) ?? jobNow(job);
    return Panel(
      edge: c.attention.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            semanticLabel: '${duo.name}. ${job.title}. $line',
            onPressed: onOpen,
            builder: (context, s) => Stage(
              glow: color,
              at: Offset(large ? 0.22 : 0.12, 0.85),
              strength: 0.3,
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, large ? 12 : 8, 14, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    DuoStanding(duo, size: large ? 108 : 64),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: large ? 108 : 64,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                duo.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    (large ? TouchType.title : TouchType.strong)
                                        .copyWith(color: color),
                              ),
                              Text(
                                job.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TouchType.body,
                              ),
                              Text(
                                line,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TouchType.hint.copyWith(
                                  color: c.attention,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: AskButtons(
              duo: duo,
              job: job,
              onResult: onResult,
              onReply: onOpen,
            ),
          ),
        ],
      ),
    );
  }
}
