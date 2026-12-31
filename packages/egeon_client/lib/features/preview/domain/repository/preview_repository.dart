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

  /// Onde o celular abre a página da aba [tab]. Enquanto ela estiver aberta, ele
  /// alcança as portas do computador que ela chamar (decisão 165).
  Future<String> openPage(String workbenchId, String tab);

  /// A página fechou no celular: as portas também.
  Future<void> closePage();

  /// Fecha a aba [tab] da janela de prévia do computador.
  Future<void> closeTab(String workbenchId, String tab);

  /// A revisão vai pelo chat da bancada, numa mensagem só; [private], pela
  /// conversa só com o agente.
  Future<void> sendReview(
    String workbenchId, {
    required String to,
    required List<MessageQuote> quotes,
    bool private = false,
  });

  /// O que [node] faz agora (`working`, `asking`, `waiting`…), como o core o
  /// nomeia; `dead` quando ele saiu da bancada.
  Stream<String> watchAgent(String workbenchId, String node);

  Future<void> openInBrowser(String url);
}
