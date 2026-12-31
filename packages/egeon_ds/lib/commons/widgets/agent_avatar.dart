import 'package:flutter/widgets.dart';

import '../utils/agent_avatar.dart';

/// O retrato de um agente em pixel art. [sprite] é um id de [agentAvatars].
class AgentAvatar extends StatelessWidget {
  const AgentAvatar(this.sprite, {this.size = 40, super.key});

  final String sprite;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/avatars/$sprite.png',
    package: 'egeon_ds',
    width: size,
    height: size,
    // 128 px reduzidos a 40: sem isto o pixel art serrilha.
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    semanticLabel: agentAvatars[sprite],
  );
}
