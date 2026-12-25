import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/web_previews.dart';
import '../entities/chat_completion.dart';
import '../repository/chat_repository.dart';

/// Os gestos do chat: abrir passo, aprofundar capa, carregar histórico e
/// mandar a mensagem do composer.
class ChatActions {
  const ChatActions(this._repository, [this._previews]);

  final ChatRepository _repository;
  final WebPreviews? _previews;

  /// ⌥-clique num link local de [opener]: a página na prévia web ao lado
  /// (decisão 98), e não no navegador.
  void previewLink(String workbenchId, String url, {String? opener}) =>
      _previews?.ask(workbenchId, url, opener: opener);

  Future<void> toggleStep(String workbenchId, String blockId, {String? node}) =>
      _repository.toggleStep(workbenchId, blockId, node: node);

  Future<void> cycleGroup(String workbenchId, String blockId, {String? node}) =>
      _repository.cycleGroup(workbenchId, blockId, node: node);

  Future<void> reveal(String workbenchId, String messageKey, {String? node}) =>
      _repository.reveal(workbenchId, messageKey, node: node);

  Future<void> loadMore(String workbenchId, {String? node}) =>
      _repository.loadMore(workbenchId, node: node);

  Future<void> answerPermission(
    String workbenchId,
    String request, {
    String? answer,
    String? choice,
    Map<String, List<String>>? answers,
  }) => _repository.answerPermission(
    workbenchId,
    request,
    answer: answer,
    choice: choice,
    answers: answers,
  );

  Future<ChatCompletion> complete(
    String workbenchId,
    String text,
    int caret, {
    String? to,
    String? search,
  }) => _repository.complete(workbenchId, text, caret, to: to, search: search);

  Future<void> clear(String workbenchId) => _repository.clear(workbenchId);

  Future<void> seen(String workbenchId) => _repository.seen(workbenchId);

  Future<void> openLink(String url) => _repository.openLink(url);

  Future<void> send(
    String workbenchId, {
    required List<String> to,
    required String text,
    String? quoteKey,
    List<MessageQuote> quotes = const [],
    bool private = false,
  }) => _repository.send(
    workbenchId,
    to: to,
    text: text,
    quoteKey: quoteKey,
    quotes: quotes,
    private: private,
  );

  Future<void> sendNow(String workbenchId, String messageKey) =>
      _repository.sendNow(workbenchId, messageKey);

  Future<void> holdVoice(String workbenchId, String to) =>
      _repository.holdVoice(workbenchId, to);

  Future<void> releaseVoice(
    String workbenchId,
    String to, {
    bool private = false,
  }) => _repository.releaseVoice(workbenchId, to, private: private);

  Future<String> newQueue(String workbenchId, {String? agent}) =>
      _repository.newQueue(workbenchId, agent: agent);
}
