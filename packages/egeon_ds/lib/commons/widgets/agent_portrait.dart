import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import 'agent_avatar.dart';
import 'eg/status.dart';
import 'moving_avatar.dart';

/// O retrato redondo, sobre a cor do agente. Sem [art], respira: retrato nenhum
/// fica congelado (decisão 127).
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

  /// No lugar da respiração: o retrato com a animação do estado dele.
  final Widget? art;

  @override
  Widget build(BuildContext context) => full ? _full() : _framed();

  Widget get _breathing => avatarMotion
      ? MovingAvatar(
          sprite,
          status: Status.ready,
          // A respiração não usa a cor; a mesma para todos reparte os quadros.
          tint: EgeonColors.clear,
          size: size,
        )
      : AgentAvatar(sprite, size: size);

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
      child: ClipOval(child: art ?? _breathing),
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
    child: ClipOval(child: art ?? _breathing),
  );
}
