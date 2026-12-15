import 'dart:async';

import '../../../../core/domain/entities/file_quote.dart';

/// Os trechos de arquivo à espera do composer de cada bancada (decisão 94):
/// o editor de arquivos cita, o composer mostra os chips e os leva no
/// `chat_send`. Como a [ConversationRequests], é a caixa entre duas telas: o
/// composer pode nem estar montado quando a citação chega.
class FileQuotes {
  final _quotes = <String, List<FileQuote>>{};
  final _changes = StreamController<String>.broadcast();

  /// A bancada cujas citações mudaram.
  Stream<String> get changes => _changes.stream;

  List<FileQuote> of(String workbenchId) =>
      List.unmodifiable(_quotes[workbenchId] ?? const <FileQuote>[]);

  void add(String workbenchId, FileQuote quote) {
    final current = _quotes.putIfAbsent(workbenchId, () => []);
    if (current.contains(quote)) return;
    current.add(quote);
    _changes.add(workbenchId);
  }

  void remove(String workbenchId, FileQuote quote) {
    if (_quotes[workbenchId]?.remove(quote) ?? false) {
      _changes.add(workbenchId);
    }
  }

  /// As citações da bancada, que saem com a mensagem.
  List<FileQuote> take(String workbenchId) {
    final taken = _quotes.remove(workbenchId) ?? const <FileQuote>[];
    if (taken.isNotEmpty) _changes.add(workbenchId);
    return taken;
  }
}
