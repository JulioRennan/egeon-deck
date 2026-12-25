import 'package:flutter/widgets.dart';

import '../../../../../commons/widgets/agent_avatar.dart';
import '../../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../../commons/widgets/eg/status.dart';
import '../../../../../commons/widgets/moving_avatar.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_type.dart';
import 'card_state.dart';

/// Prova de conceito: com `--dart-define=EGEON_AVATAR_MOTION=true` o retrato do
/// card se mexe conforme o estado.
const avatarMotion = bool.fromEnvironment('EGEON_AVATAR_MOTION');

/// Quem é o terminal, à esquerda do cabeçalho: o retrato do agente com o anel
/// na cor dele, ou `>_` no terminal comum. No canto de baixo, a bolinha do
/// estado; no maestro, a coroa no de cima.
class CardAvatar extends StatelessWidget {
  const CardAvatar({
    required this.status,
    required this.color,
    this.sprite,
    this.maestro = false,
    this.moving = avatarMotion,
    super.key,
  });

  /// Nulo no terminal comum.
  final String? sprite;
  final Status status;

  /// A cor do agente.
  final Color color;
  final bool maestro;
  final bool moving;

  static const size = 40.0;
  static const _ring = 1.5;
  static const _radius = BorderRadius.all(Radius.circular(10));

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final sprite = this.sprite;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: sprite == null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.steel,
                      borderRadius: _radius,
                    ),
                    child: Center(
                      child: Text(
                        '>_',
                        style: EgeonType.terminal.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: _radius,
                    ),
                    child: ClipRRect(
                      borderRadius: _radius,
                      child: moving
                          ? MovingAvatar(
                              sprite,
                              status: status,
                              tint: cardStatusColor(c, status),
                            )
                          : AgentAvatar(sprite),
                    ),
                  ),
          ),
          if (sprite != null)
            Positioned.fill(
              left: -_ring,
              top: -_ring,
              right: -_ring,
              bottom: -_ring,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10 + _ring),
                  border: Border.all(color: color, width: _ring),
                ),
              ),
            ),
          if (maestro)
            Positioned(
              left: -5,
              top: -5,
              child: _Badge(
                size: 18,
                color: color,
                cut: 2,
                child: EgIcon(EgIcons.crown, size: 10, color: c.graphite),
              ),
            ),
          Positioned(
            right: -3,
            bottom: -3,
            child: _Badge(
              size: 12,
              color: cardStatusColor(c, status),
              cut: 2.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Um selo redondo no canto do avatar, recortado dele por um aro na cor do
/// card.
class _Badge extends StatelessWidget {
  const _Badge({
    required this.size,
    required this.color,
    required this.cut,
    this.child,
  });

  final double size;
  final Color color;
  final double cut;
  final Widget? child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.eg.graphite,
      shape: BoxShape.circle,
    ),
    child: Padding(
      padding: EdgeInsets.all(cut),
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Center(child: child),
        ),
      ),
    ),
  );
}
