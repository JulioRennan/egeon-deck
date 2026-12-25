import 'dart:async';

import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_completion.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_queue.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_update.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_voice.dart';
import 'package:egeon_deck/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_deck/features/chat/domain/repository/chat_repository.dart';
import 'package:egeon_deck/core/domain/entities/message_quote.dart';

/// O chat falso: o teste empurra eventos e lê os gestos da UI.
class FakeChatRepository implements ChatRepository {
  final _updates = StreamController<ChatUpdate>.broadcast();
  final steps = <String>[];
  final groups = <String>[];
  final sent = <({List<String> to, String text, String? quote})>[];
  var more = 0;

  /// Faz `chat_more` falhar, para provar que o pedido se repete.
  var failMore = false;
  var snapshots = 0;
  var watchers = 0;

  /// O que o "core" devolve ao pedir o instantâneo.
  ChatThread thread = const ChatThread();

  void push(ChatUpdate update) => _updates.add(update);

  /// Entrega a thread inteira, como o core na assinatura.
  void reset(
    int rev,
    List<ChatBlock> blocks, {
    List<ChatParticipantInfo>? participants,
    List<ChatQueueInfo>? queues,
    List<PermissionRequest> permissions = const [],
  }) => push(
    ChatUpdate(
      workbench: 'b1',
      rev: rev,
      ops: [
        ResetOp(blocks),
        if (participants != null) ParticipantsOp(participants),
        if (queues != null) QueuesOp(queues),
        PermissionsOp(permissions),
      ],
    ),
  );

  /// As conversas de nó (`chat/<bancada>/<nó>`), cada uma com o seu fluxo.
  final _nodeUpdates = <String, StreamController<ChatUpdate>>{};

  /// Os nós cujo tópico foi assinado, na ordem.
  final nodesWatched = <String>[];

  /// Os gestos feitos na conversa de um nó: `nó/bloco` e `nó` do histórico.
  final nodeSteps = <String>[];
  final nodeMore = <String>[];

  void pushNode(String node, ChatUpdate update) => (_nodeUpdates.putIfAbsent(
    node,
    StreamController<ChatUpdate>.broadcast,
  )).add(update);

  @override
  Stream<ChatUpdate> watch(String workbenchId, {String? node}) {
    late StreamController<ChatUpdate> controller;
    StreamSubscription<ChatUpdate>? inner;
    final source = node == null
        ? _updates
        : _nodeUpdates.putIfAbsent(
            node,
            StreamController<ChatUpdate>.broadcast,
          );
    controller = StreamController<ChatUpdate>(
      onListen: () {
        if (node != null) nodesWatched.add(node);
        watchers++;
        inner = source.stream.listen(controller.add);
      },
      onCancel: () {
        watchers--;
        return inner?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<ChatThread> snapshot(String workbenchId, {String? node}) async {
    snapshots++;
    return thread;
  }

  @override
  Future<void> toggleStep(
    String workbenchId,
    String blockId, {
    String? node,
  }) async =>
      node == null ? steps.add(blockId) : nodeSteps.add('$node/$blockId');

  @override
  Future<void> cycleGroup(
    String workbenchId,
    String blockId, {
    String? node,
  }) async => groups.add(blockId);

  /// As chaves pedidas pelo `chat_reveal`; [refuseReveal] faz recusar.
  final reveals = <String>[];
  ChatError? refuseReveal;

  @override
  Future<void> reveal(
    String workbenchId,
    String messageKey, {
    String? node,
  }) async {
    reveals.add(messageKey);
    if (refuseReveal case final error?) throw error;
  }

  @override
  Future<void> loadMore(String workbenchId, {String? node}) async {
    if (node != null) nodeMore.add(node);
    more++;
    if (failMore) throw StateError('falhou');
  }

  var clears = 0;
  final completions = <({String text, int caret, String? to})>[];

  /// O que o "core" sugere; por padrão, nada.
  ChatCompletion Function(String text, int caret) completer = (text, caret) =>
      ChatCompletion.none(caret);
  final answers = <Map<String, Object?>>[];

  @override
  Future<void> answerPermission(
    String workbenchId,
    String request, {
    String? answer,
    String? choice,
    Map<String, List<String>>? answers,
  }) async => this.answers.add({
    'request': request,
    'answer': ?answer,
    'choice': ?choice,
    'answers': ?answers,
  });

  @override
  Future<ChatCompletion> complete(
    String workbenchId,
    String text,
    int caret, {
    String? to,
    String? search,
  }) async {
    completions.add((text: text, caret: caret, to: to));
    return completer(text, caret);
  }

  @override
  Future<void> clear(String workbenchId) async => clears++;

  final sentNow = <String>[];

  @override
  Future<void> sendNow(String workbenchId, String messageKey) async =>
      sentNow.add(messageKey);

  int seens = 0;

  @override
  Future<void> seen(String workbenchId) async => seens++;

  final links = <String>[];

  @override
  Future<void> openLink(String url) async => links.add(url);

  @override
  Future<void> send(
    String workbenchId, {
    required List<String> to,
    required String text,
    String? quoteKey,
    List<MessageQuote> quotes = const [],
    bool private = false,
  }) async {
    sent.add((to: to, text: text, quote: quoteKey));
    if (refuseSend case final error?) throw error;
    if (quotes.isNotEmpty) fileQuotes.add(quotes);
    if (private) privateSends.add(text);
  }

  /// Faz o `chat_send` ser recusado com este erro.
  ChatError? refuseSend;

  /// Os trechos de arquivo de cada envio que os levou.
  final fileQuotes = <List<MessageQuote>>[];

  /// Os textos mandados pelo chat privado de um agente.
  final privateSends = <String>[];

  /// Os gestos da voz, na ordem: `hold:<agente>` e `release:<agente>`
  /// (`:privado` quando é).
  final voice = <String>[];

  /// A recusa do "core" ao pedir para gravar.
  ChatError? refuseVoice;

  /// Segura a resposta ao apertar até o teste a dar.
  Completer<void>? answerVoice;

  /// O core conta um passo da voz.
  void say(VoiceEvent event) => push(ChatUpdate.heard('b1', event));

  @override
  Future<void> holdVoice(String workbenchId, String to) async {
    voice.add('hold:$to');
    await answerVoice?.future;
    if (refuseVoice case final error?) throw error;
  }

  @override
  Future<void> releaseVoice(
    String workbenchId,
    String to, {
    bool private = false,
  }) async => voice.add('release:$to${private ? ':privado' : ''}');

  /// As filas criadas pelo chat: o agente a que cada uma nasceu ligada.
  final newQueues = <String?>[];

  @override
  Future<String> newQueue(String workbenchId, {String? agent}) async {
    newQueues.add(agent);
    return 'fila${newQueues.length}';
  }
}
