import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';

import 'package:egeon_ds/commons/widgets/agent_face.dart';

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
  Widget build(BuildContext context) => AgentFace(
    agentAvatar(id, chosen: ChatPeople.of(context, id)?.avatar),
    key: const ValueKey('chat-avatar'),
    color: ChatPalette.ofId(context, id),
    size: size,
    activity: activity,
    badged: badged,
    crown: crown,
    surface: surface,
  );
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
