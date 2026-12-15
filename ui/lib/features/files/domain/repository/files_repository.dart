import '../../../../commons/utils/text_edit.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../entities/editor_layout.dart';
import '../entities/file_document.dart';
import '../entities/file_queries.dart';
import '../entities/files_board.dart';

/// Os arquivos da bancada falando com o core Rust (decisão 94). Falhas saem
/// como `FilesError`.
abstract interface class FilesRepository {
  /// O tópico `files/<bancada>`: inteiro a cada mudança.
  Stream<FilesBoard> watchBoard(String workbenchId);

  /// O tópico `file/<bancada>/<caminho>`.
  Stream<FileDocument> watchFile(String workbenchId, String path);

  /// Os nós de agente da bancada (`workbench/<bancada>/nodes`, o tópico do
  /// canvas), pelo id: o destino da revisão quando ninguém mais serve.
  Stream<List<String>> watchAgentNodes(String workbenchId);

  /// [dir] vazio é a raiz.
  Future<List<FileEntry>> list(String workbenchId, String dir);

  Future<List<FoundFile>> find(String workbenchId, String query, {int? limit});

  Future<SearchResults> search(
    String workbenchId,
    String query, {
    bool regex = false,
    bool caseSensitive = false,
    int? limit,
  });

  /// A versão nova. Disco mudou desde [version]: `FilesConflict`, a menos de
  /// [force].
  Future<String> write(
    String workbenchId,
    String path, {
    required String text,
    required String version,
    bool force = false,
  });

  Future<List<FileSymbol>> symbols(String workbenchId, String path);

  /// As cores do texto da aba, que ainda não foi gravado (decisão 96): o
  /// [text] inteiro, ou as [edits] desde a versão [base] que o core já tem.
  /// [rev] volta igual na resposta; `spans` nulo é sem gramática. [base] que o
  /// core não tem: `FilesResync`.
  Future<FileSyntax> syntax(
    String workbenchId,
    String path, {
    required int rev,
    String? text,
    int? base,
    List<TextEdit> edits = const [],
  });

  /// O layout do editor da bancada e a pasta dela como o `workspaces` os
  /// conta, a cada vez que mudam: decidem se o `files/<bancada>` precisa estar
  /// assinado.
  Stream<BenchEditor> watchEditor(String workbenchId);

  /// Solta a cópia da aba no core (`file_syntax_close`).
  Future<void> closeSyntax(String workbenchId, String path);

  Future<void> setLayout(String workbenchId, EditorLayout layout);

  /// A revisão da prévia de markdown (decisão 98) num `chat_send` só, para
  /// [to]: o core põe os trechos de [quotes] antes do [text].
  Future<void> sendReview(
    String workbenchId, {
    required String to,
    required String text,
    required List<MessageQuote> quotes,
  });

  /// Abre [url] no navegador do sistema (`open_url`): a prévia web fora do
  /// macOS, que ainda não tem a página nativa.
  Future<void> openInBrowser(String url);
}
