import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/widgets/agent_portrait.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/identity.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/moving_avatar.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../../node/card/domain/entities/card_activity.dart';
import '../../../node/card/presentation/widgets/card_state.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// O retrato redondo de um agente na conversa, com o anel na cor dele. Com
/// [activity], o estado no canto de baixo, em cor e forma, e o retrato se mexe
/// conforme ele; sem, só respira (os das mensagens). Com [crown], a coroa do
/// maestro no canto de cima.
class ChatFace extends StatelessWidget {
  const ChatFace(
    this.id, {
    this.size = 40,
    this.activity,
    this.badged = true,
    this.crown = false,
    this.surface,
    super.key,
  });

  final String id;
  final double size;

  /// O nome do estado, como o core o manda; nulo não mostra selo.
  final String? activity;

  /// Sem, o estado aparece só no movimento.
  final bool badged;
  final bool crown;

  /// A cor de trás, que recorta os selos do retrato.
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final person = ChatPeople.of(context, id);
    final activity = this.activity;
    final badge = activity == null || !badged ? null : _state(c, activity);
    final cut = surface ?? c.graphite;
    final sprite = agentAvatar(id, chosen: person?.avatar);
    final status = activity == null
        ? null
        : cardStatus(CardActivity(state: activity));
    return SizedBox.square(
      key: const ValueKey('chat-avatar'),
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AgentPortrait(
            sprite,
            size: size,
            color: ChatPalette.ofId(context, id),
            full: true,
            art: avatarMotion && status != null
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
              left: -6,
              top: -6,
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

/// Os rostos de uma conversa entre agentes, um por cima do outro.
class ChatFaces extends StatelessWidget {
  const ChatFaces(this.ids, {required this.surface, super.key});

  final List<String> ids;

  /// A cor de trás, que separa um rosto do outro.
  final Color surface;
  static const size = 24.0;
  static const _ring = 2.0;
  static const _most = 4;

  @override
  Widget build(BuildContext context) {
    final shown = ids.take(_most).toList();
    const step = size - 6;
    return SizedBox(
      width: size + step * (shown.length - 1),
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, id) in shown.indexed)
            Positioned(
              left: step * i,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: surface,
                  boxShadow: [BoxShadow(color: surface, spreadRadius: _ring)],
                ),
                child: ChatFace(id, size: size),
              ),
            ),
        ],
      ),
    );
  }
}

/// Para todos: dois rostos em diagonal, no espaço de um.
class ChatFacePair extends StatelessWidget {
  const ChatFacePair(this.people, {required this.surface, super.key});

  /// O id e o estado de cada um.
  final List<(String, String)> people;
  final Color surface;
  static const size = 36.0;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        if (people.firstOrNull case final first?) _face(first),
        if (people.length > 1)
          Positioned(
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: surface,
                boxShadow: [BoxShadow(color: surface, spreadRadius: 2)],
              ),
              child: _face(people[1]),
            ),
          ),
      ],
    ),
  );

  Widget _face((String, String) person) => ChatFace(
    person.$1,
    size: ChatFaces.size,
    activity: person.$2,
    badged: false,
  );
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
