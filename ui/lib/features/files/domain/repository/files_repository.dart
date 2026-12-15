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

  /// As cores de um [text] que ainda não foi gravado (decisão 96). [rev] volta
  /// igual na resposta; `spans` nulo é sem gramática.
  Future<FileSyntax> syntax(
    String workbenchId,
    String path, {
    required String text,
    required int rev,
  });

  Future<void> setLayout(String workbenchId, EditorLayout layout);
}
