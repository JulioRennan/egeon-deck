import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../entities/preview_bench.dart';
import '../entities/preview_file.dart';
import '../errors/preview_error.dart';
import 'preview_repository.dart';

/// Os tópicos `files/<bancada>` e `file/<bancada>/<caminho>` lidos pela
/// prévia, e os comandos `file_serve`, `preview_web`, `preview_close`,
/// `chat_send` e `open_url`
/// (docs/migracao/contrato-arquivos.md).
class SocketPreviewRepository implements PreviewRepository {
  const SocketPreviewRepository(this._client);

  final EgeonSocketClient _client;

  Future<EgeonMessage> _request(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: PreviewRefused.new, offline: PreviewOffline.new);

  @override
  Stream<PreviewBench> watchBench(String workbenchId) => _client
      .subscribe('files/$workbenchId')
      .parsed('files/$workbenchId', PreviewBench.fromMap);

  @override
  Stream<PreviewFile> watchFile(String workbenchId, String path) {
    // O caminho vai como um segmento de URL só.
    final topic = 'file/$workbenchId/${Uri.encodeComponent(path)}';
    return _client.subscribe(topic).parsed(topic, PreviewFile.fromMap);
  }

  @override
  Future<String> serveFile(String workbenchId, String path) async {
    final reply = await _request('file_serve', {
      'workbench': workbenchId,
      'path': path,
    });
    return reply['url']! as String;
  }

  @override
  Future<String> openPage(String workbenchId, String tab) async {
    final reply = await _request('preview_web', {
      'workbench': workbenchId,
      'tab': tab,
    });
    return reply['url']! as String;
  }

  @override
  Future<void> closePage() => _request('preview_web_close', const {});

  @override
  Future<void> closeTab(String workbenchId, String tab) =>
      _request('preview_close', {'workbench': workbenchId, 'tab': tab});

  @override
  Future<void> sendReview(
    String workbenchId, {
    required String to,
    required List<MessageQuote> quotes,
    bool private = false,
  }) => _request('chat_send', {
    'workbench': workbenchId,
    'to': [to],
    'text': '',
    if (private) 'private': true,
    if (quotes.isNotEmpty) 'quotes': [for (final q in quotes) q.toMap()],
  });

  @override
  Stream<String> watchAgent(String workbenchId, String node) {
    final topic = 'workbench/$workbenchId/nodes';
    return _client.subscribe(topic).parsed(topic, (event) {
      for (final n in event['nodes'] as List<Object?>? ?? const []) {
        if (n case {'id': final id, 'activity': {'state': final String s}}
            when id == node) {
          return s;
        }
      }
      return 'dead';
    }).distinct();
  }

  @override
  Future<void> openInBrowser(String url) => _request('open_url', {'url': url});
}
