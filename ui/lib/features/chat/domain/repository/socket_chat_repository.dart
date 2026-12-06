import '../../../../core/adapters/event_parsing.dart';
import '../../../../commons/utils/wire.dart';
import '../../../../core/adapters/egeon_socket_client.dart';
import '../entities/chat_block.dart';
import '../entities/chat_completion.dart';
import '../entities/chat_participant.dart';
import '../entities/chat_queue.dart';
import '../entities/chat_thread.dart';
import '../entities/chat_update.dart';
import '../entities/permission_request.dart';
import 'chat_repository.dart';
import '../errors/chat_error.dart';

/// O chat falando com o core Rust pelo cliente único do socket: o tópico
/// `chat/<bancada>` traz o diff de linhas, e os gestos viram `chat_step`,
/// `chat_more` e `chat_send`.
///
/// Os nomes e as chaves são os de `commands.json` (decisão 29 do core).
class SocketChatRepository implements ChatRepository {
  const SocketChatRepository(this._client);

  final EgeonSocketClient _client;

  /// Recusa e queda do socket viram [ChatError].
  Future<EgeonMessage> _request(String cmd, [EgeonMessage args = const {}]) =>
      _client
          .request(cmd, args)
          .failingAs(refused: ChatRefused.new, offline: ChatOffline.new);

  @override
  Stream<ChatUpdate> watch(String workbenchId) => _client
      .subscribe('chat/$workbenchId')
      .parsed(
        'chat/$workbenchId',
        ChatUpdate.fromMap,
        fallback: (_) => ChatUpdate.unreadable(workbenchId),
        fallbackAfterFirst: true,
      );

  /// A thread inteira: linhas, coluna, filas e bandeja. Sem as três últimas,
  /// a recuperação de um `rev` perdido esvaziaria a coluna e travaria o envio
  /// até o próximo evento.
  @override
  Future<ChatThread> snapshot(String workbenchId) async {
    final reply = await _request('chat_snapshot', {'workbench': workbenchId});
    return ChatThread(
      rev: reply['rev']! as int,
      blocks: mapList(reply['blocks'], ChatBlock.fromMap),
      participants: mapList(reply['participants'], ChatParticipantInfo.fromMap),
      queues: mapList(reply['queues'], ChatQueueInfo.fromMap),
      permissions: mapList(reply['permissions'], PermissionRequest.fromMap),
    );
  }

  /// Passo e capa são o mesmo comando: o core sabe o que cada linha faz ao
  /// clique.
  @override
  Future<void> toggleStep(String workbenchId, String blockId) => _client
      .request('chat_step', {'workbench': workbenchId, 'block': blockId});

  @override
  Future<void> cycleGroup(String workbenchId, String blockId) =>
      toggleStep(workbenchId, blockId);

  @override
  Future<void> loadMore(String workbenchId) =>
      _request('chat_more', {'workbench': workbenchId});

  @override
  Future<ChatCompletion> complete(
    String workbenchId,
    String text,
    int caret, {
    String? to,
    String? search,
  }) async => ChatCompletion.fromMap(
    await _request('chat_complete', {
      'workbench': workbenchId,
      'text': text,
      'caret': caret,
      'to': ?to,
      'search': ?search,
    }),
  );

  @override
  Future<void> clear(String workbenchId) =>
      _request('chat_clear', {'workbench': workbenchId});

  @override
  Future<void> seen(String workbenchId) =>
      _request('chat_seen', {'workbench': workbenchId});

  @override
  Future<void> openLink(String url) => _request('open_url', {'url': url});

  @override
  Future<void> answerPermission(
    String workbenchId,
    String request, {
    String? answer,
    String? choice,
    Map<String, List<String>>? answers,
  }) => _request('permission_answer', {
    'workbench': workbenchId,
    'request': request,
    'answer': ?answer,
    'choice': ?choice,
    'answers': ?answers,
  });

  @override
  Future<void> send(
    String workbenchId, {
    required List<String> to,
    required String text,
    String? quoteKey,
    bool private = false,
  }) => _request('chat_send', {
    'workbench': workbenchId,
    'to': to,
    'text': text,
    'quote': ?quoteKey,
    if (private) 'private': true,
  });

  @override
  Future<void> holdVoice(String workbenchId, String to) =>
      _request('voice_hold', {'workbench': workbenchId, 'to': to});

  @override
  Future<void> releaseVoice(
    String workbenchId,
    String to, {
    bool private = false,
  }) => _request('voice_release', {
    'workbench': workbenchId,
    'to': to,
    if (private) 'private': true,
  });

  @override
  Future<String> newQueue(String workbenchId, {String? agent}) async {
    final reply = await _request('chat_new_queue', {
      'workbench': workbenchId,
      'agent': ?agent,
    });
    return reply['node'] as String? ?? '';
  }
}
