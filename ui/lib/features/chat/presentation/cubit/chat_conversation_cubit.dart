import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/repository/message_reveals.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import '../../domain/entities/chat_thread.dart';
import '../../domain/entities/chat_voice.dart';
import '../../domain/entities/permission_request.dart';
import '../../domain/errors/chat_error.dart';
import '../../domain/usecase/chat_actions.dart';
import '../../domain/usecase/watch_chat.dart';

part 'chat_conversation_state.dart';

/// A conversa de uma bancada: as linhas, quem está nela e os pedidos de
/// permissão, inteiros como o core os manda. É dono da assinatura do chat:
/// abre ao nascer e cancela no `close()`; o composer e o painel da fila seguem
/// [threads] em vez de assinar de novo.
class ChatConversationCubit extends Cubit<ChatConversationState> {
  ChatConversationCubit({
    required this.workbenchId,
    required WatchChat watch,
    required this._actions,
    this.node,
    this._reveals,
  }) : super(const ChatOpening()) {
    _subscription = watch(workbenchId, node: node).listen(_onThread);
  }

  final String workbenchId;

  /// Preso a um nó: a conversa dele inteira, e os gestos de passo e histórico
  /// valem nela.
  final String? node;
  final ChatActions _actions;
  final MessageReveals? _reveals;
  StreamSubscription<String>? _asked;
  final _revealed = StreamController<String>.broadcast();
  final _revealFailures = StreamController<ChatError>.broadcast();
  StreamSubscription<ChatThread>? _subscription;
  var _thread = const ChatThread();
  final _changes = StreamController<ChatThread>.broadcast();
  final _voice = StreamController<VoiceEvent>.broadcast();

  /// Os eventos de voz, na hora em que chegam: não mudam a conversa, e quem
  /// nasce depois não recebe um passo que já passou.
  Stream<VoiceEvent> get voiceEvents => _voice.stream;

  void _onThread(ChatThread thread) {
    if (thread.voice case final event?) {
      _voice.add(event);
      return;
    }
    _thread = thread;
    emit(
      ChatShown(
        blocks: deskBlocks(thread.blocks),
        participants: thread.participants,
        permissions: thread.permissions,
      ),
    );
    _changes.add(thread);
  }

  /// A thread a cada mudança, começando pela de agora: quem chega depois não
  /// espera o próximo evento do core para saber quem está na conversa.
  Stream<ChatThread> get threads {
    late final StreamController<ChatThread> out;
    StreamSubscription<ChatThread>? changes;
    out = StreamController<ChatThread>(
      onListen: () {
        out.add(_thread);
        changes = _changes.stream.listen(out.add);
      },
      onCancel: () => changes?.cancel(),
    );
    return out.stream;
  }

  /// Os botões da bandeja: permitir, sempre ou negar.
  void answer(String request, String answer) =>
      _fire(_actions.answerPermission(workbenchId, request, answer: answer));

  /// Uma opção escolhida de uma pergunta de uma só.
  void choose(String request, String choice) =>
      _fire(_actions.answerPermission(workbenchId, request, choice: choice));

  /// As respostas de várias perguntas, juntas.
  void answerAll(String request, Map<String, List<String>> answers) =>
      _fire(_actions.answerPermission(workbenchId, request, answers: answers));

  /// Abre ou fecha um passo: o clique no título dele.
  void toggleStep(String blockId) =>
      _fire(_actions.toggleStep(workbenchId, blockId, node: node));

  /// Avança o nível da capa de uma sequência de passos.
  void cycleGroup(String blockId) =>
      _fire(_actions.cycleGroup(workbenchId, blockId, node: node));

  /// Cada mensagem pedida de fora que já está na janela: a tela rola até ela.
  Stream<String> get revealed => _revealed.stream;

  /// O core não achou a mensagem pedida nesta conversa.
  Stream<ChatError> get revealFailures => _revealFailures.stream;

  /// Passa a atender os pedidos de "mostrar a mensagem" da bancada, o de
  /// antes de nascer incluído. Só a página do chat chama: o composer do
  /// canvas tem a sua conversa e não pode gastar o pedido.
  void followReveals() {
    final reveals = _reveals;
    if (reveals == null || _asked != null) return;
    _asked = reveals.asked
        .where((wb) => wb == workbenchId)
        .listen((_) => _reveal(reveals.take(workbenchId)));
    _reveal(reveals.take(workbenchId));
  }

  Future<void> _reveal(String? messageKey) async {
    if (messageKey == null) return;
    try {
      await _actions.reveal(workbenchId, messageKey, node: node);
      if (!_revealed.isClosed) _revealed.add(messageKey);
    } on ChatError catch (error) {
      if (!_revealFailures.isClosed) _revealFailures.add(error);
    }
  }

  /// A janela de histórico cresce quando se rola até o começo. Devolve o
  /// futuro para quem rola saber se o pedido falhou e poder repetir.
  Future<void> loadMore() => _actions.loadMore(workbenchId, node: node);

  /// Arquiva a conversa; quem chama já confirmou.
  void clear() => _fire(_actions.clear(workbenchId));

  /// Qualquer clique no chat é você olhando: o "terminou" de quem acabou
  /// cai, como no canvas. Só pede quando há o que apagar.
  void seen() {
    final done = state.participants.any((p) => p.activity == 'waiting');
    if (done) _fire(_actions.seen(workbenchId));
  }

  /// "Enviar agora" na bolha que espera o agente. Se ela já foi, a thread que
  /// o core manda em seguida mostra.
  void sendNow(String messageKey) =>
      _fire(_actions.sendNow(workbenchId, messageKey));

  /// O link da resposta, no navegador; recusa do sistema não tem o que mostrar.
  void openLink(String url) => _fire(_actions.openLink(url));

  /// ⌥-clique num link local de [opener]: a prévia web ao lado.
  void previewLink(String url, String? opener) =>
      _actions.previewLink(workbenchId, url, opener: opener);

  /// Gesto é "mande e siga": o que vale é a thread que o core devolve.
  void _fire(Future<void> future) =>
      unawaited(future.catchError((_) {}, test: (error) => error is ChatError));

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _asked?.cancel();
    await _revealed.close();
    await _revealFailures.close();
    await _changes.close();
    await _voice.close();
    return super.close();
  }
}

/// A conversa de um nó sem terminal (`chat/<bancada>/<nó>`): todos os turnos
/// dele, inclusive os que outro agente pediu. Tipo próprio para o card ter as
/// duas conversas (a dele e a da bancada, dona das permissões) lado a lado.
class NodeChatCubit extends ChatConversationCubit {
  NodeChatCubit({
    required super.workbenchId,
    required String super.node,
    required super.watch,
    required super.actions,
  });
}
