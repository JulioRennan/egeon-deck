import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../node/queue/domain/entities/prompt_queue.dart';
import '../../../node/queue/domain/entities/queue_item.dart';
import '../../../node/queue/domain/errors/queue_error.dart';
import '../../../node/queue/domain/usecase/edit_queue.dart';
import '../../../node/queue/domain/usecase/watch_queue.dart';
import '../../domain/entities/chat_thread.dart';
import '../../domain/errors/chat_error.dart';
import '../../domain/usecase/chat_actions.dart';

part 'chat_queue_state.dart';

/// A fila de prompts da bancada vista do chat: a faixa acima do composer, o
/// painel ao lado da conversa e o modo Fila do composer. É a mesma fila do nó
/// no canvas; com mais de uma, vale a primeira que o core lista para a bancada.
/// Segue a thread da [ChatConversationCubit] para saber qual é e assina só ela.
class ChatQueueCubit extends Cubit<ChatQueueState> {
  ChatQueueCubit({
    required this.workbenchId,
    required Stream<ChatThread> threads,
    required this._watch,
    required this._edit,
    required this._actions,
  }) : super(const ChatQueueAbsent()) {
    _threads = threads.listen(_onThread);
  }

  final String workbenchId;
  final WatchQueue _watch;
  final EditQueue _edit;
  final ChatActions _actions;
  StreamSubscription<ChatThread>? _threads;
  StreamSubscription<PromptQueue>? _queue;
  String? _nodeId;

  /// A fila que o composer acabou de criar: até o core a pôr na lista da
  /// bancada, uma thread sem fila não a desfaz.
  String? _created;

  void _onThread(ChatThread thread) {
    final id = thread.queues.firstOrNull?.id;
    if (id == _nodeId || (id == null && _created == _nodeId)) return;
    _follow(id);
  }

  void _follow(String? id) {
    _nodeId = id;
    unawaited(_queue?.cancel());
    _queue = null;
    if (id == null) {
      emit(const ChatQueueAbsent());
      return;
    }
    _queue = _watch(id).listen((queue) {
      if (!isClosed && id == _nodeId) emit(ChatQueueShown(id, queue));
    });
  }

  /// Põe o texto no fim da fila. Sem fila na bancada, cria uma ligada a
  /// [agent] e a deixa andando: o item vai assim que o agente ficar livre.
  Future<void> add(String text, {String? agent}) async {
    final typed = text.trim();
    if (typed.isEmpty) return;
    try {
      final existing = _nodeId;
      if (existing != null) {
        await _edit.add(existing, text: typed);
        return;
      }
      final node = await _actions.newQueue(workbenchId, agent: agent);
      if (node.isEmpty || isClosed) return;
      _created = node;
      _follow(node);
      await _edit.add(node, text: typed);
      // A fila nasce parada no core; a criada pelo composer já anda.
      await _edit.setAuto(node, on: true);
    } on QueueError {
      return;
    } on ChatError {
      return;
    }
  }

  /// O texto editado no composer volta ao item.
  void save(String id, String text) {
    final node = _nodeId;
    final typed = text.trim();
    if (node == null || typed.isEmpty) return;
    _fire(_edit.update(node, id, typed));
  }

  void remove(String id) {
    final node = _nodeId;
    if (node != null) _fire(_edit.remove(node, id));
  }

  /// Sobe um lugar entre os próximos: passa à frente do pendente anterior,
  /// não de um que já foi.
  void raise(String id) {
    final node = _nodeId;
    final items = state.queue.items;
    final at = items.indexWhere((i) => i.id == id);
    if (node == null || at <= 0) return;
    final before = items.sublist(0, at).lastIndexWhere(ChatQueueState.isNext);
    if (before >= 0) _fire(_edit.move(node, id, to: before));
  }

  /// Manda o item ao agente agora, fora da vez. Agente ocupado o core recusa,
  /// e o item fica onde estava.
  void sendNow(String id) {
    final node = _nodeId;
    if (node != null) _fire(_edit.send(node, id: id));
  }

  /// Pausar é desligar o envio automático: nada novo sai até retomar.
  void setPaused({required bool paused}) {
    final node = _nodeId;
    if (node != null) _fire(_edit.setAuto(node, on: !paused));
  }

  /// Um pedido feito volta à fila, como o próximo a ir.
  Future<void> resend(String text) async {
    final node = _nodeId;
    final typed = text.trim();
    if (node == null || typed.isEmpty) return;
    final items = state.queue.items;
    final first = items.indexWhere(ChatQueueState.isNext);
    final to = first < 0 ? items.length : first;
    try {
      final id = await _edit.add(node, text: typed);
      if (id.isNotEmpty) await _edit.move(node, id, to: to);
    } on QueueError {
      return;
    }
  }

  /// Comando é "mande e siga": o estado que o core mandar a seguir corrige a
  /// tela se ele recusar.
  void _fire(Future<void> future) => unawaited(
    future.catchError((_) {}, test: (error) => error is QueueError),
  );

  @override
  Future<void> close() async {
    await _threads?.cancel();
    await _queue?.cancel();
    return super.close();
  }
}
