import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';

/// Um balão da conversa: as linhas do core que são da mesma fala.
class ChatMessage {
  const ChatMessage(this.blocks);

  final List<ChatBlock> blocks;

  String get id => blocks.first.id;

  /// Quem fala; nulo é você ou ninguém (uma troca entre agentes, um aviso).
  ChatWho? get from => _author(blocks.first);

  /// Continua a fala de cima: sem rosto nem nome.
  bool get continues => blocks.first.bubble > 0;

  DateTime? get at {
    for (final block in blocks) {
      if (block case HeaderBlock(:final at)) return at;
    }
    return null;
  }
}

ChatWho? _author(ChatBlock block) => switch (block) {
  HeaderBlock(:final from) ||
  ProseBlock(:final from) ||
  CodeBlock(:final from) ||
  StepBlock(:final from) ||
  GroupBlock(:final from) ||
  DiffBlock(:final from) ||
  SkillUseBlock(:final from) => from,
  _ => null,
};

/// As falas de [blocks], na ordem. O que o agente faz agora fica de fora: a
/// conversa mostra isso no fim, por agente. A linha que esta versão não conhece
/// também.
List<ChatMessage> messagesOf(List<ChatBlock> blocks) {
  final out = <List<ChatBlock>>[];
  for (final block in blocks) {
    if (block is StatusBlock || block is TypingBlock || block is UnknownBlock) {
      continue;
    }
    final last = out.lastOrNull?.last;
    final same =
        last != null &&
        last.messageKey == block.messageKey &&
        last.bubble == block.bubble &&
        // Uma troca entre agentes é uma pílula à parte, fora do balão.
        block is! ConversationBlock &&
        last is! ConversationBlock;
    if (same) {
      out.last.add(block);
    } else {
      out.add([block]);
    }
  }
  return [
    for (final group in out)
      if (group.any((b) => b is! HeaderBlock)) ChatMessage(group),
  ];
}
