import 'package:flutter/widgets.dart';

import 'package:egeon_client/features/node/card/domain/entities/card_activity.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_type.dart';
import '../utils/card_status.dart';
import 'agent_portrait.dart';
import 'eg/eg_icon.dart';
import 'eg/identity.dart';
import 'eg/spinner.dart';
import 'eg/status.dart';
import 'moving_avatar.dart';

/// O retrato redondo de um agente, com o anel na cor dele e o estado no canto:
/// [activity] o mexe e acende o selo; sem, só respira. Com [crown], a coroa do
/// maestro.
class AgentFace extends StatelessWidget {
  const AgentFace(
    this.sprite, {
    required this.color,
    this.size = 40,
    this.activity,
    this.badged = true,
    this.crown = false,
    this.crownAt = -6,
    this.surface,
    super.key,
  });

  final String sprite;
  final Color color;
  final double size;

  /// O nome do estado, como o core o manda; nulo não mostra selo.
  final String? activity;

  /// Sem, o estado aparece só no movimento.
  final bool badged;
  final bool crown;

  /// Onde a coroa fica, a partir do canto de cima do rosto.
  final double crownAt;

  /// A cor de trás, que recorta os selos do retrato.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final activity = this.activity;
    final badge = activity == null || !badged ? null : _state(c, activity);
    final cut = surface ?? c.graphite;
    final status = activity == null
        ? null
        : cardStatus(CardActivity(state: activity));
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AgentPortrait(
            sprite,
            size: size,
            color: color,
            full: true,
            // O movimento do encerrado termina apagado: aqui o rosto fica na cor
            // cheia, e quem diz o estado é o selo.
            art: avatarMotion && status != null && status != Status.dead
                ? MovingAvatar(
                    sprite,
                    status: status,
                    tint: cardStatusColor(c, status),
                    size: size,
                  )
                : null,
          ),
          if (crown)
            Positioned(
              left: crownAt,
              top: crownAt,
              child: _Badge(
                fill: Identity.sand.color(c),
                cut: cut,
                child: EgIcon.scaled(
                  EgIcons.crown,
                  dimension: 12,
                  bold: true,
                  color: c.graphite,
                ),
              ),
            ),
          if (badge != null)
            Positioned(
              right: -5,
              bottom: -5,
              child: _Badge(
                fill: badge.$1 ?? cut,
                cut: cut,
                halo: activity == 'asking' ? c.attentionSoft : null,
                child: badge.$2,
              ),
            ),
        ],
      ),
    );
  }

  /// A cor do selo (nula, a de trás) e o desenho dele.
  (Color?, Widget)? _state(EgeonColors c, String activity) {
    final status = cardStatus(CardActivity(state: activity));
    final color = cardStatusColor(c, status);
    Widget icon(EgIconData data) =>
        EgIcon.scaled(data, dimension: 10, bold: true, color: c.graphite);
    return switch (status) {
      Status.running || Status.retrying => (null, const Spinner(size: 12)),
      Status.background || Status.waiting => (color, icon(EgIcons.hourglass)),
      Status.success => (color, icon(EgIcons.check)),
      Status.danger => (color, icon(EgIcons.x)),
      Status.attention => (
        color,
        Text(
          '!',
          style: EgeonType.label.copyWith(
            fontSize: 12,
            height: 1,
            fontWeight: FontWeight.w700,
            color: c.onAttention,
            decoration: TextDecoration.none,
          ),
        ),
      ),
      Status.dead => (c.lineStrong, const SizedBox.shrink()),
      Status.idle || Status.ready => null,
    };
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.fill,
    required this.cut,
    required this.child,
    this.halo,
  });

  static const size = 16.0;

  /// O brilho em volta de quem pede você.
  final Color? halo;
  final Color fill;
  final Color cut;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size + 4,
    height: size + 4,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: fill,
      border: Border.all(color: cut, width: 2),
      boxShadow: [
        if (halo case final halo?) BoxShadow(color: halo, spreadRadius: 3),
      ],
    ),
    child: child,
  );
}
