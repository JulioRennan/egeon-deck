import 'dart:async';

import '../entities/message_quote.dart';

/// Os trechos de arquivo à espera do composer de cada bancada (decisão 94):
/// o editor de arquivos cita, o composer mostra os chips e os leva no
/// `chat_send`. Como a [ConversationRequests], é a caixa entre duas telas: o
/// composer pode nem estar montado quando a citação chega.
class FileQuotes {
  final _quotes = <String, List<MessageQuote>>{};
  final _changes = StreamController<String>.broadcast();

  /// A bancada cujas citações mudaram.
  Stream<String> get changes => _changes.stream;

  List<MessageQuote> of(String workbenchId) =>
      List.unmodifiable(_quotes[workbenchId] ?? const <MessageQuote>[]);

  void add(String workbenchId, MessageQuote quote) {
    final current = _quotes.putIfAbsent(workbenchId, () => []);
    if (current.contains(quote)) return;
    current.add(quote);
    _changes.add(workbenchId);
  }

  void remove(String workbenchId, MessageQuote quote) {
    if (_quotes[workbenchId]?.remove(quote) ?? false) {
      _changes.add(workbenchId);
    }
  }

  /// As citações da bancada, que saem com a mensagem.
  List<MessageQuote> take(String workbenchId) {
    final taken = _quotes.remove(workbenchId) ?? const <MessageQuote>[];
    if (taken.isNotEmpty) _changes.add(workbenchId);
    return taken;
  }
}
