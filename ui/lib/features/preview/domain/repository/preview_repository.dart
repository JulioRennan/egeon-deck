import '../../../../core/domain/entities/message_quote.dart';
import '../entities/preview_bench.dart';
import '../entities/preview_file.dart';

/// O que a prévia pede ao core: o texto do arquivo, a bancada (quem gravou),
/// a página servida do `.html` e o envio da revisão ao agente.
abstract interface class PreviewRepository {
  Stream<PreviewBench> watchBench(String workbenchId);

  Stream<PreviewFile> watchFile(String workbenchId, String path);

  /// A `url` do servidor da bancada para o `.html` [path] (decisão 99).
  Future<String> serveFile(String workbenchId, String path);

  /// A revisão vai pelo chat da bancada, numa mensagem só.
  Future<void> sendReview(
    String workbenchId, {
    required String to,
    required List<MessageQuote> quotes,
  });

  Future<void> openInBrowser(String url);
}
