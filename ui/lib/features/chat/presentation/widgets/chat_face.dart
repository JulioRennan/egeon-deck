import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/widgets/agent_avatar.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/identity.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../../node/card/domain/entities/card_activity.dart';
import '../../../node/card/presentation/widgets/card_state.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// O retrato redondo de um agente na conversa, com o anel na cor dele. Com
/// [activity], o estado no canto de baixo, em cor e forma; com [crown], a
/// coroa do maestro no de cima.
class ChatFace extends StatelessWidget {
  const ChatFace(
    this.id, {
    this.size = 40,
    this.activity,
    this.crown = false,
    this.surface,
    super.key,
  });

  final String id;
  final double size;

  /// O nome do estado, como o core o manda; nulo não mostra selo.
  final String? activity;
  final bool crown;

  /// A cor de trás, que recorta os selos do retrato.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final person = ChatPeople.of(context, id);
    final activity = this.activity;
    final badge = activity == null ? null : _state(c, activity);
    final cut = surface ?? c.graphite;
    final small = size * 0.4;
    return SizedBox.square(
      key: const ValueKey('chat-avatar'),
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AgentPortrait(
            agentAvatar(id, chosen: person?.avatar),
            size: size,
            color: ChatPalette.ofId(context, id),
          ),
          if (crown)
            Positioned(
              left: -4,
              top: -4,
              child: _Badge(
                size: small,
                fill: Identity.sand.color(c),
                cut: cut,
                child: EgIcon(
                  EgIcons.crown,
                  size: small * 0.62,
                  color: c.graphite,
                ),
              ),
            ),
          if (badge != null)
            Positioned(
              right: -4,
              bottom: -4,
              child: _Badge(
                size: small,
                fill: badge.$1,
                cut: cut,
                child: badge.$2,
              ),
            ),
        ],
      ),
    );
  }

  (Color, Widget)? _state(EgeonColors c, String activity) {
    final status = cardStatus(CardActivity(state: activity));
    final color = cardStatusColor(c, status);
    Widget icon(EgIconData data) =>
        EgIcon(data, size: size * 0.26, strokeWidth: 2.5, color: c.graphite);
    return switch (status) {
      Status.running ||
      Status.retrying => (c.steel, Spinner(size: size * 0.26)),
      Status.background || Status.waiting => (color, icon(EgIcons.hourglass)),
      Status.success => (color, icon(EgIcons.check)),
      Status.danger => (color, icon(EgIcons.x)),
      Status.attention => (
        color,
        Text(
          '!',
          style: EgeonType.label.copyWith(
            fontSize: size * 0.3,
            height: 1,
            fontWeight: FontWeight.w700,
            color: c.graphite,
            decoration: TextDecoration.none,
          ),
        ),
      ),
      Status.dead => (c.lineStrong, const SizedBox.shrink()),
      Status.idle || Status.ready => null,
    };
  }
}

/// Os rostos de uma conversa entre agentes, um por cima do outro.
class ChatFaces extends StatelessWidget {
  const ChatFaces(this.ids, {this.size = 22, super.key});

  final List<String> ids;
  final double size;
  static const _most = 4;

  @override
  Widget build(BuildContext context) {
    final shown = ids.take(_most).toList();
    final step = size * 0.72;
    return SizedBox(
      width: size + step * (shown.length - 1),
      height: size,
      child: Stack(
        children: [
          for (final (i, id) in shown.indexed)
            Positioned(
              left: step * i,
              child: ChatFace(id, size: size),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.size,
    required this.fill,
    required this.cut,
    required this.child,
  });

  final double size;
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
    ),
    child: child,
  );
}
