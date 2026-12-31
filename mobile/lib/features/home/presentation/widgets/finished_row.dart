import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/clock_text.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/actor_row.dart';
import '../../../../commons/widgets/people.dart';
import '../../domain/home_board.dart';

/// Quem terminou, com a última coisa que disse e a que horas.
class FinishedRow extends StatelessWidget {
  const FinishedRow({
    required this.who,
    required this.at,
    required this.says,
    required this.onOpen,
    super.key,
  });

  final HomeAgent who;
  final DateTime? at;
  final String says;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = who.agent;
    return ActorRow(
      who: Persona.of(agent),
      activity: agent.activity,
      edge: c.success.withValues(alpha: 0.32),
      glow: c.success,
      strength: 0.16,
      semanticLabel: '${agent.title} terminou. $says',
      onPressed: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  agent.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Persona.of(agent).tint(c),
                  ),
                ),
              ),
              if (at case final at?)
                Text(
                  clockText(at),
                  style: TouchType.mono(12).copyWith(color: c.textSecondary),
                ),
            ],
          ),
          Text(
            says,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TouchType.hint.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
