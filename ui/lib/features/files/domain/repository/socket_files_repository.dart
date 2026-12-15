import 'dart:convert';

import '../../../../commons/utils/text_edit.dart';
import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../../../../core/adapters/organization_feed.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../entities/editor_layout.dart';
import '../entities/file_document.dart';
import '../entities/file_queries.dart';
import '../entities/files_board.dart';
import '../errors/files_error.dart';
import 'files_repository.dart';

/// Os tópicos `files/<bancada>` e `file/<bancada>/<caminho>` e os comandos
/// `files_*`/`file_*` (docs/migracao/contrato-arquivos.md).
class SocketFilesRepository implements FilesRepository {
  const SocketFilesRepository(this._client, this._organization, {this.home});

  final EgeonSocketClient _client;
  final OrganizationFeed _organization;

  /// A pasta pessoal, para o `~` do caminho da bancada.
  final String? home;

  Future<EgeonMessage> _request(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: FilesRefused.new, offline: FilesOffline.new);

  /// O tópico de um arquivo: o caminho vai como um segmento de URL só.
  static String fileTopic(String workbenchId, String path) =>
      'file/$workbenchId/${Uri.encodeComponent(path)}';

  @override
  Stream<FilesBoard> watchBoard(String workbenchId) => _client
      .subscribe('files/$workbenchId')
      .parsed('files/$workbenchId', FilesBoard.fromMap);

  @override
  Stream<BenchEditor> watchEditor(String workbenchId) => _organization
      .watch()
      .map((org) => org.bench(workbenchId))
      .where((bench) => bench != null)
      .map((bench) => (editor: bench!.editor, path: bench.path))
      // O `workspaces` muda por tudo da organização; o layout, raramente.
      .distinct(
        (a, b) =>
            a.path == b.path && jsonEncode(a.editor) == jsonEncode(b.editor),
      )
      .map(
        (bench) => (
          layout: EditorLayout.fromMap(bench.editor),
          root: _absolute(bench.path),
        ),
      );

  String _absolute(String path) => switch (home) {
    final home? when path == '~' || path.startsWith('~/') =>
      '$home${path.substring(1)}',
    _ => path,
  };

  @override
  Stream<FileDocument> watchFile(String workbenchId, String path) {
    final topic = fileTopic(workbenchId, path);
    return _client.subscribe(topic).parsed(topic, FileDocument.fromMap);
  }

  @override
  Stream<List<String>> watchAgentNodes(String workbenchId) {
    final topic = 'workbench/$workbenchId/nodes';
    return _client
        .subscribe(topic)
        .parsed(
          topic,
          (event) => [
            for (final node in event['nodes'] as List<Object?>? ?? const [])
              if (node case {'type': 'agent', 'id': final String id}) id,
          ],
        );
  }

  @override
  Future<List<FileEntry>> list(String workbenchId, String dir) async {
    final reply = await _request('files_list', {
      'workbench': workbenchId,
      'dir': dir,
    });
    return [
      for (final e in reply['entries'] as List<Object?>? ?? const [])
        FileEntry.fromMap(e! as Map<String, Object?>),
    ];
  }

  @override
  Future<List<FoundFile>> find(
    String workbenchId,
    String query, {
    int? limit,
  }) async {
    final reply = await _request('files_find', {
      'workbench': workbenchId,
      'query': query,
      'limit': ?limit,
    });
    return [
      for (final i in reply['items'] as List<Object?>? ?? const [])
        FoundFile.fromMap(i! as Map<String, Object?>),
    ];
  }

  @override
  Future<SearchResults> search(
    String workbenchId,
    String query, {
    bool regex = false,
    bool caseSensitive = false,
    int? limit,
  }) async => SearchResults.fromMap(
    await _request('files_search', {
      'workbench': workbenchId,
      'query': query,
      if (regex) 'regex': true,
      if (caseSensitive) 'caseSensitive': true,
      'limit': ?limit,
    }),
  );

  @override
  Future<String> write(
    String workbenchId,
    String path, {
    required String text,
    required String version,
    bool force = false,
  }) async {
    try {
      final reply = await _client.request('file_write', {
        'workbench': workbenchId,
        'path': path,
        'text': text,
        'version': version,
        if (force) 'force': true,
      });
      return reply['version']! as String;
    } on EgeonCommandError catch (error) {
      // `conflict: true` separa "Recarregar / Manter o meu" de uma recusa
      // comum; o texto é só para mostrar.
      if (error.reply['conflict'] == true) {
        throw FilesConflict(error.message);
      }
      throw FilesRefused(error.message);
    } on EgeonDisconnected {
      throw const FilesOffline();
    }
  }

  @override
  Future<List<FileSymbol>> symbols(String workbenchId, String path) async {
    final reply = await _request('file_symbols', {
      'workbench': workbenchId,
      'path': path,
    });
    return [
      for (final s in reply['symbols'] as List<Object?>? ?? const [])
        FileSymbol.fromMap(s! as Map<String, Object?>),
    ];
  }

  @override
  Future<FileSyntax> syntax(
    String workbenchId,
    String path, {
    required int rev,
    String? text,
    int? base,
    List<TextEdit> edits = const [],
  }) async {
    final EgeonMessage reply;
    try {
      reply = await _client.request('file_syntax', {
        'workbench': workbenchId,
        'path': path,
        'text': ?text,
        if (text == null) ...{
          'base': base,
          'edits': [
            for (final e in edits)
              {
                'from': [e.fromLine, e.fromColumn],
                'to': [e.toLine, e.toColumn],
                'text': e.text,
              },
          ],
        },
        'rev': rev,
      });
    } on EgeonCommandError catch (error) {
      if (error.reply['resync'] == true) throw const FilesResync();
      throw FilesRefused(error.message);
    } on EgeonDisconnected {
      throw const FilesOffline();
    }
    int? n(String key) => (reply[key] as num?)?.toInt();
    return (
      rev: n('rev')!,
      spans: FileDocument.syntaxSpans(reply),
      from: n('from'),
      to: n('to'),
    );
  }

  @override
  Future<void> closeSyntax(String workbenchId, String path) =>
      _request('file_syntax_close', {'workbench': workbenchId, 'path': path});

  @override
  Future<void> setLayout(String workbenchId, EditorLayout layout) => _request(
    'files_layout',
    {'workbench': workbenchId, 'layout': layout.toMap()},
  );

  @override
  Future<void> sendReview(
    String workbenchId, {
    required String to,
    required String text,
    required List<MessageQuote> quotes,
  }) => _request('chat_send', {
    'workbench': workbenchId,
    'to': [to],
    'text': text,
    if (quotes.isNotEmpty) 'quotes': [for (final q in quotes) q.toMap()],
  });

  @override
  Future<void> openInBrowser(String url) => _request('open_url', {'url': url});
}
