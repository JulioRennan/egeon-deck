import '../../../../commons/widgets/web_preview/web_page.dart';
import '../../../../core/domain/entities/message_quote.dart';

/// O elemento escolhido na prévia web como citação no `chat_send`.
extension PickedQuote on PickedElement {
  /// As linhas do arquivo com o HTML junto, ou, sem arquivo, o seletor e o
  /// HTML.
  MessageQuote get quote => switch (file) {
    final path? => MessageQuote(
      path: path,
      from: line,
      to: line,
      label: source,
      snippet: html,
      language: 'html',
    ),
    null => MessageQuote(
      label: '$label · html',
      snippet: '$selector\n$html',
      language: 'html',
    ),
  };
}
