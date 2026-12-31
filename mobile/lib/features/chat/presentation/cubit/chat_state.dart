part of 'chat_cubit.dart';

sealed class ChatState {
  const ChatState();
}

final class ChatOpening extends ChatState {
  const ChatOpening();
}

/// Um agente no meio de um turno e o que ele faz agora.
typedef Busy = ({ChatParticipantInfo agent, String doing});

final class ChatShown extends ChatState {
  const ChatShown({
    required this.messages,
    required this.agents,
    required this.busy,
    required this.to,
    required this.everyone,
    required this.permissions,
    required this.queued,
    required this.queues,
    this.quotes = const [],
  });

  final List<ChatMessage> messages;
  final List<ChatParticipantInfo> agents;
  final List<Busy> busy;

  /// Quem recebe o que se escreve; vazia, ninguém vivo.
  final List<ChatParticipantInfo> to;

  /// Você escolheu todos, e não os que por acaso são um só.
  final bool everyone;
  final List<PermissionRequest> permissions;

  /// Escrever põe na fila em vez de mandar agora.
  final bool queued;

  /// As filas da bancada, pelo id do nó.
  final List<String> queues;

  /// O que você citou e ainda não mandou.
  final List<MessageQuote> quotes;

  ChatParticipantInfo? agent(String? id) {
    for (final a in agents) {
      if (a.id == id) return a;
    }
    return null;
  }
}
