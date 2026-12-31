import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_thread.dart';

/// O que [agent] faz neste instante, em palavras; nulo se a conversa não diz.
String? doing(ChatThread? thread, String agent) {
  for (final block in thread?.blocks.reversed ?? const <ChatBlock>[]) {
    if (block case StatusBlock(:final from, :final live)
        when from.id == agent) {
      return switch (live) {
        LiveStep(:final step) when step.text.isNotEmpty => step.text,
        LiveStep() => const LiveWorking().label,
        _ => live.label,
      };
    }
  }
  return null;
}

/// A hora da última fala da conversa.
DateTime? lastAt(ChatThread? thread) {
  for (final block in thread?.blocks.reversed ?? const <ChatBlock>[]) {
    final at = switch (block) {
      HeaderBlock(:final at) => at,
      PromptBlock(:final at) || AnswerBlock(:final at) => at,
      _ => null,
    };
    if (at != null) return at;
  }
  return null;
}

/// A última fala de [agent], numa linha.
String? lastSaid(ChatThread? thread, String agent) => lastPreview([
  for (final block in thread?.blocks ?? const <ChatBlock>[])
    if (block case ProseBlock(:final from) when from.id == agent) block,
])?.text;
