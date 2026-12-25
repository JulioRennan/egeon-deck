import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/moving_avatar.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../node/card/presentation/widgets/card_avatar.dart';
import '../../../node/card/presentation/widgets/card_state.dart';

/// Prova de conceito: cada estado mexe o retrato de um jeito. Em cima, como no
/// card; embaixo, ampliado.
class SampleMovingAvatars extends StatefulWidget {
  const SampleMovingAvatars({super.key});

  @override
  State<SampleMovingAvatars> createState() => _SampleMovingAvatarsState();
}

class _SampleMovingAvatarsState extends State<SampleMovingAvatars> {
  var _sprite = 0;
  var _round = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final sprite = agentAvatars.keys.elementAt(_sprite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Button(
              label: 'Outro retrato',
              onPressed: () =>
                  setState(() => _sprite = (_sprite + 1) % agentAvatars.length),
            ),
            const SizedBox(width: EgeonSpace.s2),
            Button(
              label: 'Tocar de novo',
              onPressed: () => setState(() => _round++),
            ),
          ],
        ),
        const SizedBox(height: EgeonSpace.s4),
        Wrap(
          key: ValueKey((_sprite, _round)),
          spacing: EgeonSpace.s6,
          runSpacing: EgeonSpace.s6,
          children: [
            for (final status in Status.values)
              Column(
                children: [
                  CardAvatar(
                    status: status,
                    color: c.accent,
                    sprite: sprite,
                    moving: true,
                  ),
                  const SizedBox(height: EgeonSpace.s3),
                  MovingAvatar(
                    sprite,
                    status: status,
                    tint: cardStatusColor(c, status),
                    size: 128,
                    replay: true,
                  ),
                  Text(
                    status.label,
                    style: EgeonType.small.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
