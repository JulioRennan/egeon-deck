import 'dart:async';

import 'package:egeon_client/features/chat/domain/repository/chat_repository.dart';
import 'package:egeon_client/features/node/queue/domain/entities/prompt_queue.dart';
import 'package:egeon_client/features/node/queue/domain/entities/queue_item.dart';
import 'package:egeon_client/features/node/queue/domain/repository/queue_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Uma tarefa e a fila em que está.
class QueuedTask {
  const QueuedTask(this.queueId, this.queue, this.item);

  final String queueId;
  final PromptQueue queue;
  final QueueItem item;

  /// Quem a recebeu ou vai receber.
  String? get agent => item.sentTo ?? queue.destination;
}

class QueuesState {
  const QueuesState([this.queues = const {}]);

  final Map<String, PromptQueue> queues;

  List<QueuedTask> _those(ItemStatus status) => [
    for (final MapEntry(key: id, value: queue) in queues.entries)
      for (final item in queue.items)
        if (item.status == status && !item.empty) QueuedTask(id, queue, item),
  ];

  List<QueuedTask> get now => _those(ItemStatus.sent);
  List<QueuedTask> get next => _those(ItemStatus.pending);
  List<QueuedTask> get done => _those(ItemStatus.done);

  /// Alguma anda sozinha.
  bool get running => queues.values.any((queue) => queue.auto);
}

/// As filas de uma bancada numa lista só. No computador cada agente tem a sua;
/// aqui se vê a ordem de todas.
class QueuesCubit extends Cubit<QueuesState> {
  QueuesCubit(this.benchId, this._queues, this._chat)
    : super(const QueuesState());

  final String benchId;
  final QueueRepository _queues;
  final ChatRepository _chat;
  final _watched = <String, StreamSubscription<PromptQueue>>{};

  /// As filas que a bancada tem agora.
  void follow(List<String> ids) {
    final gone = {..._watched.keys}.difference({...ids});
    for (final id in gone) {
      unawaited(_watched.remove(id)!.cancel());
    }
    if (gone.isNotEmpty) {
      emit(
        QueuesState(
          {...state.queues}..removeWhere((id, _) => gone.contains(id)),
        ),
      );
    }
    for (final id in ids) {
      _watched.putIfAbsent(
        id,
        () => _queues
            .watch(id)
            .listen((queue) => emit(QueuesState({...state.queues, id: queue}))),
      );
    }
  }

  /// No fim da fila de [agent]; sem uma dele, nasce, já andando.
  Future<void> add(String text, String agent) async {
    for (final MapEntry(key: id, value: queue) in state.queues.entries) {
      if (queue.destination != agent) continue;
      await _queues.add(id, text: text);
      return;
    }
    final id = await _chat.newQueue(benchId, agent: agent);
    if (id.isEmpty) return;
    await _queues.add(id, text: text);
    await _queues.setAuto(id, on: true);
  }

  /// Pausa ou retoma todas.
  Future<void> run({required bool on}) async {
    for (final id in state.queues.keys) {
      await _queues.setAuto(id, on: on);
    }
  }

  Future<void> sendNow(QueuedTask task) =>
      _queues.send(task.queueId, id: task.item.id);

  Future<void> edit(QueuedTask task, String text) =>
      _queues.update(task.queueId, task.item.id, text);

  Future<void> remove(QueuedTask task) =>
      _queues.remove(task.queueId, task.item.id);

  Future<void> reopen(QueuedTask task) =>
      _queues.reopen(task.queueId, task.item.id);

  Future<void> reply(QueuedTask task, String text) =>
      _queues.reply(task.queueId, task.item.id, text);

  /// A tarefa vizinha de [task] na fila dela, entre as que ainda não foram.
  QueuedTask? _beside(QueuedTask task, int step) {
    final same = [
      for (final t in state.next)
        if (t.queueId == task.queueId) t,
    ];
    final at = same.indexWhere((t) => t.item.id == task.item.id);
    return at < 0 ? null : same.elementAtOrNull(at + step);
  }

  bool canMove(QueuedTask task, int step) =>
      (step > 0 || _place(task) > 0) && _beside(task, step) != null;

  int _place(QueuedTask task) => [
    for (final t in state.next)
      if (t.queueId == task.queueId) t.item.id,
  ].indexOf(task.item.id);

  Future<void> move(QueuedTask task, int step) async {
    final to = task.queue.indexOf(_beside(task, step)?.item.id ?? '');
    if (to != null) await _queues.move(task.queueId, task.item.id, to: to);
  }

  @override
  Future<void> close() async {
    for (final subscription in _watched.values) {
      await subscription.cancel();
    }
    return super.close();
  }
}
