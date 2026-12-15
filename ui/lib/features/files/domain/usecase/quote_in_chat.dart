import '../../../../core/domain/entities/file_quote.dart';
import '../../../../core/domain/repository/conversation_requests.dart';
import '../../../../core/domain/repository/file_quotes.dart';
import '../../../../core/domain/repository/message_reveals.dart';

/// O editor falando com o chat da bancada: o chip no composer e a conversa
/// de um agente aberta (decisão 94).
class QuoteInChat {
  const QuoteInChat(
    this._quotes,
    this._conversations,
    this._reveals,
    this.workbenchId,
  );

  final FileQuotes _quotes;
  final ConversationRequests _conversations;
  final MessageReveals _reveals;
  final String workbenchId;

  void cite(FileQuote quote) => _quotes.add(workbenchId, quote);

  /// "Mandar para": o chip e o agente no Para do composer.
  void sendTo(String node, FileQuote quote) {
    _quotes.add(workbenchId, quote);
    talkTo(node);
  }

  void talkTo(String node) =>
      _conversations.ask(ConversationRequest(workbenchId, agent: node));

  /// "Ver turno na conversa": o chat mostra a mensagem [messageKey].
  void showTurn(String messageKey) => _reveals.ask(workbenchId, messageKey);
}
