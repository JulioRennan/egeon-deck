import '../../../../core/domain/repository/conversation_requests.dart';

/// Abre a conversa com um agente da bancada.
class TalkToAgent {
  const TalkToAgent(this._conversations, this.workbenchId);

  final ConversationRequests _conversations;
  final String workbenchId;

  void call(String node) =>
      _conversations.ask(ConversationRequest(workbenchId, agent: node));
}
