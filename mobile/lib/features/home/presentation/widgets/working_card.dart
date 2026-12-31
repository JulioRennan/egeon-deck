import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/panel.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../commons/widgets/ticking.dart';
import '../../domain/home_board.dart';

/// Quem trabalha ou terminou, num cartão de meia largura.
class WorkingCard extends StatelessWidget {
  const WorkingCard({
    required this.who,
    required this.says,
    required this.onOpen,
    this.finished = false,
    this.figure = 64,
    super.key,
  });

  final HomeAgent who;

  /// O que ele faz agora, numa linha.
  final String says;
  final bool finished;

  /// O tamanho do personagem: maior quando ninguém espera você.
  final double figure;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final persona = Persona.of(who.agent);
    final color = persona.tint(c);
    return Panel(
      radius: EgeonRadius.xl,
      edge: finished ? c.success.withValues(alpha: 0.35) : null,
      semanticLabel: '${who.agent.title}, ${who.bench.name}. $says',
      onPressed: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stage(
            glow: color,
            strength: 0.26,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Stack(
                children: [
                  Figure(persona, size: figure, activity: who.agent.activity),
                  if (!finished)
                    if (who.since case final since?)
                      Positioned(
                        top: 3.5,
                        right: 0,
                        child: TickingClock(
                          since,
                          size: 12,
                          color: c.textSecondary,
                        ),
                      ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  who.agent.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.strong.copyWith(color: color),
                ),
                Text(
                  says,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TouchType.small.copyWith(
                    color: finished ? c.success : c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
