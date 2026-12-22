import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/composer_focus.dart';
import '../../../../core/domain/repository/conversation_requests.dart';
import '../../../../core/domain/repository/file_quotes.dart';

/// O elemento escolhido na prévia web indo ao chat da bancada: o chip no
/// composer e, com "Mandar para", a conversa do agente.
class QuotePreview {
  const QuotePreview(
    this._quotes,
    this._conversations,
    this._focus,
    this.workbenchId,
  );

  final FileQuotes _quotes;
  final ConversationRequests _conversations;
  final ComposerFocus _focus;
  final String workbenchId;

  /// O agente para quem o composer do chat da bancada fala agora.
  String? get focusAgent => _focus.of(workbenchId).agent;

  void cite(MessageQuote quote) => _quotes.add(workbenchId, quote);

  void sendTo(String node, MessageQuote quote) {
    _quotes.add(workbenchId, quote);
    _conversations.ask(ConversationRequest(workbenchId, agent: node));
  }
}
