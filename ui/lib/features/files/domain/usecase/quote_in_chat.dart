import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/composer_focus.dart';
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
    this._focus,
    this.workbenchId,
  );

  final FileQuotes _quotes;
  final ConversationRequests _conversations;
  final MessageReveals _reveals;
  final ComposerFocus _focus;
  final String workbenchId;

  /// O agente para quem o composer do chat da bancada fala agora.
  String? get focusAgent => _focus.of(workbenchId).agent;

  void cite(MessageQuote quote) => _quotes.add(workbenchId, quote);

  /// "Mandar para": o chip e o agente no Para do composer.
  void sendTo(String node, MessageQuote quote) {
    _quotes.add(workbenchId, quote);
    _conversations.ask(ConversationRequest(workbenchId, agent: node));
  }

  /// "Ver turno na conversa": o chat mostra a mensagem [messageKey].
  void showTurn(String messageKey) => _reveals.ask(workbenchId, messageKey);
}
