import 'package:flutter/widgets.dart';

import '../../theme/egeon_tokens.dart';
import '../utils/agent_avatar.dart';

/// O retrato de um agente em pixel art. [sprite] é um id de [agentAvatars].
class AgentAvatar extends StatelessWidget {
  const AgentAvatar(this.sprite, {this.size = 40, super.key});

  final String sprite;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/avatars/$sprite.png',
    width: size,
    height: size,
    // 128 px reduzidos a 40: sem isto o pixel art serrilha.
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    semanticLabel: agentAvatars[sprite],
  );
}

/// O retrato redondo, sobre a cor do agente: no formulário e nos componentes
/// salvos.
class AgentPortrait extends StatelessWidget {
  const AgentPortrait(
    this.sprite, {
    required this.size,
    required this.color,
    this.full = false,
    this.art,
    super.key,
  });

  final String sprite;
  final double size;
  final Color color;

  /// O desenho ocupa o disco inteiro e cobre o aro, que é fino: nas telas de
  /// skills.
  final bool full;

  /// No lugar do desenho parado: o mesmo retrato em movimento.
  final Widget? art;

  @override
  Widget build(BuildContext context) => full ? _full() : _framed();

  Widget _full() => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.28),
      border: Border.all(
        color: color.withValues(alpha: 0.45),
        width: EgeonBorder.state,
      ),
    ),
    child: OverflowBox(
      maxWidth: size,
      maxHeight: size,
      child: ClipOval(child: art ?? AgentAvatar(sprite, size: size)),
    ),
  );

  Widget _framed() => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.28),
      border: Border.all(color: color.withValues(alpha: 0.5), width: 2),
    ),
    child: ClipOval(child: art ?? AgentAvatar(sprite, size: size)),
  );
}
