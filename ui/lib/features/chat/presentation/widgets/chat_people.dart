import 'package:flutter/widgets.dart';

import '../../domain/entities/chat_participant.dart';

/// Quem está na conversa, pelo id: o retrato, a cor e a função que cada
/// mensagem mostra de quem falou. As linhas do core só trazem o id.
class ChatPeople extends InheritedWidget {
  ChatPeople({
    required List<ChatParticipantInfo> participants,
    required super.child,
    super.key,
  }) : _byId = {for (final p in participants) p.id: p};

  final Map<String, ChatParticipantInfo> _byId;

  static ChatParticipantInfo? of(BuildContext context, String id) =>
      context.dependOnInheritedWidgetOfExactType<ChatPeople>()?._byId[id];

  /// O nome dele na tela; de quem não está na conversa, o próprio id.
  static String nameOf(BuildContext context, String id) =>
      of(context, id)?.title ?? id;

  /// Só o que as mensagens mostram: o estado muda a cada turno, e com ele a
  /// thread inteira se refaria.
  @override
  bool updateShouldNotify(ChatPeople old) =>
      old._byId.length != _byId.length ||
      _byId.values.any((p) => !p.sameFace(old._byId[p.id]));
}
