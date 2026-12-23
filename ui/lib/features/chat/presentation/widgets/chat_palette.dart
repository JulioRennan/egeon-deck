import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/identity.dart';
import '../../../../theme/egeon_colors.dart';
import '../../domain/entities/chat_block.dart';
import 'chat_people.dart';

/// A cor de quem fala na conversa: a identidade do agente (`agentIdentity`, a
/// mesma do card no canvas), a escolhida no formulário ou a do id.
abstract final class ChatPalette {
  static Identity identityOfId(BuildContext context, String id) =>
      agentIdentity(id, chosen: ChatPeople.of(context, id)?.color);

  static Color of(BuildContext context, ChatWho who) => ofId(context, who.id);

  static Color ofId(BuildContext context, String id) =>
      identityOfId(context, id).color(context.eg);
}
